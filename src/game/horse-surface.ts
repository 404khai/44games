import * as T from 'three';
import { MarchingCubes } from 'three/addons/objects/MarchingCubes.js';

let template:T.BufferGeometry|undefined;

// Smooth-union sculpt, generated once and cached. The barrel, withers, neck,
// jaw and upper-leg muscles share a single surface instead of intersecting
// independent ellipsoids. Only six skin matrices animate after construction.
function horseGeometry() {
  if(template)return template.clone();
  const resolution=48,extractor=new MarchingCubes(resolution,new T.MeshBasicMaterial(),false,false,24000);
  extractor.isolation=0;
  const half=new T.Vector3(.86,1.23,2.35),center=new T.Vector3(0,2.37,-.55);
  const shapes=[
    [0,1.96,0,.565,.65,1.43,0],
    [0,2.015,-.96,.54,.61,.58,0],
    [0,2.0,1.0,.56,.62,.58,0],
    [0,2.39,-.73,.31,.24,.48,0],
    [0,2.32,-1.18,.34,.57,.38,-.45],
    [0,2.8,-1.5,.26,.61,.28,-.5],
    [0,3.23,-1.72,.19,.19,.21,0],
    [0,2.99,-2.1,.2,.43,.2,.87],
    [0,2.95,-1.88,.205,.24,.26,.2],
    [0,2.7,-2.51,.168,.11,.22,.05],
    ...[-1,1].flatMap(s=>[ [s*.41,1.86,-1.02,.195,.41,.25,0],[s*.41,1.9,1.08,.195,.4,.27,0] ])
  ].map(([x,y,z,rx,ry,rz,angle])=>({x,y,z,rx,ry,rz,c:Math.cos(angle),s:Math.sin(angle),radius:Math.min(rx,ry,rz)}));
  for(let z=0;z<resolution;z++)for(let y=0;y<resolution;y++)for(let x=0;x<resolution;x++) {
    const px=(x/resolution*2-1)*half.x+center.x,py=(y/resolution*2-1)*half.y+center.y,pz=(z/resolution*2-1)*half.z+center.z;
    let distance=100;
    for(const q of shapes) {
      const dx=px-q.x,dy=py-q.y,dz=pz-q.z;
      const localY=dy*q.c+dz*q.s,localZ=-dy*q.s+dz*q.c;
      const d=(Math.hypot(dx/q.rx,localY/q.ry,localZ/q.rz)-1)*q.radius;
      const h=Math.max(.115-Math.abs(distance-d),0)/.115;
      distance=Math.min(distance,d)-h*h*.115*.25;
    }
    extractor.field[z*resolution*resolution+y*resolution+x]=-distance;
  }
  extractor.update();
  const g=new T.BufferGeometry(),count=extractor.count;
  g.setAttribute('position',new T.Float32BufferAttribute((extractor.geometry.attributes.position.array as Float32Array).slice(0,count*3),3));
  g.setAttribute('normal',new T.Float32BufferAttribute((extractor.geometry.attributes.normal.array as Float32Array).slice(0,count*3),3));
  g.scale(half.x,half.y,half.z);g.translate(center.x,center.y,center.z);
  const p=g.attributes.position,uv:number[]=[],colors:number[]=[],skinIndex:number[]=[],skinWeight:number[]=[];
  for(let i=0;i<p.count;i++) {
    const x=p.getX(i),y=p.getY(i),z=p.getZ(i);
    uv.push(Math.atan2(x,z)/Math.PI+.5,(y-1.1)*.8);
    const shade=.81+.17*T.MathUtils.smoothstep(2.7-y,.1,1.2)+.025*Math.sin(z*8+x*13)*Math.sin(y*11-z*5);
    colors.push(shade,shade*.98,shade*.94);
    let bone=0,weight=0;
    const neck=T.MathUtils.smoothstep(-z,1.02,1.7)*T.MathUtils.smoothstep(y,2.08,2.85);
    if(neck>0){bone=1;weight=neck;}
    if(y<2.2&&Math.abs(x)>.24)for(let leg=0;leg<4;leg++) {
      const side=leg%2?1:-1,lz=leg<2?-1.02:1.08;
      const w=(1-T.MathUtils.smoothstep(y,1.7,2.2))*(1-T.MathUtils.smoothstep(Math.abs(z-lz),.15,.48))*T.MathUtils.smoothstep(x*side,.23,.4);
      if(w>weight){bone=leg+2;weight=w;}
    }
    skinIndex.push(0,bone,0,0);skinWeight.push(1-weight,weight,0,0);
  }
  g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setAttribute('skinIndex',new T.Uint16BufferAttribute(skinIndex,4));g.setAttribute('skinWeight',new T.Float32BufferAttribute(skinWeight,4));
  g.setAttribute('color',new T.Float32BufferAttribute(colors,3));
  g.computeBoundingSphere();g.computeBoundingBox();
  extractor.geometry.dispose();(extractor.material as T.Material).dispose();template=g;return g.clone();
}

export function horseSurface(root:T.Group,neck:T.Group,legs:T.Group[],material:T.Material) {
  const rest=new T.Bone();rest.name='Body skin rest';root.add(rest);
  const joints=[rest,...[neck,...legs].map((parent,i)=>{const b=new T.Bone();b.name=i===0?'Neck skin joint':`Leg skin joint ${i}`;parent.add(b);return b;})];
  const body=new T.SkinnedMesh(horseGeometry(),material);body.name='Continuous horse skin';body.castShadow=body.receiveShadow=true;
  root.add(body);root.updateMatrixWorld(true);body.bind(new T.Skeleton(joints));
  // A small fixed animation margin avoids CPU skinned-bound recomputation.
  body.boundingSphere=new T.Sphere(new T.Vector3(0,2.2,-.5),3.5);
  return body;
}
