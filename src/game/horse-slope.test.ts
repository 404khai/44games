import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { gaitAt } from './gait';
import { hoofGrounder } from './horse-grounding';
import { groundHorse, hoofContactPoints, saddlePosition, supportHeight, terrainAngles } from './grounding';
import { createHorse } from './models';
import { MAX_RIDE_GRADE, moveAtSpeed, terrainGrade } from './rules';

const xs=[33.99296569824219,48.03961944580078,63.728031158447266];
const zs=[-99.5372314453125,-80.9278564453125,-63.728031158447266];
const heights=[
  [2.7299129962921143,7.857660293579102,42.363075256347656],
  [2.0642507076263428,2.6821370124816895,43.29179000854492],
  [2.166083812713623,5.430542945861816,45.12928009033203],
];
function terrainPatch(xs:number[],zs:number[],heights:number[][]) {
  const cell=(coords:number[],v:number)=>{
    const next=coords.findIndex(coord=>coord>v);
    return next<0?coords.length-2:Math.max(0,next-1);
  };
  return (x:number,z:number)=>{
    const i=cell(xs,x),j=cell(zs,z);
    const u=T.MathUtils.clamp((x-xs[i])/(xs[i+1]-xs[i]),0,1),v=T.MathUtils.clamp((z-zs[j])/(zs[j+1]-zs[j]),0,1);
    const a=heights[j][i],b=heights[j][i+1],c=heights[j+1][i],d=heights[j+1][i+1];
    return u+v<=1?a+u*(b-a)+v*(c-a):d+(1-u)*(c-d)+(1-v)*(b-d);
  };
}
const heightAt=terrainPatch(xs,zs,heights);

function traverse(sampleHeight=heightAt) {
  const horse=createHorse('outlaw'),contacts=hoofContactPoints(horse.group),position=new T.Vector3();
  let elapsed=0;
  return (x:number,z:number,yaw:number,pitch:number,roll:number,speed:number,phase:number,dt:number,pose=true)=>{
    elapsed+=dt;
    horse.group.rotation.set(pitch,yaw,roll,'YXZ');
    position.set(x,supportHeight(x,z,horse.group.quaternion,sampleHeight,horse.group.scale.x),z);
    horse.group.position.copy(position);
    horse.group.position.y+=Math.abs(Math.sin(elapsed*14))*speed*.005;
    horse.setGaitPhase!(phase);horse.update(elapsed,speed);
    const authored=horse.legs[0].rotation.x;
    if(pose)groundHorse(horse,position,contacts,sampleHeight,true);
    const saddleY=saddlePosition(horse.group,new T.Vector3()).y;
    return contacts.map(({mesh,points},i)=>{
      mesh.updateWorldMatrix(true,false);
      const sole=new T.Vector3(),tip=Math.min(...points.map(p=>p.z));
      let gap=Infinity,toe=Infinity;
      for(const p of points) {
        const v=p.clone().applyMatrix4(mesh.matrixWorld),free=v.y-sampleHeight(v.x,v.z);
        sole.add(v);gap=Math.min(gap,free);if(p.z<=tip+.04)toe=Math.min(toe,free);
      }
      const lift=Math.cos(phase*2*Math.PI+[0,Math.PI,Math.PI*1.5,Math.PI*.5][i]+.55);
      return {sole:sole.divideScalar(points.length),gap,toe,lift,loaded:speed<.75||lift<=.15,hip:horse.legs[i].rotation.x,authored,saddleY};
    });
  };
}
const drift=(a:T.Vector3,b:T.Vector3)=>Math.hypot(a.x-b.x,a.z-b.z);
const degrees=T.MathUtils.radToDeg;

test('slow stationary steering replants hooves under the new heading',()=>{
  const horse=createHorse('outlaw'),points=hoofContactPoints(horse.group),position=new T.Vector3();
  const foot=()=>points[0].mesh.getWorldPosition(new T.Vector3());
  const step=(yaw:number)=>{
    position.set(0,0,0);horse.group.position.copy(position);
    horse.group.rotation.set(0,yaw,0,'YXZ');horse.update(0,0);
    groundHorse(horse,position,points,()=>0,true);
    return foot();
  };
  const start=step(0);
  let end=start;
  for(let i=1;i<=40;i++)end=step(i*.02);
  assert.ok(drift(start,end)>.4,`Stationary turn left the hoof at its original anchor: ${drift(start,end)}m`);
});

