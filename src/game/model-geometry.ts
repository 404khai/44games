import * as T from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { SADDLE_ROOT_HEIGHT, SEATED_PELVIS_HEIGHT } from './mount-fit';

type V3 = [number, number, number];
type Surface = 'plain' | 'cloth' | 'leather' | 'steel' | 'mail' | 'hair' | 'coat' | 'skin';
let modelDetail = 1;
export function withModelDetail<T>(scale: number, build: () => T): T {
  const previous = modelDetail;
  modelDetail = scale;
  try { return build(); } finally { modelDetail = previous; }
}
const materials = new Map<string, T.MeshStandardMaterial>();
const details = new Map<Surface, T.DataTexture>();
const wearMaps = new Map<Surface, { color: T.DataTexture; roughness: T.DataTexture }>();
function wearMap(type: Surface) {
  if(wearMaps.has(type))return wearMaps.get(type)!;
  const size=256,color=new Uint8Array(size*size*4),rough=new Uint8Array(size*size*4);
  const noise=(x:number,y:number)=>{const n=Math.sin(x*127.1+y*311.7)*43758.5453;return n-Math.floor(n);};
  for(let y=0;y<size;y++)for(let x=0;x<size;x++) {
    const u=x/size*Math.PI*2,v=y/size*Math.PI*2,n=noise(x,y);
    const broad=(Math.sin(u*3+Math.sin(v*2))*.5+Math.cos(v*5-u)*.25+Math.sin(u*11+v*7)*.12)*.5+.5;
    let value=.83+broad*.15,roughness=.8+n*.13;
    if(type==='steel') {
      const scratch=Math.pow(Math.max(0,Math.sin(u*101+Math.sin(v*5)*.2)),35)*(.4+noise(x,Math.floor(y/24))*.6);
      value=.65+broad*.27+scratch*.08;roughness=.57+broad*.32-scratch*.12;
    } else if(type==='coat'||type==='hair') {value=.68+broad*.27+n*.04;roughness=.91+n*.08;}
    else if(type==='skin'){value=.91+broad*.07+n*.02;roughness=.86+n*.1;}
    else if(type==='leather') {value=.66+broad*.27+n*.06;roughness=.74+broad*.23;}
    else if(type==='cloth') {value=.74+broad*.2+n*.05;roughness=.91;}
    const i=(y*size+x)*4;
    color[i]=value*255;color[i+1]=value*255;color[i+2]=value*255;color[i+3]=255;
    rough[i]=rough[i+1]=rough[i+2]=roughness*255;rough[i+3]=255;
  }
  const texture=(data:Uint8Array)=>{const t=new T.DataTexture(data,size,size);t.wrapS=t.wrapT=T.RepeatWrapping;t.magFilter=T.LinearFilter;t.minFilter=T.LinearMipmapLinearFilter;t.generateMipmaps=true;t.needsUpdate=true;return t;};
  const maps={color:texture(color),roughness:texture(rough)};maps.color.colorSpace=T.SRGBColorSpace;wearMaps.set(type,maps);return maps;
}
let reflection: T.DataTexture | undefined;
function reflectionMap() {
  if(reflection)return reflection;
  const w=128,h=64,data=new Uint8Array(w*h*4);
  for(let y=0;y<h;y++)for(let x=0;x<w;x++) {
    const v=y/(h-1),sky=Math.max(0,1-v*1.6),strip=Math.exp(-Math.pow((v-.44)/.075,2));
    const window=Math.pow(Math.max(0,Math.cos(x/w*Math.PI*4-.7)),18)*(1-v)*.3;
    const i=(y*w+x)*4;
    data[i]=Math.min(255,64+sky*119+strip*63+window*100);
    data[i+1]=Math.min(255,62+sky*137+strip*66+window*100);
    data[i+2]=Math.min(255,55+sky*155+strip*73+window*100);data[i+3]=255;
  }
  reflection=new T.DataTexture(data,w,h);reflection.mapping=T.EquirectangularReflectionMapping;reflection.colorSpace=T.SRGBColorSpace;
  reflection.magFilter=reflection.minFilter=T.LinearFilter;reflection.needsUpdate=true;return reflection;
}

