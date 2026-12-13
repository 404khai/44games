import * as T from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

type V3 = [number, number, number];
type Surface = 'plain' | 'cloth' | 'leather' | 'steel' | 'mail' | 'hair';
const materials = new Map<string, T.MeshStandardMaterial>();
const details = new Map<Surface, T.DataTexture>();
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
    const mat = new T.MeshStandardMaterial({ color, metalness: metal, roughness: type === 'steel' ? .3 : type === 'leather' ? .74 : type === 'mail' ? .62 : .9 });
    if(metal>.35){mat.envMap=reflectionMap();mat.envMapIntensity=.8;}
    if (type !== 'plain') { mat.normalMap = detailMap(type); mat.normalScale.setScalar(type === 'steel' ? .22 : .55); }
    if (type === 'cloth' || type === 'hair') mat.side = T.DoubleSide;
    materials.set(key, mat);
  }
  return materials.get(key)!;
}

export function mesh(parent: T.Object3D, geometry: T.BufferGeometry, mat: T.Material, pos: V3 = [0, 0, 0], scale?: V3) {
  const m = new T.Mesh(geometry, mat); m.position.set(...pos); if (scale) m.scale.set(...scale);
  m.castShadow = m.receiveShadow = true; parent.add(m); return m;
}
export const oval = (p: T.Object3D, m: T.Material, pos: V3, size: V3) => mesh(p, new T.SphereGeometry(1, 20, 14), m, pos, size);
export const block = (p: T.Object3D, m: T.Material, pos: V3, size: V3) => mesh(p, new T.BoxGeometry(...size), m, pos);
export const pivot = (p: T.Object3D, pos: V3, name = '') => { const g = new T.Group(); g.position.set(...pos); g.name = name; p.add(g); return g; };
export function line(p: T.Object3D, m: T.Material, points: V3[], radius = .014, segments = 16) {
  const curve = new T.CatmullRomCurve3(points.map(v => new T.Vector3(...v)));
  return mesh(p, new T.TubeGeometry(curve, segments, radius, 5, false), m);
}

// Elliptical cross sections sculpt an anatomical continuous surface, not stacked spheres.
export function loft(rings: [number, number, number, number, number][], segments = 24) {
  const positions: number[] = [], uvs: number[] = [], indices: number[] = [];
  rings.forEach(([x, y, z, rx, rz], r) => {
    for (let j = 0; j <= segments; j++) {
      const a = j / segments * Math.PI * 2;
      positions.push(x + Math.cos(a) * rx, y, z + Math.sin(a) * rz); uvs.push(j / segments, r / (rings.length - 1));
      if (r < rings.length - 1 && j < segments) { const k = r * (segments + 1) + j; indices.push(k, k + segments + 1, k + 1, k + 1, k + segments + 1, k + segments + 2); }
    }
  });
  const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(positions, 3)); g.setAttribute('uv', new T.Float32BufferAttribute(uvs, 2)); g.setIndex(indices); g.computeVertexNormals(); return g;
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
  const g = new T.PlaneGeometry(1, 1, cols, rows), p = g.attributes.position, colors: number[] = [];
  const base = new T.Color('#ffffff'), border = new T.Color(hemColor || '#ffffff');
  for (let i = 0; i < p.count; i++) {
    const u = (i % (cols + 1)) / cols, v = Math.floor(i / (cols + 1)) / rows;
    p.setXYZ(i, ...point(u, v)); const c = hemColor && (u < .065 || u > .935 || v > .9) ? border : base; colors.push(c.r, c.g, c.b);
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

// Tapered, volumetric locks keep their silhouette from the rear as well as the
// side. All strands share one draw call and the same GPU wind/shadow deformation.
export function hairBundle(parent: T.Object3D, mat: T.Material, strands: { points: V3[]; radius: number }[]): Fabric {
  const geometries=strands.map(({points,radius})=>{
    const curve=new T.CatmullRomCurve3(points.map(p=>new T.Vector3(...p)));
    const g=new T.TubeGeometry(curve,14,radius,5,false),p=g.attributes.position,uv=g.attributes.uv;
    for(let i=0;i<p.count;i++) {
      const t=uv.getX(i),center=curve.getPointAt(t),taper=Math.pow(1-t,.65)*.95+.015;
      p.setXYZ(i,center.x+(p.getX(i)-center.x)*taper,center.y+(p.getY(i)-center.y)*taper,center.z+(p.getZ(i)-center.z)*taper);
      uv.setXY(i,uv.getY(i),1-t);
    }
    g.computeVertexNormals();return g;
  });
  const geometry=mergeGeometries(geometries,false)!;geometries.forEach(g=>g.dispose());
  const wind=windMaterial(mat,false),m=mesh(parent,geometry,wind.material);m.customDepthMaterial=wind.depth;m.userData.deforming=true;m.name='Volumetric wind hair';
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
  root.children.forEach(c => { if (c instanceof T.Mesh && !c.userData.deforming && !Array.isArray(c.material)) { const list = batches.get(c.material) || []; list.push(c); batches.set(c.material, list); } });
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