test('a loaded hoof steps forward when its old anchor is beyond leg reach',()=>{
  const horse=createHorse('outlaw'),points=hoofContactPoints(horse.group),position=new T.Vector3();
  const step=(z:number)=>{
    position.set(0,0,z);horse.group.position.copy(position);horse.update(0,0);
    groundHorse(horse,position,points,()=>0,true);
  };
  step(0);
  for(let i=1;i<=6;i++)step(-i*.3);
  const soleY=Math.min(...points[0].points.map(p=>points[0].mesh.localToWorld(p.clone()).y));
  assert.ok(Math.abs(soleY-.005)<.001,`Unreachable anchor lifted the loaded hoof to ${soleY}m`);
});

test('a loaded gallop hoof stays locked at 30 FPS as well as 60 FPS',()=>{
  for(const fps of [60,30]) {
    const horse=createHorse('outlaw'),points=hoofContactPoints(horse.group),position=new T.Vector3(),speed=21;
    const step=(i:number)=>{
      position.set(0,0,-i*speed/fps);horse.group.position.copy(position);
      horse.setGaitPhase!(.33+i*gaitAt(speed).rate/fps);horse.update(i/fps,speed);
      groundHorse(horse,position,points,()=>0,true);
      return points[0].points.reduce((centre,p)=>centre.add(points[0].mesh.localToWorld(p.clone())),new T.Vector3()).divideScalar(points[0].points.length);
    };
    const start=step(0),end=step(1);
    assert.ok(drift(start,end)<.001,`At ${fps} FPS, the loaded hoof drifted ${drift(start,end)}m`);
  }
});

test('all four loaded soles reach the Redwater east bank at a standstill',t=>{
  const cases=[
    {x:67,z:-551,heightAt:terrainPatch([61.26353454589844,65.81314849853516,70.61991882324219],[-570.121337890625,-546.4160766601562],[[39.821044921875,41.31711959838867,47.54623794555664],[40.515079498291016,43.662601470947266,43.4024658203125]])},
    {x:84,z:-581,heightAt:terrainPatch([81.08118438720703,86.77655029296875],[-594.1815795898438,-570.121337890625],[[42.15609359741211,50.44677734375],[50.25010681152344,50.14319610595703]])},
  ];
  const gaps=cases.map(({x,z,heightAt})=>{
    const horse=createHorse('outlaw'),points=hoofContactPoints(horse.group),yaw=-1;
    const {pitch,roll}=terrainAngles(x,z,yaw,heightAt,.75);
    horse.group.rotation.set(pitch,yaw,roll,'YXZ');
    const position=new T.Vector3(x,supportHeight(x,z,horse.group.quaternion,heightAt,.75),z);
    horse.group.position.copy(position);horse.update(0,0);
    groundHorse(horse,position,points,heightAt,true);
    return points.map(({mesh,points})=>Math.min(...points.map(p=>{
      const v=mesh.localToWorld(p.clone());return v.y-heightAt(v.x,v.z);
    })));
  });
  t.diagnostic(JSON.stringify(gaps));
  assert.ok(gaps.flat().every(gap=>Math.abs(gap-.005)<.001),'A stationary loaded sole left the terrain');
});

test('trailing anchors do not jolt the saddle during straight-line acceleration',t=>{
  const horse=createHorse('outlaw'),points=hoofContactPoints(horse.group),position=new T.Vector3(),saddle=new T.Vector3();
  let z=0,phase=0,previousY=0,maxStep=0,maxSettle=0;
  const dt=.01;
  for(let i=0;i<450;i++){
    const speed=Math.min(21,i*dt*5);
    z-=speed*dt;phase+=gaitAt(speed).rate*dt;
    horse.setGaitPhase!(phase);horse.update(i*dt,speed);
    position.set(0,0,z);horse.group.position.copy(position);
    groundHorse(horse,position,points,()=>0,true);
    const y=saddlePosition(horse.group,saddle).y;
    if(i)maxStep=Math.max(maxStep,Math.abs(y-previousY));
    previousY=y;maxSettle=Math.max(maxSettle,-position.y);
  }
  t.diagnostic(JSON.stringify({maxStep,maxSettle}));
  assert.ok(maxStep<.05&&maxSettle<.55,'A trailing hoof dragged or jolted the saddle');
});

