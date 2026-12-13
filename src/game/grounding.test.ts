import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { moveCircle, groundSpeed, terrainGrade, MAX_RIDE_GRADE, safeDismount } from './rules';
import { terrainAngles, supportHeight, seatRider } from './grounding';
import { createHorse, createRider } from './models';

test('holding gallop into a boulder resolves to zero travel speed, including the effect/audio input',()=>{
  const obstacles=[{x:0,z:0,radius:3}],dt=.04;
  let z=8,speed=21;
  for(let i=0;i<100;i++) {
    const next=moveCircle(0,z,0,-21*dt,.9,obstacles);
    speed=groundSpeed(21,next.x,next.z-z,dt);z=next.z;
  }
  assert.ok(z>=3.9);assert.equal(speed,0);
  assert.equal(groundSpeed(-8,0,.16,.04),-4);
});

test('swept travel rejects a canyon wall but still permits rolling terrain',()=>{
  const cliff=(x:number)=>Math.max(0,x-4)*3;
  const stopped=moveCircle(0,0,10,0,.9,[],(x,z)=>terrainGrade(x,z,cliff)<=MAX_RIDE_GRADE);
  assert.ok(stopped.x<4,'Horse must stop before its forequarters enter the wall');
  assert.ok(terrainGrade(stopped.x,stopped.z,cliff)<=MAX_RIDE_GRADE);
  const rolling=(x:number,z:number)=>x*.2+z*.15;
  const travelled=moveCircle(0,0,10,10,.9,[],(x,z)=>terrainGrade(x,z,rolling)<=MAX_RIDE_GRADE);
  assert.ok(Math.abs(travelled.x-10)<1e-6&&Math.abs(travelled.z-10)<1e-6);
});

test('dismount rejects an unwalkable canyon side and isolated high ledge, but allows the open side',()=>{
  const wall=(x:number)=>Math.max(0,x-1.3)*3;
  assert.equal(safeDismount(0,0,2.35,0,[],wall),false);
  assert.equal(safeDismount(0,0,-2.35,0,[],wall),true);
  const ledge=(x:number)=>x>1.3?5:0;
  assert.equal(safeDismount(0,0,4,0,[],ledge),false);
  assert.equal(safeDismount(0,0,-2.35,0,[{x:-2.35,z:0,radius:1}],wall),false);
});

test('horse ground frame follows the same slope at every heading and clears all four hooves',()=>{
  const ground=(x:number,z:number)=>2+x*.25-z*.18;
  for(const yaw of [0,Math.PI/2,1.89,-2.7]) {
    const {pitch,roll}=terrainAngles(51.8,-86.3,yaw,ground);
    const rotation=new T.Quaternion().setFromEuler(new T.Euler(pitch,yaw,roll,'YXZ'));
    const normal=new T.Vector3(0,1,0).applyQuaternion(rotation);
    assert.ok(normal.distanceTo(new T.Vector3(-.25,1,.18).normalize())<1e-8);
    const height=supportHeight(51.8,-86.3,rotation,ground);
    for(const side of [-.43,.43])for(const end of [-1.05,1.05]) {
      const foot=new T.Vector3(side,0,end).applyQuaternion(rotation).add(new T.Vector3(51.8,height,-86.3));
      assert.ok(foot.y>=ground(foot.x,foot.z)-1e-8);
    }
  }
});

for(const id of ['outlaw','knight'] as const)test(`${id}: boots stay on stirrups through pitched, banked and rotated saddle transforms`,()=>{
  const horse=createHorse(id),rider=createRider(id);
  for(const [pitch,yaw,roll] of [[.32,1.89,.2],[-.38,-2.1,-.24],[.5,Math.PI/2,.12]]) {
    horse.group.position.set(51.8,12,-86.3);horse.group.rotation.set(pitch,yaw,roll,'YXZ');
    rider.update(0,0,true,0,false,false);seatRider(horse.group,rider.group);
    horse.group.updateMatrixWorld(true);rider.group.updateMatrixWorld(true);
    rider.legs.forEach((leg,i)=>{
      const foot=leg.getObjectByName('Sole contact')!.getWorldPosition(new T.Vector3());
      const stirrup=horse.group.localToWorld(horse.stirrups![i].clone());
      assert.ok(foot.distanceTo(stirrup)<.025,`Boot gap ${foot.distanceTo(stirrup)}m`);
    });
  }
});
