import * as T from 'three';
import type { WorldId } from './types';

const mats = new Map<string, T.MeshStandardMaterial>();
function material(color: string, metal = 0) {
  const key = color + metal;
  if (!mats.has(key)) mats.set(key, new T.MeshStandardMaterial({ color, roughness: metal ? 0.35 : 0.88, metalness: metal }));
  return mats.get(key)!;
}
function part(parent: T.Object3D, geo: T.BufferGeometry, color: string, x: number, y: number, z: number, metal = 0) {
  const m = new T.Mesh(geo, material(color, metal)); m.position.set(x, y, z); m.castShadow = true; m.receiveShadow = true; parent.add(m); return m;
}
const box = (p: T.Object3D, color: string, size: number[], pos: number[], metal = 0) => part(p, new T.BoxGeometry(...size as [number, number, number]), color, ...pos as [number, number, number], metal);
const ellipsoid = (p: T.Object3D, color: string, size: number[], pos: number[], metal = 0) => {
  const mesh = part(p, new T.SphereGeometry(1, 12, 9), color, ...pos as [number, number, number], metal); mesh.scale.set(...size as [number, number, number]); return mesh;
};
export interface Horse { group: T.Group; legs: T.Group[]; knees: T.Group[]; neck: T.Group; tail: T.Group; mane: T.Mesh[]; update: (time: number, speed: number) => void; }
export function createHorse(id: WorldId, enemy = false): Horse {
  const group = new T.Group(), legs: T.Group[] = [], knees: T.Group[] = [], mane: T.Mesh[] = [];
  const coat = enemy ? '#44372d' : id === 'outlaw' ? '#89472b' : '#4a3930';
  const dark = '#29231f';
  ellipsoid(group, coat, [0.67, 0.78, 1.5], [0, 2, 0]);
  ellipsoid(group, coat, [0.66, 0.85, 0.65], [0, 2.13, -0.94]);
  ellipsoid(group, coat, [0.7, 0.8, 0.7], [0, 2.12, 1.04]);
  const neck = new T.Group(); neck.position.set(0, 2.2, -1); group.add(neck);
  const n = ellipsoid(neck, coat, [0.4, 0.98, 0.47], [0, 0.65, -0.3]); n.rotation.x = -0.36;
  const head = ellipsoid(neck, coat, [0.32, 0.45, 0.65], [0, 1.25, -0.74]); head.rotation.x = 0.25;
  ellipsoid(neck, '#382d25', [0.28, 0.24, 0.34], [0, 1.09, -1.2]);
  for (const s of [-1, 1]) {
    const ear = part(neck, new T.ConeGeometry(0.13, 0.52, 5), coat, s * 0.22, 1.85, -0.48); ear.rotation.z = -s * 0.24;
    ellipsoid(neck, '#101410', [0.045, 0.06, 0.075], [s * 0.3, 1.39, -0.88]);
    const strap = box(neck, dark, [0.035, 0.11, 0.91], [s * 0.33, 1.3, -0.81]); strap.rotation.x = -0.35;
    // Reins are visible curves, attached to the bridle and saddle.
    const curve = new T.CatmullRomCurve3([new T.Vector3(s * 0.32, 1.2, -1), new T.Vector3(s * 0.43, 0.65, -0.4), new T.Vector3(s * 0.3, 0.57, 0.82)]);
    part(neck, new T.TubeGeometry(curve, 10, 0.022, 4), dark, 0, 0, 0);
  }
  for (let i = 0; i < 10; i++) {
    const tuft = ellipsoid(neck, dark, [0.17, 0.19, 0.24], [0, 1.38 - i * 0.12, -0.23 + i * 0.06]); mane.push(tuft);
  }
  for (let i = 0; i < 4; i++) {
    const front = i < 2, side = i % 2 ? 1 : -1;
    const leg = new T.Group(); leg.position.set(side * 0.46, 1.88, front ? -0.98 : 0.98); group.add(leg); legs.push(leg);
    ellipsoid(leg, coat, [0.19, 0.52, 0.23], [0, -0.4, 0]);
    const knee = new T.Group(); knee.position.y = -0.8; leg.add(knee); knees.push(knee);
    ellipsoid(knee, coat, [0.12, 0.43, 0.14], [0, -0.36, 0]);
    box(knee, dark, [0.28, 0.21, 0.4], [0, -0.78, -0.08]);
  }
  const tail = new T.Group(); tail.position.set(0, 2.28, 1.43); group.add(tail);
  for (let i = 0; i < 7; i++) {
    const tuft = ellipsoid(tail, dark, [0.16 + i * 0.013, 0.42, 0.2], [Math.sin(i) * 0.06, -i * 0.2, i * 0.16]); tuft.rotation.x = -0.5;
  }
  box(group, id === 'knight' ? '#294553' : '#57432b', [1.22, 0.15, 1.7], [0, 2.67, 0.16]);
  ellipsoid(group, '#36291f', [0.53, 0.18, 0.61], [0, 2.81, 0.13]);
  for (const s of [-1, 1]) {
    const stirrup = part(group, new T.TorusGeometry(0.17, 0.028, 5, 8), '#b4ac8c', s * 0.72, 1.4, 0.17, 0.6); stirrup.rotation.y = Math.PI / 2;
    box(group, '#3a2a20', [0.035, 1.1, 0.08], [s * 0.65, 1.94, 0.17]);
    if (id === 'knight') {
      box(group, '#2d5363', [0.05, 0.82, 1.94], [s * 0.67, 2, 0.1]);
      for (let j = 0; j < 3; j++) box(group, '#bdba95', [0.06, 0.65, 0.035], [s * 0.71, 1.95, -0.5 + j * 0.54]);
      ellipsoid(neck, '#9ba4a2', [0.34, 0.15, 0.73], [0, 1.52, -0.85], 0.72);
    } else box(group, '#655238', [0.4, 0.56, 0.6], [s * 0.74, 2.3, 0.95]);
  }
  return { group, legs, knees, neck, tail, mane, update(time, speed) {
    const stride = Math.min(Math.abs(speed) / 8, 1), t = time * (speed > 12 ? 13 : 8);
    legs.forEach((leg, i) => { const phase = t + (i === 0 || i === 3 ? 0 : Math.PI); leg.rotation.x = Math.sin(phase) * 0.66 * stride; knees[i].rotation.x = Math.max(0, Math.cos(phase)) * 0.95 * stride; });
    neck.rotation.x = Math.sin(t * 2) * 0.035 * stride;
    tail.rotation.z = Math.sin(time * 3) * 0.16; tail.rotation.x = -stride * 0.65;
    mane.forEach((m, i) => { m.rotation.z = Math.sin(time * 7 + i * 0.8) * (0.08 + stride * 0.13); });
  }};
}
export interface Rider { group: T.Group; legs: T.Group[]; arms: T.Group[]; cape: T.Mesh; weapon: T.Group; update: (time: number, speed: number, mounted: boolean, attack: number, aim: boolean, lance: boolean) => void; }
export function createRider(id: WorldId, enemy = false): Rider {
  const group = new T.Group(), legs: T.Group[] = [], arms: T.Group[] = [];
  const knight = id === 'knight', cloth = enemy ? '#773c33' : knight ? '#2e5365' : '#3c4134', armor = '#8c9697', skin = '#a77954';
  ellipsoid(group, knight ? armor : cloth, [0.38, 0.58, 0.25], [0, 1.32, 0], knight ? 0.75 : 0);
  box(group, '#3a3025', [0.7, 0.12, 0.51], [0, 0.99, 0]);
  ellipsoid(group, knight ? armor : skin, [0.23, 0.29, 0.22], [0, 2.1, 0], knight ? 0.8 : 0);
  if (knight) {
    box(group, '#242a29', [0.34, 0.06, 0.09], [0, 2.14, -0.21]);
    part(group, new T.ConeGeometry(0.12, 0.48, 7), '#2d5264', 0, 2.56, 0.04);
  } else {
    const brim = part(group, new T.CylinderGeometry(0.48, 0.48, 0.055, 16), '#685039', 0, 2.32, 0); brim.rotation.z = 0.04;
    part(group, new T.CylinderGeometry(0.24, 0.3, 0.29, 10), '#685039', 0, 2.45, 0.02);
    box(group, '#92876a', [0.45, 0.19, 0.1], [0, 1.96, -0.19]);
  }
  for (const s of [-1, 1]) {
    const leg = new T.Group(); leg.position.set(s * 0.23, 1, 0); group.add(leg); legs.push(leg);
    ellipsoid(leg, knight ? armor : '#4f4939', [0.15, 0.32, 0.17], [0, -0.3, 0], knight ? 0.7 : 0);
    ellipsoid(leg, knight ? armor : '#3c3327', [0.13, 0.28, 0.13], [0, -0.75, 0], knight ? 0.7 : 0);
    box(leg, '#342e27', [0.25, 0.17, 0.45], [0, -1, -0.1]);
    const arm = new T.Group(); arm.position.set(s * 0.43, 1.65, 0); group.add(arm); arms.push(arm);
    ellipsoid(arm, knight ? armor : cloth, [0.17, 0.35, 0.17], [0, -0.24, 0], knight ? 0.65 : 0);
    ellipsoid(arm, knight ? armor : cloth, [0.13, 0.29, 0.13], [0, -0.64, -0.08], knight ? 0.65 : 0);
    ellipsoid(arm, '#6e5942', [0.12, 0.13, 0.12], [0, -0.89, -0.08]);
  }
  const capeGeo = new T.PlaneGeometry(0.89, 1.25, 5, 8); capeGeo.translate(0, -0.625, 0);
  const cape = new T.Mesh(capeGeo, new T.MeshStandardMaterial({ color: cloth, side: T.DoubleSide, roughness: 1 })); cape.position.set(0, 1.87, 0.26); cape.castShadow = true; group.add(cape);
  if (knight) {
    const shield = part(arms[0], new T.CylinderGeometry(0.42, 0.23, 0.09, 5), cloth, -0.15, -0.55, -0.12, 0.2); shield.rotation.z = Math.PI / 2;
    box(arms[0], '#c3c0a0', [0.1, 0.54, 0.07], [-0.22, -0.55, -0.17]);
  }
  const weapon = new T.Group(); arms[1].add(weapon); weapon.position.set(0, -0.83, -0.12);
  if (knight) {
    box(weapon, '#b9c4c4', [0.1, 1.2, 0.055], [0, 0.58, 0], 0.9);
    box(weapon, '#b7a779', [0.42, 0.07, 0.09], [0, 0, 0], 0.7);
    box(weapon, '#3b3028', [0.075, 0.25, 0.07], [0, -0.15, 0]);
  } else {
    box(weapon, '#684d30', [0.11, 0.17, 0.64], [0, 0, 0.1]);
    for (const s of [-1, 1]) { const barrel = part(weapon, new T.CylinderGeometry(0.035, 0.035, 0.9, 7), '#545952', s * 0.043, 0.07, -0.54, 0.7); barrel.rotation.x = Math.PI / 2; }
  }
  const lanceMesh = part(group, new T.CylinderGeometry(0.025, 0.045, 4.8, 7), '#b4a37c', 0.65, 2.6, -0.2); lanceMesh.rotation.x = -0.3; lanceMesh.visible = false;
  return { group, legs, arms, cape, weapon, update(time, speed, mounted, attack, aim, lance) {
    const stride = Math.min(Math.abs(speed) / 5, 1);
    legs.forEach((leg, i) => { leg.rotation.z = mounted ? (i ? 0.35 : -0.35) : 0; leg.rotation.x = mounted ? -0.45 : Math.sin(time * 10 + i * Math.PI) * 0.55 * stride; });
    arms[0].rotation.x = mounted ? 0.95 : Math.sin(time * 10) * 0.35 * stride;
    arms[1].rotation.x = aim ? 1.3 : mounted ? 0.85 : -0.1;
    weapon.rotation.x = !knight && aim ? -1.3 : !knight && mounted ? -0.65 : 0;
    arms[1].rotation.z = Math.sin(attack * Math.PI) * -1.8;
    group.rotation.x = mounted ? -0.08 - stride * 0.08 : 0;
    const p = capeGeo.attributes.position;
    for (let i = 0; i < p.count; i++) { const y = p.getY(i); p.setZ(i, Math.sin(time * 5 + y * 5 + p.getX(i) * 3) * 0.09 * -y + -y * stride * 0.5); }
    p.needsUpdate = true; capeGeo.computeVertexNormals();
    lanceMesh.visible = knight && lance; weapon.visible = !lance;
    lanceMesh.rotation.x = lance && attack > 0 ? -1.4 : -0.3;
  }};
}