// Small, deterministic tangent-space maps: no network assets or canvas dependency.
function detailMap(surface: Surface) {
  if (details.has(surface)) return details.get(surface)!;
  const size = 128, heights = new Float32Array(size * size), data = new Uint8Array(size * size * 4);
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const noise = Math.sin(x * 127.1 + y * 311.7) * 43758.5453 % 1;
    let h = noise * .12;
    if (surface === 'cloth') h += Math.sin(x * Math.PI / 2) * Math.cos(y * Math.PI / 2) * .38;
    if (surface === 'leather') h += Math.sin(x * .4 + Math.sin(y * .7)) * .13;
    if (surface === 'steel') h = noise * .025 + Math.sin(y * 2) * .014;
    if (surface === 'hair') h = Math.sin(x * Math.PI / 2) * .3 + noise * .08;
    if (surface === 'coat') h = Math.sin(x*2+Math.sin(y*.1))*.08+noise*.035;
    if (surface === 'skin') h = noise*.035;
    if (surface === 'mail') {
      const row = Math.floor(y / 16), u = ((x + (row % 2) * 8) % 16 - 8) / 7, v = (y % 16 - 8) / 6;
      h = Math.exp(-Math.pow((Math.sqrt(u * u + v * v) - .75) * 9, 2)) * .75;
    }
    heights[y * size + x] = h;
  }
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const sample = (a: number, b: number) => heights[((b + size) % size) * size + (a + size) % size];
    const n = new T.Vector3((sample(x - 1, y) - sample(x + 1, y)) * 1.3, (sample(x, y - 1) - sample(x, y + 1)) * 1.3, 1).normalize();
    const i = (y * size + x) * 4;
    data[i] = (n.x * .5 + .5) * 255; data[i + 1] = (n.y * .5 + .5) * 255; data[i + 2] = (n.z * .5 + .5) * 255; data[i + 3] = 255;
  }
  const texture = new T.DataTexture(data, size, size);
  texture.wrapS = texture.wrapT = T.RepeatWrapping; texture.repeat.set(surface === 'mail' ? 3 : 4, surface === 'mail' ? 3 : 4);
  texture.magFilter = T.LinearFilter; texture.minFilter = T.LinearMipmapLinearFilter; texture.generateMipmaps = true; texture.needsUpdate = true;
  details.set(surface, texture); return texture;
}

export function surface(color: string, type: Surface = 'plain', metal = 0) {
  const key = `${color}/${type}/${metal}`;
  if (!materials.has(key)) {
    const mat = new T.MeshStandardMaterial({ color, metalness: metal, roughness: type === 'steel' ? .5 : type === 'coat' ? .92 : type==='skin'?.82:type === 'leather' ? .84 : type === 'mail' ? .7 : .94 });
    if(metal>.35){mat.envMap=reflectionMap();mat.envMapIntensity=.8;}
    if(type==='coat'||type==='hair'){mat.envMap=reflectionMap();mat.envMapIntensity=.08;}
    if(type==='coat')mat.vertexColors=true;
    if (type !== 'plain') { mat.normalMap = detailMap(type); mat.normalScale.setScalar(type === 'mail' ? .3 : type==='skin'?.06:type==='coat'?.14:type==='steel'?.12:.2); const maps=wearMap(type);mat.map=maps.color;mat.roughnessMap=maps.roughness;}
    if (type === 'cloth' || type === 'hair') mat.side = T.DoubleSide;
    materials.set(key, mat);
  }
  return materials.get(key)!;
}

export function mesh(parent: T.Object3D, geometry: T.BufferGeometry, mat: T.Material, pos: V3 = [0, 0, 0], scale?: V3) {
  const m = new T.Mesh(geometry, mat); m.position.set(...pos); if (scale) m.scale.set(...scale);
  m.castShadow = m.receiveShadow = true; parent.add(m); return m;
}
export const oval = (p: T.Object3D, m: T.Material, pos: V3, size: V3) =>
  mesh(p, new T.SphereGeometry(1, modelDetail < 1 ? 8 : 18, modelDetail < 1 ? 6 : 12), m, pos, size);
