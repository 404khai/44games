import test from 'node:test';
import assert from 'node:assert/strict';
import {gaitAt,beatsBetween} from './gait';

test('gait thresholds agree with walking, trotting, cantering and galloping',()=>{
  assert.equal(gaitAt(0).rate,0);
  assert.equal(gaitAt(3).name,'Walking');
  assert.equal(gaitAt(-6).name,'Trotting');
  assert.equal(gaitAt(9.5).name,'Cantering');
  assert.equal(gaitAt(21).name,'Galloping');
});
test('slow frames retain all crossed hoof beats across cycle boundaries',()=>{
  assert.deepEqual(beatsBetween(.7,1.6,[0,.25,.5,.75]).map(e=>e.phase),[.75,1,1.25,1.5]);
  assert.deepEqual(beatsBetween(.5,.75,[0,.25,.5,.75]).map(e=>e.phase),[.5]);
  assert.deepEqual(beatsBetween(.75,.75,[0,.5]),[]);
});
