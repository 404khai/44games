import * as T from 'three';
import type { WorldId } from './types';
import { STANDING_PELVIS_HEIGHT, SEATED_PELVIS_HEIGHT, SEATED_HIP_ANGLE, SEATED_KNEE_ANGLE, SEATED_LEG_SPLAY } from './mount-fit';
import { surface, mesh, oval, block, pivot, line, loft, smoothLoft, fabric, hairBundle, batchRigid, batchFabric, heraldry, type Fabric } from './model-geometry';

export interface Rider { group: T.Group; legs: T.Group[]; arms: T.Group[]; cape: T.Mesh; weapon: T.Group; mountPose?: (progress: number, plantedFootWorld?: T.Vector3, side?: number) => void; poseMount?: (progress: number, mounting: boolean, side: number) => void; update: (time: number, speed: number, mounted: boolean, attack: number, aim: boolean, lance: boolean) => void; }

function shieldGeometry() {
  const outline=new T.Shape();outline.moveTo(-.34,.39);outline.quadraticCurveTo(0,.53,.34,.39);outline.lineTo(.3,-.12);outline.quadraticCurveTo(.23,-.38,0,-.53);outline.quadraticCurveTo(-.23,-.38,-.3,-.12);outline.closePath();
  return new T.ExtrudeGeometry(outline,{depth:.065,bevelEnabled:true,bevelThickness:.025,bevelSize:.025,bevelSegments:2,steps:1,curveSegments:12});
}

