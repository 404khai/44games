import test from 'node:test';
import assert from 'node:assert/strict';
import { clearsRedwaterNorthLine, createSandstoneRock, createSandstoneSkirt, sandstoneScatterSize } from './redwater-rocks';
import { redwaterRelief } from './world';

function crossSection(z: number, side: number) {
  const center = Math.sin(z * .005) * 30 + Math.sin(z * .012) * 18;
  return Array.from({ length: 131 }, (_, offset) => redwaterRelief(center + side * offset, z));
}

test('Redwater banks leave the riding corridor clear and rise into continuous sandstone shelves', () => {
  for (const z of [8, -40, -130, -270, -520, -900, 450]) for (const side of [-1, 1]) {
    const bank = crossSection(z, side);
    assert.ok(bank.slice(0, 12).every(y => y === 0));
    assert.ok(bank[130] > 35);

    const rise = bank.slice(1).map((y, i) => y - bank[i]);
    assert.ok(rise.every(dy => dy >= -1e-8 && dy < 6));
    const risers = rise.flatMap((dy, i) => dy > .8 && !(rise[i - 1] > .8) ? [i] : []);
    assert.equal(risers.length, 3, `three separate ledges at z=${z}, side=${side}`);
    assert.ok(bank[risers[0]] > 3, 'the scree apron rises into the lowest rock ledge');
  }
});

test('Redwater ledges vary longitudinally and independently across the canyon', () => {
  const lowerCliff = (z: number, side: number) => crossSection(z, side).findIndex(y => y > 14);
  const widths = [8, -42, -75, -122, -169, -201].map(z => lowerCliff(z, 1));
  assert.ok(Math.max(...widths) - Math.min(...widths) >= 8);
  assert.notEqual(lowerCliff(-130, 1), lowerCliff(-130, -1));
});

test('scatter stays outside the riding line and nearby rocks are capped in size', () => {
  assert.equal(sandstoneScatterSize(.35, 7), 0);
  assert.equal(sandstoneScatterSize(3, 8), 0);
  const shoulder = sandstoneScatterSize(3, 10);
  assert.ok(shoulder > 0 && shoulder <= 1.15);
  assert.ok(sandstoneScatterSize(3, 45) > shoulder);
});

test('scree scatter leaves a clear northbound lane even where the canyon bends away', () => {
  const z=-227.6842, x=-.7118, size=.8869;
  const center = Math.sin(z * .005) * 30 + Math.sin(z * .012) * 18;
  const path = Math.sin(z * .007) * 14;
  assert.equal(sandstoneScatterSize(size, Math.min(Math.abs(x-center),Math.abs(x-path))), size);
  assert.equal(clearsRedwaterNorthLine(x,z,size), false);
  assert.equal(clearsRedwaterNorthLine(-7.5,z,1), false, 'the rock footprint would overlap the lane');
  assert.equal(clearsRedwaterNorthLine(-10,z,1), true, 'outcrops still appear on the shoulder');
});

test('both sandstone LODs weld the rounded rock and the close mesh has more detail', () => {
  const noise = (x: number, z: number) => Math.sin(x) * Math.cos(z);
  const far = createSandstoneRock(0, 1, noise);
  const near = createSandstoneRock(0, 2, noise);
  assert.ok(far.index && near.index && near.index.count > far.index.count);
  const { position, normal } = near.attributes;
  assert.ok(position.count < near.index.count / 2, 'vertices and normals are shared around the weathered edges');
  for (let i=0; i<normal.count; i++) {
    assert.ok(Math.abs(Math.hypot(normal.getX(i),normal.getY(i),normal.getZ(i))-1) < .001);
  }
  far.dispose();
  near.dispose();
});

test('sandstone skirt follows uneven ground and embeds its outer ring', () => {
  const heightAt = (x: number, z: number) => .08 * x + Math.sin(z) * .17;
  const skirt = createSandstoneSkirt(12, -26, 1, heightAt, Math.sin);
  const { position, normal } = skirt.attributes;
  for (let i=0; i<position.count; i++) {
    const lift = position.getY(i) - heightAt(position.getX(i), position.getZ(i));
    assert.ok(i < position.count * .75 ? lift > .05 : lift < -.04);
    assert.ok(normal.getY(i) > 0);
  }
  skirt.dispose();
});
