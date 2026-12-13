import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { moveCircle, groundSpeed, terrainGrade, MAX_RIDE_GRADE, safeDismount, moveAtSpeed, WORLD_LIMIT } from './rules';
import { terrainAngles, supportHeight, seatRider, hoofContactPoints, hoofCorrection, groundHorse } from './grounding';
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

test('resolved acceleration sustains a gallop along the open world-edge axis, but a full obstruction still stops it',()=>{
  let edge={x:WORLD_LIMIT,z:0,speed:0};
  for(let i=0;i<200;i++)edge=moveAtSpeed(edge.x,edge.z,-Math.PI/4,edge.speed,21,5,.04,.9,[]);
  assert.ok(edge.speed>14&&edge.z<-70,'Blocked-axis feedback must not reduce the free axis to a crawl');
  let boulder={x:0,z:8,speed:0};
  for(let i=0;i<200;i++)boulder=moveAtSpeed(boulder.x,boulder.z,0,boulder.speed,21,5,.04,.9,[{x:0,z:0,radius:3}]);
  assert.ok(boulder.z>=3.9);assert.equal(boulder.speed,0);
  const coast=moveAtSpeed(0,0,0,10,0,5,.04,.9,[]);
  assert.ok(Math.abs(coast.speed-9.8)<1e-8,'Releasing forward should decelerate normally on open ground');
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

test('actual scaled hoof soles clear a 26-degree slope while the body is still easing toward its final pitch',()=>{
  const horse=createHorse('outlaw'),heightAt=(_x:number,z:number)=>-z*.5;
  horse.update(0,0);horse.group.rotation.set(.35,0,0,'YXZ');
  horse.group.position.y=supportHeight(0,0,horse.group.quaternion,heightAt,horse.group.scale.x);
  const contacts=hoofContactPoints(horse.group),lift=hoofCorrection(contacts,heightAt);
  assert.equal(contacts.length,4);assert.ok(lift>0,'The old centre-only footprint misses the toe contact');
  horse.group.position.y+=lift;
  assert.equal(hoofCorrection(contacts,heightAt),0,'The full sole rim must no longer intersect terrain');
});

for(const id of ['outlaw','knight'] as const)test(`${id}: boots stay on stirrups through pitched, banked and rotated saddle transforms`,()=>{
  const horse=createHorse(id),rider=createRider(id);
  for(const [pitch,yaw,roll] of [[.32,1.89,.2],[-.38,-2.1,-.24],[.5,Math.PI/2,.12]]) {
    horse.group.position.set(51.8,12,-86.3);horse.group.rotation.set(pitch,yaw,roll,'YXZ');
    rider.update(0,0,true,0,false,false);seatRider(horse.group,rider.group);
    horse.group.updateMatrixWorld(true);rider.group.updateMatrixWorld(true);
    rider.legs.forEach((leg,i)=>{
      const foot=leg.getObjectByName('Sole contact')!.getWorldPosition(new T.Vector3());
      // The model exports stirrups in parent-space metres, already including model scale.
      const stirrup=horse.stirrups![i].clone().applyQuaternion(horse.group.quaternion).add(horse.group.position);
      assert.ok(foot.distanceTo(stirrup)<.025,`Boot gap ${foot.distanceTo(stirrup)}m`);
    });
  }
});

test('model stance settling updates the gameplay root while preserving visual bob, and never grounds an airborne horse',()=>{
  const horse=createHorse('outlaw'),heightAt=(x:number,z:number)=>3+.2*x-.5*z;
  const angles=terrainAngles(0,0,.4,heightAt,horse.group.scale.x);
  horse.group.rotation.set(angles.pitch,.4,angles.roll,'YXZ');horse.update(0,0);
  const position=new T.Vector3(0,supportHeight(0,0,horse.group.quaternion,heightAt,horse.group.scale.x),0),bob=.06;
  horse.group.position.copy(position).y+=bob;
  const contacts=hoofContactPoints(horse.group),before=position.y;
  groundHorse(horse,position,contacts,heightAt,true);
  assert.ok(position.y<before,'A straight stance chain needs room to bend toward the higher feet');
  assert.ok(Math.abs(horse.group.position.y-position.y-bob)<1e-8,'Camera/gameplay root must follow IK without absorbing the visual bob');
  for(const {mesh,points} of contacts) {
    mesh.updateWorldMatrix(true,false);
    const clearance=Math.min(...points.map(point=>{const p=point.clone().applyMatrix4(mesh.matrixWorld);return p.y-heightAt(p.x,p.z);}));
    assert.ok(clearance>.004&&clearance<.009,`Every stance sole should plant at 5mm, not float: ${clearance}`);
  }
  horse.group.position.y+=2;position.y+=2;
  const airborne=horse.group.position.y;
  groundHorse(horse,position,contacts,heightAt,false);
  assert.equal(horse.group.position.y,airborne,'Jumping must not snap the horse down to terrain');
});
