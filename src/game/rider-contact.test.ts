import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {createHorse,createRider} from './models';
import {terrainAngles,supportHeight,groundHorse,hoofContactPoints,saddlePosition} from './grounding';
import {poseMountTransition} from './rider-contact';

function bootClearances(rider:ReturnType<typeof createRider>,heightAt:(x:number,z:number)=>number) {
  rider.group.updateWorldMatrix(true,true);
  return rider.legs.map(leg=>{
    let minimum=Infinity;
    leg.getObjectByName('Terrain aligned boot')!.traverse(o=>{
      if(!(o instanceof T.Mesh))return;
      const p=o.geometry.attributes.position;
      for(let i=0;i<p.count;i++) {
        const v=new T.Vector3().fromBufferAttribute(p,i).applyMatrix4(o.matrixWorld);
        minimum=Math.min(minimum,v.y-heightAt(v.x,v.z));
      }
    });return minimum;
  });
}

for(const id of ['outlaw','knight'] as const)test(`${id}: standing and slope dismount plant both actual boots rather than a shared root height`,()=>{
  const rider=createRider(id),heightAt=(x:number,z:number)=>.45*x-.24*z+.025*Math.sin(x*4+z);
  for(const yaw of [0,1.9,4.869468613]) {
    rider.update(0,0,false,0,false,false);rider.group.position.set(47.6,heightAt(47.6,-81.3),-81.3);rider.group.rotation.set(0,yaw,0,'YXZ');
    rider.groundFeet!(heightAt);
    for(const h of bootClearances(rider,heightAt))assert.ok(h>=.003&&h<=.012,`Buried/floating boot after dismount: ${h}m`);
  }
});

for(const id of ['outlaw','knight'] as const)for(const side of [-1,1])for(const slope of [false,true])test(`${id}: ${side} mount keeps support at 29%, reaches stirrup before lift and reverses to planted slope boots (${slope})`,()=>{
  const horse=createHorse(id),rider=createRider(id),heightAt=(x:number,z:number)=>slope?.45*x-.24*z:0,yaw=4.869468613;
  const angles=terrainAngles(0,0,yaw,heightAt,horse.group.scale.x);horse.group.rotation.set(angles.pitch,yaw,angles.roll,'YXZ');
  const position=new T.Vector3(0,supportHeight(0,0,horse.group.quaternion,heightAt,horse.group.scale.x),0);horse.group.position.copy(position);horse.update(0,0);groundHorse(horse,position,hoofContactPoints(horse.group),heightAt,true);
  const step=new T.Vector3(side*.95*Math.cos(yaw)+.2*Math.sin(yaw),0,-side*.95*Math.sin(yaw)+.2*Math.cos(yaw));step.y=heightAt(step.x,step.z);
  const foot=new T.Vector3(side*2.3*Math.cos(yaw),0,-side*2.3*Math.sin(yaw));foot.y=heightAt(foot.x,foot.z);
  const saddle=saddlePosition(horse.group,new T.Vector3()),near=side<0?0:1,stirrup=horse.stirrups![near].clone().applyQuaternion(horse.group.quaternion).add(horse.group.position);
  for(const mounting of [true,false])for(const phase of [.01,.1,.2,.29,.35,.38,.4,.4049615384618251,.45,.5,.55,.6,.62,.7,.8,.9,.99,1]) {
    rider.update(0,0,!mounting,0,false,false);
    poseMountTransition(rider,horse,mounting?phase:1-phase,mounting,side,mounting?foot:saddle,step,mounting?saddle:foot,heightAt);
    for(const h of bootClearances(rider,heightAt))assert.ok(h>=.003,`Swing/support release boot penetration at ${phase}: ${h}m`);
    if(phase<=.38) {
      const h=bootClearances(rider,heightAt)[1-near];assert.ok(h>=.003&&h<=.012,`Far foot lost terrain support at ${phase}: ${h}m`);
      assert.ok(Math.abs(rider.group.position.y-(phase<.2?heightAt(rider.group.position.x,rider.group.position.z):step.y))<.001,'Root must not lift before stirrup contact');
    }
    if(phase>=.38) {
      const p=rider.legs[near].getObjectByName('Sole contact')!.getWorldPosition(new T.Vector3());
      assert.ok(p.distanceTo(stirrup)<.012,`Boot missed stirrup at ${phase}: ${p.distanceTo(stirrup)}m`);
    }
  }
  rider.update(0,0,true,0,false,false);poseMountTransition(rider,horse,1,false,side,saddle,step,foot,heightAt);
  for(const h of bootClearances(rider,heightAt))assert.ok(h>=.003&&h<=.012,`Final dismount sole clearance ${h}m`);
});

test('rider grounding edits joint transforms only and cannot leak IK into the next mounted animation',()=>{
  const rider=createRider('knight'),versions=new Map<T.BufferGeometry,number>();
  rider.group.traverse(o=>{if(o instanceof T.Mesh){versions.set(o.geometry,(o.geometry.attributes.position as T.BufferAttribute).version);o.geometry.computeVertexNormals=()=>{throw new Error('Per-frame normal rebuild');};}});
  for(let i=0;i<30;i++){rider.update(i/30,0,false,0,false,false);rider.groundFeet!((x,z)=>.45*x-.24*z);}
  rider.update(0,0,true,0,false,false);
  const fresh=createRider('knight');fresh.update(0,0,true,0,false,false);
  rider.legs.forEach((leg,i)=>assert.ok(leg.quaternion.angleTo(fresh.legs[i].quaternion)<1e-7));
  for(const [g,version] of versions)assert.equal((g.attributes.position as T.BufferAttribute).version,version);
});
