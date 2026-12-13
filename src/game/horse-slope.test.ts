import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { gaitAt } from './gait';
import { groundHorse, hoofContactPoints, supportHeight, terrainAngles } from './grounding';
import { createHorse } from './models';

// Silverpine Wilds high-detail terrain vertices sampled from d83f5bc.
// Interpolate on the same two triangles per cell as the playable terrain.
const xs=[43.09611511230469,48.46773147583008,53.998477935791016];
const zs=[-90.13124084472656,-83.78685760498047,-77.56468963623047];
const heights=[
  [-1.5658422708511353,-1.4170010089874268,-1.5344046354293823],
  [-1.6489895582199097,-1.4746170043945312,-1.6027780771255493],
  [-1.7277286052703857,-1.5123522281646729,-1.6250447034835815],
];
function heightAt(x:number,z:number) {
  assert.ok(x>=xs[0]&&x<=xs[2]&&z>=zs[0]&&z<=zs[2],`Traverse left terrain fixture: ${x}, ${z}`);
  const i=x<xs[1]?0:1,j=z<zs[1]?0:1,u=(x-xs[i])/(xs[i+1]-xs[i]),v=(z-zs[j])/(zs[j+1]-zs[j]);
  const a=heights[j][i],b=heights[j][i+1],c=heights[j+1][i],d=heights[j+1][i+1];
  return u+v<=1?a+u*(b-a)+v*(c-a):d+(1-u)*(c-d)+(1-v)*(b-d);
}

test('6 km/h slope traverse keeps planted foreleg angles smooth without sacrificing swing clearance',t=>{
  const horse=createHorse('knight'),contacts=hoofContactPoints(horse.group),position=new T.Vector3();
  const x=46.6,z=-82.4,yaw=-2.09,speed=6/3.6,dt=.01,window=5,rate=gaitAt(speed).rate;
  const {rotation,scale}=horse.group;
  const initial=terrainAngles(x,z,yaw,heightAt,scale.x);
  rotation.set(initial.pitch,yaw,initial.roll,'YXZ');
  const stanceOffsets=[0,Math.PI,Math.PI*1.5,Math.PI*.5];
  const history:{stance:number;sole:T.Vector3;angles:T.Quaternion[]}[][]=[];
  let maxAngle=0,maxDrift=0,minSwing=Infinity,maxSwing=0,minToe=Infinity,minPlant=Infinity,maxPlant=0;
  for(let step=0;step<=350;step++) {
    const t=step*dt,phase=t*rate;
    position.x=x-Math.sin(yaw)*speed*t;position.z=z-Math.cos(yaw)*speed*t;
    const slope=terrainAngles(position.x,position.z,yaw,heightAt,scale.x),ease=1-Math.exp(-dt*8);
    rotation.set(T.MathUtils.lerp(rotation.x,slope.pitch,ease),yaw,T.MathUtils.lerp(rotation.z,slope.roll,ease),'YXZ');
    position.y=supportHeight(position.x,position.z,horse.group.quaternion,heightAt,scale.x);
    horse.group.position.copy(position);
    horse.group.position.y+=Math.abs(Math.sin((t+dt)*14))*speed*.005;
    horse.setGaitPhase!(phase);
    horse.update(t+dt,speed);
    groundHorse(horse,position,contacts,heightAt,true);

    const frame=contacts.map(({mesh,points},i)=>{
      mesh.updateWorldMatrix(true,false);
      const sole=new T.Vector3(),tip=Math.min(...points.map(p=>p.z));
      let clearance=Infinity,toeClearance=Infinity;
      for(const p of points) {
        const world=p.clone().applyMatrix4(mesh.matrixWorld);
        const free=world.y-heightAt(world.x,world.z);
        clearance=Math.min(clearance,free);
        if(p.z<=tip+.04)toeClearance=Math.min(toeClearance,free);
        sole.add(world);
      }
      const stance=Math.cos(phase*2*Math.PI+stanceOffsets[i]+.55);
      if(stance>=.65) {
        minSwing=Math.min(minSwing,clearance);maxSwing=Math.max(maxSwing,clearance);
        minToe=Math.min(minToe,toeClearance);
      }
      if(stance<=.15) {
        minPlant=Math.min(minPlant,clearance);maxPlant=Math.max(maxPlant,clearance);
      }
      return {stance,sole:sole.divideScalar(points.length),angles:[horse.legs[i].quaternion.clone(),horse.knees[i].quaternion.clone()]};
    });
    history.push(frame);
    if(step<window)continue;
    for(let i=0;i<frame.length;i++) {
      if(!history.slice(step-window,step+1).every(sample=>sample[i].stance<=.15))continue;
      const a=history[step-window][i],b=frame[i];
      maxDrift=Math.max(maxDrift,Math.hypot(a.sole.x-b.sole.x,a.sole.z-b.sole.z));
      if(i<2)for(let joint=0;joint<a.angles.length;joint++) {
        maxAngle=Math.max(maxAngle,T.MathUtils.radToDeg(a.angles[joint].angleTo(b.angles[joint])));
      }
    }
  }
  const metrics={maxAngle,maxDrift,minSwing,maxSwing,minToe,minPlant,maxPlant};
  t.diagnostic(JSON.stringify(metrics));
  assert.ok(maxAngle<12,'Planted foreleg rotated more than 12° in 50 ms');
  assert.ok(minSwing>=.008&&minToe>=.010&&maxSwing>=.035,'Swing hooves skimmed the terrain or failed to lift');
  assert.ok(minPlant>=.004&&maxPlant<=.007&&maxDrift<=.147,'Planted hooves lost contact or drifted beyond the baseline');
});
