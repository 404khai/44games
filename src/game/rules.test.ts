import test from 'node:test';
import assert from 'node:assert/strict';
import { approach, canMount, circleBlocked, moveCircle, shortestAngle, WORLD_LIMIT, clamp, moveAtSpeed } from './rules';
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
test('an oblique world-space head-on gallop reaches contact without sideways drift', () => {
  const boulder=[{x:0,z:0,radius:3}],yaw=.4,dt=1/60;
  const nx=Math.sin(yaw),nz=Math.cos(yaw);
  let horse={x:nx*4.04,z:nz*4.04,speed:0};
  for(let i=0;i<600;i++)horse=moveAtSpeed(horse.x,horse.z,yaw,horse.speed,21,5,dt,.9,boulder);
  assert.ok(Math.abs(Math.hypot(horse.x,horse.z)-3.9)<1e-6);
  assert.ok(Math.abs(horse.x*nz-horse.z*nx)<1e-8);
  assert.equal(horse.speed,0);
  assert.equal(circleBlocked(horse.x,horse.z,.9,boulder),false);

  const retreat=moveAtSpeed(horse.x,horse.z,yaw,horse.speed,-8.4,5,dt,.9,boulder);
  assert.ok(retreat.speed<0);
  assert.ok(Math.hypot(retreat.x,retreat.z)>3.9);
});
test('glancing input keeps the tangential component and can steer away freely', () => {
  const boulder=[{x:0,z:0,radius:3}],angle=Math.PI/12,dt=.01;
  const yaw=-angle;
  const glance=moveAtSpeed(0,3.9,yaw,21,21,5,dt,.9,boulder);
  assert.ok(Math.abs(glance.x/dt-21*Math.sin(angle))<1e-8);
  assert.equal(glance.z,3.9);
  assert.equal(circleBlocked(glance.x,glance.z,.9,boulder),false);

  const fromRest=moveAtSpeed(0,3.9,yaw,0,21,5,dt,.9,boulder);
  assert.ok(Math.abs(fromRest.speed-5*dt)<1e-8);
  assert.ok(fromRest.x>0);
  const away=moveCircle(glance.x,glance.z,.3,.35,.9,boulder);
  assert.ok(Math.abs(away.x-glance.x-.3)<1e-8&&Math.abs(away.z-glance.z-.35)<1e-8);
});
test('two contacting boulders block travel into their corner but allow a retreat', () => {
  const radius=.5,cornerZ=Math.sqrt(3);
  const boulders=[{x:-1,z:0,radius:1.5},{x:1,z:0,radius:1.5}];
  for(const obstacles of [boulders,[...boulders].reverse()]){
    let point={x:0,z:cornerZ+1};
    for(let i=0;i<200;i++)point=moveCircle(point.x,point.z,0,-.2,radius,obstacles);
    assert.ok(Math.hypot(point.x,point.z-cornerZ)<1e-6);
    assert.equal(circleBlocked(point.x,point.z,radius,obstacles),false);
    const retreat=moveCircle(point.x,point.z,0,1,radius,obstacles);
    assert.ok(Math.abs(retreat.z-point.z-1)<1e-8);
  }
});
test('a slope fallback cannot slide backwards relative to the requested movement', () => {
  const boulder=[{x:Math.SQRT2,z:Math.SQRT2,radius:1.1}];
  const dx=.06,dz=.12,canEnter=(_x:number,z:number)=>z<=0;
  let horse={x:0,z:0};
  for(let i=0;i<5;i++) {
    const moved=moveCircle(horse.x,horse.z,dx,dz,.9,boulder,canEnter);
    assert.ok((moved.x-horse.x)*dx+(moved.z-horse.z)*dz>=0,JSON.stringify({horse,moved}));
    horse=moved;
  }
  assert.deepEqual(horse,{x:0,z:0});
  assert.deepEqual(moveCircle(0,0,dx,dz,.9,[],canEnter),{x:dx,z:0});
});
