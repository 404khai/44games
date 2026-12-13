import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
import { createHighlandLandmarks, HIGHLAND_SITES, type HighlandSite } from './highland-landmarks';
import { createWornBlockGeometry } from './highland-stone';
import { circleBlocked } from './rules';

const flat = () => 0;
const at = (site: HighlandSite, x: number, z: number) => ({
  x: site.x + x * Math.cos(site.yaw) + z * Math.sin(site.yaw),
  z: site.z - x * Math.sin(site.yaw) + z * Math.cos(site.yaw),
});

test('all three landmarks retain a bounded instanced draw / triangle budget', () => {
  for (const quality of ['high', 'low'] as const) {
    const result = createHighlandLandmarks({ heightAt: flat, quality });
    let draws = 0, triangles = 0;
    result.group.traverse(object => {
      if (!(object instanceof THREE.InstancedMesh)) return;
      draws++;
      triangles += (object.geometry.index?.count ?? object.geometry.attributes.position.count) / 3 * object.count;
      assert.ok(object.boundingSphere && Number.isFinite(object.boundingSphere.radius));
      for (const value of object.instanceMatrix.array) assert.ok(Number.isFinite(value));
    });
    assert.ok(draws <= 12, `Both LODs together use ${draws} draws`);
    assert.ok(triangles < 260_000, `Both LODs together use ${triangles} triangles`);
    assert.equal(result.landmarks.length, 3);
    assert.equal(result.group.children.length, 3);
    result.dispose();
  }
});

test('an entire horse-width route stays open through the abbey and every aqueduct bay', () => {
  const result = createHighlandLandmarks({ heightAt: flat });
  const clear = (site: HighlandSite, x: number, z: number) => {
    const p = at(site, x, z);
    for (const collider of result.colliders) assert.ok(
      Math.hypot(p.x - collider.x, p.z - collider.z) > collider.radius + .85,
      `${site.id} route at ${x},${z} obstructed`,
    );
  };
  const abbey = HIGHLAND_SITES[0], aqueduct = HIGHLAND_SITES[1];
  for (let z = -26; z <= 31; z += .5) for (const x of [-1.4, 0, 1.4]) clear(abbey, x, z);
  for (let bay = 0; bay < 6; bay++) for (let z = -7; z <= 7; z += .5) {
    for (const dx of [-2.5, 0, 2.5]) clear(aqueduct, -40 + bay * 16 + dx, z);
  }
  result.dispose();
});

test('site relocation, deterministic layouts and terrain ownership remain independent', () => {
  const sites = HIGHLAND_SITES.map(site => ({ ...site, x: site.x + 200, z: site.z - 50 }));
  const heightAt = (x: number, z: number) => x * .017 + Math.sin(z * .02) * 2;
  const a = createHighlandLandmarks({ heightAt, sites }), b = createHighlandLandmarks({ heightAt, sites });
  assert.deepEqual(a.colliders, b.colliders);
  assert.deepEqual(a.clearings, sites.map(({ x, z, radius }) => ({ x, z, radius })));
  a.landmarks.forEach(({ position }, i) => assert.equal(position.y, heightAt(sites[i].x, sites[i].z)));
  const aa: THREE.InstancedMesh[] = [], bb: THREE.InstancedMesh[] = [];
  a.group.traverse(o => { if (o instanceof THREE.InstancedMesh) aa.push(o); });
  b.group.traverse(o => { if (o instanceof THREE.InstancedMesh) bb.push(o); });
  aa.forEach((mesh, i) => assert.deepEqual(mesh.instanceMatrix.array, bb[i].instanceMatrix.array));
  a.dispose(); b.dispose();
});

