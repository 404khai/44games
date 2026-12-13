import * as T from 'three';
import { SADDLE_ROOT_HEIGHT } from './mount-fit';

type HeightAt=(x:number,z:number)=>number;

/** Local pitch/roll; use Euler order YXZ so yaw does not change the slope axis. */
export function terrainAngles(x:number,z:number,yaw:number,heightAt:HeightAt,scale=1) {
  const sin=Math.sin(yaw),cos=Math.cos(yaw),length=1.15*scale,width=.48*scale;
  const front=heightAt(x-sin*length,z-cos*length),back=heightAt(x+sin*length,z+cos*length);
  const right=heightAt(x+cos*width,z-sin*width),left=heightAt(x-cos*width,z+sin*width);
  const pitch=Math.atan2(front-back,length*2);
  return {pitch,roll:Math.atan((right-left)/(width*2)*Math.cos(pitch))};
}

/** Ground clearance uses the actual tilted hoof footprint, including during pose easing. */
export function supportHeight(x:number,z:number,rotation:T.Quaternion,heightAt:HeightAt,scale=1) {
  let height=heightAt(x,z);
  const point=new T.Vector3();
  for(const side of [-.43,.43])for(const end of [-1.05,1.05]) {
    point.set(side*scale,0,end*scale).applyQuaternion(rotation);
    height=Math.max(height,heightAt(x+point.x,z+point.z)-point.y);
  }
  return height;
}

/** Horse and rider share a scene parent; the seat offset rotates with the saddle. */
export function saddlePosition(horse:T.Object3D,target:T.Vector3) {
  return target.set(0,SADDLE_ROOT_HEIGHT,0).applyQuaternion(horse.quaternion).add(horse.position);
}
export function seatRider(horse:T.Object3D,rider:T.Object3D) {
  saddlePosition(horse,rider.position);rider.quaternion.copy(horse.quaternion);
}

/** Keep the real sole rim, not only an estimated leg centre, clear during slope easing. */
export function hoofContactPoints(horse:T.Object3D) {
  const contacts:{mesh:T.Mesh;points:T.Vector3[]}[]=[];
  horse.traverse(object=>{
    if(!(object instanceof T.Mesh)||object.name!=='Closed hoof capsule')return;
    object.geometry.computeBoundingBox();
    const vertices=object.geometry.getAttribute('position'),bottom=object.geometry.boundingBox!.min.y;
    const points:T.Vector3[]=[];
    for(let i=0;i<vertices.count;i++)if(vertices.getY(i)<=bottom+.015)points.push(new T.Vector3().fromBufferAttribute(vertices,i));
    contacts.push({mesh:object,points});
  });
  return contacts;
}
const contactProbe=new T.Vector3();
export function hoofCorrection(contacts:ReturnType<typeof hoofContactPoints>,heightAt:HeightAt) {
  let clearance=0;
  for(const {mesh,points} of contacts) {
    mesh.updateWorldMatrix(true,false);
    for(const point of points) {
      contactProbe.copy(point).applyMatrix4(mesh.matrixWorld);
      clearance=Math.max(clearance,heightAt(contactProbe.x,contactProbe.z)-contactProbe.y);
    }
  }
  return clearance>0?clearance+.005:0;
}
