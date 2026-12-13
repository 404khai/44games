import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { createRiderCloak } from './rider-cloak';

function shaderFor(material: T.Material, depth = false) {
  const source = depth ? T.ShaderLib.depth : T.ShaderLib.standard;
  const shader = { uniforms: {}, vertexShader: source.vertexShader, fragmentShader: source.fragmentShader } as Parameters<T.Material['onBeforeCompile']>[0];
  material.onBeforeCompile(shader, {} as T.WebGLRenderer);
  return shader;
}

for (const id of ['knight', 'outlaw'] as const) {
  test(`${id}: cloak cups the shoulders and opens into two nonrectangular riding tails`, () => {
    const parent = new T.Group(), cloak = createRiderCloak(parent, id);
    const geometry = cloak.mesh.geometry, p = geometry.attributes.position, uv = geometry.attributes.uv;
    const top: T.Vector3[] = [], hem: T.Vector3[] = [], centreTop: T.Vector3[] = [], centreHem: T.Vector3[] = [];
    for (let i = 0; i < p.count; i++) {
      const point = new T.Vector3().fromBufferAttribute(p, i);
      assert.ok(point.toArray().every(Number.isFinite));
      if (uv.getY(i) === 1) { top.push(point); if (uv.getX(i) === .5) centreTop.push(point); }
      if (uv.getY(i) === 0) { hem.push(point); if (uv.getX(i) === .5) centreHem.push(point); }
      if (id === 'outlaw' && point.x < -.23 && point.x > -.32 && point.y > .59 && uv.getY(i) > .92) {
        assert.ok(point.z > .183, 'Left yoke must cover the rear bandolier, not expose a clipped leather patch');
      }
      const n = new T.Vector3().fromBufferAttribute(geometry.attributes.normal, i);
      assert.ok(Math.abs(n.length() - 1) < 1e-5);
    }
    const range = (list: T.Vector3[], axis: 'x' | 'y' | 'z') => Math.max(...list.map(p => p[axis])) - Math.min(...list.map(p => p[axis]));
    assert.ok(range(top, 'y') > .10, 'Shoulder line must arch rather than form a board');
    assert.ok(range(top, 'z') > .14, 'Yoke must wrap around the body');
    assert.ok(range(hem, 'x') > range(top, 'x') * 1.5, 'Hem must flare from the gathered shoulders');
    assert.ok(range(hem, 'y') > .08, 'Hem must have a shaped riding notch / wear');
    assert.equal(centreTop.length, 2); assert.equal(centreHem.length, 2);
    assert.equal(centreTop[0].distanceTo(centreTop[1]), 0, 'Centre seam must join at the neck');
    assert.ok(centreHem[0].distanceTo(centreHem[1]) > .03, 'Riding vent must really open, not stretch triangles across it');
    assert.ok(geometry.index!.count / 3 < 2500);
    assert.equal(parent.children.length, 1, 'Both tails, yoke and trim share one draw');
    assert.equal(cloak.mesh.userData.deforming, true);
    cloak.dispose(); assert.equal(parent.children.length, 0);
  });

  test(`${id}: moving cloth and its shadows share uniforms without per-frame buffer uploads`, () => {
    const cloak = createRiderCloak(new T.Group(), id);
    const visible = shaderFor(cloak.mesh.material as T.Material);
    const depth = shaderFor(cloak.mesh.customDepthMaterial!, true);
    const distance = shaderFor(cloak.mesh.customDistanceMaterial!, true);
    for (const shader of [visible, depth, distance]) {
      assert.ok(shader.vertexShader.includes('transformed += cloakOffset(uv)'));
      assert.equal(shader.uniforms.uCloakWind, visible.uniforms.uCloakWind);
      assert.equal(shader.uniforms.uCloakTime, visible.uniforms.uCloakTime);
      assert.equal(shader.uniforms.uCloakMounted, visible.uniforms.uCloakMounted);
    }
    assert.ok(visible.vertexShader.includes('objectNormal = normalize(cross('), 'Lighting must follow moving folds');
    const geometry = cloak.mesh.geometry;
    const versions = Object.values(geometry.attributes).map(a => (a as T.BufferAttribute).version);
    geometry.computeVertexNormals = () => { throw Error('Per-frame normal rebuild'); };
    for (let i = 0; i < 120; i++) { cloak.setMounted(i / 120); cloak.update(i / 60, i / 60); }
    assert.deepEqual(Object.values(geometry.attributes).map(a => (a as T.BufferAttribute).version), versions);
    assert.deepEqual(Array.from(geometry.attributes.position.array), Array.from(cloak.rest));
    cloak.update(12, 30); assert.equal(visible.uniforms.uCloakWind.value, 2.2);
    cloak.update(12, -30); assert.equal(visible.uniforms.uCloakWind.value, 0);
    cloak.setMounted(true); assert.equal(visible.uniforms.uCloakMounted.value, 1);
    cloak.setMounted(.45); assert.equal(visible.uniforms.uCloakMounted.value, .45);
    cloak.setMounted(false); assert.equal(visible.uniforms.uCloakMounted.value, 0);
    cloak.dispose();
  });
}

test('a different rider cannot overwrite the player cloak wind or source material', () => {
  const source = new T.MeshStandardMaterial({ color: '#263f63' });
  const player = createRiderCloak(new T.Group(), 'knight', source);
  const npc = createRiderCloak(new T.Group(), 'knight', source);
  const playerShader = shaderFor(player.mesh.material as T.Material), npcShader = shaderFor(npc.mesh.material as T.Material);
  player.update(4, 1.8); npc.update(9, .3);
  assert.equal(playerShader.uniforms.uCloakWind.value, 1.8);
  assert.equal(playerShader.uniforms.uCloakTime.value, 4);
  assert.equal(npcShader.uniforms.uCloakWind.value, .3);
  assert.equal(source.color.getHexString(), '263f63');
  assert.equal(source.vertexColors, false);
  assert.notEqual(player.mesh.customDepthMaterial, npc.mesh.customDepthMaterial);
  player.dispose(); npc.dispose(); source.dispose();
});
