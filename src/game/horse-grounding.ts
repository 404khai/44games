import * as T from 'three';
import { terrainGrade } from './rules';

type HeightAt=(worldX:number,worldZ:number)=>number;
/** Two-bone stance IK. All cached samples are sole vertices, not guessed feet.
 * Call after gait update, before copying the saddle transform to the rider.
 * Root Y may settle down to keep the legs reachable; geometry stays immutable.
 */
export function hoofGrounder(root:T.Group,hips:T.Group[],knees:T.Group[],ankles:T.Group[],hooves:T.Mesh[],stance:number[],{swingTargets=true}={}) {
  const chain=hips.map((hip,i)=>{
    const upper=knees[i].position.clone(),lower=ankles[i].position.clone(),points:T.Vector3[]=[],unique=new Set<string>();
    const hoof=hooves[i],vertices=hoof.geometry.attributes.position;
    hoof.geometry.computeBoundingBox();const bottom=hoof.geometry.boundingBox!.min.y;
    hoof.updateMatrix();
    for(let j=0;j<vertices.count;j++)if(vertices.getY(j)<=bottom+.015) {
      const p=new T.Vector3().fromBufferAttribute(vertices,j).applyMatrix4(hoof.matrix),key=p.toArray().map(n=>n.toFixed(5)).join(',');
      if(!unique.has(key)){unique.add(key);points.push(p);}
    }
    const sole=new T.Vector3();points.forEach(p=>sole.add(p));sole.divideScalar(points.length);
    return {hip,knee:knees[i],ankle:ankles[i],upper,lower,a:upper.length(),b:lower.length(),points,sole,
      target:new T.Vector3(),soleTarget:new T.Vector3(),orientation:new T.Quaternion(),support:1,front:i<2,
      gaitSole:new T.Vector3(),gaitOrientation:new T.Quaternion(),groundOrientation:new T.Quaternion(),
      plant:new T.Vector3(),plantOrientation:new T.Quaternion(),planted:false,previousSupport:1};
  });
  const probe=new T.Vector3(),normal=new T.Vector3(),forward=new T.Vector3(),right=new T.Vector3(),back=new T.Vector3(),hipWorld=new T.Vector3(),rootWorld=new T.Vector3();
  const localTarget=new T.Vector3(),direction=new T.Vector3(),pole=new T.Vector3(),kneeTarget=new T.Vector3(),lowerTarget=new T.Vector3(),scaleVector=new T.Vector3();
  const frame=new T.Matrix4(),rootRotation=new T.Quaternion(),upperRotation=new T.Quaternion(),kneeRotation=new T.Quaternion(),ankleRotation=new T.Quaternion();
  const previousRoot=new T.Vector3(),previousRotation=new T.Quaternion(),travel=new T.Vector3();
  let hasPreviousRoot=false;
  let previousSettle=0;
  const clear=(c:typeof chain[number],heightAt:HeightAt)=>{
    let minimum=Infinity;c.ankle.updateWorldMatrix(true,false);
    for(const p of c.points){probe.copy(p).applyMatrix4(c.ankle.matrixWorld);minimum=Math.min(minimum,probe.y-heightAt(probe.x,probe.z));}
    return minimum;
  };
  const setTarget=(c:typeof chain[number],heightAt:HeightAt,scale:number)=>{
    c.soleTarget.copy(c.gaitSole);
    c.orientation.copy(c.groundOrientation);
    if(c.planted) {
      c.soleTarget.lerp(c.plant,c.support);
      c.orientation.copy(c.plantOrientation);
    }
    if(swingTargets)c.orientation.slerp(c.gaitOrientation,1-c.support);
    const {x,z}=c.soleTarget,y=c.gaitSole.y;
    let soleY=-Infinity;
    for(const p of c.points) {
      probe.copy(p).sub(c.sole).multiplyScalar(scale).applyQuaternion(c.orientation);
      soleY=Math.max(soleY,heightAt(x+probe.x,z+probe.z)-probe.y);
    }
    const contactY=soleY+.005;
    c.soleTarget.y=swingTargets?Math.max(contactY,T.MathUtils.lerp(y,contactY,c.support)):contactY;
    c.target.copy(c.soleTarget).sub(probe.copy(c.sole).multiplyScalar(scale).applyQuaternion(c.orientation));
  };
  const reachable=(c:typeof chain[number],scale:number,down:number)=>{
    const vertical=hipWorld.y-c.target.y;
    return Math.hypot(hipWorld.x-c.target.x,vertical-down,hipWorld.z-c.target.z)<=(c.a+c.b-.00001)*scale;
  };
  const replant=(c:typeof chain[number],heightAt:HeightAt,scale:number,keepContact:boolean)=>{
    if(!keepContact){c.plant.copy(c.soleTarget);c.plantOrientation.copy(c.orientation);}
    c.planted=true;
    setTarget(c,heightAt,scale);
    if(reachable(c,scale,0))return;
    const {x,z}=c.plant;
    probe.copy(c.sole).multiplyScalar(scale).applyQuaternion(c.plantOrientation);
    const underX=hipWorld.x+probe.x,underZ=hipWorld.z+probe.z;
    c.plant.x=underX;c.plant.z=underZ;
    setTarget(c,heightAt,scale);
    if(!reachable(c,scale,0)) {
      c.planted=false;
      setTarget(c,heightAt,scale);
      return;
    }
    let low=0,high=1;
    for(let i=0;i<8;i++) {
      const t=(low+high)*.5;
      c.plant.x=T.MathUtils.lerp(underX,x,t);c.plant.z=T.MathUtils.lerp(underZ,z,t);
      setTarget(c,heightAt,scale);
      if(reachable(c,scale,0))low=t;else high=t;
    }
    c.plant.x=T.MathUtils.lerp(underX,x,low);c.plant.z=T.MathUtils.lerp(underZ,z,low);
    setTarget(c,heightAt,scale);
  };
  const solve=(c:typeof chain[number],weight:number)=>{
    localTarget.copy(c.target);root.worldToLocal(localTarget);localTarget.sub(c.hip.position);
    const distance=T.MathUtils.clamp(localTarget.length(),Math.abs(c.a-c.b)+.001,c.a+c.b-.00001);
    direction.copy(localTarget).normalize();
    pole.set(0,0,c.front?-1:1).addScaledVector(direction,-direction.z*(c.front?-1:1));
    if(pole.lengthSq()<1e-6)pole.set(1,0,0).addScaledVector(direction,-direction.x);
    pole.normalize();
    const along=(c.a*c.a-c.b*c.b+distance*distance)/(2*distance),bend=Math.sqrt(Math.max(0,c.a*c.a-along*along));
    kneeTarget.copy(direction).multiplyScalar(along).addScaledVector(pole,bend);
    upperRotation.setFromUnitVectors(probe.copy(c.upper).normalize(),direction.copy(kneeTarget).normalize());
    lowerTarget.copy(localTarget).setLength(distance).sub(kneeTarget).applyQuaternion(kneeRotation.copy(upperRotation).invert());
    kneeRotation.setFromUnitVectors(probe.copy(c.lower).normalize(),lowerTarget.normalize());
    c.hip.quaternion.slerp(upperRotation,weight);c.knee.quaternion.slerp(kneeRotation,weight);c.knee.updateWorldMatrix(true,false);
    c.knee.getWorldQuaternion(ankleRotation).invert().multiply(c.orientation);
    c.ankle.quaternion.slerp(ankleRotation,weight);
  };
  return (heightAt:HeightAt,weight:number,dt=0)=>{
    weight=T.MathUtils.clamp(weight,0,1);
    if(weight===0) {
      hasPreviousRoot=false;
      for(const c of chain){c.planted=false;c.previousSupport=1;}
      return;
    }
    root.updateWorldMatrix(true,true);root.getWorldScale(scaleVector);root.getWorldQuaternion(rootRotation);
    root.getWorldPosition(rootWorld);
    travel.copy(rootWorld).sub(previousRoot).setY(0);
    const moved=hasPreviousRoot?travel.length():0;
    const slowTravel=swingTargets&&dt>0&&moved/dt<3.5&&terrainGrade(rootWorld.x,rootWorld.z,heightAt)>.15;
    const limitSettle=swingTargets&&hasPreviousRoot&&dt>0;
    const turned=hasPreviousRoot&&Math.abs(rootRotation.dot(previousRotation))<.995;
    if(!hasPreviousRoot||turned||moved>1e-5)previousRotation.copy(rootRotation);
    previousRoot.copy(rootWorld);hasPreviousRoot=true;
    const scale=scaleVector.y,swing=swingTargets?1-Math.min(...stance):0;
    const maxSettle=swingTargets&&(moved<=1e-5||slowTravel)?scale:.45;
    let settle=0;
    for(let i=0;i<chain.length;i++) {
      const c=chain[i];c.support=stance[i]*weight;
      c.gaitSole.copy(c.sole).applyMatrix4(c.ankle.matrixWorld);
      c.hip.getWorldPosition(hipWorld);
      const canPlant=swingTargets&&weight===1&&!turned;
      if(!canPlant||c.support===0)c.planted=false;
      const touchingDown=canPlant&&!c.planted&&c.support>0&&(c.support>c.previousSupport||c.support===1);
      const {x,z}=c.gaitSole,epsilon=T.MathUtils.lerp(.06,.16,swing);
      if(touchingDown) {
        c.plant.copy(c.gaitSole);
        if(moved>1e-5&&c.support<1) {
          probe.copy(c.hip.position).add(c.upper).add(c.lower).add(c.sole);
          root.localToWorld(probe);
          c.plant.x=probe.x+travel.x/moved*.36*scale;
          c.plant.z=probe.z+travel.z/moved*.36*scale;
        }
      }
      const sampleX=touchingDown?c.plant.x:x,sampleZ=touchingDown?c.plant.z:z;
      normal.set(-(heightAt(sampleX+epsilon,sampleZ)-heightAt(sampleX-epsilon,sampleZ))/(2*epsilon),1,-(heightAt(sampleX,sampleZ+epsilon)-heightAt(sampleX,sampleZ-epsilon))/(2*epsilon)).normalize();
      forward.set(0,0,-1).applyQuaternion(rootRotation).addScaledVector(normal,-forward.dot(normal)).normalize();
      right.crossVectors(forward,normal).normalize();back.copy(forward).negate();frame.makeBasis(right,normal,back);c.groundOrientation.setFromRotationMatrix(frame);
      if(swingTargets)c.ankle.getWorldQuaternion(c.gaitOrientation);
      if(touchingDown){c.plantOrientation.copy(c.groundOrientation);c.planted=true;}
      setTarget(c,heightAt,scale);
      if(c.planted&&!(slowTravel&&c.support===1)&&!reachable(c,scale,T.MathUtils.clamp(hipWorld.y-c.target.y,0,maxSettle))) {
        c.planted=false;
        setTarget(c,heightAt,scale);
      }
      c.previousSupport=c.support;
      const reachMargin=swingTargets?T.MathUtils.lerp(.005,.055,swing)*c.support:.005;
      const horizontal=(hipWorld.x-c.target.x)**2+(hipWorld.z-c.target.z)**2,reach=(c.a+c.b)*scale*(1-reachMargin);
      const required=hipWorld.y-c.target.y-Math.sqrt(Math.max(0,reach*reach-horizontal));
      settle=Math.max(settle,swingTargets?required:required*c.support);
    }
    settle=Math.min(settle,maxSettle);
    if(limitSettle)settle=T.MathUtils.clamp(settle,previousSettle-(slowTravel?1:4)*dt,previousSettle+(slowTravel?3:4)*dt);
    previousSettle=settle;
    if(settle>0) {
      root.getWorldPosition(rootWorld);rootWorld.y-=settle;
      if(root.parent)root.parent.worldToLocal(rootWorld);
      root.position.copy(rootWorld);root.updateWorldMatrix(true,true);
    }
    for(const c of chain) {
      if(swingTargets) {
        c.hip.getWorldPosition(hipWorld);
        const keepContact=c.planted&&slowTravel;
        if(c.planted&&!reachable(c,scale,0)) {
          c.planted=false;
          setTarget(c,heightAt,scale);
        }
        if(!c.planted&&c.support===1&&!turned&&weight===1)replant(c,heightAt,scale,keepContact);
        solve(c,weight);continue;
      }
      let blend=c.support;
      if(clear(c,heightAt)<.004)blend=Math.max(blend,weight);
      if(blend>0)solve(c,blend);
      if(blend>0&&blend<.999&&clear(c,heightAt)<0)solve(c,weight);
    }
  };
}