export const block = (p: T.Object3D, m: T.Material, pos: V3, size: V3) => mesh(p, new T.BoxGeometry(...size), m, pos);
export const pivot = (p: T.Object3D, pos: V3, name = '') => { const g = new T.Group(); g.position.set(...pos); g.name = name; p.add(g); return g; };
export function line(p: T.Object3D, m: T.Material, points: V3[], radius = .014, segments = 16) {
  const curve = new T.CatmullRomCurve3(points.map(v => new T.Vector3(...v)));
  const seg = modelDetail < 1 ? Math.max(4, Math.round(segments * modelDetail)) : segments;
  return mesh(p, new T.TubeGeometry(curve, seg, radius, modelDetail < 1 ? 3 : 5, false), m);
}

function buildLoft(rings: [number, number, number, number, number][], segments: number, capped: boolean) {
  const positions: number[] = [], uvs: number[] = [], indices: number[] = [];
  rings.forEach(([x, y, z, rx, rz], r) => {
    for (let j = 0; j <= segments; j++) {
      const a = j / segments * Math.PI * 2;
      positions.push(x + Math.cos(a) * rx, y, z + Math.sin(a) * rz); uvs.push(j / segments, r / (rings.length - 1));
      if (r < rings.length - 1 && j < segments) { const k = r * (segments + 1) + j; indices.push(k, k + segments + 1, k + 1, k + 1, k + segments + 1, k + segments + 2); }
    }
  });
  if(capped)for(const r of [0,rings.length-1]) {
    const [x,y,z,rx,rz]=rings[r],center=positions.length/3;
    positions.push(x,y,z);uvs.push(.5,.5);
    for(let j=0;j<=segments;j++) {
      const a=j/segments*Math.PI*2;
      positions.push(x+Math.cos(a)*rx,y,z+Math.sin(a)*rz);uvs.push(.5+Math.cos(a)*.5,.5+Math.sin(a)*.5);
      if(j<segments) {
        const next=center+j+1;
        if(r===0)indices.push(center,next,next+1);else indices.push(center,next+1,next);
      }
    }
  }
  const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(positions, 3)); g.setAttribute('uv', new T.Float32BufferAttribute(uvs, 2)); g.setIndex(indices); g.computeVertexNormals(); return g;
}

// Elliptical cross sections sculpt an anatomical continuous surface, not stacked spheres.
export function loft(rings: [number, number, number, number, number][], segments = 24, capped = false) {
  const seg = modelDetail < 1 ? Math.max(8, Math.round(segments * modelDetail)) : segments;
  return buildLoft(rings, seg, capped);
}

// Interpolate cross sections before tessellation: necks, ribcages and limbs have
// continuous contours rather than the straight sides of stacked primitives.
export function smoothLoft(rings: [number,number,number,number,number][], segments=24,steps=36) {
  const seg = modelDetail < 1 ? Math.max(8, Math.round(segments * modelDetail)) : segments;
  const st = modelDetail < 1 ? Math.max(8, Math.round(steps * modelDetail)) : steps;
  const center=new T.CatmullRomCurve3(rings.map(r=>new T.Vector3(r[0],r[1],r[2])));
  const radius=new T.CatmullRomCurve3(rings.map((r,i)=>new T.Vector3(r[3],r[4],i/rings.length)));
  return buildLoft(Array.from({length:st+1},(_,i)=>{const p=center.getPoint(i/st),r=radius.getPoint(i/st);return [p.x,p.y,p.z,Math.max(.002,r.x),Math.max(.002,r.y)];}),seg,false);
}

export function mountedHandTarget(side:number,time:number,speed:number) {
  const stride=Math.min(Math.abs(speed)/5,1),gallop=T.MathUtils.smoothstep(Math.abs(speed),11,22),cycle=time*(3+Math.abs(speed)*.06)*Math.PI*2;
  return new T.Vector3(0,-.34,-.005).applyAxisAngle(new T.Vector3(1,0,0),1.25).add(new T.Vector3(0,-.3,0))
    .applyEuler(new T.Euler(.22+gallop*.12,0,side*.09)).add(new T.Vector3(side*.36,.59,.01))
    .multiply(new T.Vector3(.88,1,.92)).applyEuler(new T.Euler(-.065-gallop*.13,0,Math.sin(cycle)*.013*stride)).add(new T.Vector3(0,SADDLE_ROOT_HEIGHT+SEATED_PELVIS_HEIGHT+.08,0));
}

