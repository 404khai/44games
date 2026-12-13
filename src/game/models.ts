import * as T from 'three';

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
export { createHorse, type Horse } from './horse-model';
export { createRider, type Rider } from './rider-model';
export { SADDLE_ROOT_HEIGHT, HORSE_MODEL_SCALE } from './mount-fit';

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
