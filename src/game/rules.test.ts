import test from 'node:test';
import assert from 'node:assert/strict';
import { approach, canMount, circleBlocked, moveCircle, shortestAngle, WORLD_LIMIT, clamp } from './rules';
test('mounting requires a nearby stationary horse', () => {
  assert.ok(canMount(3, 0)); assert.equal(canMount(8, 0), false); assert.equal(canMount(3, 8), false);
});
test('horse and walker collision radii prevent crossing trunks without blocking distant terrain', () => {
  const trunks = [{x: 4, z: -10, radius: 0.6}];
  assert.ok(circleBlocked(3, -10, 0.9, trunks));
  assert.equal(circleBlocked(3, -10, 0.3, trunks), false);
  assert.equal(circleBlocked(0, 0, 0.9, trunks), false);
  assert.equal(circleBlocked(4, -10, 0.9, []), false);
});
test('movement acceleration never overshoots and camera takes shortest rotation', () => {
  assert.equal(approach(0, 1, 4), 1); assert.equal(approach(8, 0, 3), 5);
  assert.ok(Math.abs(shortestAngle(Math.PI - 0.1, -Math.PI + 0.1) - 0.2) < 0.001);
});
test('recall cannot tunnel through a boulder or stop inside its mount trap',()=>{
  const boulder=[{x:0,z:0,radius:3}];
  const stopped=moveCircle(0,8,0,-16,.9,boulder);
  assert.ok(stopped.z>=3.9);
  assert.equal(circleBlocked(stopped.x,stopped.z,.9,boulder),false);
  const retreat=moveCircle(stopped.x,stopped.z,0,1,.9,boulder);
  assert.ok(retreat.z>stopped.z);
  assert.deepEqual(moveCircle(0,8,0,-16,.9,[]),{x:0,z:-8});
});
test('roaming positions stay inside the two-kilometre-wide playable terrain', () => {
  assert.equal(clamp(1500, -WORLD_LIMIT, WORLD_LIMIT), 1000);
  assert.equal(clamp(-1200, -WORLD_LIMIT, WORLD_LIMIT), -1000);
  assert.equal(clamp(375, -WORLD_LIMIT, WORLD_LIMIT), 375);
});