test('an unloading hoof keeps the reachable blended contact target',()=>{
  const root=new T.Group(),hip=new T.Group(),knee=new T.Group(),ankle=new T.Group();
  const sole=new T.Mesh(new T.BoxGeometry(.2,.1,.2));
  root.add(hip);hip.add(knee);knee.add(ankle);ankle.add(sole);
  hip.position.y=1.7;knee.position.y=-1;ankle.position.y=-1;
  const stance=[1],ground=hoofGrounder(root,[hip],[knee],[ankle],[sole],stance);
  ground(()=>0,1);
  root.position.set(0,0,-2.2);
  hip.rotation.set(0,0,0);knee.rotation.set(0,0,0);ankle.rotation.set(0,0,0);
  stance[0]=.5;ground(()=>0,1);
  const z=sole.getWorldPosition(new T.Vector3()).z;
  assert.ok(Math.abs(z+1.1)<.001,`Unloading snapped the sole to z=${z} instead of the reachable z=-1.1`);
});

test('a loaded hoof replants if its anchor needs more settle than this frame allows',()=>{
  const root=new T.Group(),hip=new T.Group(),knee=new T.Group(),ankle=new T.Group();
  const sole=new T.Mesh(new T.BoxGeometry(.2,.1,.2));
  root.add(hip);hip.add(knee);knee.add(ankle);ankle.add(sole);
  hip.position.y=1.8;knee.position.y=-1;ankle.position.y=-1;
  const ground=hoofGrounder(root,[hip],[knee],[ankle],[sole],[1]);
  ground(()=>0,1);
  root.position.set(0,0,-1.3);
  hip.rotation.set(0,0,0);knee.rotation.set(0,0,0);ankle.rotation.set(0,0,0);
  ground(()=>0,1,.01);
  const gap=sole.getWorldPosition(new T.Vector3()).y-.05;
  assert.ok(Math.abs(gap-.005)<.001,`Settling lag lifted a loaded sole to ${gap}m`);
});

test('loaded gallop hooves find ground within the moving settle budget',()=>{
  const horse=createHorse('outlaw'),contacts=hoofContactPoints(horse.group),position=new T.Vector3();
  const speed=21,dt=1/30,offsets=[0,.55,Math.PI+.4,Math.PI+.95];
  let maxGap=0;
  for(let i=0;i<=10;i++){
    const phase=.33+i*gaitAt(speed).rate*dt;
    horse.setGaitPhase!(phase);horse.update(i*dt,speed);
    position.set(0,0,-i*speed*dt);horse.group.position.copy(position);
    groundHorse(horse,position,contacts,()=>0,true);
    for(const [j,{mesh,points}] of contacts.entries()){
      if(Math.cos(phase*2*Math.PI+offsets[j]+.55)>.15)continue;
      maxGap=Math.max(maxGap,Math.min(...points.map(p=>mesh.localToWorld(p.clone()).y)));
    }
  }
  assert.ok(maxGap<.006,`Moving settle budget lifted a loaded gallop sole to ${maxGap}m`);
});

  // slope-samples.json rows 3727–3752: [ms from start, x, z, pitch°, roll°, m/s, gait cycles].
const samples=[
    [0,46.3996393439,-82.5512657153,-6.1510766929,-14.4263286024,0,0],
    [162.4,46.3996393439,-82.5512657153,-5.7724837356,-14.6304272268,0,0],
    [277.5,46.3996393439,-82.5512657153,-5.6874461638,-14.6762707933,0,0],
    [486.9,46.5040984776,-82.4922039731,-5.6421179525,-14.7007071316,1,0],
    [600.4,46.640793874,-82.4149156788,-5.635265035,-14.7044015243,1.569,.1044897959],
    [746.6,46.8982953445,-82.2693229964,-5.6320872376,-14.7061146678,2.2985,.229877551],
    [796.9,47.0095162049,-82.2064381384,-5.6316069186,-14.7063736067,2.553,.2905264894],
    [842.6,47.119176141,-82.144435835,-5.631314277,-14.706531369,2.7815,0.344417893],
    [892.2,47.222158304,-82.04154,-5.631098905,-14.706647476,3.027,0.403132715],
    [944.1,47.257076903,-81.892716841,-5.63094609,-14.706729858,3.288,0.467029808],
    [988.3,47.263190969,-81.824528247,-5.630857945,-14.706777377,1.596291737,0.536436364],
    [1033.8,47.318129131,-81.793465921,-4.997056021,-14.719317353,1.369791737,0.578232282],
    [1086.7,47.371453683,-81.76331594,-3.175117536,-14.738563784,1.104291737,0.63047718],
    [1138.5,47.376430497,-81.738761559,-1.886409639,-14.75066881,0.484511616,0.672273098],
    [1186,47.377742553,-81.728481016,-1.063260784,-14.758036202,0.200967501,0],
    [1235.1,47.377742553,-81.728442316,-0.483892555,-14.763221695,0,0],
    [1280.4,47.377742553,-81.728442316,-0.120058344,-14.766478104,0,0],
    [1328,47.377742553,-81.728442316,0.144678701,-14.768847568,0,0],
    [1372.5,47.377742553,-81.728442316,0.316850701,-14.770388552,0,0],
    [1413.7,47.377742553,-81.728442316,0.428845073,-14.77139093,0,0],
    [1460,47.377742553,-81.728442316,0.518467857,-14.772193077,0,0],
    [1499.1,47.377742553,-81.728442316,0.571655395,-14.772669119,0,0],
    [1542.6,47.377742553,-81.728442316,0.614639626,-14.773053838,0,0],
    [1590.8,47.377742553,-81.728442316,0.647502533,-14.77334797,0,0],
    [1631.8,47.377742553,-81.728442316,0.667074661,-14.773523145,0,0],
    [1691.1,47.377742553,-81.728442316,0.685763921,-14.773690419,0,0],
];

