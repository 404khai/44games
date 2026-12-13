import test from 'node:test';
import assert from 'node:assert/strict';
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
    assert.ok(bank[risers[0]] > 1, 'the scree apron starts before the first rock ledge');
  }
});

test('Redwater ledges vary longitudinally and independently across the canyon', () => {
  const lowerCliff = (z: number, side: number) => crossSection(z, side).findIndex(y => y > 14);
  const widths = [8, -42, -75, -122, -169, -201].map(z => lowerCliff(z, 1));
  assert.ok(Math.max(...widths) - Math.min(...widths) >= 8);
  assert.notEqual(lowerCliff(-130, 1), lowerCliff(-130, -1));
});
