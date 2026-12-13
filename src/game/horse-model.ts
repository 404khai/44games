import * as T from 'three';
import type { WorldId } from './types';
import { HORSE_MODEL_SCALE } from './mount-fit';
import { surface, mesh, oval, block, pivot, line, loft, smoothLoft, mountedHandTarget, rein, fabric, hairBundle, batchRigid, batchFabric, heraldry, type Fabric } from './model-geometry';

export interface Horse { group: T.Group; legs: T.Group[]; knees: T.Group[]; neck: T.Group; tail: T.Group; mane: T.Mesh[]; stirrups?: T.Vector3[]; setGaitPhase?: (cycles: number) => void; setReinsHeld?: (held: boolean) => void; update: (time: number, speed: number) => void; }

export function createHorse(id: WorldId, enemy = false): Horse {
  const knight = id === 'knight', group = new T.Group(), legs: T.Group[] = [], knees: T.Group[] = [], fetlocks: T.Group[] = [], mane: T.Mesh[] = [], cloth: Fabric[] = [];
  group.name = knight ? 'Borderlands destrier · blue and silver barding' : 'Chestnut mustang · desert tack';
  const coat = surface(enemy ? '#42362f' : knight ? '#38342f' : '#74503a', 'coat');
  const warm = coat, darkCoat = surface(knight ? '#272724' : '#392f28', 'coat');
  const hair = surface(knight ? '#b4ab8c' : '#251a16', 'hair'), darkHair = surface('#241f1b', 'hair');
  const hoof = surface('#302a23', 'leather'), leather = surface('#36251b', 'leather'), edgeLeather = surface('#775335', 'leather');
  const metal = surface('#b3b9b6', 'steel', .82), brass = surface('#b39a62', 'steel', .7), blue = surface(enemy ? '#694238' : '#243f63', 'cloth'), mail = surface('#62686c', 'mail', .75);

  // A single smooth barrel includes the scapula, withers, ribcage and croup.
  // No separately intersecting shoulder/haunch spheres or spherical joints.
  const body = mesh(group, smoothLoft([[0,-1.61,0,.015,.04],[0,-1.4,0,.35,.44],[0,-1.08,-.015,.56,.65],[0,-.55,.025,.59,.66],[0,.1,.03,.565,.64],[0,.68,-.035,.61,.68],[0,1.22,-.02,.49,.59],[0,1.56,.02,.025,.045]], 28,40), coat, [0,1.97,0]); body.rotation.x = Math.PI / 2;
  const neck = pivot(group, [0,2.12,-1.12], 'Flexible neck and head');neck.scale.set(.93,.76,1.05);
  mesh(neck, smoothLoft([[0,-.39,.19,.36,.43],[0,-.12,.09,.4,.5],[0,.23,-.03,.38,.48],[0,.62,-.19,.32,.42],[0,.98,-.36,.255,.33],[0,1.28,-.5,.205,.25],[0,1.51,-.57,.17,.19],[0,1.59,-.57,.07,.1]],28,28),coat);
  mesh(neck, smoothLoft([[0,.64,-1.3,.035,.065],[0,.73,-1.35,.17,.16],[0,.88,-1.24,.19,.27],[0,1.08,-1.04,.19,.34],[0,1.31,-.78,.225,.3],[0,1.51,-.66,.205,.24],[0,1.64,-.6,.13,.15],[0,1.68,-.57,.01,.015]],28,28),coat);
  oval(neck, surface('#4b4036','coat'), [0,.77,-1.36], [.185,.13,.215]);
  oval(neck, darkCoat, [0,.7,-1.22], [.18,.045,.24]);
  line(neck, leather, [[-.19,.72,-1.43],[0,.69,-1.53],[.19,.72,-1.43]], .012);
  for (const s of [-1, 1]) {
    // Pointed ears with a darker inset, alert eyes, lids and recessed nostrils.
    const ear = pivot(neck,[s*.16,1.55,-.51]); ear.rotation.z = -s*.15; ear.rotation.x = -.14;ear.scale.set(.7,.7,.8);
    mesh(ear, loft([[0,0,0,.1,.1],[0,.16,.015,.105,.065],[0,.38,-.015,.035,.035],[0,.46,-.035,.003,.005]], 12), coat);
    oval(ear, darkCoat, [0,.2,-.055], [.047,.16,.012]);
    oval(neck, darkCoat,[s*.215,1.32,-.91],[.027,.044,.061]);
    oval(neck, surface('#15100c'), [s*.239,1.33,-.934],[.012,.025,.032]);
    oval(neck, surface('#b1b4a1'),[s*.248,1.344,-.945],[.003,.005,.006]);
    oval(neck, surface('#201b17'),[s*.18,.84,-1.42],[.015,.045,.065]).rotation.x = -.35;
    line(neck, leather, [[s*.19,1.58,-.56],[s*.27,1.38,-.75],[s*.27,1.06,-1.14],[s*.215,.78,-1.32]], .025);
    const bit = mesh(neck, new T.TorusGeometry(.082,.014,6,16),metal,[s*.25,.8,-1.19]); bit.rotation.y = Math.PI/2;
    for (const z of [-.83,-.1,.7]) block(group, brass, [s*.62,2.4,z],[.028,.07,.065]);
  }
  group.updateMatrixWorld(true);
  const reins=[-1,1].map(side=>{
    const bit=new T.Vector3(side*.25,.8,-1.19),a=neck.localToWorld(bit.clone()),rest=new T.Vector3(side*.32,2.72,.04);
    const strap=rein(group,leather,[[a.x,a.y,a.z],[side*.5,a.y-.14,-1.75],[side*.68,2.58,-.8],[rest.x,rest.y,rest.z]]);
    return {side,bit,rest,strap};
  });
  line(neck,leather,[[-.2,.88,-1.48],[0,.9,-1.53],[.2,.88,-1.48]],.034);
  line(neck,edgeLeather,[[-.2,.92,-1.47],[0,.94,-1.51],[.2,.92,-1.47]],.009);
  // A narrow blaze gives the outlaw horse the chestnut reference's recognizable face.
  if (!knight) {
    line(neck,surface('#ba9f7a','hair'),[[0,1.43,-1.04],[0,1.26,-1.12],[.015,1.09,-1.36],[.02,.94,-1.49]],.025);
  }

  const locks=Array.from({length:23},(_,i)=>{
    const t=i/22,y=1.56-t*1.4,z=-.39+t*.65;
    return {points:[[0,y,z],[.09,y-.04,z+.06],[.2,y-.14-t*.1,z+.1],[.21+Math.sin(i)*.025,y-.27-t*.12,z+.15]] as [number,number,number][],radius:.04};
  });
  for(let i=0;i<5;i++)locks.push({points:[[(i-2)*.035,1.65,-.64],[(i-2)*.04,1.59,-.78],[(i-2)*.045,1.42,-.92],[(i-2)*.03,1.27,-.99]],radius:.03});
  const maneBundle=hairBundle(neck,darkHair,locks);cloth.push(maneBundle);mane.push(maneBundle.mesh);

  for(let i=0;i<4;i++) {
    const front=i<2, s=i%2?1:-1;
    const leg=pivot(group,[s*.41,2.03,front?-1.02:1.08],front?'Foreleg shoulder':'Hindleg hip'); legs.push(leg);
    mesh(leg,smoothLoft([[0,-.9,front?0:-.18,.084,.095],[0,-.64,front?-.04:-.17,.105,.125],[0,-.32,front?.02:-.025,.16,.2],[0,-.04,.04,.22,.3],[0,.28,.035,.17,.26],[0,.39,.025,.04,.12]],16,18),coat);
    const knee=pivot(leg,[0,-.87,front?0:-.18],'Knee / hock'); knees.push(knee);
    mesh(knee,smoothLoft([[0,-.75,front?.025:.15,.073,.08],[0,-.61,front?.02:.12,.065,.07],[0,-.22,front?0:.04,.07,.077],[0,-.025,0,.103,.11],[0,.1,.015,.08,.09]],12,12),darkCoat);
    line(knee,warm,[[s*.06,-.13,-.04],[s*.06,-.4,.015],[s*.06,-.64,front?.02:.12]],.017);
    const fetlock=pivot(knee,[0,-.71,front?.025:.15],'Pastern'); fetlocks.push(fetlock);
    oval(fetlock,darkCoat,[0,-.025,.015],[.089,.105,.102]);
    mesh(fetlock,loft([[0,-.43,-.075,.13,.2],[0,-.39,-.08,.145,.205],[0,-.25,-.06,.13,.16],[0,-.19,-.025,.09,.1]],16,true),hoof).name='Closed hoof capsule';
    mesh(fetlock,loft([[0,-.21,-.02,.09,.1],[0,-.1,0,.085,.09],[0,.04,.02,.09,.105]],12),i===3?surface('#b3a18a','hair'):darkCoat);
    line(fetlock,metal,[[-.12,-.423,-.13],[0,-.43,-.255],[.12,-.423,-.13]],.012);
  }
  const tail=pivot(group,[0,2.26,knight?1.47:1.36],'Tail dock');
  oval(tail,hair,[0,-.045,.12],[.13,.15,.22]).rotation.x=.5;
  const tailHair=hairBundle(tail,hair,Array.from({length:15},(_,i)=>{
    const a=i/15*Math.PI*2,x=Math.cos(a)*.07,z=Math.sin(a)*.06;
    return {points:[[x,0,.08+z],[x*1.6,-.35,.32+z],[x*1.7,-.82,.49+z],[x*.8+Math.sin(i)*.025,-1.38-(i%3)*.055,.65+z]] as [number,number,number][],radius:i===0?.11:.038};
  }));cloth.push(tailHair);

  // Thick quilted pad, shaped leather seat, pommel and cantle.
  oval(group,knight?blue:surface('#6e5841','cloth'),[0,2.57,.08],[.66,.13,.79]);
  oval(group,leather,[0,2.66,.08],[.5,.13,.56]);
  oval(group,edgeLeather,[0,2.78,.49],[.48,.19,.13]).rotation.x=-.25;
  oval(group,leather,[0,2.75,-.43],[.35,.19,.12]);
  if(!knight) {
    mesh(group,new T.CylinderGeometry(.045,.07,.18,12),edgeLeather,[0,2.91,-.42]);
    oval(group,edgeLeather,[0,3.01,-.42],[.11,.038,.085]);
  }
  for(const s of [-1,1]) {
    line(group,leather,[[s*.54,2.64,-.22],[s*.72,2.3,-.23],[s*.79,1.97,-.23]],.026);
    const stirrup=mesh(group,new T.TorusGeometry(.135,.021,6,14),metal,[s*.79,1.97,-.23]); stirrup.rotation.y=Math.PI/2;
    block(group,metal,[s*.79,1.835,-.23],[.09,.035,.27]);
    line(group,leather,[[s*.57,2.54,-.6],[s*.63,1.85,-.62],[0,1.29,-.6],[-s*.63,1.85,-.62]],.045);
  }
  if(knight) {
    // Short, curved quarter cloths follow the shoulder and haunch rather than
    // enclosing the horse in square panels. The saddle opening clears both legs.
    for(const s of [-1,1]) for(const section of [0,1]) {
      const panel=fabric(group,blue,18,13,(u,v)=>{
        const z=section===0?-1.43+u*.87:.2+u*1.2;
        const curve=Math.sin(u*Math.PI),edge=section===0?u:1-u;
        return [s*(.71*Math.sqrt(1-v*v*.3)+.025*Math.sin(v*Math.PI)+Math.sin(u*Math.PI*6)*.012*v),2.52-v*(.72+curve*.26)+edge*.08,z+v*.035];
      },'#c7c5a0'); cloth.push(panel);
      const crest=heraldry(group,surface('#bfc1b1','steel',.25),.52); crest.position.set(s*.777,2.02,section===0?-1:.87); crest.rotation.y=s*Math.PI/2;
    }
    const rump=fabric(group,blue,20,12,(u,v)=>{
      const a=(u-.5)*Math.PI,x=Math.sin(a)*(.71+v*.1),notch=Math.exp(-Math.pow(x/.17,2))*.49*(1-v);
      return [x,2.59-v*.95-notch,.98+Math.cos(a)*(.54+v*.08)];
    },'#c7c5a0');cloth.push(rump);
    // Segmented chamfron, neck crinet, mail chest and sculpted peytral.
    const chamfron=oval(neck,metal,[0,1.25,-1.105],[.21,.32,.11]); chamfron.rotation.x=.6;
    line(neck,brass,[[0,1.55,-.91],[0,1.33,-1.14],[0,1.08,-1.3]],.018);
    for(let i=0;i<5;i++) {
      const plate=mesh(neck,loft([[0,-.13,0,.33+i*.018,.25],[0,.07,0,.31+i*.018,.23]],20),metal,[0,1.19-i*.205,-.27+i*.07]); plate.rotation.x=-.25;
      line(neck,brass,[[-.23,1.2-i*.205,-.4+i*.07],[0,1.27-i*.205,-.5+i*.07],[.23,1.2-i*.205,-.4+i*.07]],.011);
    }
    mesh(group,smoothLoft([[0,1.5,-1.12,.23,.16],[0,1.65,-1.18,.44,.22],[0,1.97,-1.19,.54,.235],[0,2.27,-1.12,.46,.2],[0,2.49,-1.05,.24,.18]],24,16),mail);
    mesh(group,loft([[0,1.66,-1.32,.34,.08],[0,1.79,-1.36,.49,.09],[0,1.97,-1.35,.5,.09],[0,2.1,-1.32,.42,.08]],24),metal);
    for(const s of [-1,1]) line(group,brass,[[0,1.55,-1.4],[s*.43,1.65,-1.4],[s*.56,1.91,-1.3]],.019);
  } else {
    for(const s of [-1,1]) {
      oval(group,leather,[s*.66,2.18,1.01],[.25,.36,.36]);
      oval(group,edgeLeather,[s*.68,2.42,1.01],[.27,.13,.38]);
      line(group,edgeLeather,[[s*.89,2.38,.79],[s*.91,2.06,.8],[s*.84,1.96,.83]],.019);
      block(group,brass,[s*.91,2.14,.86],[.035,.09,.1]);
      for(let j=0;j<4;j++) line(group,edgeLeather,[[s*.55,2.54,.65+j*.12],[s*.8,2.39,.65+j*.12]],.015);
    }
    const roll=mesh(group,new T.CylinderGeometry(.21,.21,1.15,20),surface('#756e50','cloth'),[0,2.66,1.04]);roll.rotation.z=Math.PI/2;
    for(const s of [-1,1]) { const strap=mesh(group,new T.TorusGeometry(.217,.025,6,16),leather,[s*.36,2.66,1.04]);strap.rotation.y=Math.PI/2; }
    line(group,edgeLeather,[[-.57,2.47,-.73],[0,1.88,-1.4],[.57,2.47,-.73]],.057);
  }
  batchRigid(group);
  const mergedHair=batchFabric(group);const visibleMane=[...new Set(mane.map(m=>mergedHair.get(m)||m))];
  group.scale.setScalar(HORSE_MODEL_SCALE);
  let previousTime: number | undefined, externalPhase: number | undefined, cycle=0,reinsHeld=false;
  const stirrups=[new T.Vector3(-.79,1.85,-.23),new T.Vector3(.79,1.85,-.23)].map(p=>p.multiplyScalar(HORSE_MODEL_SCALE));
  return {group,legs,knees,neck,tail,mane:visibleMane,stirrups,setReinsHeld(held){reinsHeld=held;},setGaitPhase(cycles) { if(Number.isFinite(cycles))externalPhase=cycles*Math.PI*2; },update(time,speed) {
    const stride=Math.min(Math.abs(speed)/5,1), trot=T.MathUtils.smoothstep(Math.abs(speed),4,7),gallop=T.MathUtils.smoothstep(Math.abs(speed),11,19);
    const rate=T.MathUtils.lerp(1.15+Math.abs(speed)*.07,2+Math.abs(speed)*.035,trot);
    cycle=externalPhase??cycle+Math.max(0,Math.min(time-(previousTime??time),.1))*rate*Math.PI*2;previousTime=time;externalPhase=undefined;
    const direction=speed<0?-1:1;
    legs.forEach((leg,i)=>{
      const walkPhase=[0,Math.PI,Math.PI*1.5,Math.PI*.5][i], trotPhase=[0,Math.PI,Math.PI,0][i],runPhase=[0,.55,Math.PI+.4,Math.PI+.95][i];
      const phase=cycle+T.MathUtils.lerp(T.MathUtils.lerp(walkPhase,trotPhase,trot),runPhase,gallop), swing=Math.sin(phase);
      leg.rotation.x=swing*(.43+gallop*.35)*stride*direction;
      knees[i].rotation.x=(i<2?1:-1)*Math.max(0,Math.cos(phase+.55))*(.75+gallop*.45)*stride;
      fetlocks[i].rotation.x=-Math.sin(phase+.5)*stride*.18;
    });
    neck.rotation.x=Math.sin(cycle*2)*(.018+gallop*.027)*stride+Math.sin(time*.7)*.009;
    neck.rotation.y=Math.sin(time*.63)*.018*(1-stride);
    neck.updateMatrix();
    reins.forEach(({side,bit,rest,strap})=>strap.update(bit.clone().applyMatrix4(neck.matrix),reinsHeld?mountedHandTarget(side,time,speed).divideScalar(HORSE_MODEL_SCALE):rest));
    tail.rotation.z=Math.sin(time*2.2)*(.06+stride*.05);tail.rotation.x=-stride*.18;
    cloth.forEach((f,i)=>f.update(time+i*.17,.35+stride*1.3));
  }};
}