// Only two anchor uniforms change each frame. Tube vertices/normals remain
// immutable; bit and glove ends are identical in color and shadow passes.
export function rein(parent:T.Object3D,source:T.Material,points:V3[]) {
  const start=new T.Vector3(...points[0]),end=new T.Vector3(...points[points.length-1]);
  const from={value:new T.Vector3()},to={value:new T.Vector3()};
  const material=(source as T.MeshStandardMaterial).clone(),depth=new T.MeshDepthMaterial({depthPacking:T.RGBADepthPacking});
  const patch=(shader:Parameters<T.Material['onBeforeCompile']>[0])=>{
    shader.uniforms.uReinFrom=from;shader.uniforms.uReinTo=to;
    shader.vertexShader='uniform vec3 uReinFrom;\nuniform vec3 uReinTo;\n'+shader.vertexShader;
    shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\ntransformed += mix(uReinFrom, uReinTo, uv.x);');
  };
  material.onBeforeCompile=depth.onBeforeCompile=patch;material.customProgramCacheKey=()=> 'rein-anchors';depth.customProgramCacheKey=()=> 'rein-shadow-anchors';
  const m=line(parent,material,points,.012,24);m.customDepthMaterial=depth;m.userData.deforming=true;m.name='Bit to glove leather rein';
  return {update(a:T.Vector3,b:T.Vector3){from.value.copy(a).sub(start);to.value.copy(b).sub(end);}};
}