test('outer abbey buttress toes block walking and riding from either side at both LODs',()=>{
  const abbey=HIGHLAND_SITES[0];
  for(const quality of ['high','low'] as const) {
    const result=createHighlandLandmarks({heightAt:flat,quality,sites:[abbey]});
    for(const side of [-1,1])for(let bay=0;bay<4;bay++)for(const dz of [-.8,.8]) {
      const toe=at(abbey,side*12.95,-13.4+bay*9.2-4.3+dz);
      assert.ok(circleBlocked(toe.x,toe.z,0,result.colliders),`Unprotected ${side} buttress ${bay}`);
    }
    result.dispose();
  }
});

test('the LOD swaps geometry, and teardown frees shared resources exactly once', () => {
  const result = createHighlandLandmarks({ heightAt: flat });
  const camera = new THREE.PerspectiveCamera();
  result.group.updateMatrixWorld(true);
  const lod = result.group.children[0] as THREE.LOD;
  camera.position.copy(lod.position).add(new THREE.Vector3(0, 0, 40)); camera.updateMatrixWorld(true);
  lod.update(camera); assert.equal(lod.levels[0].object.visible, true);
  camera.position.copy(lod.position).add(new THREE.Vector3(0, 0, 900)); camera.updateMatrixWorld(true);
  lod.update(camera); assert.equal(lod.levels[0].object.visible, false); assert.equal(lod.levels[1].object.visible, true);
  const resources = new Set<THREE.EventDispatcher>();
  result.group.traverse(object => {
    if (!(object instanceof THREE.InstancedMesh)) return;
    resources.add(object); resources.add(object.geometry);
    const material = object.material as THREE.MeshStandardMaterial;
    resources.add(material);
    for (const texture of [material.map, material.normalMap, material.roughnessMap]) if (texture) resources.add(texture);
  });
  let freed = 0;
  for (const resource of resources) resource.addEventListener('dispose' as never, (() => { freed++; }) as never);
  result.dispose(); result.dispose();
  assert.equal(freed, resources.size); assert.equal(result.group.children.length, 0);
});

test('chamfered blocks have outward finite normals with no degenerate triangles', () => {
  const geometry = createWornBlockGeometry(), p = geometry.attributes.position, n = geometry.attributes.normal;
  assert.equal(p.count / 3, 44);
  for (let i = 0; i < p.count; i += 3) {
    const center = new THREE.Vector3();
    for (let j = 0; j < 3; j++) center.add(new THREE.Vector3().fromBufferAttribute(p, i + j));
    const normal = new THREE.Vector3().fromBufferAttribute(n, i);
    assert.ok(normal.length() > .999 && center.dot(normal) > 0);
  }
  geometry.dispose();
});

test('only software fallback consolidates masonry and uses Lambert; both hardware presets retain PBR geometry', () => {
  const high = createHighlandLandmarks({ heightAt: flat, quality: 'high' });
  const low = createHighlandLandmarks({ heightAt: flat, quality: 'low' });
  const software = createHighlandLandmarks({ heightAt: flat, quality: 'low', softwareRenderer: true });
  const measure = (root: THREE.Object3D) => {
    let masonryInstances = 0;
    const mats: THREE.Material[] = [];
    root.traverse(o => {
      if (!(o instanceof THREE.InstancedMesh)) return;
      mats.push(o.material as THREE.Material);
      if (o.name === 'Chamfered limestone masonry') masonryInstances += o.count;
    });
    return { masonryInstances, mats };
  };
  const h = measure(high.group), l = measure(low.group), s = measure(software.group);
  assert.ok(h.mats.every(m => m instanceof THREE.MeshStandardMaterial));
  assert.ok(l.mats.every(m => m instanceof THREE.MeshStandardMaterial));
  assert.ok(s.mats.every(m => m instanceof THREE.MeshLambertMaterial));
  assert.ok(s.masonryInstances < l.masonryInstances * 0.35, `Expected software masonry (${s.masonryInstances}) < 35% of hardware Performance (${l.masonryInstances})`);
  assert.equal(software.landmarks.length, 3);
  high.dispose(); low.dispose(); software.dispose();
});
