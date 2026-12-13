import * as T from 'three';
import { Sky } from 'three/addons/objects/Sky.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { FXAAShader } from 'three/addons/shaders/FXAAShader.js';
import { createWorld } from './world';
import { createHorse, createRider, SADDLE_ROOT_HEIGHT, type Horse, type Rider } from './models';
import { GameAudio } from './audio';
import { approach, canMount, circleBlocked, clamp, moveCircle, shortestAngle, WORLD_LIMIT } from './rules';
import { groundSpeed, terrainGrade, MAX_RIDE_GRADE, safeDismount, moveAtSpeed } from './rules';
import { terrainAngles, supportHeight, saddlePosition, seatRider, hoofContactPoints, hoofCorrection } from './grounding';
import { cameraFraming, riderHeadHeight, DEFAULT_CAMERA_ZOOM, DEFAULT_CAMERA_PITCH, cloudCoverage, cloudFragment, shadeClouds } from './presentation';
import type { Quality, World, WorldId } from './types';

export interface GameSettings { muted: boolean; quality: Quality; sensitivity: number; }
/** Legacy encounter fields stay inert so existing catalogue clients can migrate independently. */
export interface HudState {
  mounted: boolean; mounting: boolean; speed: number; nearHorse: boolean; distance: number;
  objective: number; defeated: number; total: number; aiming: boolean; cinematic: boolean; lance: boolean;
  elapsed: number; x: number; z: number; yaw: number; enemies: { x: number; z: number }[];
  location?: string; discovered?: number; fps?: number; renderer?: string;
  landmarks?: { x: number; z: number; label: string; discovered: boolean }[];
}

export class RidingGame {
  private renderer: T.WebGLRenderer;
  private composer?: EffectComposer;
  private antialias?: ShaderPass;
  private scene = new T.Scene();
  private camera = new T.PerspectiveCamera(50, 1, 0.15, 3000);
  private sun: T.DirectionalLight;
  private sunDirection=new T.Vector3();
  private clouds?:T.Texture;
  private skyTime={value:0};
  private standingHeight=2.3;
  private ridingHeight=4.3;
  private environment?: T.WebGLRenderTarget;
  private world: World;
  private horse: Horse;
  private hoofContacts:ReturnType<typeof hoofContactPoints>=[];
  private rider: Rider;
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
  private mounting = true;
  private transitionFrom = new T.Vector3();
  private transitionTo = new T.Vector3();
  private mountStep = new T.Vector3();
  private mountSide = 1;
  private elapsed = 0;
  private distance = 0;
  private jump = 0;
  private jumpVelocity = 0;
  private orbit = 0.035;
  private pitch = DEFAULT_CAMERA_PITCH;
  private zoom = DEFAULT_CAMERA_ZOOM;
  private dragging = false;
  private pointerX = 0;
  private pointerY = 0;
  private recalling = false;
  private paused = false;
  private disposed = false;
  private dust: T.Points;
  private horseShadow: T.Mesh<T.PlaneGeometry,T.MeshBasicMaterial>;
  private footShadow: T.Mesh<T.PlaneGeometry,T.MeshBasicMaterial>;
  private dustPositions = new Float32Array(160 * 3);
  private dustAges = new Float32Array(160).fill(10);
  private dustIndex = 0;
  private dustEmission = 0;
  private hudTimer = 0;
  private qualityTimer = 0;
  private averageFrame = 1 / 60;
  private effectiveRatio = 1;
  private softwareRenderer = false;
  private discoveries = new Set<string>();
  private currentLocation = '';
  private boundaryMessageAt = -20;
  private resizeObserver: ResizeObserver;
  private abort = new AbortController();
  private scratch = new T.Vector3();
  private cameraDesired = new T.Vector3();
  private lookAt = new T.Vector3();