export interface Fabric { mesh: T.Mesh; rest: Float32Array; update: (time: number, breeze: number) => void; }
interface WindMaterial { material: T.MeshStandardMaterial; depth: T.MeshDepthMaterial; time: { value: number }; breeze: { value: number }; }
const winds = new WeakMap<T.Material, Map<boolean, WindMaterial>>();
function windMaterial(source: T.Material, vertexColors: boolean) {
  let variants = winds.get(source);
  if (!variants) { variants = new Map(); winds.set(source, variants); }
  if (variants.has(vertexColors)) return variants.get(vertexColors)!;
  const mat = (source as T.MeshStandardMaterial).clone();mat.vertexColors = vertexColors;
  const depth = new T.MeshDepthMaterial({ depthPacking: T.RGBADepthPacking, side: T.DoubleSide });
  const state = { material: mat, depth, time: { value: 0 }, breeze: { value: .3 } };
  const patch = (shader: Parameters<T.Material['onBeforeCompile']>[0]) => {
    shader.uniforms.uFabricTime = state.time; shader.uniforms.uFabricBreeze = state.breeze;
    shader.vertexShader = 'uniform float uFabricTime;\nuniform float uFabricBreeze;\n' + shader.vertexShader;
    // UV.y is one at the shoulder/root and zero at the free hem. Both render
    // and shadow passes deform on the GPU; no per-frame vertex/normal uploads.
    shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', `
      #include <begin_vertex>
      float pin = 1.0 - uv.y;
      float wave = sin(uFabricTime * 3.8 - pin * 5.0 + position.x * 5.0 + position.z * 2.0) * 0.055
                 + sin(uFabricTime * 6.1 + pin * 9.0) * 0.024;
      transformed.x += wave * pin * uFabricBreeze;
      transformed.y += sin(uFabricTime * 3.0 + pin * 6.0) * 0.018 * pin * uFabricBreeze;
      transformed.z += (pin * pin * 0.14 + wave * pin) * uFabricBreeze;
    `);
  };
  mat.onBeforeCompile = patch;depth.onBeforeCompile = patch;
  mat.customProgramCacheKey = () => 'saddlebound-wind-v1';depth.customProgramCacheKey = () => 'saddlebound-wind-depth-v1';
  variants.set(vertexColors, state);return state;
}
export function fabric(parent: T.Object3D, mat: T.Material, cols: number, rows: number, point: (u: number, v: number) => V3, hemColor?: string): Fabric {
  const c = modelDetail < 1 ? Math.max(4, Math.round(cols * modelDetail)) : cols;
  const r = modelDetail < 1 ? Math.max(4, Math.round(rows * modelDetail)) : rows;
  const g = new T.PlaneGeometry(1, 1, c, r), p = g.attributes.position, colors: number[] = [];
  const base = new T.Color('#ffffff'), border = new T.Color(hemColor || '#ffffff');
  for (let i = 0; i < p.count; i++) {
    const u = (i % (c + 1)) / c, v = Math.floor(i / (c + 1)) / r;
    p.setXYZ(i, ...point(u, v)); const col = hemColor && (u < .065 || u > .935 || v > .9) ? border : base; colors.push(col.r, col.g, col.b);
  }
  g.computeVertexNormals();
  if (hemColor) g.setAttribute('color', new T.Float32BufferAttribute(colors, 3));
  const wind = windMaterial(mat, Boolean(hemColor));
  const m = mesh(parent, g, wind.material); m.customDepthMaterial = wind.depth;m.name = 'Wind cloth'; m.userData.deforming = true;
  g.computeBoundingSphere();if(g.boundingSphere)g.boundingSphere.radius += .7;
  const rest = new Float32Array(p.array);
  return { mesh: m, rest, update(time, breeze) {
    wind.time.value = time;wind.breeze.value = breeze;
  }};
}

let strandMask:T.DataTexture|undefined;
function hairMask() {
  if(strandMask)return strandMask;
  const size=128,data=new Uint8Array(size*size*4);
  for(let y=0;y<size;y++)for(let x=0;x<size;x++) {
    const u=x/(size-1),v=y/size;
    const fiber=Math.sin(u*Math.PI*18+Math.sin(v*9)*.42)*.5+.5;
    const alpha=T.MathUtils.smoothstep(fiber,.2,.52)*Math.pow(Math.sin(u*Math.PI),.24);
    const i=(y*size+x)*4;data[i]=data[i+1]=data[i+2]=alpha*255;data[i+3]=255;
  }
  strandMask=new T.DataTexture(data,size,size);strandMask.wrapT=T.RepeatWrapping;strandMask.minFilter=T.LinearMipmapLinearFilter;strandMask.magFilter=T.LinearFilter;strandMask.generateMipmaps=true;strandMask.needsUpdate=true;return strandMask;
}

// Crossed, tapered hair cards carry many fine alpha-tested fibers instead of
// opaque polygonal ropes. Color and shadow passes share their cutout and wind.
export function hairBundle(parent: T.Object3D, mat: T.Material, strands: { points: V3[]; radius: number }[]): Fabric {
  const active=modelDetail<1?strands.filter((_,i)=>i%2===0):strands;
  const steps=modelDetail<1?6:16,cards=modelDetail<1?2:3,widen=modelDetail<1?1.35:1;
  const geometries=active.map(({points,radius})=>{
    const curve=new T.CatmullRomCurve3(points.map(p=>new T.Vector3(...p))),frames=curve.computeFrenetFrames(steps,false);
    const positions:number[]=[],uv:number[]=[],indices:number[]=[];
    for(let card=0;card<cards;card++)for(let i=0;i<=steps;i++) {
      const t=i/steps,center=curve.getPointAt(t),taper=Math.pow(1-t,.65)*.95+.015,angle=card/cards*Math.PI;
      const width=frames.normals[i].clone().multiplyScalar(Math.cos(angle)).addScaledVector(frames.binormals[i],Math.sin(angle)).multiplyScalar(radius*taper*widen);
      for(const side of [-1,1]){const p=center.clone().addScaledVector(width,side);positions.push(p.x,p.y,p.z);uv.push((side+1)/2,1-t);}
      if(i<steps){const n=(card*(steps+1)+i)*2;indices.push(n,n+1,n+2,n+1,n+3,n+2);}
    }
    const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(positions,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setIndex(indices);
    g.computeVertexNormals();return g;
  });
  const geometry=mergeGeometries(geometries,false)!;geometries.forEach(g=>g.dispose());
  const wind=windMaterial(mat,false);wind.material.alphaMap=wind.depth.alphaMap=hairMask();wind.material.alphaTest=wind.depth.alphaTest=.35;wind.material.alphaToCoverage=false;
  const m=mesh(parent,geometry,wind.material);m.customDepthMaterial=wind.depth;m.userData.deforming=true;m.name='Fine-fiber wind hair';
  geometry.computeBoundingSphere();if(geometry.boundingSphere)geometry.boundingSphere.radius+=.7;
  return {mesh:m,rest:new Float32Array(geometry.attributes.position.array),update(time,breeze){wind.time.value=time;wind.breeze.value=breeze;}};
}

export function batchFabric(root: T.Object3D): Map<T.Mesh, T.Mesh> {
  const result = new Map<T.Mesh, T.Mesh>();
  root.children.filter(c => c instanceof T.Group).forEach(c => batchFabric(c).forEach((v,k) => result.set(k,v)));
  const batches = new Map<T.Material, T.Mesh[]>();
  root.children.forEach(c => { if(c instanceof T.Mesh && c.userData.deforming && !Array.isArray(c.material)) { const list=batches.get(c.material)||[];list.push(c);batches.set(c.material,list); } });
  batches.forEach((list,mat)=>{
    if(list.length<2)return;
    const geometries=list.map(m=>{m.updateMatrix();const g=m.geometry.index?m.geometry.toNonIndexed():m.geometry.clone();return g.applyMatrix4(m.matrix);});
    const combined=mergeGeometries(geometries,false);
    if(combined) {
      const joined=mesh(root,combined,mat);joined.userData.deforming=true;joined.customDepthMaterial=list[0].customDepthMaterial;joined.name='Batched wind cloth / hair';
      combined.computeBoundingSphere();if(combined.boundingSphere)combined.boundingSphere.radius+=.7;
      list.forEach(m=>{root.remove(m);m.geometry.dispose();result.set(m,joined);});
    }
    geometries.forEach(g=>g.dispose());
  });
  return result;
}

// Preserve animation pivots, but batch every rigid surface by material per pivot.
export function batchRigid(root: T.Object3D) {
  root.children.filter(c => c instanceof T.Group).forEach(batchRigid);
  const batches = new Map<T.Material, T.Mesh[]>();
  root.children.forEach(c => { if (c instanceof T.Mesh && !(c instanceof T.SkinnedMesh) && !c.userData.deforming && !Array.isArray(c.material)) { const list = batches.get(c.material) || []; list.push(c); batches.set(c.material, list); } });
  batches.forEach((list, mat) => {
    if (list.length < 2) return;
    const geometries = list.map(m => { m.updateMatrix(); const g = m.geometry.index ? m.geometry.toNonIndexed() : m.geometry.clone(); g.applyMatrix4(m.matrix); return g; });
    const combined = mergeGeometries(geometries, false);
    if (combined) { list.forEach(m => { root.remove(m); m.geometry.dispose(); }); mesh(root, combined, mat); }
    geometries.forEach(g => g.dispose());
  });
}

// A small geometric horse-head crest, used on both shield and caparison.
export function heraldry(parent: T.Object3D, mat: T.Material, scale = 1) {
  const crest = pivot(parent, [0, 0, 0]); crest.scale.setScalar(scale);
  line(crest, mat, [[-.02,.28,0],[-.15,.18,0],[-.18,.01,0],[-.09,-.11,0],[-.1,-.28,0],[.15,-.28,0],[.19,-.03,0],[.09,.16,0],[.06,.32,0],[-.02,.22,0]], .016);
  line(crest, mat, [[-.15,.13,0],[-.26,.05,0],[-.23,-.02,0],[-.09,-.03,0]], .017);
  line(crest, mat, [[.08,.16,0],[.2,.04,0],[.23,-.13,0],[.17,-.23,0]], .02);
  oval(crest, mat, [-.08,.1,-.005], [.023,.023,.016]);
  return crest;
}
