import * as T from 'three';
import { createWorld } from './world';
import { createHorse, createRider, createConvoy, type Horse, type Rider } from './models';
import { GameAudio } from './audio';
import { approach, canHit, canMount, clamp, shortestAngle, WORLD_LIMIT } from './rules';
import type { Quality, World, WorldId } from './types';

export interface GameSettings { muted: boolean; quality: Quality; sensitivity: number; }
export interface HudState { mounted: boolean; mounting: boolean; speed: number; nearHorse: boolean; distance: number; objective: number; defeated: number; total: number; aiming: boolean; cinematic: boolean; lance: boolean; elapsed: number; x: number; z: number; yaw: number; enemies: {x:number;z:number}[]; }
interface Enemy { horse: Horse; rider: Rider; position: T.Vector3; alive: boolean; phase: number; }
export class RidingGame {
  private renderer: T.WebGLRenderer;
  private scene = new T.Scene();
  private camera = new T.PerspectiveCamera(58, 1, 0.15, 1700);
  private world: World;
  private horse: Horse;
  private rider: Rider;
  private enemies: Enemy[] = [];
  private allies: { rider: Rider; position: T.Vector3 }[] = [];
  private audio = new GameAudio();
  private clock = new T.Clock();
  private frame = 0;
  private keys = new Set<string>();
  private foot = new T.Vector3();
  private position = new T.Vector3();
  private yaw = 0;
  private speed = 0;
  private mounted = false;
  private transition = 0;
  private mountingFrom = new T.Vector3();
  private elapsed = 0;
  private distance = 0;
  private attack = 0;
  private cooldown = 0;
  private jump = 0;
  private jumpVelocity = 0;
  private aiming = false;
  private lance = false;
  private cinematic = false;
  private tutorialShown = false;
  private objective = 0;
  private defeated = 0;
  private target = new T.Vector3(0, 0, -100);
  private orbit = 0;
  private pitch = 0.1;
  private dragging = false;
  private paused = false;
  private disposed = false;
  private dust: T.Points;
  private convoy?: ReturnType<typeof createConvoy>;
  private dustPositions = new Float32Array(220 * 3);
  private hudTimer = 0;
  private resizeObserver: ResizeObserver;
  private abort = new AbortController();
  constructor(private container: HTMLElement, readonly id: WorldId, private settings: GameSettings, private onHud: (hud: HudState) => void, private onPause: () => void, private onMessage: (text: string) => void, private onComplete: () => void) {
    this.renderer = new T.WebGLRenderer({ antialias: settings.quality === 'high', powerPreference: 'high-performance' });
    this.renderer.setPixelRatio(Math.min(devicePixelRatio, settings.quality === 'high' ? 1.7 : 1));
    this.renderer.shadowMap.enabled = settings.quality === 'high'; this.renderer.shadowMap.type = T.PCFSoftShadowMap;
    this.renderer.outputColorSpace = T.SRGBColorSpace; this.renderer.toneMapping = T.ACESFilmicToneMapping; this.renderer.toneMappingExposure = 1.14;
    container.appendChild(this.renderer.domElement); this.renderer.domElement.setAttribute('aria-label', 'Interactive 3D horseback adventure');
    const desert = id === 'outlaw';
    this.scene.background = new T.Color(desert ? '#c9b593' : '#a5b7af');
    this.scene.fog = new T.FogExp2(desert ? '#c9b593' : '#a5b7af', desert ? 0.0023 : 0.0028);
    this.scene.add(new T.HemisphereLight(desert ? '#fff1cb' : '#e2f0ee', desert ? '#6d4933' : '#535940', 2.3));
    const sun = new T.DirectionalLight(desert ? '#ffd4a0' : '#ffe3b0', 3.5); sun.position.set(-65, 70, -80); sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048); sun.shadow.camera.left = -48; sun.shadow.camera.right = 48; sun.shadow.camera.top = 48; sun.shadow.camera.bottom = -48; sun.shadow.bias = -0.0005; sun.shadow.normalBias = 0.04; this.scene.add(sun); this.scene.add(sun.target);
    const sky = new T.Mesh(new T.SphereGeometry(1400, 24, 16), new T.ShaderMaterial({ side: T.BackSide, depthWrite: false, uniforms: { top: { value: new T.Color(desert ? '#68878c' : '#63828c') }, bottom: { value: new T.Color(desert ? '#edc391' : '#d4dbca') } }, vertexShader: 'varying vec3 vPosition; void main(){vPosition=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: 'varying vec3 vPosition;uniform vec3 top;uniform vec3 bottom;void main(){float h=normalize(vPosition).y;vec3 col=mix(bottom,top,pow(max(h,0.),.55));gl_FragColor=vec4(col,1.);}' })); this.scene.add(sky);
    this.world = createWorld(id, settings.quality); this.scene.add(this.world.group);
    this.position.copy(this.world.spawn); this.foot.copy(this.position).add(new T.Vector3(2.5, 0, 1.5));
    this.horse = createHorse(id); this.horse.group.position.copy(this.position); this.scene.add(this.horse.group);
    this.rider = createRider(id); this.rider.group.position.copy(this.foot); this.scene.add(this.rider.group);
    this.createEncounters();
    if(desert){this.convoy=createConvoy(this.world.heightAt);this.scene.add(this.convoy.group);}
    this.camera.position.copy(this.foot).add(new T.Vector3(5, 5, 10)); this.camera.lookAt(this.position.clone().add(new T.Vector3(0, 2, 0)));
    const dustGeometry = new T.BufferGeometry(); for (let i=0;i<220;i++) this.dustPositions[i*3+1] = -100;
    dustGeometry.setAttribute('position', new T.BufferAttribute(this.dustPositions, 3));
    this.dust = new T.Points(dustGeometry, new T.PointsMaterial({ color: desert ? '#d7bc8d' : '#b6b393', size: 0.32, transparent: true, opacity: 0.27, depthWrite: false })); this.dust.frustumCulled = false; this.scene.add(this.dust);
    const signal = this.abort.signal;
    window.addEventListener('keydown', this.keyDown, { signal }); window.addEventListener('keyup', this.keyUp, { signal }); window.addEventListener('blur', this.blur, { signal });
    const canvas = this.renderer.domElement;
    canvas.addEventListener('contextmenu', e => e.preventDefault(), { signal });
    canvas.addEventListener('pointerdown', e => { if (e.button === 2) this.aiming = !this.aiming; else if (e.button === 0) this.performAttack(); this.dragging = e.button === 1; canvas.setPointerCapture(e.pointerId); }, { signal });
    canvas.addEventListener('pointerup', () => this.dragging = false, { signal });
    canvas.addEventListener('pointermove', e => { if (e.buttons === 1 || this.dragging || this.aiming) { this.orbit -= e.movementX * 0.003 * this.settings.sensitivity; this.pitch = clamp(this.pitch + e.movementY * 0.002, -0.3, 0.65); } }, { signal });
    canvas.addEventListener('wheel', e => { e.preventDefault(); this.pitch = clamp(this.pitch + e.deltaY * 0.001, -0.3, 0.65); }, { signal, passive: false });
    this.resizeObserver = new ResizeObserver(this.resize); this.resizeObserver.observe(container); this.resize();
    void this.audio.start(); this.audio.setMuted(settings.muted); this.frame = requestAnimationFrame(this.tick);
  }
  private createEncounters() {
    const positions = this.id === 'outlaw' ? [[-8,-100],[7,-116],[0,-137],[10,-154]] : [[-10,-95],[0,-105],[10,-97],[-5,-126],[8,-132],[0,-145]];
    for (const [x,z] of positions) {
      const horse = createHorse(this.id, true), rider = createRider(this.id, true), position = new T.Vector3(x, this.world.heightAt(x,z), z);
      horse.group.position.copy(position); horse.group.rotation.y = Math.PI; rider.group.position.copy(position).add(new T.Vector3(0,2.1,0)); rider.group.rotation.y = Math.PI;
      this.scene.add(horse.group, rider.group); this.enemies.push({ horse,rider,position,alive:true,phase:Math.random()*6 });
    }
    if (this.id === 'knight') for(let i=0;i<16;i++) {
      const rider=createRider('knight'); const position=new T.Vector3((i%4-1.5)*3,0,-14-Math.floor(i/4)*4); position.y=this.world.heightAt(position.x,position.z);
      rider.group.position.copy(position); this.scene.add(rider.group); this.allies.push({rider,position});
    }
  }
  private resize = () => { const w=this.container.clientWidth,h=this.container.clientHeight; this.camera.aspect=w/h;this.camera.updateProjectionMatrix();this.renderer.setSize(w,h); };
  private keyDown = (e: KeyboardEvent) => {
    if (['Space','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','Tab'].includes(e.code)) e.preventDefault();
    if (e.repeat) return;
    this.keys.add(e.code);
    if (e.code === 'Escape') this.onPause();
    if(this.paused)return;
    if (e.code === 'KeyE') this.mount();
    if (e.code === 'KeyQ') { this.aiming = !this.aiming; this.audio.play('ui'); }
    if (e.code === 'KeyF' || e.code === 'Enter') this.performAttack();
    if (e.code === 'KeyR' && this.id === 'knight') { this.lance=!this.lance; this.onMessage(this.lance?'Lance equipped':'Sword equipped'); }
    if (e.code === 'Space' && this.mounted && this.jump === 0) { this.jumpVelocity=7; this.audio.play('jump'); }
    if (e.code === 'KeyC') { this.orbit=0;this.pitch=0.1; }
  };
  private keyUp = (e: KeyboardEvent) => this.keys.delete(e.code);
  private blur = () => { this.keys.clear(); if(!this.paused)this.onPause(); };
  input(code:string,down:boolean) { if(down)this.keyDown({code,repeat:false,preventDefault(){}} as KeyboardEvent); else this.keys.delete(code); }
  private mount() {
    if(this.transition>0)return;
    if(this.mounted) {
      if(Math.abs(this.speed)>2){this.onMessage('Slow to a walk before dismounting');return;}
      this.mounted=false;this.foot.copy(this.position).add(new T.Vector3(2.3*Math.cos(this.yaw),0,-2.3*Math.sin(this.yaw)));this.foot.y=this.world.heightAt(this.foot.x,this.foot.z);this.rider.group.position.copy(this.foot);this.audio.play('dismount');this.aiming=false;
    } else if(canMount(this.foot.distanceTo(this.position),this.speed)) { this.transition=0.001;this.mountingFrom.copy(this.foot);this.audio.play('mount'); }
    else this.onMessage('Walk closer to your horse to mount');
  }
  private performAttack() {
    if(this.paused || !this.mounted || this.cooldown>0 || this.transition>0)return;
    if(this.id==='outlaw'&&!this.aiming){this.aiming=true;this.onMessage('Line up a rider, then click or press F');return;}
    this.attack=0.001;this.cooldown=this.id==='outlaw'?0.8:0.5;
    const kind=this.id==='outlaw'?'shot':this.lance?'lance':'sword';this.audio.play(kind);this.cinematic=false;
    const origin=this.position; const facing=new T.Vector3(-Math.sin(this.yaw+(this.aiming?this.orbit:0)),0,-Math.cos(this.yaw+(this.aiming?this.orbit:0)));
    let hit:Enemy|undefined;let nearest=Infinity;
    for(const enemy of this.enemies) {if(!enemy.alive)continue;const delta=enemy.position.clone().sub(origin);delta.y=0;const d=delta.length();if(canHit(d,delta.normalize().dot(facing),kind)&&d<nearest){nearest=d;hit=enemy;}}
    if(hit){hit.alive=false;this.defeated++;this.audio.play('hit');this.onMessage(this.id==='outlaw'?'Raider driven off':'Opponent unhorsed');
      if(this.defeated===this.enemies.length){this.objective=3;this.audio.play('complete');setTimeout(()=>{if(!this.disposed)this.onComplete();},900);}
    }
  }
  setPaused(value:boolean) { this.paused=value;this.keys.clear();if(!value){this.clock.getDelta();void this.audio.start();} }
  updateSettings(settings: GameSettings) {this.settings=settings;this.audio.setMuted(settings.muted);this.renderer.setPixelRatio(Math.min(devicePixelRatio,settings.quality==='high'?1.7:1));this.renderer.shadowMap.enabled=settings.quality==='high';}
  private tick = () => {
    if(this.disposed)return;this.frame=requestAnimationFrame(this.tick);
    const realDt=Math.min(this.clock.getDelta(),0.05); if(this.paused)return;
    const dt=realDt*(this.cinematic?0.28:1);this.elapsed+=dt;this.cooldown=Math.max(0,this.cooldown-realDt);
    if(this.attack>0){this.attack+=realDt*2.4;if(this.attack>=1)this.attack=0;}
    const forward=this.keys.has('KeyW')||this.keys.has('ArrowUp'), backward=this.keys.has('KeyS')||this.keys.has('ArrowDown'), left=this.keys.has('KeyA')||this.keys.has('ArrowLeft'), right=this.keys.has('KeyD')||this.keys.has('ArrowRight');
    const gallop=this.keys.has('ShiftLeft')||this.keys.has('ShiftRight');
    const topSpeed=this.mounted?(gallop?25:13):5;
    this.speed=approach(this.speed,this.transition>0?0:forward?topSpeed:backward?-topSpeed*0.35:0,dt*(this.mounted?7:15));
    if(this.transition===0){this.yaw+=(Number(left)-Number(right))*dt*(this.mounted?1.25:2.2);const active=this.mounted?this.position:this.foot;const oldX=active.x,oldZ=active.z;active.x=clamp(active.x-Math.sin(this.yaw)*this.speed*dt,-WORLD_LIMIT,WORLD_LIMIT);active.z=clamp(active.z-Math.cos(this.yaw)*this.speed*dt,-WORLD_LIMIT,WORLD_LIMIT);if(this.convoy&&active.x>-28.5&&active.x<-19.5&&active.z>-154&&active.z<-85){active.x=oldX;active.z=oldZ;this.speed=0;}active.y=this.world.heightAt(active.x,active.z);}
    if(this.mounted)this.distance+=Math.abs(this.speed)*dt;
    if(this.jumpVelocity!==0||this.jump>0){this.jumpVelocity-=dt*18;this.jump=Math.max(0,this.jump+this.jumpVelocity*dt);if(this.jump===0)this.jumpVelocity=0;}
    this.horse.group.position.copy(this.position);this.horse.group.position.y+=this.jump+(this.mounted?Math.abs(Math.sin(this.elapsed*(this.speed>12?26:16)))*Math.min(Math.abs(this.speed)*0.008,0.14):0);this.horse.group.rotation.y=this.mounted?this.yaw:this.horse.group.rotation.y;
    this.horse.update(this.elapsed,this.mounted?this.speed:0);
    const saddle=this.horse.group.position.clone().add(new T.Vector3(0,2.2,0));
    if(this.transition>0){this.transition+=realDt/1.8;const t=clamp(this.transition,0,1),ease=t*t*(3-2*t);const climb=clamp((t-.12)/.6,0,1);this.rider.group.position.lerpVectors(this.mountingFrom,saddle,ease);this.rider.group.position.y=this.mountingFrom.y+(saddle.y-this.mountingFrom.y)*Math.sin(climb*Math.PI/2);this.rider.group.rotation.y=this.horse.group.rotation.y;if(t>=1){this.transition=0;this.mounted=true;this.yaw=this.horse.group.rotation.y;this.objective=Math.max(1,this.objective);this.onMessage(this.id==='outlaw'?'Follow the smoke. Find the Iron Caravan.':'Ride with your company. The borderlands await.');}}
    else {this.rider.group.position.copy(this.mounted?saddle:this.foot);this.rider.group.rotation.y=this.yaw;}
    this.rider.update(this.elapsed,this.speed,this.mounted,this.attack,this.aiming,this.lance);
    if(this.transition>0){const t=this.transition;this.rider.arms.forEach(a=>a.rotation.x=-1.1);this.rider.legs[0].rotation.x=-Math.sin(t*Math.PI)*1.2;this.rider.legs[1].rotation.z=Math.sin(clamp((t-.3)/.7,0,1)*Math.PI)*1.5;}
    const active=this.mounted?this.position:this.foot, nearBattle=active.distanceTo(this.target)<65;
    if(this.mounted&&nearBattle&&this.objective<2){this.objective=2;this.onMessage(this.id==='outlaw'?'The caravan is under attack. Drive off the raiders.':'Break the enemy line. Stay in the saddle.');}
    if(this.mounted&&nearBattle&&!this.tutorialShown){this.cinematic=true;this.tutorialShown=true;window.setTimeout(()=>{this.cinematic=false;},11000);}
    this.enemies.forEach(enemy=>{if(enemy.alive){
      if(nearBattle){const a=this.elapsed*0.15+enemy.phase;enemy.position.x+=Math.sin(a)*dt*1.7;enemy.position.z+=Math.cos(a)*dt;}
      enemy.position.y=this.world.heightAt(enemy.position.x,enemy.position.z);enemy.horse.group.position.copy(enemy.position);enemy.rider.group.position.copy(enemy.position).add(new T.Vector3(0,2.2,0));enemy.horse.update(this.elapsed+enemy.phase,nearBattle?3:0);enemy.rider.update(this.elapsed,0,true,0,false,false);
    }else{enemy.rider.group.rotation.z=approach(enemy.rider.group.rotation.z,Math.PI/2,dt*3);enemy.rider.group.position.y=approach(enemy.rider.group.position.y,enemy.position.y+0.3,dt*5);enemy.horse.group.position.z+=dt*12;enemy.horse.update(this.elapsed,12);if(enemy.horse.group.position.z>active.z+100){enemy.horse.group.visible=false;enemy.rider.group.visible=false;}}});
    this.allies.forEach((ally,i)=>{if(this.mounted&&this.objective<3){ally.position.z-=dt*4;ally.position.y=this.world.heightAt(ally.position.x,ally.position.z);ally.rider.group.position.copy(ally.position);ally.rider.update(this.elapsed+i,4,false,0,false,false);}});
    this.world.update(dt,this.elapsed,active);
    this.convoy?.update(this.elapsed);
    const followAngle=this.yaw+this.orbit,camDistance=this.aiming?5.7:this.mounted?10.5:7.2;
    const desired=new T.Vector3(active.x+Math.sin(followAngle)*camDistance+(this.aiming?1.3:0),active.y+(this.mounted?5.8:3.8)+this.pitch*9,active.z+Math.cos(followAngle)*camDistance);
    desired.y=Math.max(desired.y,this.world.heightAt(desired.x,desired.z)+1.1);this.camera.position.lerp(desired,1-Math.exp(-realDt*4));
    this.camera.lookAt(active.x-Math.sin(followAngle)*(this.aiming?18:3),active.y+(this.mounted?3.1:1.7)+this.jump,active.z-Math.cos(followAngle)*(this.aiming?18:3));
    this.camera.fov=approach(this.camera.fov,this.aiming?43:gallop&&this.speed>14?67:58,realDt*20);this.camera.updateProjectionMatrix();
    sunFollow(this.scene,active);
    const dustActive=this.mounted&&Math.abs(this.speed)>4;const n=Math.floor(this.elapsed*50)%220;
    for(let i=0;i<220;i++){this.dustPositions[i*3+1]+=dt*0.45;this.dustPositions[i*3]+=dt*0.3;if(i===n&&dustActive){this.dustPositions[i*3]=active.x+(Math.random()-.5);this.dustPositions[i*3+1]=active.y+.3;this.dustPositions[i*3+2]=active.z+Math.cos(this.yaw)*1.5;}}
    this.dust.geometry.attributes.position.needsUpdate=true;this.dust.visible=dustActive;
    this.audio.update(dt,{speed:Math.abs(this.speed),mounted:this.mounted,world:this.id});
    this.hudTimer+=realDt;if(this.hudTimer>0.07){this.hudTimer=0;this.onHud({mounted:this.mounted,mounting:this.transition>0,speed:Math.abs(this.speed),nearHorse:this.foot.distanceTo(this.position)<4.5,distance:this.distance,objective:this.objective,defeated:this.defeated,total:this.enemies.length,aiming:this.aiming,cinematic:this.cinematic,lance:this.lance,elapsed:this.elapsed,x:active.x,z:active.z,yaw:this.yaw,enemies:this.enemies.filter(e=>e.alive).map(e=>({x:e.position.x,z:e.position.z}))});}
    this.renderer.render(this.scene,this.camera);
  };
  dispose(){this.disposed=true;cancelAnimationFrame(this.frame);this.abort.abort();this.resizeObserver.disconnect();this.audio.dispose();this.world.dispose?.();const geometries=new Set<T.BufferGeometry>(),materials=new Set<T.Material>();this.scene.traverse(o=>{if(o instanceof T.Mesh||o instanceof T.Points){geometries.add(o.geometry);const m=o.material;if(Array.isArray(m))m.forEach(a=>materials.add(a));else materials.add(m);}});geometries.forEach(g=>g.dispose());materials.forEach(m=>m.dispose());this.renderer.dispose();this.renderer.domElement.remove();}
}
function sunFollow(scene:T.Scene,position:T.Vector3){const sun=scene.children.find(o=>o instanceof T.DirectionalLight) as T.DirectionalLight|undefined;if(sun){sun.position.copy(position).add(new T.Vector3(-65,70,-80));sun.target.position.copy(position);}}
