import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { createHorse, createRider, SADDLE_ROOT_HEIGHT } from './models';
import { mountedHandTarget } from './model-geometry';

for(const id of ['knight','outlaw'] as const) {
  test(`${id}: seated boots meet stirrups at the shared saddle root height`,()=>{
    const horse=createHorse(id),rider=createRider(id);
    rider.group.position.y=SADDLE_ROOT_HEIGHT;rider.update(0,0,true,0,false,false);rider.group.updateMatrixWorld(true);
    rider.legs.forEach((leg,i)=>{
      const sole=leg.getObjectByName('Sole contact')!.getWorldPosition(new T.Vector3());
      assert.ok(sole.distanceTo(horse.stirrups![i])<.025,`boot/stirrup gap: ${sole.distanceTo(horse.stirrups![i])}`);
    });
  });
  test(`${id}: standing helmet clears saddle height without scaling the rider`,()=>{
    const rider=createRider(id);rider.update(0,0,false,0,false,false);rider.group.updateMatrixWorld(true);
    const head=rider.group.getObjectByName('Head')!;
    const top=head.localToWorld(new T.Vector3(0,.46,0)).y;
    assert.ok(top>2.66*.75+.25,`Head ${top} barely reaches saddle`);
  });
  test(`${id}: all four hoof soles are closed and visible from below`,()=>{
    const horse=createHorse(id);horse.group.updateMatrixWorld(true);let soles=0;
    horse.group.traverse(o=>{
      if(!(o instanceof T.Mesh)||o.name!=='Closed hoof capsule')return;
      const origin=o.localToWorld(new T.Vector3(0,-.6,-.075));
      const hits=new T.Raycaster(origin,new T.Vector3(0,1,0),0,.2).intersectObject(o,false);
      assert.ok(hits.length>0,'No outward-facing sole surface below hoof');soles++;
    });assert.equal(soles,4);
  });
  test(`${id}: wind and animation update without CPU geometry/normal rebuilds`,()=>{
    const horse=createHorse(id),rider=createRider(id),versions=new Map<T.BufferGeometry,[number,number]>();
    let draws=0,triangles=0;
    for(const root of [horse.group,rider.group])root.traverse(o=>{
      if(!(o instanceof T.Mesh))return;
      draws++;triangles+=(o.geometry.index?.count??o.geometry.attributes.position.count)/3;
      versions.set(o.geometry,[(o.geometry.attributes.position as T.BufferAttribute).version,(o.geometry.attributes.normal as T.BufferAttribute).version]);
      o.geometry.computeVertexNormals=()=>{throw new Error('Per-frame normal rebuild');};
      for(const n of o.geometry.attributes.position.array)assert.ok(Number.isFinite(n));
    });
    for(let i=0;i<120;i++) {horse.setGaitPhase?.(i/60);horse.update(i/60,18);rider.update(i/60,18,true,0,false,false);}
    versions.forEach(([p,n],g)=>{assert.equal((g.attributes.position as T.BufferAttribute).version,p);assert.equal((g.attributes.normal as T.BufferAttribute).version,n);});
    assert.ok(draws<130,`Mesh submission budget exceeded: ${draws}`);assert.ok(triangles<80000,`Triangle budget exceeded: ${triangles}`);
  });
}

test('reins follow the actual mounted glove contacts at idle, walk and canter',()=>{
  for(const id of ['knight','outlaw'] as const) {
    const rider=createRider(id);rider.group.position.y=SADDLE_ROOT_HEIGHT;
    for(const speed of [0,3,16,23]) for(const time of [0,.35,1.2]) {
      rider.update(time,speed,true,0,false,false);rider.group.updateMatrixWorld(true);
      for(const [side,name] of [[-1,'Left rein contact'],[1,'Right rein contact']] as const) {
        const hand=rider.group.getObjectByName(name)!.getWorldPosition(new T.Vector3());
        assert.ok(hand.distanceTo(mountedHandTarget(side,time,speed))<.001,`${id} hand/rein separation at speed ${speed}`);
      }
    }
  }
});

test('walk, diagonal trot and asymmetric gallop use different leg phasing',()=>{
  const horse=createHorse('outlaw');
  const pose=(speed:number)=>{horse.setGaitPhase?.(.18);horse.update(1,speed);return horse.legs.map(l=>l.rotation.x);};
  const walk=pose(3),trot=pose(9),gallop=pose(23);
  assert.ok(Math.abs(trot[0]-trot[3])<1e-6);assert.ok(Math.abs(trot[1]-trot[2])<1e-6);
  assert.ok(Math.abs(walk[0]-walk[3])>.1);assert.ok(Math.abs(gallop[0]-gallop[3])>.1);
});

test('mounting mirrors the leg swing and dismounting reverses it',()=>{
  const rider=createRider('outlaw');
  rider.poseMount?.(.6,true,-1);const left=rider.legs.map(l=>l.rotation.z);
  rider.poseMount?.(.6,true,1);const right=rider.legs.map(l=>l.rotation.z);
  assert.ok(Math.abs(left[0]+right[1])<1e-6);assert.ok(Math.abs(left[1]+right[0])<1e-6);
  rider.poseMount?.(.4,false,-1);assert.ok(Math.abs(rider.legs[1].rotation.z-left[1])<1e-6);
});
