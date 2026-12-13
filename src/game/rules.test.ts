import test from 'node:test';
import assert from 'node:assert/strict';
import { approach, canMount, canHit, shortestAngle } from './rules';
test('mounting requires a nearby stationary horse', () => {
  assert.ok(canMount(3, 0)); assert.equal(canMount(8, 0), false); assert.equal(canMount(3, 8), false);
});
test('fictional mounted attacks use distinct ranges and require facing the target', () => {
  assert.ok(canHit(40, 0.95, 'shot')); assert.equal(canHit(40, -0.9, 'shot'), false);
  assert.equal(canHit(8, 1, 'sword'), false); assert.ok(canHit(8, 1, 'lance'));
});
test('movement acceleration never overshoots and camera takes shortest rotation', () => {
  assert.equal(approach(0, 1, 4), 1); assert.equal(approach(8, 0, 3), 5);
  assert.ok(Math.abs(shortestAngle(Math.PI - 0.1, -Math.PI + 0.1) - 0.2) < 0.001);
});