export function createRider(id: WorldId, enemy=false): Rider {
  const knight=id==='knight',group=new T.Group(),legs:T.Group[]=[],arms:T.Group[]=[],shins:T.Group[]=[],forearms:T.Group[]=[],fabrics:Fabric[]=[];
  group.name=knight?'Blue Order knight · articulated plate harness':'Desert outlaw · weathered riding duster';
  const steel=surface('#9ca7ab','steel',.85),bright=surface('#c2c9c6','steel',.88),darkSteel=surface('#505d64','steel',.8),gold=surface('#c0ab79','steel',.72),mail=surface('#545c62','mail',.72);
  const cloth=surface(enemy?'#764539':knight?'#263f63':'#504b3b','cloth'),clothLight=surface(knight?'#38557b':'#6a6048','cloth');
  const leather=surface('#382c22','leather'),wornLeather=surface('#675039','leather'),glove=surface(knight?'#514b40':'#665b43','leather'),skin=surface('#ac805a','leather');
  const pelvis=pivot(group,[0,STANDING_PELVIS_HEIGHT,0],'Pelvis · stand / saddle pivot'),body=pivot(pelvis,[0,.08,0],'Breathing chest');
  body.scale.set(.88,1,.92);
  mesh(body,smoothLoft([[0,-.04,0,.23,.16],[0,.07,0,.28,.18],[0,.28,0,.275,.175],[0,.51,0,.34,.205],[0,.63,.015,.33,.19],[0,.7,.02,.19,.13],[0,.73,.02,.1,.09]],24,20),knight?mail:cloth);
  oval(pelvis,knight?mail:cloth,[0,-.03,.02],[.29,.15,.2]);
  const head=pivot(body,[0,.86,0],'Head');head.scale.set(.86,.8,.86);
  mesh(body,new T.CylinderGeometry(.093,.1,.18,16),knight?mail:skin,[0,.78,0]);
  if(knight) {
    // Ridged breastplate, articulated fauld and a real close-helm silhouette.
    mesh(body,loft([[0,.12,-.025,.25,.17],[0,.23,-.02,.285,.205],[0,.4,-.035,.325,.225],[0,.57,-.015,.32,.205],[0,.65,.01,.22,.15]],24),steel);
    line(body,bright,[[0,.16,-.195],[0,.35,-.267],[0,.55,-.23],[0,.64,-.15]],.014);
    for(const s of [-1,1]) line(body,gold,[[s*.09,.65,-.15],[s*.22,.57,-.175],[s*.3,.51,-.17]],.012);
    for(let i=0;i<3;i++) {
      const plate=mesh(body,loft([[0,-.045,0,.29+i*.017,.205+i*.01],[0,.045,0,.28+i*.017,.195+i*.01]],24),steel,[0,.11-i*.075,-.01]);
      plate.rotation.x=.07;
      line(body,bright,[[-.23-i*.012,.1-i*.075,-.13],[0,.07-i*.075,-.225-i*.01],[.23+i*.012,.1-i*.075,-.13]],.009);
    }
    oval(body,steel,[0,.69,.01],[.18,.074,.17]);
    mesh(head,smoothLoft([[0,-.035,.015,.12,.135],[0,.02,.015,.18,.185],[0,.19,.02,.205,.2],[0,.33,.025,.18,.175],[0,.42,.035,.115,.12],[0,.46,.045,.005,.01]],24,18),steel);
    // The visor projects into a central beak, with twin black sight apertures.
    const visor=mesh(head,loft([[0,.015,-.075,.14,.145],[0,.075,-.08,.18,.18],[0,.16,-.075,.195,.18],[0,.215,-.045,.192,.175]],24),darkSteel);
    visor.scale.z=1.08;
    for(const s of [-1,1]) {
      const slit=block(head,surface('#151d22'),[s*.087,.218,-.2],[.142,.023,.04]);slit.rotation.y=-s*.25;
      line(head,bright,[[s*.173,.247,-.135],[s*.09,.267,-.196],[0,.267,-.226]],.012);
      oval(head,gold,[s*.2,.19,-.015],[.019,.027,.027]);
      for(let i=0;i<4;i++) oval(head,surface('#202c31'),[s*(.07+i*.025),.1-(i%2)*.03,-.242+i*.012],[.008,.008,.004]);
    }
    line(head,bright,[[0,.015,-.23],[0,.16,-.285],[0,.247,-.225]],.012);
    line(head,darkSteel,[[0,.3,-.13],[0,.43,-.07],[0,.47,.04],[0,.35,.19]],.025);
    const plumeBase=pivot(head,[0,.46,.065]);
    oval(plumeBase,darkSteel,[0,.015,0],[.09,.04,.09]);
    const plume=hairBundle(plumeBase,surface('#444d49','hair'),Array.from({length:12},(_,i)=>({points:[[(i-5.5)*.008,0,0],[(i-5.5)*.012,.2,.06],[(i-5.5)*.013,.35,.27],[(i-5.5)*.012,.17,.61]] as [number,number,number][],radius:.022})));fabrics.push(plume);
    // Fitted blue surcoat strip under the breastplate, visible below the fauld.
    for(const s of [-1,1]) {
      const tabard=fabric(pelvis,cloth,6,8,(u,v)=>[s*(.14+u*.13),-.13-v*.55,-.18-Math.sin(v*Math.PI)*.06], '#c9c4a5');fabrics.push(tabard);
    }
  } else {
    // Cheekbones, brow, nose, ears and an exposed eye line above the scarf.
    mesh(head,loft([[0,-.1,-.015,.085,.1],[0,-.055,-.025,.13,.13],[0,.065,0,.155,.14],[0,.2,.015,.15,.135],[0,.3,.02,.1,.1],[0,.34,.03,.01,.01]],24),skin);
    oval(head,skin,[0,.085,-.138],[.033,.065,.047]);
    for(const s of [-1,1]) {
      oval(head,skin,[s*.151,.075,0],[.027,.057,.035]);
      oval(head,surface('#33271d'),[s*.065,.142,-.129],[.045,.018,.014]);
      oval(head,surface('#181b16'),[s*.065,.146,-.141],[.012,.011,.005]);
      line(head,surface('#5e4731'),[[s*.025,.178,-.13],[s*.065,.19,-.126],[s*.107,.177,-.107]],.011);
    }
    // Folded bandanna wraps from the bridge of the nose to the back of the neck.
    const scarf=mesh(head,loft([[0,-.19,.01,.09,.1],[0,-.11,-.015,.16,.155],[0,-.025,-.02,.17,.175],[0,.065,-.015,.163,.16],[0,.095,.015,.145,.13]],24),surface('#928367','cloth'));
    scarf.rotation.x=.08;
    for(let i=0;i<4;i++) line(head,clothLight,[[-.12,-.11+i*.047,-.13],[-.02,-.13+i*.05,-.187],[.13,-.08+i*.043,-.13]],.008);
    const scarfTail=fabric(head,surface('#928367','cloth'),4,7,(u,v)=>[.12+u*.12+v*.12,-.06-v*.37,.11+v*.16]);fabrics.push(scarfTail);
    // Curled, asymmetric brim and a pinched crown, rather than a cylinder hat.
    const brimPos:number[]=[],brimUv:number[]=[],brimIndex:number[]=[],segments=64;
    for(let r=0;r<5;r++) for(let j=0;j<=segments;j++) {
      const a=j/segments*Math.PI*2,t=r/4,rx=.19+t*.27,rz=.17+t*.25;
      brimPos.push(Math.cos(a)*rx,.285+Math.pow(t,3)*(.05*Math.cos(a*2)+.02*Math.sin(a*3)),Math.sin(a)*rz-.015);
      brimUv.push(j/segments,t);
      if(r<4&&j<segments){const k=r*(segments+1)+j;brimIndex.push(k,k+1,k+segments+1,k+1,k+segments+2,k+segments+1);}
    }
    const brimGeo=new T.BufferGeometry();brimGeo.setAttribute('position',new T.Float32BufferAttribute(brimPos,3));brimGeo.setAttribute('uv',new T.Float32BufferAttribute(brimUv,2));brimGeo.setIndex(brimIndex);brimGeo.computeVertexNormals();
    const hatMat=surface('#786044','cloth');mesh(head,brimGeo,hatMat);
    const crown=loft([[0,.275,0,.205,.18],[0,.34,0,.205,.18],[0,.49,.015,.18,.15],[0,.555,.02,.14,.12],[0,.568,.02,.015,.018]],32);
    const cp=crown.attributes.position;
    for(let i=0;i<cp.count;i++){const y=cp.getY(i);if(y>.48)cp.setY(i,y-.045*Math.exp(-Math.pow(cp.getX(i)/.07,2)));}crown.computeVertexNormals();mesh(head,crown,hatMat);
    mesh(head,loft([[0,.3,0,.21,.184],[0,.347,0,.208,.183]],32),leather);
    block(head,gold,[-.21,.323,-.01],[.012,.04,.065]);
    line(head,leather,[[-.17,.26,.06],[-.19,-.04,.02],[-.11,-.19,-.03]],.009);

    // Layered coat front, lapels, leather belt and diagonal ammunition bandolier.
    for(const s of [-1,1]) {
      const lapel=fabric(body,wornLeather,5,6,(u,v)=>[s*(.035+u*.22+Math.sin(v*Math.PI)*.05),.63-v*.56,-.18-Math.sin(v*Math.PI)*.045+u*u*.06]);fabrics.push(lapel);
      line(body,clothLight,[[s*.07,.64,-.19],[s*.18,.44,-.235],[s*.06,.29,-.235]],.016);
      for(let j=0;j<4;j++) oval(body,gold,[s*.06,.17+j*.11,-.215],[.014,.014,.009]);
      const skirt=fabric(pelvis,cloth,7,9,(u,v)=>[s*(.1+u*.28+v*.1),-.03-v*.63,.12+v*.17+Math.sin(u*7)*.015]);fabrics.push(skirt);
      block(body,leather,[s*.3,.16,.02],[.09,.23,.16]);
      line(body,clothLight,[[s*.29,.26,-.065],[s*.3,.1,-.07]],.013);
    }
    for(let i=0;i<11;i++) {
      const t=i/10,x=-.3+t*.55,y=.62-t*.58;
      const cartridge=mesh(body,new T.CylinderGeometry(.018,.02,.115,8),gold,[x,y,-.222]);cartridge.rotation.z=-.65;
      oval(body,darkSteel,[x+.035,y+.042,-.222],[.021,.021,.021]);
    }
    line(body,leather,[[-.31,.69,-.105],[-.1,.41,-.24],[.27,.03,-.2],[.28,.06,.16],[-.29,.66,.14]],.043);
  }
  mesh(body,loft([[0,-.018,0,.292,.205],[0,.052,0,.292,.205]],24),leather);
  block(body,gold,[0,.018,-.211],[.105,.075,.022]);block(body,leather,[0,.018,-.226],[.066,.045,.012]);

  for(const s of [-1,1]) {
    const leg=pivot(pelvis,[s*.18,-.025,0],s<0?'Left thigh':'Right thigh');legs.push(leg);
    mesh(leg,smoothLoft([[0,-.47,0,.094,.106],[0,-.28,.01,.12,.14],[0,-.075,.01,.14,.16],[0,.025,.01,.12,.13]],18,10),knight?mail:cloth);
    const shin=pivot(leg,[0,-.45,0],'Articulated knee');shins.push(shin);
    mesh(shin,loft([[0,-.4,.025,.073,.085],[0,-.31,.015,.095,.105],[0,-.14,0,.11,.12],[0,.015,-.005,.105,.11]],18),knight?darkSteel:leather);
    if(knight) {
      mesh(leg,smoothLoft([[0,-.45,-.045,.1,.08],[0,-.27,-.055,.125,.105],[0,-.08,-.035,.135,.12]],18,8),steel);
      oval(shin,steel,[0,.025,-.07],[.113,.09,.09]);
      oval(shin,steel,[s*.095,.01,0],[.06,.075,.09]);
      mesh(shin,smoothLoft([[0,-.4,-.015,.075,.07],[0,-.23,-.035,.091,.085],[0,-.055,-.025,.097,.09]],16,8),steel);
      line(shin,bright,[[0,-.04,-.147],[0,-.21,-.142],[0,-.39,-.08]],.01);
      // Cuisse and greave straps remain visible around the back of each leg.
      for(const y of [-.12,-.34]) mesh(shin,new T.TorusGeometry(.103,.012,5,16),leather,[0,y,0]).rotation.x=Math.PI/2;
    } else {
      oval(leg,clothLight,[s*.01,-.3,-.015],[.13,.18,.14]);
      for(let i=0;i<3;i++) line(leg,wornLeather,[[-.09,-.3-i*.044,-.08],[0,-.325-i*.044,-.13],[.09,-.3-i*.044,-.08]],.008);
      mesh(shin,loft([[0,-.14,0,.116,.13],[0,-.07,0,.12,.13]],18),wornLeather);
      block(shin,gold,[s*.11,-.12,-.01],[.02,.04,.07]);
    }
    const boot=oval(shin,knight?darkSteel:leather,[0,-.425,-.085],[.098,.092,.19]);boot.rotation.x=.05;
    pivot(shin,[0,-.5,-.1],'Sole contact');
    if(knight) for(let i=0;i<4;i++) oval(shin,steel,[0,-.38-i*.012,-.03-i*.055],[.113-i*.008,.047,.065]);
    else {
      block(shin,leather,[0,-.49,.025],[.16,.06,.14]);
      line(shin,darkSteel,[[s*.1,-.4,.09],[s*.13,-.4,.16],[0,-.4,.19],[-s*.1,-.4,.09]],.014);
      mesh(shin,new T.TorusGeometry(.035,.009,5,8),gold,[0,-.4,.225]);
    }

    const arm=pivot(body,[s*.36,.59,.01],s<0?'Left upper arm':'Right upper arm');arms.push(arm);
    mesh(arm,smoothLoft([[0,-.34,0,.085,.09],[s*.015,-.19,.01,.112,.12],[s*.01,-.055,.005,.125,.13],[0,.035,0,.09,.095]],16,10),knight?mail:cloth);
    const forearm=pivot(arm,[0,-.3,0],'Elbow');forearms.push(forearm);
    mesh(forearm,smoothLoft([[0,-.3,0,.065,.075],[0,-.17,.005,.092,.095],[0,-.025,0,.093,.1]],16,8),knight?darkSteel:cloth);
    if(knight) {
      // Three overlapping pauldron lames; couters and fluted vambraces.
      for(let i=0;i<3;i++) {
        mesh(arm,loft([[0,-.055,0,.15-i*.012,.15-i*.012],[s*.008,.025,0,.158-i*.012,.16-i*.012],[0,.075,0,.095,.105]],18),steel,[s*(.025+i*.013),.015-i*.065,.01]);
        line(arm,i===0?gold:bright,[[s*.17,.06-i*.065,-.07],[0,.1-i*.065,-.14],[-s*.1,.025-i*.065,-.12]],.009);
      }
      oval(forearm,steel,[s*.02,.005,0],[.098,.075,.105]);
      mesh(forearm,loft([[0,-.3,-.015,.072,.08],[0,-.18,-.02,.09,.09],[0,-.04,-.02,.095,.09]],18),steel);
      for(const x of [-.045,0,.045]) line(forearm,bright,[[x,-.055,-.12],[x,-.24,-.112]],.006);
    } else {
      mesh(arm,smoothLoft([[0,-.15,0,.12,.13],[s*.015,-.04,.005,.136,.14],[0,.025,0,.09,.1]],16,7),clothLight);
      mesh(forearm,loft([[0,-.29,0,.087,.095],[0,-.13,0,.106,.117]],16),wornLeather);
      for(let i=0;i<3;i++) line(forearm,glove,[[-.09,-.13-i*.045,-.04],[0,-.15-i*.045,-.12],[.09,-.13-i*.045,-.04]],.009);
    }
    oval(forearm,knight?steel:glove,[0,-.34,-.005],[.069,.09,.066]);
    pivot(forearm,[0,-.34,-.005],s<0?'Left rein contact':'Right rein contact');
    oval(forearm,glove,[-s*.063,-.32,-.055],[.036,.065,.04]);
    for(let i=0;i<3;i++) line(forearm,knight?bright:leather,[[-.05,-.34-i*.025,-.067],[.045,-.34-i*.025,-.067]],.007);
  }

  // Adult leg proportions; independent shin scaling keeps the knee pivot and
  // sole contact coherent instead of stretching the entire rider or root.
  legs.forEach((leg,i)=>{
    leg.rotation.order='ZXY';
    for(const child of leg.children)if(child instanceof T.Mesh){child.position.y*=1.1;child.scale.y*=1.1;}
    shins[i].position.y=-.5;shins[i].scale.y=1.1;
  });

  // Shoulder-pinned cloth with a sculpted asymmetric, torn hem.
  const capeFabric=fabric(body,cloth,18,20,(u,v)=>{
    const x=(u-.5)*(knight?.76:.92)*(1+v*.32),rags=knight?Math.cos(u*Math.PI*8)*.024:Math.sin(u*47)*.065+Math.sin(u*83)*.035;
    return [x,.68-v*(knight?1.16:1.02)+rags*v*v,.19+Math.sin(v*Math.PI)*.08+v*.13+Math.cos(u*25)*.035*v];
  },knight?'#c3c3a6':undefined);fabrics.push(capeFabric);const cape=capeFabric.mesh;cape.name=knight?'Blue wool mantle':'Tattered desert poncho';
  if(!knight) {
    for(const s of [-1,1]) {
      const shoulder=fabric(body,cloth,7,8,(u,v)=>[s*(.1+u*.39),.68-v*(.27+u*.13),-.07-v*.12+u*.1]);fabrics.push(shoulder);
    }
  }
  if(knight) {
    const shield=pivot(forearms[0],[-.13,-.13,-.055],'Heater shield');shield.rotation.y=-.32;shield.rotation.z=-.13;shield.scale.setScalar(.9);
    mesh(shield,shieldGeometry(),gold,[0,0,-.08]);
    const face=mesh(shield,shieldGeometry(),cloth,[0,0,-.115]);face.scale.set(.92,.93,.45);
    const crest=heraldry(shield,surface('#c7c7ab','steel',.4),.88);crest.position.z=-.14;
    line(shield,gold,[[-.24,.3,-.147],[0,.38,-.147],[.24,.3,-.147],[.21,-.12,-.147],[0,-.4,-.147],[-.21,-.12,-.147],[-.24,.3,-.147]],.012);
    for(const s of [-1,1]) line(shield,gold,[[s*.24,.3,-.15],[s*.11,.09,-.15],[s*.16,-.25,-.15]],.011);
    line(shield,gold,[[-.29,.11,-.15],[-.12,.02,-.15],[.12,.02,-.15],[.29,.11,-.15]],.011);
    // Sword is sheathed while roaming; there is no permanent blade sticking through the reins.
    const sheath=pivot(pelvis,[-.33,-.03,.075],'Sword and scabbard');sheath.rotation.z=-.22;sheath.rotation.x=-.2;
    mesh(sheath,new T.CylinderGeometry(.038,.025,.91,10),leather,[0,-.41,0]);
    for(const y of [.02,-.8]) mesh(sheath,new T.CylinderGeometry(.042,.042,.075,10),gold,[0,y,0]);
    block(sheath,gold,[0,.07,0],[.27,.04,.06]);mesh(sheath,new T.CylinderGeometry(.029,.029,.17,10),leather,[0,.18,0]);oval(sheath,gold,[0,.29,0],[.05,.05,.045]);
  } else {
    const holster=pivot(pelvis,[.32,-.04,.04],'Long-gun saddle holster');holster.rotation.z=.16;holster.rotation.x=-.2;
    oval(holster,leather,[0,-.26,0],[.085,.32,.12]);
    block(holster,wornLeather,[0,.1,.015],[.06,.26,.11]);
    line(holster,clothLight,[[.06,-.45,-.07],[.08,-.1,-.08],[.05,.02,-.07]],.007);
    block(holster,gold,[.085,-.1,-.03],[.02,.05,.065]);
  }

  // Keep the legacy controls/API functional for callers; weapons are stowed at rest.
  const weapon=pivot(forearms[1],[0,-.34,-.04],'Hand-held weapon');
  if(knight) {
    block(weapon,bright,[0,.51,0],[.055,.96,.025]);
    mesh(weapon,new T.ConeGeometry(.04,.18,4),bright,[0,1.08,0]);
    block(weapon,gold,[0,.02,0],[.26,.04,.06]);mesh(weapon,new T.CylinderGeometry(.025,.025,.17,10),leather,[0,-.09,0]);
  } else {
    block(weapon,wornLeather,[0,0,.13],[.085,.1,.36]);
    oval(weapon,wornLeather,[0,-.04,.31],[.06,.11,.17]);
    block(weapon,darkSteel,[0,.015,-.12],[.1,.11,.25]);
    for(const s of [-1,1]) {const barrel=mesh(weapon,new T.CylinderGeometry(.027,.027,.65,12),darkSteel,[s*.03,.04,-.51]);barrel.rotation.x=Math.PI/2;}
    const trigger=mesh(weapon,new T.TorusGeometry(.043,.008,5,12,Math.PI*1.5),gold,[0,-.09,-.1]);trigger.rotation.y=Math.PI/2;
  }
  weapon.visible=false;
  const lanceRest=pivot(body,[.39,.19,.12],'Resting striped lance');lanceRest.rotation.z=-.27;lanceRest.rotation.x=.22;
  const shaftLength=3.7;
  for(let i=0;i<16;i++) mesh(lanceRest,new T.CylinderGeometry(.026-i*.0007,.027-i*.0007,shaftLength/16,10),i%2?clothLight:surface('#b4b6aa','cloth'),[0,.03+i*shaftLength/16,0]);
  mesh(lanceRest,new T.ConeGeometry(.032,.3,8),bright,[0,shaftLength+.06,0]);
  mesh(lanceRest,new T.ConeGeometry(.15,.22,16),steel,[0,.16,0]).rotation.x=Math.PI;
  const pennant=fabric(lanceRest,cloth,7,6,(u,v)=>[u*.37,3.13-v*.32-u*.12,0], '#d1c8a2');fabrics.push(pennant);
  lanceRest.visible=knight;
  batchRigid(group);const mergedCloth=batchFabric(group);const visibleCape=mergedCloth.get(cape)||cape;
  const mountPose=(progress: number,plantedFootWorld?: T.Vector3,side=-1)=>{
    const t=T.MathUtils.clamp(progress,0,1),reach=T.MathUtils.smoothstep(t,0,.23),swing=T.MathUtils.smoothstep(t,.43,.85),settle=T.MathUtils.smoothstep(t,.8,1);
    const near=side<0?0:1,far=1-near,sign=side<0?-1:1;
    pelvis.position.y=T.MathUtils.lerp(STANDING_PELVIS_HEIGHT,SEATED_PELVIS_HEIGHT,settle);
    body.rotation.x=-Math.sin(t*Math.PI)*.27;body.rotation.z=Math.sin(t*Math.PI)*.18*sign;
    arms.forEach((arm,i)=>{arm.rotation.x=.25+reach*.5;arm.rotation.z=(i?1:-1)*.12;forearms[i].rotation.x=1.12;});
    legs[near].rotation.set(T.MathUtils.lerp(reach*.95,SEATED_HIP_ANGLE,settle),0,sign*reach*SEATED_LEG_SPLAY);shins[near].rotation.x=T.MathUtils.lerp(-reach*.95,SEATED_KNEE_ANGLE,settle);
    legs[far].rotation.set(T.MathUtils.lerp(-.2,SEATED_HIP_ANGLE,swing),0,-sign*(.08+Math.sin(swing*Math.PI)*1.4+settle*(SEATED_LEG_SPLAY-.08)));shins[far].rotation.x=SEATED_KNEE_ANGLE*swing;
    legs.forEach((leg,i)=>leg.position.x=(i?1:-1)*T.MathUtils.lerp(.18,.2,settle));
    if(plantedFootWorld&&t>.18&&t<.87) {
      group.updateMatrixWorld(true);
      const target=pelvis.worldToLocal(plantedFootWorld.clone()).sub(legs[near].position);
      const a=.5,b=Math.hypot(.55,.1),distance=T.MathUtils.clamp(target.length(),.08,a+b-.001);
      const knee=-Math.acos(T.MathUtils.clamp((distance*distance-a*a-b*b)/(2*a*b),-1,1));
      const direction=Math.atan2(-target.z,Math.hypot(target.x,target.y));
      legs[near].rotation.z=Math.atan2(target.x,-target.y);
      legs[near].rotation.x=direction-Math.atan2(b*Math.sin(knee),a+b*Math.cos(knee));
      shins[near].rotation.x=knee-Math.atan2(.1,.55);
    }
  };
  return {group,legs,arms,cape:visibleCape,weapon,mountPose,poseMount(progress,mounting,side) { mountPose(mounting?progress:1-progress,undefined,side); },update(time,speed,mounted,attack,aim,lance) {
    const stride=Math.min(Math.abs(speed)/5,1),gallop=T.MathUtils.smoothstep(Math.abs(speed),11,22),cycle=time*(3+Math.abs(speed)*.06)*Math.PI*2;
    pelvis.position.y=mounted?SEATED_PELVIS_HEIGHT:STANDING_PELVIS_HEIGHT+Math.abs(Math.sin(cycle))*.022*stride;
    body.rotation.x=mounted?-.065-gallop*.13:Math.sin(cycle)*.012*stride;
    body.rotation.z=mounted?Math.sin(cycle)*.013*stride:Math.sin(cycle*.5)*.014*stride;
    head.rotation.y=Math.sin(time*.7)*.035*(1-stride);head.rotation.x=mounted?.04+gallop*.08:0;
    legs.forEach((leg,i)=>{
      const s=i?1:-1,phase=cycle+i*Math.PI;
      leg.rotation.z=mounted?s*SEATED_LEG_SPLAY:0;
      leg.rotation.x=mounted?SEATED_HIP_ANGLE+Math.sin(cycle)*.015*stride:Math.sin(phase)*.48*stride;
      shins[i].rotation.x=mounted?SEATED_KNEE_ANGLE:Math.max(0,-Math.sin(phase))*.65*stride;
      leg.position.x=s*(mounted?.2:.18);
    });
    arms.forEach((arm,i)=>{
      arm.rotation.z=(i?1:-1)*(mounted?.09:.06);
      arm.rotation.x=mounted?.22+gallop*.12:Math.sin(cycle+(i?0:Math.PI))*.23*stride;
      forearms[i].rotation.x=mounted?1.25: .13;
    });
    if(aim&&!knight){arms[1].rotation.x=1.1;forearms[1].rotation.x=.35;weapon.rotation.x=-Math.PI/2;}
    else weapon.rotation.x=knight?0:-.45;
    if(attack>0&&knight){arms[1].rotation.z=-Math.sin(attack*Math.PI)*1.4;arms[1].rotation.x=.8;forearms[1].rotation.x=.3;}
    weapon.visible=knight?attack>0&&!lance:aim||attack>0;
    lanceRest.visible=knight&&mounted;lanceRest.rotation.x=lance&&attack>0?-1.2:.22;
    fabrics.forEach((f,i)=>f.update(time+i*.21,.3+stride*.7+gallop*.9));
    // Historical callers may tilt the root during mounting; walking update resets it.
    group.rotation.x=0;
  }};
}