export function createConvoy(heightAt: (x:number,z:number)=>number) {
  const group=new T.Group(), wheels:T.Mesh[]=[];group.name='Hijacked Iron Caravan';
  const iron='#464940',rust='#8a5a39',wood='#534334';
  for(let i=0;i<4;i++) {
    const car=new T.Group();const x=-24,z=-145+i*17;car.position.set(x,heightAt(x,z),z);group.add(car);
    box(car,iron,[5.6,.65,13],[0,1.6,0],.5);
    for(const side of [-1,1])for(const axle of [-4.2,4.2]){
      const wheel=part(car,new T.CylinderGeometry(1.14,1.14,.4,12),iron,side*2.8,1.1,axle,.6);wheel.rotation.z=Math.PI/2;wheels.push(wheel);
      part(car,new T.TorusGeometry(.74,.06,4,10),'#afa17e',side*3.02,1.1,axle,.7).rotation.y=Math.PI/2;
      box(car,rust,[.14,.14,9],[side*3.05,1.1,0],.5);
    }
    if(i===0){
      const boiler=part(car,new T.CylinderGeometry(1.7,1.7,8,12),iron,0,3.6,-1.1,.65);boiler.rotation.x=Math.PI/2;
      part(car,new T.CylinderGeometry(.63,.36,3.2,8),iron,0,6.1,-3.6,.6);
      part(car,new T.CylinderGeometry(.8,.8,.24,10),rust,0,7.72,-3.6,.5);
      box(car,rust,[4.7,4.5,4.2],[0,4,3.8],.5);box(car,iron,[5.5,.3,5.3],[0,6.4,3.8],.5);
      for(const s of [-1,1])box(car,'#aab99e',[.07,1.45,2.3],[s*2.37,4.6,3.6],.2);
      part(car,new T.SphereGeometry(.34,8,6),'#e8d994',0,4,-5.25);
      for(let j=0;j<7;j++){const guard=box(car,rust,[.17,1.9,2.4],[(j-3)*.62,1.6,-7],.5);guard.rotation.x=-.55;}
    } else {
      box(car,wood,[4.7,1.6,11.6],[0,2.6,0]);
      if(i===2) {
        for(let k=0;k<9;k++)box(car,k%2?rust:wood,[1.3,1.5,1.4],[(k%3-1)*1.45,4.05,-3.4+Math.floor(k/3)*2]);
      } else {
        const roof=part(car,new T.CylinderGeometry(2.38,2.38,11.5,12,1,false,0,Math.PI),'#a18b66',0,3.9,0);roof.rotation.x=Math.PI/2;roof.rotation.z=Math.PI/2;
        for(let k=0;k<5;k++) {
          const bow=part(car,new T.TorusGeometry(2.42,.06,4,12,Math.PI),iron,0,3.9,-5+k*2.5,.4);bow.rotation.z=0;
        }
      }
      for(const s of [-1,1])box(car,rust,[.2,2.3,10.7],[s*2.5,3.7,0],.4);
    }
    if(i<3)box(car,iron,[.35,.35,4.5],[0,1.9,8],.5);
  }
  // Rail geometry is shared across both rails and all sleepers.
  for(const x of [-26.2,-21.8])box(group,'#827965',[.14,.15,410],[x,heightAt(x,-100)+.1,-100],.65);
  const sleeperGeo=new T.BoxGeometry(6.3,.13,.46), sleeperMat=material(wood);
  const sleepers=new T.InstancedMesh(sleeperGeo,sleeperMat,150),dummy=new T.Object3D();
  for(let i=0;i<150;i++){const z=100-i*2.7;dummy.position.set(-24,heightAt(-24,z),z);dummy.updateMatrix();sleepers.setMatrixAt(i,dummy.matrix);}sleepers.receiveShadow=true;group.add(sleepers);
  const smokeGeo=new T.SphereGeometry(1,7,5),smokeMat=new T.MeshBasicMaterial({color:'#494c43',transparent:true,opacity:.2,depthWrite:false});
  const smoke:T.Mesh[]=[];for(let i=0;i<18;i++){const puff=new T.Mesh(smokeGeo,smokeMat);group.add(puff);smoke.push(puff);}
  return {group,update(time:number){smoke.forEach((p,i)=>{const t=(time*.19+i/18)%1;p.position.set(-24+t*17,heightAt(-24,-145)+8+t*24,-148.6+t*8);p.scale.setScalar(.8+t*5);});}};
}