test('the recorded Redwater Canyon foreleg snap does not move the planted sole',t=>{
  const frame=traverse(),yaw=-2.08539,eased=({x,z,pitch,roll,dt}:{x:number;z:number;pitch:number;roll:number;dt:number})=>{
    const slope=terrainAngles(x,z,yaw,heightAt,.75),ease=1-Math.exp(-dt*8);
    return [T.MathUtils.lerp(T.MathUtils.degToRad(pitch),slope.pitch,ease),T.MathUtils.lerp(T.MathUtils.degToRad(roll),slope.roll,ease)];
  };
  const contacts=samples.slice(0,7).map(([ms,x,z,pitch,roll,speed,phase],i)=>{
    const dt=i===0?.01:Math.min(.2,(ms-samples[i-1][0])/1000);
    const [p,r]=eased({x,z,pitch,roll,dt});
    return frame(x,z,yaw,p,r,speed,phase,dt)[0];
  });
  const [before,after]=contacts.slice(-2);
  assert.ok(before.lift<=.15&&after.lift<=.15);
  const angle=degrees(Math.abs(after.hip-before.hip)),natural=degrees(Math.abs(after.authored-before.authored)),slide=drift(before.sole,after.sole);
  t.diagnostic(JSON.stringify({angle,natural,slide,beforeGap:before.gap,afterGap:after.gap}));
  assert.ok(angle<6&&slide<.001,'The recorded fully loaded foreleg snapped or slid');
  assert.ok(Math.abs(before.gap-.005)<.001&&Math.abs(after.gap-.005)<.001,'The planted sole left the terrain');
});

function windowMetrics(rows:{time:number;feet:ReturnType<ReturnType<typeof traverse>>}[]) {
  const metrics=Array.from({length:4},()=>({snap:0,drift:0,gap:0,toe:Infinity}));
  let saddleStep=0;
  for(const [i,row] of rows.entries()){
    if(i)saddleStep=Math.max(saddleStep,Math.abs(row.feet[0].saddleY-rows[i-1].feet[0].saddleY));
    row.feet.forEach((foot,k)=>{
      const result=metrics[k];
      if(!foot.loaded){if(foot.lift>=.65)result.toe=Math.min(result.toe,foot.toe);return;}
      result.gap=Math.max(result.gap,Math.abs(foot.gap-.005));
      for(let j=i-1;j>=0&&row.time-rows[j].time<=.060001;j--){
        const prior=rows[j].feet[k];
        if(!prior.loaded)break;
        if(row.time-rows[j].time<.039999)continue;
        result.snap=Math.max(result.snap,degrees(Math.abs(foot.hip-prior.hip)));
        result.drift=Math.max(result.drift,drift(foot.sole,prior.sole));
      }
    });
  }
  return {metrics,saddleStep};
}

test('the full recorded approach retains loaded contacts through the stop',t=>{
  const frame=traverse(),yaw=-2.08539;
  const rows=samples.map(([ms,x,z,pitch,roll,speed,phase],i)=>{
    const dt=i?Math.min(.2,(ms-samples[i-1][0])/1000):.01;
    const slope=terrainAngles(x,z,yaw,heightAt,.75),ease=1-Math.exp(-dt*8);
    return {time:ms/1000,feet:frame(x,z,yaw,T.MathUtils.lerp(T.MathUtils.degToRad(pitch),slope.pitch,ease),
      T.MathUtils.lerp(T.MathUtils.degToRad(roll),slope.roll,ease),speed,phase,dt)};
  });
  const result=windowMetrics(rows);
  t.diagnostic(JSON.stringify(result));
  assert.ok(result.metrics.every(m=>m.drift<.01&&m.gap<.001&&m.toe>=.004));
  assert.ok(result.metrics.slice(0,2).every(m=>m.snap<15)&&result.saddleStep<.19);
});