  constructor(
    private container: HTMLElement,
    readonly id: WorldId,
    private settings: GameSettings,
    private onHud: (hud: HudState) => void,
    private onPause: () => void,
    private onMessage: (text: string) => void,
    // Kept for compatibility; peaceful free roam has no completion condition.
    _onComplete: () => void,
  ) {
    // Canvas MSAA is immutable. Post-process AA can actually follow live preferences.
    this.renderer = new T.WebGLRenderer({ antialias: false, powerPreference: 'high-performance' });
    const gl = this.renderer.getContext();
    const debug = gl.getExtension('WEBGL_debug_renderer_info');
    this.softwareRenderer = debug ? /swiftshader|llvmpipe|software/i.test(gl.getParameter(debug.UNMASKED_RENDERER_WEBGL)) : false;
    this.effectiveRatio = this.pixelRatio();
    this.renderer.setPixelRatio(this.effectiveRatio);
    this.renderer.shadowMap.enabled = settings.quality === 'high' && !this.softwareRenderer;
    this.renderer.shadowMap.type = T.PCFSoftShadowMap;
    this.renderer.outputColorSpace = T.SRGBColorSpace;
    this.renderer.toneMapping = T.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = id === 'outlaw' ? .94 : 1;
    container.appendChild(this.renderer.domElement);
    this.renderer.domElement.setAttribute('aria-label', 'Interactive 3D free-roaming horseback world');

    const desert = id === 'outlaw';
    this.scene.fog = new T.FogExp2(desert ? '#d0b995' : '#aab7a4', desert ? .00065 : .0008);
    this.scene.add(new T.HemisphereLight('#c4d4df',desert?'#93816a':'#798369',1.5));
    this.sun = new T.DirectionalLight(desert ? '#ffe1b3' : '#ffedc9', 3);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(2048, 2048);
    Object.assign(this.sun.shadow.camera, { left: -42, right: 42, top: 42, bottom: -42, near: 5, far: 250 });
    this.sun.shadow.bias = -0.00025;
    this.sun.shadow.normalBias = 0.035;
    this.sun.shadow.camera.updateProjectionMatrix();
    this.scene.add(this.sun, this.sun.target);

    const sky = new Sky();
    // Match the horizon to linear scene fog before the shared output/tone-mapping pass.
    sky.material.uniforms.horizonColor={value:this.scene.fog.color};
    sky.material.fragmentShader='uniform vec3 horizonColor;\n'+sky.material.fragmentShader.replace('#include <tonemapping_fragment>','gl_FragColor.rgb=mix(horizonColor,gl_FragColor.rgb,smoothstep(0.0,0.3,max(direction.y,0.0)));\n#include <tonemapping_fragment>');
    sky.scale.setScalar(200000);
    if(!this.softwareRenderer) {
      this.clouds=cloudCoverage();
      sky.material.uniforms.cloudCoverage={value:this.clouds};sky.material.uniforms.cloudTime=this.skyTime;
      sky.material.fragmentShader=cloudFragment+sky.material.fragmentShader.replace('#include <tonemapping_fragment>',shadeClouds+'\n#include <tonemapping_fragment>');
    }
    sky.material.uniforms.turbidity.value = desert ? 3.5 : 3.8;
    sky.material.uniforms.rayleigh.value = desert ? 1.6 : 1.8;
    sky.material.uniforms.mieCoefficient.value = 0.004;
    sky.material.uniforms.mieDirectionalG.value = 0.82;
    const sunDirection = this.sunDirection.set(-.65,desert?.46:.62,.38).normalize();
    sky.material.uniforms.sunPosition.value.copy(sunDirection);
    this.scene.add(sky);
    // PMREM also needs float render targets; retain direct/hemisphere lighting without them.
    if(!this.softwareRenderer&&this.renderer.extensions.has('EXT_color_buffer_float')) {
      const pmrem = new T.PMREMGenerator(this.renderer);
      this.environment = pmrem.fromScene(this.scene, 0.04, 0.1, 250000, { size: 128 });
      this.scene.environment = this.environment.texture;
      pmrem.dispose();
    }
    this.scene.environmentIntensity = 0.38;

    this.world = createWorld(id, this.softwareRenderer ? 'low' : settings.quality);
    this.scene.add(this.world.group);
    this.position.copy(this.world.spawn);
    this.foot.copy(this.position).add(new T.Vector3(2.5, 0, 1.4));
    this.foot.y = this.world.heightAt(this.foot.x, this.foot.z);
    this.horse = createHorse(id);
    this.hoofContacts=hoofContactPoints(this.horse.group);
    this.horse.group.position.copy(this.position);
    this.scene.add(this.horse.group);
    this.rider = createRider(id);
    this.rider.group.position.copy(this.foot);
    this.scene.add(this.rider.group);
    this.rider.update(0,0,false,0,false,false);
    this.standingHeight=riderHeadHeight(this.rider.group);
    this.rider.update(0,0,true,0,false,false);
    this.ridingHeight=SADDLE_ROOT_HEIGHT+riderHeadHeight(this.rider.group);
    this.rider.update(0,0,false,0,false,false);
    if(this.softwareRenderer||!this.renderer.extensions.has('EXT_color_buffer_float')) {
      // Model reflection textures otherwise trigger Three's implicit float PMREM path.
      const simplified=new Map<T.Material,T.Material>();
      for(const root of [this.horse.group,this.rider.group])root.traverse(object=>{
        if(!(object instanceof T.Mesh))return;
        const simplify=(material:T.Material)=>{
          if(!(material instanceof T.MeshStandardMaterial))return material;
          if(!simplified.has(material)) {
            const copy=material.clone();copy.envMap=null;copy.envMapIntensity=0;
            // Material.clone omits these callbacks; keep the model's shared wind uniforms.
            copy.onBeforeCompile=material.onBeforeCompile;
            copy.customProgramCacheKey=material.customProgramCacheKey.bind(material);
            copy.metalness=Math.min(copy.metalness,.25);copy.roughness=Math.max(copy.roughness,.7);
            if(this.softwareRenderer){copy.normalMap=null;copy.bumpMap=null;}
            simplified.set(material,copy);
          }
          return simplified.get(material)!;
        };
        object.material=Array.isArray(object.material)?object.material.map(simplify):simplify(object.material);
      });
    }
    this.currentLocation = desert ? 'The Ashen Expanse' : 'The Verdant March';
    this.camera.position.copy(this.foot).add(new T.Vector3(.2,this.standingHeight*1.1,this.standingHeight*2.2));
    this.camera.lookAt(this.foot.x,this.foot.y+this.standingHeight*.65,this.foot.z);
    this.sun.position.copy(this.foot).addScaledVector(sunDirection, 140);

    const dustGeometry = new T.BufferGeometry();
    for (let i = 0; i < 160; i++) this.dustPositions[i * 3 + 1] = -100;
    dustGeometry.setAttribute('position', new T.BufferAttribute(this.dustPositions, 3));
    const dustCanvas = document.createElement('canvas'); dustCanvas.width = dustCanvas.height = 32;
    const ctx = dustCanvas.getContext('2d')!;
    const gradient = ctx.createRadialGradient(16, 16, 0, 16, 16, 16);
    gradient.addColorStop(0, '#ffffffbb'); gradient.addColorStop(1, '#ffffff00');
    ctx.fillStyle = gradient; ctx.fillRect(0, 0, 32, 32);
    const dustTexture = new T.CanvasTexture(dustCanvas);
    this.dust = new T.Points(dustGeometry, new T.PointsMaterial({ map: dustTexture, color: desert ? '#d3b687' : '#b8b797', size: desert ? 0.75 : 0.3, transparent: true, opacity: desert ? 0.27 : 0.13, depthWrite: false }));
    this.dust.frustumCulled = false; this.scene.add(this.dust);

    const shadowCanvas=document.createElement('canvas');shadowCanvas.width=shadowCanvas.height=64;
    const shadowContext=shadowCanvas.getContext('2d')!;
    const shadowGradient=shadowContext.createRadialGradient(32,32,0,32,32,32);
    shadowGradient.addColorStop(0,'#000000c0');shadowGradient.addColorStop(.45,'#00000070');shadowGradient.addColorStop(1,'#00000000');
    shadowContext.fillStyle=shadowGradient;shadowContext.fillRect(0,0,64,64);
    const shadowMap=new T.CanvasTexture(shadowCanvas);
    const shadow=(width:number,length:number)=>{
      const mesh=new T.Mesh(new T.PlaneGeometry(width,length,4,6).rotateX(-Math.PI/2),new T.MeshBasicMaterial({map:shadowMap,transparent:true,opacity:.35,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1,polygonOffsetUnits:-1}));
      mesh.frustumCulled=false;mesh.renderOrder=1;this.scene.add(mesh);return mesh;
    };
    this.horseShadow=shadow(3.2,5.4);this.footShadow=shadow(1.5,1.7);
    // Half-float color attachments are optional on WebGL 2, including mobile GPUs.
    if(!this.softwareRenderer) {
      const renderSize=this.renderer.getSize(new T.Vector2());
      const renderTarget=new T.WebGLRenderTarget(renderSize.x,renderSize.y,{type:this.renderer.extensions.has('EXT_color_buffer_float')?T.HalfFloatType:T.UnsignedByteType});
      this.composer=new EffectComposer(this.renderer,renderTarget);
      this.composer.addPass(new RenderPass(this.scene,this.camera));
      this.composer.addPass(new OutputPass());
      // FXAA consumes sRGB output, so it deliberately follows OutputPass.
      this.antialias=new ShaderPass(FXAAShader);this.antialias.enabled=settings.quality==='high';
      this.composer.addPass(this.antialias);
    }

    const signal = this.abort.signal;
    window.addEventListener('keydown', this.keyDown, { signal });
    window.addEventListener('keyup', this.keyUp, { signal });
    window.addEventListener('blur', this.blur, { signal });
    document.addEventListener('visibilitychange', () => { if (document.hidden) this.blur(); }, { signal });
    const canvas = this.renderer.domElement;
    canvas.addEventListener('contextmenu', e => e.preventDefault(), { signal });
    canvas.addEventListener('pointerdown', e => {
      this.dragging = true; this.pointerX = e.clientX; this.pointerY = e.clientY;
      canvas.setPointerCapture(e.pointerId); void this.audio.start();
    }, { signal });
    canvas.addEventListener('pointerup', () => { this.dragging = false; }, { signal });
    canvas.addEventListener('pointercancel', () => { this.dragging = false; }, { signal });
    canvas.addEventListener('pointermove', e => {
      if (!this.dragging || this.paused) return;
      this.orbit -= (e.clientX - this.pointerX) * 0.004 * this.settings.sensitivity;
      this.pitch = clamp(this.pitch + (e.clientY - this.pointerY) * 0.003, -0.23, 0.75);
      this.pointerX = e.clientX; this.pointerY = e.clientY;
    }, { signal });
    canvas.addEventListener('wheel', e => { e.preventDefault(); this.zoom = clamp(this.zoom + e.deltaY * .0025, 1.1, 4.8); }, { signal, passive: false });
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.setPaused(true); this.onMessage('Graphics context interrupted. Return to the menu to reload the world.'); this.onPause(); }, { signal });
    this.resizeObserver = new ResizeObserver(this.resize);
    this.resizeObserver.observe(container); this.resize();
    this.audio.setMuted(settings.muted); void this.audio.start();
    this.frame = requestAnimationFrame(this.tick);
  }

  private pixelRatio() {
    if(this.softwareRenderer) {
      const pixels=Math.max(1,this.container.clientWidth*this.container.clientHeight);
      return Math.min(devicePixelRatio,.65,Math.sqrt(230400/pixels));
    }
    return Math.min(devicePixelRatio,this.settings.quality==='high'?1.65:1);
  }
  private resize = () => {
    const w = Math.max(1, this.container.clientWidth), h = Math.max(1, this.container.clientHeight);
    this.camera.aspect = w / h; this.camera.updateProjectionMatrix();
    if(this.softwareRenderer) {
      const previousSize=this.renderer.getSize(new T.Vector2());
      this.effectiveRatio=previousSize.x!==w||previousSize.y!==h?this.pixelRatio():Math.min(this.effectiveRatio,this.pixelRatio());
    }
    this.renderer.setPixelRatio(this.effectiveRatio);this.renderer.setSize(w, h);
    this.composer?.setPixelRatio(this.effectiveRatio);this.composer?.setSize(w,h);
    this.antialias?.uniforms.resolution.value.set(1/(w*this.effectiveRatio),1/(h*this.effectiveRatio));
  };
  private keyDown = (e: KeyboardEvent) => {
    if (this.paused) return;
    if (['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(e.code)) e.preventDefault();
    if (e.repeat) return;
    this.keys.add(e.code); void this.audio.start();
    if (e.code === 'Escape') { this.onPause(); return; }
    if (e.code === 'KeyE') this.mount();
    if (e.code === 'KeyQ' && !this.mounted && !this.transition) {
      this.recalling = true; this.audio.play('mount'); this.onMessage('Your companion is on the way.');
    }
    if (e.code === 'Space' && this.mounted && this.jump === 0 && this.transition === 0) { this.jumpVelocity = 6; this.audio.play('jump'); }
    if (e.code === 'KeyC') { this.orbit = .035; this.pitch = DEFAULT_CAMERA_PITCH; this.zoom = DEFAULT_CAMERA_ZOOM; }
    if (e.code === 'KeyV') this.zoom = this.zoom < 1.5 ? DEFAULT_CAMERA_ZOOM : this.zoom < 2.2 ? 2.8 : 1.3;
  };
  private keyUp = (e: KeyboardEvent) => { this.keys.delete(e.code); };
  private blur = () => { this.keys.clear(); this.dragging = false; if (!this.paused) this.onPause(); };
  input(code: string, down: boolean) {
    if (down) this.keyDown({ code, repeat: false, preventDefault() {} } as KeyboardEvent);
    else this.keys.delete(code);
  }

  private mount() {
    if (this.transition > 0 || this.jump > 0) return;
    this.recalling = false;
    if (this.mounted) {
      if (Math.abs(this.speed) > 1.8) { this.onMessage('Come to a stop before dismounting.'); return; }
      this.mounting = false;
      this.transitionFrom.copy(this.rider.group.position);
      // Choose the visible side of an orbited camera, not always the horse's right.
      this.mountSide=Math.sin(this.orbit)>=0?1:-1;
      this.transitionTo.copy(this.position).add(new T.Vector3(this.mountSide*2.3*Math.cos(this.yaw),0,-this.mountSide*2.3*Math.sin(this.yaw)));
      const canLand=()=>safeDismount(this.position.x,this.position.z,this.transitionTo.x,this.transitionTo.z,this.world.colliders??[],this.world.heightAt);
      if(!canLand()) {this.mountSide*=-1;this.transitionTo.copy(this.position).add(new T.Vector3(this.mountSide*2.3*Math.cos(this.yaw),0,-this.mountSide*2.3*Math.sin(this.yaw)));}
      if(!canLand()) {this.onMessage('Find a little more room to dismount.');return;}
      this.transitionTo.x=clamp(this.transitionTo.x,-WORLD_LIMIT,WORLD_LIMIT);this.transitionTo.z=clamp(this.transitionTo.z,-WORLD_LIMIT,WORLD_LIMIT);
      this.transitionTo.y = this.world.heightAt(this.transitionTo.x, this.transitionTo.z);
      this.transition = 0.001; this.audio.play('dismount');
    } else if (canMount(this.foot.distanceTo(this.position), this.speed)) {
      this.mounting = true; this.transitionFrom.copy(this.foot);
      const heading=this.horse.group.rotation.y;
      this.mountSide=(this.foot.x-this.position.x)*Math.cos(heading)-(this.foot.z-this.position.z)*Math.sin(heading)>=0?1:-1;
      this.transitionTo.copy(this.position).add(new T.Vector3(0,SADDLE_ROOT_HEIGHT,0));
      this.transition = 0.001; this.audio.play('mount');
    } else this.onMessage('Walk closer to your horse, or press Q to call it.');
    if(this.transition) {
      const heading=this.horse.group.rotation.y;
      this.mountStep.set(this.position.x+this.mountSide*.95*Math.cos(heading)+.2*Math.sin(heading),0,this.position.z-this.mountSide*.95*Math.sin(heading)+.2*Math.cos(heading));
      this.mountStep.y=this.world.heightAt(this.mountStep.x,this.mountStep.z);
    }
  }

  setPaused(value: boolean) {
    if (this.disposed) return;
    this.paused = value; this.keys.clear(); this.dragging = false;
    this.audio.setPaused(value);
    if (!value) this.clock.getDelta();
  }
  updateSettings(settings: GameSettings) {
    this.settings = settings; this.audio.setMuted(settings.muted);
    this.effectiveRatio = this.pixelRatio(); this.renderer.setPixelRatio(this.effectiveRatio);
    this.renderer.shadowMap.enabled = settings.quality === 'high' && !this.softwareRenderer;
    this.renderer.shadowMap.needsUpdate=true;
    this.scene.traverse(object=>{if(object instanceof T.Mesh){for(const material of Array.isArray(object.material)?object.material:[object.material])material.needsUpdate=true;}});
    if(this.antialias)this.antialias.enabled=settings.quality==='high';
    this.resize();
  }

  private collides(x: number, z: number, radius: number) {
    return circleBlocked(x,z,radius,this.world.colliders??[]);
  }
  private advance(dt: number) {
    const forward = this.keys.has('KeyW') || this.keys.has('ArrowUp');
    const backward = this.keys.has('KeyS') || this.keys.has('ArrowDown');
    const left = this.keys.has('KeyA') || this.keys.has('ArrowLeft');
    const right = this.keys.has('KeyD') || this.keys.has('ArrowRight');
    const gallop = this.keys.has('ShiftLeft') || this.keys.has('ShiftRight');
    const topSpeed = this.mounted ? (gallop ? 21 : 9.5) : gallop ? 5 : 2.7;
    const target=forward?topSpeed:backward?-topSpeed*.4:0;
    if (this.transition > 0) {this.speed=approach(this.speed,0,dt*12);return;}
    // A horse turns less tightly at a gallop, while remaining steerable at rest.
    this.yaw += (Number(left) - Number(right)) * dt * (this.mounted ? 1.45 - Math.abs(this.speed) * 0.022 : 2.1);
    const active = this.mounted ? this.position : this.foot;
    const oldX = active.x, oldZ = active.z;
    const radius = this.mounted ? 0.9 : 0.3;
    // Axis-separated collision permits sliding around trunks instead of sticky full stops.
    const moved=moveAtSpeed(oldX,oldZ,this.yaw,this.speed,target,this.mounted?5:12,dt,radius,this.world.colliders??[],
      (x,z)=>terrainGrade(x,z,this.world.heightAt)<=(this.mounted?MAX_RIDE_GRADE:1));
    active.x=moved.x;active.z=moved.z;
    active.y = this.world.heightAt(active.x, active.z);
    this.speed=moved.speed;
    this.distance += Math.hypot(active.x - oldX, active.z - oldZ);
    if ((Math.abs(active.x) >= WORLD_LIMIT-.01 || Math.abs(active.z) >= WORLD_LIMIT-.01) && this.elapsed-this.boundaryMessageAt>15) {
      this.boundaryMessageAt=this.elapsed;this.onMessage('The trail ends here. Turn back towards the wilds.');
    }
  }

  private animateMount(dt: number, saddle: T.Vector3) {
    this.transition += dt / (this.mounting ? 2.6 : 2);
    const t = clamp(this.transition, 0, 1);
    const ease=(x:number)=>{const n=clamp(x,0,1);return n*n*(3-2*n);};
    const root=this.rider.group.position;
    if (this.mounting) this.transitionTo.copy(saddle);
    if(this.mounting) {
      if(t<.22)root.lerpVectors(this.transitionFrom,this.mountStep,ease(t/.22));
      else if(t<.5){root.copy(this.mountStep);root.y+=ease((t-.22)/.28)*SADDLE_ROOT_HEIGHT*.75;}
      else if(t<.82){root.lerpVectors(this.mountStep,saddle,ease((t-.5)/.32));root.y=this.mountStep.y+SADDLE_ROOT_HEIGHT*.75+(saddle.y+.18-this.mountStep.y-SADDLE_ROOT_HEIGHT*.75)*ease((t-.5)/.32);}
      else {root.copy(saddle);root.y+=.18*(1-ease((t-.82)/.18));}
    } else {
      if(t<.23){root.copy(this.transitionFrom);root.y+=.15*ease(t/.23);}
      else if(t<.53){root.lerpVectors(this.transitionFrom,this.mountStep,ease((t-.23)/.3));root.y=this.transitionFrom.y+.15;}
      else if(t<.86){root.copy(this.mountStep);root.y+=(this.transitionFrom.y+.15-this.mountStep.y)*(1-ease((t-.53)/.33));}
      else root.lerpVectors(this.mountStep,this.transitionTo,ease((t-.86)/.14));
    }
    this.rider.group.rotation.set(0,this.horse.group.rotation.y,0,'YXZ');
    this.rider.group.quaternion.slerp(this.horse.group.quaternion,this.mounting?ease((t-.5)/.5):1-ease(t/.53));
    const articulated=this.rider as Rider&{poseMount?:(progress:number,mounting:boolean,side:number)=>void};
    if(articulated.poseMount)articulated.poseMount(t,this.mounting,this.mountSide);
    else {
      const phase=this.mounting?t:1-t;
      this.rider.arms.forEach(a=>{a.rotation.x=Math.sin(phase*Math.PI)*1.2;});
      const near=this.mountSide>0?1:0,far=1-near;
      this.rider.legs[near].rotation.x=-Math.sin(phase*Math.PI)*1.1;
      this.rider.legs[far].rotation.z=-this.mountSide*Math.sin(phase*Math.PI)*1.4;
    }
    if (t >= 1) {
      this.transition = 0; this.mounted = this.mounting; this.speed = 0;
      if (this.mounted) { this.yaw = this.horse.group.rotation.y; this.orbit = 0.1; }
      else {this.foot.copy(this.transitionTo);this.audio.play('land');}
    }
  }

  private updateParticles(dt: number, active: T.Vector3) {
    const emit = this.mounted && this.jump < 0.15 && Math.abs(this.speed) > 3;
    this.dustEmission += emit ? dt * Math.abs(this.speed) * 2 : 0;
    while (this.dustEmission >= 1) {
      this.dustEmission--; const i = this.dustIndex++ % 160;
      this.dustAges[i] = 0;
      const spread=Math.random()-0.5;
      this.dustPositions[i * 3] = active.x + Math.sin(this.yaw)*1.5 + Math.cos(this.yaw)*spread;
      this.dustPositions[i * 3 + 1] = active.y + 0.2;
      this.dustPositions[i * 3 + 2] = active.z + Math.cos(this.yaw)*1.5 - Math.sin(this.yaw)*spread;
    }
    for (let i = 0; i < 160; i++) {
      this.dustAges[i] += dt;
      if (this.dustAges[i] > 2) this.dustPositions[i * 3 + 1] = -100;
      else { this.dustPositions[i * 3 + 1] += dt * 0.38; this.dustPositions[i * 3] += dt * 0.6; }
    }
    this.dust.geometry.attributes.position.needsUpdate = true;
  }

  private groundShadow(mesh:T.Mesh<T.PlaneGeometry,T.MeshBasicMaterial>,at:T.Vector3,yaw:number,jump:number) {
    mesh.position.copy(at);mesh.rotation.y=yaw;
    const positions=mesh.geometry.attributes.position;
    for(let i=0;i<positions.count;i++) {
      const x=positions.getX(i),z=positions.getZ(i);
      const worldX=at.x+x*Math.cos(yaw)+z*Math.sin(yaw),worldZ=at.z-x*Math.sin(yaw)+z*Math.cos(yaw);
      positions.setY(i,this.world.heightAt(worldX,worldZ)-at.y+.045);
    }
    positions.needsUpdate=true;
    mesh.material.opacity=(this.renderer.shadowMap.enabled?.12:.42)/(1+jump*1.4);
  }

  private tick = () => {
    if (this.disposed) return;
    this.frame = requestAnimationFrame(this.tick);
    const rawDt = this.clock.getDelta();
    if (this.paused) return;
    const dt = Math.min(rawDt, 0.2);
    this.elapsed += dt;
    this.skyTime.value=this.elapsed;
    this.averageFrame += (Math.min(rawDt, 0.3) - this.averageFrame) * 0.025;
    this.qualityTimer += dt;
    const minimumRatio=this.softwareRenderer?Math.min(.35,this.pixelRatio()*.65):.8;
    if (this.qualityTimer > (this.softwareRenderer?2:4) && this.averageFrame > 1 / 27 && this.effectiveRatio > minimumRatio) {
      this.effectiveRatio = Math.max(minimumRatio, this.effectiveRatio - 0.1);
      this.renderer.setPixelRatio(this.effectiveRatio); this.qualityTimer = 0;
      this.resize();
    }
    for(let remaining=dt;remaining>0;){const step=Math.min(remaining,.04);this.advance(step);remaining-=step;}
    if (this.jumpVelocity !== 0 || this.jump > 0) {
      this.jumpVelocity -= dt * 17; this.jump = Math.max(0, this.jump + this.jumpVelocity * dt);
      if (!this.jump) {this.jumpVelocity = 0;this.audio.play('land');}
    }
    let recallSpeed=0;
    if (this.recalling && !this.mounted) {
      this.scratch.subVectors(this.foot, this.position); this.scratch.y = 0;
      const distance = this.scratch.length();
      if (distance < 3.2) this.recalling = false;
      else {
        const horseYaw = Math.atan2(-this.scratch.x, -this.scratch.z);
        this.horse.group.rotation.y += shortestAngle(this.horse.group.rotation.y, horseYaw) * Math.min(1, dt * 3);
        this.scratch.normalize().multiplyScalar(Math.min(8*dt,distance-3));
        const moved=moveCircle(this.position.x,this.position.z,this.scratch.x,this.scratch.z,.9,this.world.colliders??[],
          (x,z)=>terrainGrade(x,z,this.world.heightAt)<=MAX_RIDE_GRADE);
        recallSpeed=groundSpeed(8,moved.x-this.position.x,moved.z-this.position.z,dt);
        if(Math.hypot(moved.x-this.position.x,moved.z-this.position.z)<.001) {
          this.recalling=false;this.onMessage('Your horse needs a clear path. Move into the open and call again.');
        }
        this.position.x=moved.x;this.position.z=moved.z;
        this.position.y = this.world.heightAt(this.position.x, this.position.z);
      }
    }
    if (this.mounted) this.horse.group.rotation.y = this.yaw;
    // Tilt around local axes, and keep the tilted hoof footprint above the ground.
    const heading = this.horse.group.rotation.y;
    const scale=this.horse.group.scale.x;
    const slope=terrainAngles(this.position.x,this.position.z,heading,this.world.heightAt,scale),ease=1-Math.exp(-dt*8);
    this.horse.group.rotation.set(
      T.MathUtils.lerp(this.horse.group.rotation.x,clamp(slope.pitch,-.55,.55),ease),heading,
      T.MathUtils.lerp(this.horse.group.rotation.z,clamp(slope.roll,-.55,.55),ease),'YXZ');
    this.position.y=supportHeight(this.position.x,this.position.z,this.horse.group.quaternion,this.world.heightAt,scale);
    this.horse.group.position.copy(this.position);
    this.horse.group.position.y += this.jump + (this.mounted ? Math.abs(Math.sin(this.elapsed * (this.speed > 12 ? 22 : 14))) * Math.min(Math.abs(this.speed) * 0.005, 0.08) : 0);
    const horseSpeed=this.mounted?this.speed:recallSpeed;
    this.audio.update(dt,{speed:Math.abs(this.speed),mounted:this.mounted,world:this.id,horseSpeed:Math.abs(horseSpeed),grounded:this.jump<.08});
    const articulatedHorse=this.horse as Horse&{setGaitPhase?:(cycles:number)=>void};
    articulatedHorse.setGaitPhase?.(this.audio.getGaitPhase());
    this.horse.setReinsHeld?.(this.mounted);
    this.horse.update(this.elapsed,horseSpeed);
    if(!this.jump) {
      const lift=hoofCorrection(this.hoofContacts,this.world.heightAt);
      this.position.y+=lift;this.horse.group.position.y+=lift;
    }
    saddlePosition(this.horse.group,this.scratch);
    this.rider.update(this.elapsed, this.speed, this.mounted, 0, false, false);
    if (this.transition > 0) this.animateMount(dt, this.scratch);
    else if(this.mounted)seatRider(this.horse.group,this.rider.group);
    else {this.rider.group.position.copy(this.foot);this.rider.group.rotation.set(0,this.yaw,0,'YXZ');}
    this.groundShadow(this.horseShadow,this.position,heading,this.jump);
    this.footShadow.visible=!this.mounted&&!this.transition;
    if(this.footShadow.visible)this.groundShadow(this.footShadow,this.foot,this.yaw,0);

    const active = this.mounted ? this.position : this.foot;
    this.world.update(dt, this.elapsed, active);
    for (const landmark of this.world.landmarks) {
      const distance = Math.hypot(landmark.position.x - active.x, landmark.position.z - active.z);
      if (distance < 65) {
        this.currentLocation = landmark.label;
        if (!this.discoveries.has(landmark.label)) {
          this.discoveries.add(landmark.label);
          this.onMessage(`Discovered · ${landmark.label}`); this.audio.play('ui');
        }
      }
    }
    const followAngle = this.yaw + this.orbit;
    const view=cameraFraming(this.mounted,this.mounted?this.ridingHeight:this.standingHeight,this.zoom,this.pitch);
    const zoom=view.distance;
    this.cameraDesired.set(active.x + Math.sin(followAngle) * zoom, active.y + view.eye + this.jump * .65, active.z + Math.cos(followAngle) * zoom);
    // Shorten the boom before a tree/rock instead of letting the camera enter it.
    let boom = zoom;
    const dirX = Math.sin(followAngle), dirZ = Math.cos(followAngle);
    for (const c of this.world.colliders ?? []) {
      const dx=c.x-active.x,dz=c.z-active.z,along=dx*dirX+dz*dirZ;
      if(along<1||along>boom+c.radius)continue;
      const perpendicular=dx*dx+dz*dz-along*along,radius=c.radius+.45;
      if(perpendicular<radius*radius)boom=Math.min(boom,Math.max(2.5,along-Math.sqrt(radius*radius-perpendicular)-.4));
    }
    this.cameraDesired.x=active.x+dirX*boom;this.cameraDesired.z=active.z+dirZ*boom;
    this.cameraDesired.y = Math.max(this.cameraDesired.y, this.world.heightAt(this.cameraDesired.x, this.cameraDesired.z) + 0.9);
    this.camera.position.lerp(this.cameraDesired, 1 - Math.exp(-dt * 5));
    this.lookAt.set(active.x-Math.sin(followAngle)*view.ahead,active.y+view.focus+this.jump*.65,active.z-Math.cos(followAngle)*view.ahead);
    this.camera.lookAt(this.lookAt);
    const targetFov=50+clamp((Math.abs(this.speed)-11)*.4,0,4);
    this.camera.fov = approach(this.camera.fov, targetFov, dt * 12); this.camera.updateProjectionMatrix();
    this.sun.position.copy(active).addScaledVector(this.sunDirection,140);
    this.sun.target.position.copy(active);
    this.updateParticles(dt, active);
    this.hudTimer += dt;
    if (this.hudTimer > 0.1) {
      this.hudTimer = 0;
      this.onHud({ mounted: this.mounted, mounting: this.transition > 0, speed: Math.abs(this.speed), nearHorse: this.foot.distanceTo(this.position) < 4.5, distance: this.distance,
        objective: 0, defeated: 0, total: 0, aiming: false, cinematic: false, lance: false,
        elapsed: this.elapsed, x: active.x, z: active.z, yaw: this.yaw, enemies: [], location: this.currentLocation,
        discovered: this.discoveries.size, fps: Math.round(1 / this.averageFrame), renderer: this.softwareRenderer?'WebGL 2 · Software rendering · reduced resolution':'WebGL 2',
        landmarks: this.world.landmarks.map(l => ({ x: l.position.x, z: l.position.z, label: l.label, discovered: this.discoveries.has(l.label) })),
      });
    }
    if(this.composer&&this.settings.quality==='high')this.composer.render(dt);
    else this.renderer.render(this.scene,this.camera);
  };

  dispose() {
    this.disposed = true; cancelAnimationFrame(this.frame); this.abort.abort(); this.resizeObserver.disconnect();
    this.audio.dispose(); this.world.dispose?.();
    const geometries = new Set<T.BufferGeometry>(), materials = new Set<T.Material>(), textures = new Set<T.Texture>();
    this.scene.traverse(o => {
      if (o instanceof T.Mesh || o instanceof T.Points) {
        geometries.add(o.geometry);
        if(o instanceof T.Mesh) {
          if(o.customDepthMaterial)materials.add(o.customDepthMaterial);
          if(o.customDistanceMaterial)materials.add(o.customDistanceMaterial);
        }
        const list = Array.isArray(o.material) ? o.material : [o.material];
        list.forEach(m => { materials.add(m); Object.values(m).forEach(v => { if (v instanceof T.Texture) textures.add(v); }); });
      }
    });
    geometries.forEach(g => g.dispose()); materials.forEach(m => m.dispose()); textures.forEach(t => t.dispose());
    this.composer?.passes.forEach(pass=>pass.dispose());this.composer?.dispose();
    this.environment?.dispose();this.clouds?.dispose();this.sun.shadow.dispose();
    this.renderer.dispose(); this.renderer.domElement.remove();
  }
}
