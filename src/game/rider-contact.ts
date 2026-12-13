import * as T from 'three';
import { hoofGrounder } from './horse-grounding';
import { saddlePosition } from './grounding';
import { SADDLE_ROOT_HEIGHT } from './mount-fit';
import type { Horse } from './horse-model';
import type { Rider } from './rider-model';

type HeightAt=(x:number,z:number)=>number;

/** Uniform-scale hip/knee/ankle chains; the horse's tested sole solver also fits human stance. */
export function createRiderFooting(pelvis:T.Group,hips:T.Group[],knees:T.Group[],ankles:T.Group[],soles:T.Mesh[],support:number[]) {
  const ground=hoofGrounder(pelvis,hips,knees,ankles,soles,support,{swingTargets:false});
  const chains=hips.map((hip,i)=>({hip,knee:knees[i],ankle:ankles[i],upper:knees[i].position.clone(),lower:ankles[i].position.clone(),sole:ankles[i].getObjectByName('Sole contact')!.position.clone()}));
  const target=new T.Vector3(),direction=new T.Vector3(),pole=new T.Vector3(),kneePoint=new T.Vector3(),lower=new T.Vector3(),probe=new T.Vector3();
  const hipRotation=new T.Quaternion(),kneeRotation=new T.Quaternion(),orientation=new T.Quaternion();
  const plant=(index:number,worldSole:T.Vector3,settlePelvis=false)=>{
    const c=chains[index],a=c.upper.length(),b=c.lower.length();
    c.ankle.updateWorldMatrix(true,false);c.ankle.getWorldQuaternion(orientation);
    target.copy(worldSole).sub(probe.copy(c.sole).applyQuaternion(orientation));
    pelvis.worldToLocal(target);target.sub(c.hip.position);
    // While weight is on the stirrup, crouch rather than stretching the support leg.
    const reach=a+b-.00001,horizontal=target.x*target.x+target.z*target.z;
    if(settlePelvis&&target.length()>reach&&horizontal<reach*reach) {
      const y=Math.sign(target.y)*Math.sqrt(reach*reach-horizontal);
      pelvis.position.y+=target.y-y;target.y=y;
    }
    const distance=T.MathUtils.clamp(target.length(),Math.abs(a-b)+.00001,a+b-.00001);
    direction.copy(target).normalize();
    pole.set(0,0,-1).addScaledVector(direction,direction.z);
    if(pole.lengthSq()<1e-6)pole.set(1,0,0).addScaledVector(direction,-direction.x);
    pole.normalize();
    const along=(a*a-b*b+distance*distance)/(2*distance),bend=Math.sqrt(Math.max(0,a*a-along*along));
    kneePoint.copy(direction).multiplyScalar(along).addScaledVector(pole,bend);
    hipRotation.setFromUnitVectors(probe.copy(c.upper).normalize(),kneePoint.normalize());
    lower.copy(target).setLength(distance).sub(kneePoint.multiplyScalar(a)).applyQuaternion(kneeRotation.copy(hipRotation).invert());
    kneeRotation.setFromUnitVectors(probe.copy(c.lower).normalize(),lower.normalize());
    c.hip.quaternion.copy(hipRotation);c.knee.quaternion.copy(kneeRotation);c.knee.updateWorldMatrix(true,false);
    c.knee.getWorldQuaternion(hipRotation).invert().multiply(orientation);c.ankle.quaternion.copy(hipRotation);
  };
  return {ground,plant};
}

/** Reversible approach -> ground-supported stirrup reach -> lift -> swing -> sit. */
export function poseMountTransition(rider:Rider,horse:Horse,progress:number,mounting:boolean,side:number,from:T.Vector3,step:T.Vector3,to:T.Vector3,heightAt:HeightAt) {
  const t=T.MathUtils.clamp(mounting?progress:1-progress,0,1),ease=(a:number,b:number)=>T.MathUtils.smoothstep(t,a,b);
  const saddle=saddlePosition(horse.group,new T.Vector3()),root=rider.group.position;
  const stirrup=horse.stirrups?.[side<0?0:1]?.clone().applyQuaternion(horse.group.quaternion).add(horse.group.position);
  const liftY=Math.max(step.y,Math.min(step.y+SADDLE_ROOT_HEIGHT*.72,(stirrup?.y??saddle.y)-.3));
  if(t<.2)root.lerpVectors(mounting?from:to,step,ease(0,.2));
  else if(t<.4)root.copy(step);
  else if(t<.62){root.copy(step);root.y=T.MathUtils.lerp(step.y,liftY,ease(.4,.62));}
  else if(t<.84) {
    const u=ease(.62,.84);root.lerpVectors(step,saddle,u);
    root.y=T.MathUtils.lerp(liftY,saddle.y+.12,u);
  } else {root.copy(saddle);root.y+=.12*(1-ease(.84,1));}
  rider.group.rotation.set(0,horse.group.rotation.y+side*Math.PI/2*ease(0,.2)*(1-ease(.4,.82)),0,'YXZ');
  rider.group.quaternion.slerp(horse.group.quaternion,ease(.55,1));
  rider.poseMount?.(progress,mounting,side,stirrup,heightAt);
}
