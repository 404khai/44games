import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {createHorse,createRider,SADDLE_ROOT_HEIGHT} from './models';
import {groundHorse,hoofContactPoints,supportHeight,terrainAngles} from './grounding';

function soles(horse:ReturnType<typeof createHorse>,heightAt:(x:number,z:number)=>number) {
  const clearances:number[]=[];horse.group.updateMatrixWorld(true);
  horse.group.traverse(o=>{
    if(!(o instanceof T.Mesh)||o.name!=='Closed hoof capsule')return;
    const p=o.geometry.attributes.position;o.geometry.computeBoundingBox();const bottom=o.geometry.boundingBox!.min.y;
    let minimum=Infinity;
    for(let i=0;i<p.count;i++)if(p.getY(i)<=bottom+.015) {
      const v=new T.Vector3().fromBufferAttribute(p,i).applyMatrix4(o.matrixWorld);minimum=Math.min(minimum,v.y-heightAt(v.x,v.z));
    }
    clearances.push(minimum);
  });return clearances;
}

for(const id of ['knight','outlaw'] as const)for(const uneven of [false,true])test(`${id}: four actual soles plant on 26° pitch / 13° roll${uneven?' and uneven heights':''}`,()=>{
  const horse=createHorse(id);horse.group.rotation.order='YXZ';horse.group.rotation.set(T.MathUtils.degToRad(26),4.869468613,T.MathUtils.degToRad(-13));horse.group.position.set(47.6,.24,-81.3);
  const normal=new T.Vector3(0,1,0).applyQuaternion(horse.group.quaternion);
  const heightAt=(x:number,z:number)=>-(normal.x*(x-47.6)+normal.z*(z+81.3))/normal.y+(uneven?.07*Math.sin((x-47.6)*3.1)*Math.cos((z+81.3)*2.7):0);
  horse.update(0,0);horse.group.updateMatrixWorld(true);const rootBefore=horse.group.position.y;
  horse.groundFeet!(heightAt,1);const contacts=soles(horse,heightAt);
  assert.equal(contacts.length,4);for(const clearance of contacts)assert.ok(clearance>=.0035&&clearance<=.011,`Floating/buried sole: ${clearance}m`);
  assert.ok(horse.group.position.y<rootBefore,'Reachable stance should settle root rather than stretching legs');
  const settledY=horse.group.position.y;horse.groundFeet!(heightAt,1);assert.ok(Math.abs(horse.group.position.y-settledY)<.0001,'Repeated contact accumulated a root drop');
  const rider=createRider(id);rider.update(0,0,true,0,false,false);rider.group.quaternion.copy(horse.group.quaternion);rider.group.position.set(0,SADDLE_ROOT_HEIGHT,0).applyQuaternion(horse.group.quaternion).add(horse.group.position);rider.group.updateMatrixWorld(true);
  for(let i=0;i<2;i++) {
    const foot=rider.legs[i].getObjectByName('Sole contact')!.getWorldPosition(new T.Vector3());
    const stirrup=horse.stirrups![i].clone().applyQuaternion(horse.group.quaternion).add(horse.group.position);
    assert.ok(foot.distanceTo(stirrup)<.025,'Grounding moved boot away from stirrup');
  }
});

test('jump weight zero preserves animation, and a walking swing is not planted',()=>{
  const horse=createHorse('outlaw');horse.update(.5,16);horse.group.position.y=.2;
  const before=[horse.group.position.toArray(),...horse.legs.map(o=>o.quaternion.toArray()),...horse.knees.map(o=>o.quaternion.toArray())];
  horse.groundFeet!(()=>0,0);
  assert.deepEqual([horse.group.position.toArray(),...horse.legs.map(o=>o.quaternion.toArray()),...horse.knees.map(o=>o.quaternion.toArray())],before);
  let airborne=false;
  for(const phase of [0,.15,.3,.45,.6,.75,.9]) {
    horse.group.position.y=0;horse.setGaitPhase!(phase);horse.update(1,16);horse.groundFeet!(()=>0,1);
    const heights=soles(horse,()=>0);for(const h of heights)assert.ok(h>=-.001,`Hoof penetrated flat ground by ${h}m`);
    if(heights.some(h=>h>.08))airborne=true;
  }
  assert.ok(airborne,'Grounding froze all four feet through the swing phase');
});

test('repeated terrain IK changes bones only and resets on the next gait update',()=>{
  const horse=createHorse('knight'),versions=new Map<T.BufferGeometry,[number,number]>();
  horse.group.traverse(o=>{if(o instanceof T.Mesh){versions.set(o.geometry,[(o.geometry.attributes.position as T.BufferAttribute).version,(o.geometry.attributes.normal as T.BufferAttribute).version]);o.geometry.computeVertexNormals=()=>{throw new Error('Normals rebuilt during terrain contact');};}});
  for(let i=0;i<120;i++){horse.group.position.y=.15;horse.update(i/60,0);horse.groundFeet!((x,z)=>.08*Math.sin(x*3)+.06*Math.cos(z*4),1);}
  for(const [g,[p,n]] of versions){assert.equal((g.attributes.position as T.BufferAttribute).version,p);assert.equal((g.attributes.normal as T.BufferAttribute).version,n);}
  horse.update(3,0);for(const leg of horse.legs)assert.ok(leg.quaternion.angleTo(new T.Quaternion())<1e-8,'IK accumulated into the next animation frame');
});

test('walk trot and gallop remain above tilted uneven terrain while swing feet lift',()=>{
  const horse=createHorse('outlaw');horse.group.rotation.order='YXZ';horse.group.rotation.set(.35,1.7,-.17);
  const normal=new T.Vector3(0,1,0).applyQuaternion(horse.group.quaternion);
  const heightAt=(x:number,z:number)=>-(normal.x*x+normal.z*z)/normal.y+.03*Math.sin(x*3)*Math.cos(z*2);
  for(const speed of [3,9,23])for(const phase of [0,.15,.3,.45,.6,.75,.9]) {
    horse.group.position.y=.08;horse.setGaitPhase!(phase);horse.update(phase,speed);horse.groundFeet!(heightAt,1);
    for(const clearance of soles(horse,heightAt))assert.ok(clearance>=-.002,`Speed ${speed} phase ${phase}: sole penetration ${clearance}`);
  }
});

test('stationary hooves reach both faces of a steep Redwater scree break',()=>{
  const horse=createHorse('outlaw'), root=horse.group, heading=-1;
  const heightAt=(x:number,z:number)=>Math.min(1.296*x+.099*z, -.054*x-.175*z);
  const x=1.187,z=-4.584,scale=root.scale.x;
  const {pitch,roll}=terrainAngles(x,z,heading,heightAt,scale);
  root.rotation.set(pitch,heading,roll,'YXZ');
  const position=new T.Vector3(x,supportHeight(x,z,root.quaternion,heightAt,scale),z);
  root.position.copy(position);
  const before=root.position.y;
  horse.update(0,0);
  groundHorse(horse,position,hoofContactPoints(root),heightAt,true);
  assert.ok(before-root.position.y>.45,'the old settle cap still leaves the downhill hoof out of reach');
  for (const gap of soles(horse,heightAt)) assert.ok(gap>=.0035&&gap<=.011,`Scree sole clearance: ${gap}m`);
});