function movingApproach(x:number,z:number,yaw:number,sampleHeight:typeof heightAt,cruise:number,brake=false) {
  const frame=traverse(sampleHeight),dt=.01;
  let phase=0,speed=cruise,{pitch,roll}=terrainAngles(x,z,yaw,sampleHeight,.75);
  return Array.from({length:351},(_,i)=>{
    if(i){
      ({x,z,speed}=moveAtSpeed(x,z,yaw,speed,brake&&i>=40?0:cruise,5,dt,.9,[],
        (x,z)=>terrainGrade(x,z,sampleHeight)<=MAX_RIDE_GRADE));
      phase+=gaitAt(speed).rate*dt;
    }
    const slope=terrainAngles(x,z,yaw,sampleHeight,.75),ease=1-Math.exp(-dt*8);
    pitch=T.MathUtils.lerp(pitch,slope.pitch,ease);roll=T.MathUtils.lerp(roll,slope.roll,ease);
    return {time:i*dt,feet:frame(x,z,yaw,pitch,roll,speed,phase,dt)};
  });
}

test('the full grade-aware 6 km/h approach stops without a foreleg snap',t=>{
  const result=windowMetrics(movingApproach(46.6,-82.4,-2.09,heightAt,6/3.6));
  t.diagnostic(JSON.stringify(result));
  assert.ok(result.metrics.every(m=>m.drift<.01&&m.gap<.001&&m.toe>=.004));
  assert.ok(result.metrics.slice(0,2).every(m=>m.snap<15)&&result.saddleStep<.04);
});

test('a moving stop on the Redwater east bank retains 5 mm loaded sole clearance',t=>{
  const bank=terrainPatch([61.26353454589844,65.81314849853516,70.61991882324219],[-570.121337890625,-546.4160766601562],
    [[39.821044921875,41.31711959838867,47.54623794555664],[40.515079498291016,43.662601470947266,43.4024658203125]]);
  const result=windowMetrics(movingApproach(67-Math.sin(1)*.49,-551+Math.cos(1)*.49,-1,bank,1,true));
  t.diagnostic(JSON.stringify(result));
  assert.ok(result.metrics.every(m=>m.gap<.001));
});

test('at a steady 6 km/h the approach keeps stance locked while the swing toe clears the slope',t=>{
  const frame=traverse(),yaw=-2.09,dt=.01,speed=6/3.6,x0=46.6,z0=-82.4;
  let {pitch,roll}=terrainAngles(x0,z0,yaw,heightAt,.75);
  const history=Array.from({length:46},(_,i)=>{
    const time=dt*i,x=x0-Math.sin(yaw)*speed*time,z=z0-Math.cos(yaw)*speed*time;
    const slope=terrainAngles(x,z,yaw,heightAt,.75),ease=1-Math.exp(-dt*8);
    pitch=T.MathUtils.lerp(pitch,slope.pitch,ease);roll=T.MathUtils.lerp(roll,slope.roll,ease);
    return frame(x,z,yaw,pitch,roll,speed,time*gaitAt(speed).rate,dt);
  });
  let maxDrift=0,maxAngle=0,plantError=0,toe=Infinity,peak=0;
  for(let j=0;j<history.length;j++)for(let i=0;i<4;i++){
    const b=history[j][i];
    if(b.lift>=.65){toe=Math.min(toe,b.toe);peak=Math.max(peak,b.gap);}
    if(b.lift<=.15)plantError=Math.max(plantError,Math.abs(b.gap-.005));
    if(j<5||!history.slice(j-5,j+1).every(row=>row[i].lift<=.15))continue;
    const a=history[j-5][i];maxDrift=Math.max(maxDrift,drift(a.sole,b.sole));
    if(i<2)maxAngle=Math.max(maxAngle,degrees(Math.abs(b.hip-a.hip)));
  }
  t.diagnostic(JSON.stringify({maxDrift,maxAngle,plantError,toe,peak}));
  assert.ok(maxDrift<.001&&plantError<.001,'A planted hoof slid or lost its 5 mm clearance');
  assert.ok(maxAngle<13&&toe>=.004&&peak>.02,'The foreleg snapped or the swing failed to clear terrain');
});
