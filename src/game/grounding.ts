import * as T from 'three';

type HeightAt=(x:number,z:number)=>number;

/** Local pitch/roll; use Euler order YXZ so yaw does not change the slope axis. */
export function terrainAngles(x:number,z:number,yaw:number,heightAt:HeightAt) {
  const sin=Math.sin(yaw),cos=Math.cos(yaw),length=1.15,width=.48;
  const front=heightAt(x-sin*length,z-cos*length),back=heightAt(x+sin*length,z+cos*length);
  const right=heightAt(x+cos*width,z-sin*width),left=heightAt(x-cos*width,z+sin*width);
  const pitch=Math.atan2(front-back,length*2);
  return {pitch,roll:Math.atan((right-left)/(width*2)*Math.cos(pitch))};
}

/** Ground clearance uses the actual tilted hoof footprint, including during pose easing. */
export function supportHeight(x:number,z:number,rotation:T.Quaternion,heightAt:HeightAt) {
  let height=heightAt(x,z);
  const point=new T.Vector3();
  for(const side of [-.43,.43])for(const end of [-1.05,1.05]) {
    point.set(side,0,end).applyQuaternion(rotation);
    height=Math.max(height,heightAt(x+point.x,z+point.z)-point.y);
  }
  return height;
}

/** Horse and rider share a scene parent; the seat offset rotates with the saddle. */
export function saddlePosition(horse:T.Object3D,target:T.Vector3) {
  return target.set(0,2.2,0).applyQuaternion(horse.quaternion).add(horse.position);
}
export function seatRider(horse:T.Object3D,rider:T.Object3D) {
  saddlePosition(horse,rider.position);rider.quaternion.copy(horse.quaternion);
}
