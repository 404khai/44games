import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { createHorse, createRider, SADDLE_ROOT_HEIGHT } from './models';
import { mountedHandTarget, withModelDetail } from './model-geometry';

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

test('continuous horse skin has one closed connected surface and GPU joint weights',()=>{
  const horse=createHorse('outlaw'),skin=horse.group.getObjectByName('Continuous horse skin') as T.SkinnedMesh;
  assert.ok(skin instanceof T.SkinnedMesh);assert.equal(skin.skeleton.bones.length,6);
  const p=skin.geometry.attributes.position,weights=skin.geometry.attributes.skinWeight;
  const edges=new Map<string,number>(),neighbors=new Map<string,Set<string>>();
  const point=(i:number)=>[p.getX(i),p.getY(i),p.getZ(i)].map(n=>Math.round(n*100000)).join(',');
  for(let i=0;i<p.count;i+=3) {
    const triangle=[point(i),point(i+1),point(i+2)];
    for(let j=0;j<3;j++) {
      const a=triangle[j],b=triangle[(j+1)%3];if(a===b)continue;
      const edge=[a,b].sort().join('|');edges.set(edge,(edges.get(edge)||0)+1);
      if(!neighbors.has(a))neighbors.set(a,new Set());if(!neighbors.has(b))neighbors.set(b,new Set());neighbors.get(a)!.add(b);neighbors.get(b)!.add(a);
    }
    for(let j=i;j<i+3;j++)assert.ok(Math.abs(weights.getX(j)+weights.getY(j)+weights.getZ(j)+weights.getW(j)-1)<1e-6);
  }
  for(const count of edges.values())assert.equal(count,2,'Open or non-manifold horse skin edge');
  const queue=[neighbors.keys().next().value!],visited=new Set(queue);
  for(let i=0;i<queue.length;i++)for(const next of neighbors.get(queue[i])!)if(!visited.has(next)){visited.add(next);queue.push(next);}
  assert.equal(visited.size,neighbors.size,'Disconnected coat surfaces');
  horse.group.updateMatrixWorld(true);skin.skeleton.update();
  let sample=0;while(sample<p.count&&weights.getY(sample)<.999)sample++;
  assert.ok(sample<p.count,'Missing neck weights');
  const rest=skin.applyBoneTransform(sample,new T.Vector3().fromBufferAttribute(p,sample));
  horse.update(1,22);horse.group.updateMatrixWorld(true);skin.skeleton.update();
  const moved=skin.applyBoneTransform(sample,new T.Vector3().fromBufferAttribute(p,sample));
  assert.ok(rest.distanceTo(moved)>.003,'Neck skin does not follow animated neck');
});

test('mounting mirrors the leg swing and dismounting reverses it',()=>{
  const rider=createRider('outlaw');
  rider.poseMount?.(.6,true,-1);const left=rider.legs.map(l=>l.rotation.z);
  rider.poseMount?.(.6,true,1);const right=rider.legs.map(l=>l.rotation.z);
  assert.ok(Math.abs(left[0]+right[1])<1e-6);assert.ok(Math.abs(left[1]+right[0])<1e-6);
  rider.poseMount?.(.4,false,-1);assert.ok(Math.abs(rider.legs[1].rotation.z-left[1])<1e-6);
});

test('fine hair uses identical color and shadow cutouts without alpha-to-coverage overrides',()=>{
  let count=0;
  for(const root of [createHorse('knight').group,createHorse('outlaw').group,createRider('knight').group])root.traverse(o=>{
    if(!(o instanceof T.Mesh)||Array.isArray(o.material)||!o.userData.deforming)return;
    const material=o.material as T.MeshStandardMaterial;if(!material.alphaMap)return;
    const depth=o.customDepthMaterial as T.MeshDepthMaterial;
    assert.equal(material.alphaToCoverage,false,'Three forces shadow cutoff .5 when alphaToCoverage is enabled');
    assert.equal(depth.alphaTest,material.alphaTest);assert.equal(depth.alphaMap,material.alphaMap);count++;
  });assert.ok(count>=5,'Expected mane tail and plume fiber masks');
});

for(const id of ['knight','outlaw'] as const)test(`${id}: software detail reduces tessellated accessories but preserves continuous skin, contacts and later hardware detail`,()=>{
  // The newer six-bone continuous skin is cached independently of these tessellation helpers.
  const countTris=(root:T.Object3D,skin=false)=>{let tris=0;root.traverse(o=>{if(o instanceof T.Mesh&&(o instanceof T.SkinnedMesh)===skin)tris+=(o.geometry.index?.count??o.geometry.attributes.position.count)/3;});return tris;};
  const full=countTris(createHorse(id).group)+countTris(createRider(id).group);
  const skin=countTris(createHorse(id).group,true);
  const reduced=withModelDetail(.42,()=>{
    const horse=createHorse(id),rider=createRider(id);
    assert.equal(countTris(horse.group,true),skin,'The continuous body skin must keep its shared rig and silhouette');
    rider.group.position.y=SADDLE_ROOT_HEIGHT;rider.update(0,0,true,0,false,false);rider.group.updateMatrixWorld(true);
    rider.legs.forEach((leg,i)=>{
      const sole=leg.getObjectByName('Sole contact')!.getWorldPosition(new T.Vector3());
      assert.ok(sole.distanceTo(horse.stirrups![i])<.025);
    });
    return countTris(horse.group)+countTris(rider.group);
  });
  const after=countTris(createHorse(id).group)+countTris(createRider(id).group);
  assert.ok(reduced<full*.35,`Expected reduced triangles (${reduced}) < 35% of full (${full})`);
  assert.equal(after,full);
});
