import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { createHighlandLandmarks, HIGHLAND_SITES } from './highland-landmarks';
import { budgetMeadowUpdates, createMeadowBlades, createMeadowSeedHeads, createMeadowTileStream, createPineCrown, createWoodlandShrub, highlandTrunkRadius, meadowBands, planHighlandUnderstory, visitMeadowTile } from './highland-vegetation';
import type { World, WorldId, Quality } from './types';

type Collider = { x: number; z: number; radius: number };
const TAU = Math.PI * 2;
const EXTENT = 1600;
const smooth = (a: number, b: number, x: number) => {
  const t = THREE.MathUtils.clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
};
function randomSource(seed: number) {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function noise(x: number, z: number) {
  const hash = (a: number, b: number) => {
    const n = Math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return n - Math.floor(n);
  };
  const ix = Math.floor(x), iz = Math.floor(z);
  const u = smooth(0, 1, x - ix), v = smooth(0, 1, z - iz);
  return THREE.MathUtils.lerp(THREE.MathUtils.lerp(hash(ix, iz), hash(ix + 1, iz), u),
    THREE.MathUtils.lerp(hash(ix, iz + 1), hash(ix + 1, iz + 1), u), v) * 2 - 1;
}
const trailX = (z: number) => Math.sin(z * .007) * 14;
const brookX = (z: number) => 57 + Math.sin(z * .008) * 28 + Math.sin(z * .019) * 5;
const brookY = (z: number) => -1.6 + z * .0015;
const brookWidth = (z: number) => 7.4+Math.sin(z*.031)*1.35+noise(z*.063,17)*1.1;
const canyonX = (z: number) => Math.sin(z * .005) * 30 + Math.sin(z * .012) * 18;

/** ±1,000m is the playable square; the extra 600m is horizon terrain. */
export function createWorld(id: WorldId, quality: Quality = 'high'): World & { colliders: Collider[] } {
  const sand = id === 'outlaw', high = quality === 'high';
  const pathX = (z: number) => sand ? trailX(z) : Math.sin(z * .009) * 19 + Math.sin(z * .027) * 7;
  const reserved = (x: number, z: number, padding = 0) => !sand && HIGHLAND_SITES.some(site => Math.hypot(x-site.x,z-site.z)<site.radius+padding);
  const vista = (x: number, z: number) => HIGHLAND_SITES.some(site => {
    const dz=site.z-8,t=(x*site.x+(z-8)*dz)/(site.x*site.x+dz*dz);
    return t>.08&&t<1&&Math.hypot(x-site.x*t,z-8-dz*t)<7+t*14;
  });
  const group = new THREE.Group(); group.name = sand ? 'Redwater Canyons' : 'Silverpine Wilds';
  const rand = randomSource(sand ? 40441 : 19492), time = { value: 0 };
  const geometries = new Set<THREE.BufferGeometry>(), materials = new Set<THREE.Material>();
  const textures = new Set<THREE.Texture>();
  const batches: THREE.InstancedMesh[] = [], colliders: Collider[] = [];
  const dummy = new THREE.Object3D();
  const sceneryUpdates: ((position: THREE.Vector3) => void)[] = [];
  const waterPlayer = { value: new THREE.Vector3(0, -100, 8) }, waterMotion = { value: 0 };
  const previousPlayer = new THREE.Vector3(0, 0, 8);
  let disposed = false;
  const ownGeometry = <T extends THREE.BufferGeometry>(g: T): T => { geometries.add(g); return g; };
  const ownMaterial = <T extends THREE.Material>(m: T): T => { materials.add(m); return m; };
  const material = (color: THREE.ColorRepresentation, roughness = 1) => ownMaterial(high
    ? new THREE.MeshStandardMaterial({ color, roughness }) : new THREE.MeshLambertMaterial({ color }));
  // Local CC0 photographic scans: no external texture service at runtime.
  const surfaceMaps = new Map<string, THREE.Texture>();
  function surfaceMap(name: string, kind: 'color' | 'height' | 'normal') {
    const key = `${name}-${kind}`;
    let texture = surfaceMaps.get(key);
    if (!texture) {
      const placeholder = document.createElement('canvas');placeholder.width = placeholder.height = 1;
      const context = placeholder.getContext('2d')!;
      context.globalAlpha = /atlas|leaf|shrub|bush|meadow/.test(name) ? 0 : .5;
      context.fillStyle = kind === 'normal' ? '#8080ff' : kind === 'height' ? '#808080' : sand ? '#b78d61' : '#65704c';context.fillRect(0,0,1,1);
      texture = new THREE.Texture(placeholder);texture.needsUpdate = true;
      const target = texture;
      new THREE.ImageLoader().load(`${import.meta.env.BASE_URL}textures/world/${key}.webp`, image => {
        if (disposed) return;
        // WebGL2 immutable 1x1 placeholder storage must be reallocated.
        target.dispose();
        target.image = image;target.needsUpdate = true;
      },undefined,()=>console.warn(`Surface texture unavailable: ${key}`));
      texture.colorSpace = kind === 'color' ? THREE.SRGBColorSpace : THREE.NoColorSpace;
      texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
      texture.anisotropy = high ? 2 : 1;
      if (!high) texture.minFilter = THREE.LinearMipmapNearestFilter;
      textures.add(texture); surfaceMaps.set(key, texture);
    }
    return texture;
  }
  function loadModel(name: string, ready: (parts: {name:string;geometry:THREE.BufferGeometry}[]) => void) {
    new GLTFLoader().load(`${import.meta.env.BASE_URL}models/world/${name}.glb`,asset=>{
      asset.scene.updateMatrixWorld(true);
      const parts:{name:string;geometry:THREE.BufferGeometry}[]=[];
      asset.scene.traverse(object=>{
        if(!(object instanceof THREE.Mesh)) return;
        if(!disposed) parts.push({name:object.name,geometry:ownGeometry(object.geometry.clone().applyMatrix4(object.matrixWorld))});
        object.geometry.dispose();
        for(const surface of Array.isArray(object.material) ? object.material : [object.material]) surface.dispose();
      });
      if(!disposed) ready(parts);
    },undefined,()=>console.warn(`Landscape model unavailable: ${name}`));
  }
  function atlasCard(width: number, variant: number, crossed = true) {
    const parts:THREE.BufferGeometry[]=[];
    for(let side=0;side<(crossed ? 2 : 1);side++) {
      const card=new THREE.PlaneGeometry(width,1,1,crossed ? 2 : 1);card.translate(0,.5,0);
      card.rotateY(side*Math.PI*.5);
      const uv=card.attributes.uv;
      for(let i=0;i<uv.count;i++) uv.setXY(i,(uv.getX(i)+variant%2)*.5,(uv.getY(i)+1-Math.floor(variant/2))*.5);
      parts.push(card.toNonIndexed());card.dispose();
    }
    const geometry=ownGeometry(mergeGeometries(parts)!);parts.forEach(part=>part.dispose());return geometry;
  }
  function collider(x: number, z: number, radius: number, spawnClearance = 12) {
    if (Math.abs(x) <= 1000 && Math.abs(z) <= 1000 && Math.hypot(x, z - 8) > spawnClearance) colliders.push({ x, z, radius });
  }

  function rawHeight(x: number, z: number) {
    const d = x - pathX(z), path = 1 - Math.exp(-d * d / 1200);
    let h = Math.sin(x * .013) * 1.2 + Math.cos(z * .018) * 1.4;
    if (sand) {
      const erosion = noise(x * .032, z * .025) * 13 + noise(x * .087, z * .062) * 3;
      const canyonDistance = Math.abs(x - canyonX(z)) + erosion;
      const buttress=noise(z*.045,x*.008)*7+noise(z*.12,x*.022)*2;
      const terraces = smooth(64, 76, canyonDistance+buttress) * .71 + smooth(88, 115, canyonDistance + noise(z * .03, 8) * 16) * .29;
      const wall = terraces * (59 + noise(x * .009, z * .014) * 24 + noise(x * .027, z * .051) * 10);
      const talus=smooth(36,65,canyonDistance)*(3+Math.abs(noise(x*.07,z*.09))*6);
      const mesas = smooth(330, 650, canyonDistance) * (22 + Math.abs(noise(x * .004, z * .004)) * 78);
      h += path * (Math.sin(x * .019 + Math.sin(z * .008) * 2.2) * 3 + noise(x * .037, z * .025) * 1.3) + wall + mesas + talus;
      const oasis = Math.hypot(x + 58, z + 285);
      h = THREE.MathUtils.lerp(h, -2.5 + oasis * oasis * .003, 1 - smooth(20, 44, oasis));
    } else {
      const peak = (px: number, pz: number, width: number, height: number) =>
        Math.exp(-((x - px) ** 2 + (z - pz) ** 2) / (width * width)) * height;
      const mountains = peak(-650, -650, 230, 215) + peak(720, -820, 290, 285)
        + peak(-950, 400, 250, 190) + peak(670, 850, 270, 240);
      const clearing = .35 + .65 * smooth(12, 60, Math.hypot(x, z - 8));
      h += clearing * (noise(x * .008, z * .008) * 10 + noise(x * .027, z * .027) * 2.2);
      h += mountains * (1 + noise(x * .018, z * .018) * .18 + noise(x * .055, z * .055) * .045);
      const bank = Math.abs(x - brookX(z)), influence = Math.exp(-bank * bank / 1050);
      const ford = 1 - smooth(26, 50, Math.abs(z + 65));
      const bed = brookY(z) + 1.25 - (2.5 - ford * .9) * Math.exp(-bank * bank / 130);
      h = THREE.MathUtils.lerp(h, bed, influence);
    }
    return h;
  }

  // A nonuniform grid concentrates vertices around the roaming start/stream.
  // heightAt interpolates the SAME triangles, preventing floating feet on slopes.
  const segments = high ? 320 : 96, row = segments + 1, gridPower = high ? 1.35 : 1.55;
  const coordinate = (i: number) => {
    const n = i / segments * 2 - 1;
    return Math.sign(n) * Math.pow(Math.abs(n), gridPower) * EXTENT;
  };
  const heights = new Float32Array(row * row), coords = new Float32Array(row);
  for (let i = 0; i < row; i++) coords[i] = coordinate(i);
  const terrainGeometry = ownGeometry(new THREE.PlaneGeometry(EXTENT * 2, EXTENT * 2, segments, segments));
  terrainGeometry.rotateX(-Math.PI / 2);
  const p = terrainGeometry.attributes.position;
  for (let z = 0; z < row; z++) for (let x = 0; x < row; x++) {
    const i = z * row + x, y = rawHeight(coords[x], coords[z]);
    heights[i] = y; p.setXYZ(i, coords[x], y, coords[z]);
  }
  terrainGeometry.computeVertexNormals();
  const heightAt = (x: number, z: number) => {
    const index = (v: number) => (Math.sign(v) * Math.pow(Math.min(Math.abs(v) / EXTENT, 1), 1 / gridPower) + 1) * segments * .5;
    const ix = Math.min(Math.floor(index(x)), segments - 1), iz = Math.min(Math.floor(index(z)), segments - 1);
    const u = THREE.MathUtils.clamp((x - coords[ix]) / (coords[ix + 1] - coords[ix]), 0, 1);
    const v = THREE.MathUtils.clamp((z - coords[iz]) / (coords[iz + 1] - coords[iz]), 0, 1);
    const a = heights[iz * row + ix], b = heights[iz * row + ix + 1];
    const c = heights[(iz + 1) * row + ix], d = heights[(iz + 1) * row + ix + 1];
    return u + v <= 1 ? a + u * (b - a) + v * (c - a) : d + (1 - u) * (c - d) + (1 - v) * (b - d);
  };

  const groundColor = surfaceMap(sand ? 'sand' : 'grass', 'color');
  const cliffColor = surfaceMap(sand ? 'sandstone' : 'rock', 'color');
  const cliffHeight = high ? surfaceMap(sand ? 'sandstone' : 'rock', 'height') : cliffColor;
  const trailColor = sand ? groundColor : surfaceMap('trail', 'color');
  const terrainMaterial = material('#ffffff');
  terrainMaterial.onBeforeCompile = shader => {
    shader.uniforms.uWorldTime = time;
    for (const [name, value] of Object.entries({ uGroundColor: groundColor,
      uCliffColor: cliffColor, uTrailColor: trailColor })) {
      shader.uniforms[name] = { value };
    }
    shader.vertexShader = 'varying vec3 vGround;\nvarying vec3 vSlope;\n' + shader.vertexShader;
    shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvGround=position;vSlope=normal;');
    shader.fragmentShader = `
      varying vec3 vGround; varying vec3 vSlope; uniform float uWorldTime;
      uniform sampler2D uGroundColor,uCliffColor,uTrailColor;
      float gHash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
      float gNoise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
        return mix(mix(gHash(i),gHash(i+vec2(1.,0.)),f.x),mix(gHash(i+vec2(0.,1.)),gHash(i+1.),f.x),f.y);}
      vec4 triplanar(sampler2D map,vec3 p,vec3 n){
        vec3 w=pow(abs(n),vec3(5.));w/=max(dot(w,vec3(1.)),.0001);
        return texture2D(map,p.zy)*w.x+texture2D(map,p.xz)*w.y+texture2D(map,p.xy)*w.z;
      }
    ` + shader.fragmentShader;
    shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>', `
      #include <color_fragment>
      vec2 p=vGround.xz;
      vec4 groundSample=texture2D(uGroundColor,p/${sand ? '4.' : '3.5'});
      float n=${high ? 'gNoise(p*.035)' : 'groundSample.g'};
      float slope=1.-clamp(vSlope.y,0.,1.);
      float trail=1.-smoothstep(.7,3.2,abs(p.x-(${sand ? 'sin(p.y*.007)*14.' : 'sin(p.y*.009)*19.+sin(p.y*.027)*7.'}))+(groundSample.a-.5)*2.2);
      ${sand ? '' : 'trail*=mix(.18,.85,n);'}
      float ford=${sand ? '0.' : '(1.-smoothstep(26.,50.,abs(p.y+65.)))*(1.-smoothstep(10.,15.,abs(p.x-(57.+sin(p.y*.008)*28.+sin(p.y*.019)*5.))))'};
      float wetBank=${sand ? '0.' : '(1.-smoothstep(7.,15.,abs(p.x-(57.+sin(p.y*.008)*28.+sin(p.y*.019)*5.))+(n-.5)*2.))*(1.-smoothstep(-.4,1.,vGround.y-(-1.6+p.y*.0015)))'};
      vec3 groundScan=groundSample.rgb;
      float cliffWeight=smoothstep(.07,.4,slope);
      vec4 cliffSample=vec4(.3,.3,.3,.5);
      if(cliffWeight>.001||vGround.y>135.) cliffSample=${high ? 'triplanar(uCliffColor,vGround*.17,normalize(vSlope))' : 'texture2D(uCliffColor,(abs(vSlope.x)>abs(vSlope.z) ? vGround.zy : vGround.xy)*.17)'};
      vec3 cliffScan=cliffSample.rgb;
      ${high ? 'float surfaceRelief=mix(groundSample.a*.11,cliffSample.a*.3,cliffWeight);' : ''}
      ${sand ? `
        vec3 ground=groundScan*vec3(.78,.55,.34)*mix(.75,1.1,n);
        float weathering=${high ? 'mix(n,cliffSample.a,.6)' : 'n'};
        vec3 cliff=cliffScan*mix(vec3(.68,.43,.27),vec3(.93,.71,.48),weathering);
        ground=mix(ground,cliff,cliffWeight);
      ` : `
        float meadowCover=smoothstep(.21,.79,gNoise(p*.068)*.72+gNoise(p*.19)*.28);
        vec3 ground=groundScan*mix(vec3(.45,.6,.37),vec3(.69,.77,.54),n);
        vec3 turf=mix(vec3(.081,.102,.034),vec3(.139,.168,.065),meadowCover);
        ground=mix(ground,mix(ground,turf,.61),1.-smoothstep(130.,165.,vGround.y));
        if(trail>.001||ford>.001||wetBank>.001){
          vec4 pathSample=texture2D(uTrailColor,p*.28);
          ground=mix(ground,pathSample.rgb*mix(vec3(.48,.43,.34),vec3(.67,.65,.53),ford)*(1.-wetBank*.18),max(trail,max(ford*.85,wetBank*.65)));
          ${high ? 'surfaceRelief=mix(surfaceRelief,pathSample.a*.15,max(trail,ford));' : ''}
        }
        ground=mix(ground,cliffScan*.65,clamp(cliffWeight+smoothstep(135.,205.,vGround.y)*.3,0.,1.));
        float snow=smoothstep(175.,235.,vGround.y+n*22.)*(1.-smoothstep(.25,.65,slope));
        ground=mix(ground,vec3(.76,.81,.8),snow);
      `}
      diffuseColor.rgb=ground;
    `);
    if (high) shader.fragmentShader=shader.fragmentShader.replace('#include <normal_fragment_maps>', `
      #include <normal_fragment_maps>
      vec2 heightGradient=vec2(dFdx(surfaceRelief),dFdy(surfaceRelief));
      vec3 sx=dFdx(-vViewPosition),sy=dFdy(-vViewPosition);
      vec3 rx=cross(sy,normal),ry=cross(normal,sx);
      float determinant=dot(sx,rx);
      normal=normalize(abs(determinant)*normal-sign(determinant)*(heightGradient.x*rx+heightGradient.y*ry));
    `);
  };
  terrainMaterial.customProgramCacheKey = () => `roaming-terrain-${id}-${quality}`;
  const terrain = new THREE.Mesh(terrainGeometry, terrainMaterial);
  terrain.name = 'Continuous mountain and valley terrain'; terrain.receiveShadow = true; group.add(terrain);
  const architecture = sand ? null : createHighlandLandmarks({heightAt,quality});
  if(architecture) {group.add(architecture.group);colliders.push(...architecture.colliders);}

  function batch(geometry: THREE.BufferGeometry, surface: THREE.Material, count: number,
    place: (object: THREE.Object3D, index: number) => void, shadow = false, variation = 0) {
    const objects = new THREE.InstancedMesh(geometry, surface, count);
    for (let i = 0; i < count; i++) {
      dummy.position.set(0, 0, 0); dummy.rotation.set(0, 0, 0); dummy.scale.set(1, 1, 1);
      place(dummy, i); dummy.updateMatrix(); objects.setMatrixAt(i, dummy.matrix);
      if (variation) {
        const shade = 1 - variation + rand() * variation * 1.4;
        objects.setColorAt(i, new THREE.Color().setRGB(shade, shade * (.93 + rand() * .1), shade));
      }
    }
    objects.instanceMatrix.needsUpdate = true; objects.castShadow = shadow;
    objects.receiveShadow = true; objects.computeBoundingSphere(); batches.push(objects); group.add(objects); return objects;
  }
  const rockMaterial = material(sand ? '#ac7850' : '#9b9c88');
  rockMaterial.map = cliffColor;
  if (high) { rockMaterial.bumpMap = cliffHeight; rockMaterial.bumpScale = .24; }
  for (let variant = 0; variant < 4; variant++) {
    const rockGeometry = ownGeometry(new THREE.IcosahedronGeometry(1, high ? 2 : 0));
    const vertices = rockGeometry.attributes.position;
    for (let i = 0; i < vertices.count; i++) {
      const x = vertices.getX(i), y = vertices.getY(i), z = vertices.getZ(i);
      const erosion = 1 + noise(x * 3.1 + variant * 8, z * 2.7 + y * 1.9) * .23;
      vertices.setXYZ(i, x * erosion + y * .17, y * erosion * (.65 + variant * .085), z * erosion);
    }
    rockGeometry.computeVertexNormals();
    batch(rockGeometry, rockMaterial, high ? 150 : 35, (object, i) => {
    const radius = i < 28 ? 190 : 1150;
    let x = (rand() - .5) * radius * 2, z = (rand() - .5) * radius * 2 - 80;
    if(reserved(x,z,3)) {object.scale.setScalar(0);return;}
    if (sand && Math.abs(x - pathX(z)) < 7) x += x < pathX(z) ? -13 : 13;
    if (!sand && Math.abs(x - brookX(z)) < 15) x += 20;
    const size = .35 + Math.pow(rand(), 3) * (sand ? 7 : 3.8);
    const spread = size * 1.2;
    const ground = [heightAt(x, z), heightAt(x-spread,z),heightAt(x+spread,z),heightAt(x,z-spread),heightAt(x,z+spread)];
    // Reject sheer faces; bury the foot below the lowest footprint sample.
    // Center-only placement made rocks visibly hover over the downhill side.
    if (Math.max(...ground) - Math.min(...ground) > size * 1.25) { object.scale.setScalar(0); return; }
    object.position.set(x, Math.min(...ground) - size * .08, z);
    object.rotation.set(rand() * .4, rand() * TAU, rand() * .3);
    object.scale.set(size * (1 + rand() * .6), size * (.6 + rand() * .45), size);
    if(size>.85) {
      object.updateMatrix();const probe=new THREE.Vector3();let exposed=false;
      for(let vertex=0;vertex<vertices.count;vertex++) {
        probe.fromBufferAttribute(vertices,vertex).applyMatrix4(object.matrix);
        if(probe.y>heightAt(probe.x,probe.z)+.12) {exposed=true;break;}
      }
      if(exposed) collider(x,z,Math.max(object.scale.x,object.scale.z)*.82);
      else object.scale.setScalar(0);
    }
    }, high, .32);
  }

  // Both grass and crowns sway in one shader; rooted geometry stays anchored.
  function windMaterial(color: THREE.ColorRepresentation, crown = false, diffuse = false, meadow?: ReturnType<typeof meadowBands>[number]) {
    const surface = ownMaterial(high && !diffuse ? new THREE.MeshStandardMaterial({ color, roughness: 1, side: THREE.DoubleSide })
      : new THREE.MeshLambertMaterial({ color, side: THREE.DoubleSide }));
    surface.emissive.set(color).multiplyScalar(crown ? .08 : .025);
    surface.onBeforeCompile = shader => {
      shader.uniforms.uWorldTime = time;
      if (meadow) shader.uniforms.uMeadowRider={value:previousPlayer};
      shader.vertexShader = `uniform float uWorldTime;\nvarying float vTip;\n${meadow ? 'uniform vec3 uMeadowRider;\n' : ''}` + shader.vertexShader;
      shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', `
        #include <begin_vertex>
        vec3 anchor=vec3(0.);
        #ifdef USE_INSTANCING
          anchor=instanceMatrix[3].xyz;
        #endif
        float wave=sin(uWorldTime*1.6+anchor.x*.045+anchor.z*.06+position.y*2.);
        float gust=sin(uWorldTime*.63+anchor.x*.012+anchor.z*.018);
        float tip=max(position.y,0.);
        transformed.x+=(wave*.12+gust*.17)*tip*tip*${meadow ? '.5' : crown ? '.035' : '1.'};
        transformed.z+=sin(uWorldTime*1.3+anchor.x*.08)*tip*tip*${crown ? '.02' : '.1'};
        ${meadow ? `
          float d=distance(anchor.xz,uMeadowRider.xz);
          float cover=1.-smoothstep(${meadow.fade}.,${meadow.outer}.,d);
          ${meadow.inner ? `cover*=smoothstep(${meadow.inner}.,${meadow.inner+9}.,d);` : ''}
          transformed*=cover;
        ` : ''}
        vTip=clamp(position.y,0.,1.);
      `);
      shader.fragmentShader = 'varying float vTip;\n' + shader.fragmentShader;
      shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>',
        `#include <color_fragment>\ndiffuseColor.rgb*=mix(${meadow ? '.82,1.02' : '.62,1.08'},vTip);`);
    };
    surface.customProgramCacheKey = () => `roaming-wind-${crown}-${meadow?.outer ?? 0}`;
    return surface;
  }
  const blade = ownGeometry(new THREE.BufferGeometry());
  const bladeVertices:number[]=[],bladeIndices:number[]=[];
  for(let stem=0;stem<(high ? 3 : 1);stem++) {
    const angle=stem*2.2,base=bladeVertices.length/3,dx=Math.cos(angle),dz=Math.sin(angle);
    for(let level=0;level<3;level++) {
      const y=level*.33,width=.035*(1-level/3),bend=y*y*.19;
      for(const side of [-1,1]) bladeVertices.push((bend+side*width)*dx+stem*.07,y,(bend+side*width)*dz);
      if(level<2){const n=base+level*2;bladeIndices.push(n,n+1,n+2,n+1,n+3,n+2);}
    }
    bladeVertices.push(.26*dx+stem*.07,.87+stem*.06,.26*dz);bladeIndices.push(base+4,base+5,base+6);
  }
  blade.setAttribute('position',new THREE.Float32BufferAttribute(bladeVertices,3));blade.setIndex(bladeIndices);blade.computeVertexNormals();
  function meadowInstances(geometry:THREE.BufferGeometry,surface:THREE.Material,capacity:number,name:string) {
    const mesh=new THREE.InstancedMesh(ownGeometry(geometry),surface,capacity);
    mesh.name=name;mesh.count=0;mesh.frustumCulled=false;mesh.receiveShadow=true;
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    batches.push(mesh);group.add(mesh);
    const slots:{index:number}[]=[];
    let first=Infinity,last=-1;
    const dirty=(i:number)=>{first=Math.min(first,i);last=Math.max(last,i);};
    function upload(attribute:THREE.InstancedBufferAttribute) {
      const start=first*attribute.itemSize, end=(last+1)*attribute.itemSize;
      const pending=attribute.updateRanges[0];
      if(pending) {
        const limit=Math.max(end,pending.start+pending.count);
        pending.start=Math.min(start,pending.start);
        pending.count=limit-pending.start;
      } else attribute.addUpdateRange(start,end-start);
      attribute.needsUpdate=true;
    }
    return {
      add(matrix:THREE.Matrix4,color?:THREE.Color) {
        const slot={index:slots.length};
        slots.push(slot);
        mesh.setMatrixAt(slot.index,matrix);
        if(color) {
          const initial=!mesh.instanceColor;
          mesh.setColorAt(slot.index,color);
          if(initial) mesh.instanceColor!.setUsage(THREE.DynamicDrawUsage);
        }
        dirty(slot.index);
        return slot;
      },
      remove(slot:{index:number}) {
        const tail=slots.pop()!;
        if(tail===slot) return;
        const i=slot.index,j=tail.index;
        mesh.instanceMatrix.array.copyWithin(i*16,j*16,j*16+16);
        mesh.instanceColor?.array.copyWithin(i*3,j*3,j*3+3);
        slots[i]=tail;tail.index=i;dirty(i);
      },
      flush() {
        mesh.count=slots.length;
        if(last<first) return;
        upload(mesh.instanceMatrix);
        if(mesh.instanceColor) upload(mesh.instanceColor);
        first=Infinity;last=-1;
      }
    };
  }
  const meadowStreams: ReturnType<typeof createMeadowTileStream>[]=[];
  const meadowUploads:(()=>void)[]=[];
  if(sand) batch(blade,windMaterial('#8a7651'),high ? 2600 : 250,object=>{
    const near = rand() < .68, radius = near ? 165 : 620;
    let x = (rand() - .5) * radius * 2, z = (rand() - .5) * radius * 2 - (near ? 25 : 150);
    if (Math.abs(x - pathX(z)) < 2.6 && rand() > .18) x += x < pathX(z) ? -2 : 2;
    const y = heightAt(x, z);
    object.position.set(x, y - .035, z); object.rotation.y = rand() * TAU;
    object.scale.set(.65 + rand() * .7, .2 + rand() * .45, .65+rand()*.7);
  },false,.3);
  else for(const band of meadowBands(high)) {
    const surface=windMaterial('#ffffff',false,true,band);
    surface.vertexColors=true;surface.emissive.set('#687347').multiplyScalar(.06);
    const color=new THREE.Color();
    const allowed=(x:number,z:number)=>Math.abs(x-pathX(z))>1.3+noise(x*.3,z*.2)*.48
      && Math.abs(x-brookX(z))>brookWidth(z)+.15 && !reserved(x,z,0);
    type Slot=ReturnType<ReturnType<typeof meadowInstances>['add']>;
    const stream=createMeadowTileStream(band,tile=>{
      const blades:Slot[]=[], heads:Slot[]=[];
      visitMeadowTile(tile,band,allowed,plant=>{
        const {x,z,tint,width,height,rotation}=plant, y=heightAt(x,z);
        if (y>155 || Math.abs(heightAt(x+.7,z)-y)>.48 || Math.abs(heightAt(x,z+.7)-y)>.48) return;
        dummy.position.set(x,y-.035,z);dummy.rotation.set(0,rotation,0);dummy.scale.set(width,height,width);dummy.updateMatrix();
        blades.push(grass.add(dummy.matrix,color.setRGB(.68+tint*.32,.83+tint*.15,.65+tint*.31)));
        if(seeds && plant.variant) heads.push(seeds.add(dummy.matrix));
      });
      return {blades,heads};
    },({blades,heads})=>{
      for(const slot of blades) grass.remove(slot);
      if(seeds) for(const slot of heads) seeds.remove(slot);
    });
    const grass=meadowInstances(createMeadowBlades(band.inner ? 3 : high ? 7 : 6),surface,stream.capacity,
      band.inner ? 'Highland meadow distant blades' : 'Highland meadow near blades');
    const seeds=band.inner ? undefined : meadowInstances(createMeadowSeedHeads(),surface,stream.seedCapacity,'Highland meadow seed heads');
    stream.setCenter(previousPlayer);
    while(stream.step()) { /* populate the first frame */ }
    grass.flush();seeds?.flush();
    meadowStreams.push(stream);meadowUploads.push(grass.flush);if(seeds) meadowUploads.push(seeds.flush);
  }
  if(meadowStreams.length) {
    const update=budgetMeadowUpdates(meadowStreams);
    sceneryUpdates.push(position=>{
      update(position);
      for(const flush of meadowUploads) flush();
    });
  }

  // Clear, flowing water uses small PBR geometry, not a screen-space reflection pass.
  function addWater(geometry: THREE.BufferGeometry) {
    ownGeometry(geometry);
    const positions=geometry.attributes.position,depths=new Float32Array(positions.count);
    for(let i=0;i<positions.count;i++) depths[i]=Math.max(0,positions.getY(i)-heightAt(positions.getX(i),positions.getZ(i)));
    geometry.setAttribute('aWaterDepth',new THREE.BufferAttribute(depths,1));
    const surface = ownMaterial(high ? new THREE.MeshPhysicalMaterial({ color: '#3e7770', roughness: .34, metalness: .02, clearcoat: .24, side: THREE.DoubleSide,transparent:true,opacity:.62,depthWrite:false })
      : new THREE.MeshLambertMaterial({ color: '#3e7770', side: THREE.DoubleSide,transparent:true,opacity:.62,depthWrite:false }));
    surface.forceSinglePass = true;
    surface.onBeforeCompile = shader => {
      shader.uniforms.uWorldTime = time;
      shader.uniforms.uWaterPlayer = waterPlayer;shader.uniforms.uWaterMotion = waterMotion;
      shader.vertexShader = 'attribute float aWaterDepth;varying float vWaterDepth;varying vec3 vWater;\nvarying vec2 vWaterUv;\n' + shader.vertexShader;
      shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvWater=position;vWaterUv=uv;vWaterDepth=aWaterDepth;');
      shader.fragmentShader = 'uniform float uWorldTime;uniform vec3 uWaterPlayer;uniform float uWaterMotion;\nvarying float vWaterDepth;varying vec3 vWater;\nvarying vec2 vWaterUv;\n' + shader.fragmentShader;
      shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>', `
        #include <color_fragment>
        float wave=sin(vWater.z*1.7+vWater.x*.8+uWorldTime*2.7)*sin(vWater.x*2.2-uWorldTime*1.8);
        float distanceToRider=length(vWater.xz-uWaterPlayer.xz);
        float contact=(1.-smoothstep(.3,1.2,abs(vWater.y-uWaterPlayer.y)))*uWaterMotion;
        float ripple=sin(distanceToRider*10.-uWorldTime*8.)*exp(-distanceToRider*.7)*contact;
        float ford=1.-smoothstep(26.,50.,abs(vWater.z+65.));
        float edge=smoothstep(.67,1.,abs(vWaterUv.x*2.-1.));
        diffuseColor.rgb=mix(vec3(.035,.085,.072),vec3(.085,.13,.085),edge)+wave*.009;
        float foam=edge*smoothstep(.96,.999,sin(vWater.z*2.+uWorldTime*2.)*.5+.5);
        diffuseColor.rgb=mix(diffuseColor.rgb,vec3(.33,.4,.34),foam*.14);
        diffuseColor.rgb+=ripple*.12+max(ripple,0.)*vec3(.22,.24,.21);
        diffuseColor.a*=mix(.85,.5,ford)*(1.-smoothstep(.78,1.,abs(vWaterUv.x*2.-1.)))*smoothstep(.015,.17,vWaterDepth);
      `);
      if (high) shader.fragmentShader = shader.fragmentShader.replace('#include <normal_fragment_maps>', `
        #include <normal_fragment_maps>
        normal=normalize(normal+vec3(sin(vWater.x*2.4+uWorldTime*2.)*.055+ripple*.15,0.,cos(vWater.z*2.-uWorldTime*2.8)*.055+ripple*.15));
      `);
    };
    surface.customProgramCacheKey = () => 'roaming-water';
    const water = new THREE.Mesh(geometry, surface); water.name = 'Flowing water'; water.receiveShadow = true; group.add(water);
  }

  if (sand) {
    // Scanned, fractured wall sections sit partly inside the eroded heightfield.
    // Low uses an 800-triangle derivative, rather than the full near mesh.
    loadModel(`weathered-face-${quality}`,parts=>{
      const face=material('#c9ab88');face.map=surfaceMap('rock-face','color');
      if(face instanceof THREE.MeshStandardMaterial) {face.normalMap=surfaceMap('rock-face','normal');face.normalScale.set(.75,.75);}
      for(const part of parts) batch(part.geometry,face,high ? 42 : 15,(object,i)=>{
        const side=i%2 ? -1 : 1,z=-42-Math.floor(i/2)*(high ? 32 : 85)+(rand()-.5)*23;
        const height=12+rand()*20,center=canyonX(z),floor=heightAt(center,z);
        let shoulder=46;
        for(let r=38;r<=96;r+=1.5) {shoulder=r;if(heightAt(center+side*r,z)>floor+6)break;}
        const x=center+side*(shoulder-height*.12);
        const bed=Math.min(heightAt(x,z),heightAt(x-4,z),heightAt(x+4,z),heightAt(x,z-5),heightAt(x,z+5));
        object.position.set(x,bed-height*.16,z);object.rotation.set((rand()-.5)*.2,-side*Math.PI*.32+(rand()-.5)*.55,(rand()-.5)*.12);
        object.scale.set(height*(.75+rand()*.45),height,height*(.65+rand()*.3));object.updateMatrix();
        const vertex=part.geometry.attributes.position,probe=new THREE.Vector3();let exposed=false;
        for(let j=0;j<vertex.count;j++) {
          probe.fromBufferAttribute(vertex,j).applyMatrix4(object.matrix);
          if(probe.y>heightAt(probe.x,probe.z)+.12) {exposed=true;break;}
        }
        if(exposed)collider(x,z,height*.38);else object.scale.setScalar(0);
      },high,.17).name='Weathered canyon face';
    });
    const talus=ownGeometry(new THREE.DodecahedronGeometry(1,0));
    const talusMaterial=material('#ac9474');talusMaterial.map=cliffColor;
    batch(talus,talusMaterial,high ? 400 : 70,object=>{
      const side=rand()<.5 ? -1 : 1,z=-(rand()*880+12),x=canyonX(z)+side*(42+rand()*15),size=.3+Math.pow(rand(),2)*2.7;
      const bed=Math.min(heightAt(x,z),heightAt(x-size,z),heightAt(x+size,z),heightAt(x,z-size),heightAt(x,z+size));
      object.position.set(x,bed+size*.23,z);object.rotation.set(rand()*.6,rand()*TAU,rand()*.4);object.scale.set(size,size*.52,size*(.65+rand()*.5));
      if(size>.85) {
        object.updateMatrix();const vertex=talus.attributes.position,probe=new THREE.Vector3();let exposed=false;
        for(let j=0;j<vertex.count;j++) {probe.fromBufferAttribute(vertex,j).applyMatrix4(object.matrix);if(probe.y>heightAt(probe.x,probe.z)+.12){exposed=true;break;}}
        if(exposed)collider(x,z,size*.78);else object.scale.setScalar(0);
      }
    },high,.27).name='Canyon scree';
    const cactusGeometry = ownGeometry(new THREE.CylinderGeometry(.8, 1, 1, 9));
    const cacti: {x:number;z:number;h:number;side:number}[] = [];
    for (let i = 0; i < (high ? 200 : 85); i++) {
      let x = (rand() - .5) * 1500, z = (rand() - .5) * 1800;
      if (Math.abs(x - pathX(z)) < 12) x += 22;
      const h = 1.8 + rand() * 3.2; cacti.push({x,z,h,side:rand()<.5 ? -1 : 1}); collider(x,z,h*.08);
    }
    batch(cactusGeometry, material('#64735a'), cacti.length * 3, (object,i) => {
      const {x,z,h,side} = cacti[Math.floor(i/3)], part=i%3, y=heightAt(x,z), r=h*.065;
      if (!part) { object.position.set(x,y+h*.5,z); object.scale.set(r,h,r); }
      else if (part===1) { object.position.set(x+side*h*.16,y+h*.52,z); object.rotation.z=Math.PI/2; object.scale.set(r*.72,h*.34,r*.72); }
      else { object.position.set(x+side*h*.32,y+h*.66,z); object.scale.set(r*.72,h*.3,r*.72); }
    },high);
    for (const [x,z,size] of [[150,-230,1],[-290,210,1.6],[410,-630,1.8]]) {
      const points: THREE.Vector3[] = [];
      const base=heightAt(x,z),left=heightAt(x+15*size,z),right=heightAt(x-15*size,z);
      for (let i=0;i<=20;i++) {
        const a=i/20*Math.PI;
        points.push(new THREE.Vector3(Math.cos(a)*15,Math.sin(a)*22+(THREE.MathUtils.lerp(left,right,i/20)-base)/size,Math.sin(a*3)*1.4));
      }
      const geometry=ownGeometry(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points),32,3.6,7,false));
      const archUv=geometry.attributes.uv;
      for(let i=0;i<archUv.count;i++) archUv.setXY(i,archUv.getX(i)*12,archUv.getY(i)*2);
      const arch=new THREE.Mesh(geometry,rockMaterial);arch.name='Eroded sandstone arch';
      arch.position.set(x,base-1,z);arch.scale.setScalar(size);arch.castShadow=true;arch.receiveShadow=true;group.add(arch);
      collider(x-15*size,z,3.6*size);collider(x+15*size,z,3.6*size);
    }
    const oasis = new THREE.CircleGeometry(22, high ? 64 : 32); oasis.rotateX(-Math.PI/2); oasis.translate(-58,-1,-285); addWater(oasis);
    // Reed beds around the sheltered pool.
    batch(blade,windMaterial('#788750'),high ? 900 : 300,object=>{
      const a=rand()*TAU,r=20+rand()*14,x=-58+Math.cos(a)*r,z=-285+Math.sin(a)*r;
      object.position.set(x,heightAt(x,z),z);object.rotation.y=rand()*TAU;object.scale.set(1,1+rand(),1);
    });
  } else {
    const trunkGeometry=ownGeometry(new THREE.CylinderGeometry(.38,1,1,high ? 9 : 6,high ? 4 : 1,true));
    const trunkVertices=trunkGeometry.attributes.position;
    for(let i=0;i<trunkVertices.count;i++) {
      const x=trunkVertices.getX(i),y=trunkVertices.getY(i),z=trunkVertices.getZ(i);
      const ridge=1+noise(x*9+z,y*12)*.09;
      trunkVertices.setXYZ(i,x*ridge+(y+.5)*(y+.5)*.09,y,z*ridge);
    }
    trunkGeometry.computeVertexNormals();
    const bark=material('#b1aa95');
    bark.map=surfaceMap('bark','color');bark.map.repeat.set(2,5);
    if (high) { bark.bumpMap=surfaceMap('bark','height');bark.bumpScale=.12;bark.bumpMap.repeat.copy(bark.map.repeat); }
    const trees: {x:number;z:number;h:number;pine:boolean;variant:number;width:number}[]=[];
    const count=high ? 1250 : 320;
    const groves=[[-48,-37],[-76,-71],[79,-62],[-136,-186],[128,-205],[40,45]];
    for(let i=0;i<count;i++) {
      const near=i<(high ? 400 : 110), radius=near ? 380 : 1150;
      const patch=Math.floor(i/7),angle=rand()*TAU,spread=Math.sqrt(rand())*(near ? 34 : 90);
      let x=noise(patch*1.37,18)*radius+Math.cos(angle)*spread;
      let z=noise(patch*1.13,57)*radius+Math.sin(angle)*spread-(near ? 110 : 40);
      if(i<18) {const grove=groves[Math.floor(i/3)];x=grove[0]+Math.cos(angle)*9;z=grove[1]+Math.sin(angle)*9;}
      const viewOpening=z<10&&z>-500&&Math.abs(x-(8-z*.04))<18+Math.max(0,-z)*.075;
      if(viewOpening||vista(x,z)||reserved(x,z,5)||Math.hypot(x,z-8)<18||Math.abs(x-brookX(z))<16||Math.abs(x-pathX(z))<2.5) continue;
      const y=heightAt(x,z);if(y>145) continue;
      const h=8+Math.pow(rand(),.7)*(near ? 14 : 24),pine=rand()<(i<18 ? .7 : near ? .26 : .52),variant=Math.floor(rand()*3),width=.74+rand()*.5;
      trees.push({x,z,h,pine,variant,width});collider(x,z,highlandTrunkRadius(h));
    }
    const understoryHabitat=(x:number,z:number)=>!reserved(x,z,1.5) && Math.abs(x-brookX(z))>brookWidth(z)+1
      && Math.abs(x-pathX(z))>2.4 && heightAt(x,z)<137;
    const understorySpawnClearance=8;
    const {shrubs,ferns,saplings}=planHighlandUnderstory(trees,high,understoryHabitat,
      (x,z)=>understoryHabitat(x,z) && !vista(x,z) && Math.hypot(x,z-8)>understorySpawnClearance);
    for(const {x,z,height} of saplings) collider(x,z,highlandTrunkRadius(height),understorySpawnClearance);
    const bushes=shrubs.filter(shrub=>!shrub.basal);
    const basalShrubs=shrubs.filter(shrub=>shrub.basal);
    const pines=trees.filter(tree=>tree.pine),deciduous=trees.filter(tree=>!tree.pine);
    const conifers=[...pines.map((tree,i)=>({...tree,rotation:i*2.39996,tint:(i*.61803)%1})),
      ...saplings.map(plant=>({...plant,h:plant.height}))];
    batch(trunkGeometry,bark,conifers.length,(object,i)=>{
      const {x,z,h}=conifers[i];object.position.set(x,heightAt(x,z)+h*.31,z);object.scale.set(h*.029,h*.62,h*.029);
    },high,.25).name='Highland conifer trunks';
    const branchGeometry=high ? ownGeometry(new THREE.CylinderGeometry(.25,1,1,6,1,true)) : trunkGeometry;
    if (high) batch(branchGeometry,bark,pines.length*2,(object,i)=>{
      const {x,z,h}=pines[Math.floor(i/2)],a=i*2.4,reach=h*.1;
      const start=new THREE.Vector3(x,heightAt(x,z)+h*.4,z);
      const end=new THREE.Vector3(x+Math.sin(a)*reach,start.y+h*.21,z+Math.cos(a)*reach);
      const direction=end.clone().sub(start);
      object.position.copy(start).addScaledVector(direction,.5);
      object.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),direction.clone().normalize());
      object.scale.set(h*.009,direction.length(),h*.009);
    },high,.25);
    const needles=windMaterial('#ffffff',true);
    needles.side=THREE.FrontSide;needles.vertexColors=true;needles.emissive.set('#405537').multiplyScalar(.045);
    const needleTint=new THREE.Color();
    for(let variant=0;variant<3;variant++) {
      const subset=conifers.filter(t=>t.variant===variant);
      const crowns=batch(ownGeometry(createPineCrown(variant,high)),needles,subset.length,(object,i)=>{
        const {x,z,h,width,rotation}=subset[i];object.position.set(x,heightAt(x,z),z);object.rotation.y=rotation;
        object.scale.set(h*width,h,h*width);
      },high);
      crowns.name='Highland tiered conifer crowns';
      subset.forEach(({tint},i)=>crowns.setColorAt(i,needleTint.setRGB(.64+tint*.31,.83+tint*.12,.73+(1-tint)*.24)));
    }
    // Camera-facing baked LODs retain the original branching silhouettes in the
    // distance. Only six close trees use the scanned, decimated 3D geometry.
    const treeCards:{tree:typeof trees[number];mesh:THREE.InstancedMesh;index:number}[]=[];
    function treeTransform(object: THREE.Object3D, tree: typeof trees[number], visible=true) {
      object.position.set(tree.x,heightAt(tree.x,tree.z),tree.z);object.rotation.set(0,0,0);
      object.scale.set(tree.h*tree.width,tree.h,tree.h*tree.width);if(!visible)object.scale.setScalar(0);
    }
    for(let variant=0;variant<4;variant++) {
      const subset=deciduous.filter((_,i)=>i%4===variant);
      const surface=ownMaterial(new THREE.MeshBasicMaterial({map:surfaceMap('tree-atlas','color'),color:'#e8dfb8',alphaTest:.36,side:THREE.DoubleSide}));
      surface.onBeforeCompile=shader=>{
        shader.uniforms.uWorldTime=time;
        shader.vertexShader='uniform float uWorldTime;\n'+shader.vertexShader;
        shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>',`
          #include <begin_vertex>
          vec3 center=(modelMatrix*instanceMatrix*vec4(0.,0.,0.,1.)).xyz;
          vec3 facing=cameraPosition-center;vec2 right=normalize(vec2(facing.z,-facing.x));
          float sway=sin(uWorldTime*.8+center.x*.07)*position.y*position.y*.006;
          transformed.xz=right*(position.x+sway);
        `);
      };
      surface.customProgramCacheKey=()=> 'landscape-tree-impostor';
      const mesh=batch(atlasCard([.721,.839,.712,.851][variant],variant,false),surface,subset.length,(object,i)=>treeTransform(object,subset[i]),false,.14);
      subset.forEach((tree,index)=>treeCards.push({tree,mesh,index}));
    }
    if(high) loadModel('golden-tree',parts=>{
      const nearMeshes=parts.map(part=>{
        const leaf=part.name.includes('Golden_leaves'),surface=windMaterial('#ffffff',true);
        surface.map=leaf ? surfaceMap('leaf','color') : bark.map;
        if(leaf) {surface.map!.flipY=false;surface.alphaTest=.35;surface.alphaToCoverage=true;} else surface.side=THREE.FrontSide;
        return batch(part.geometry,surface,6,object=>object.scale.setScalar(0),true,.12);
      });
      const last=new THREE.Vector3(Infinity,0,Infinity);
      const refresh=(position:THREE.Vector3)=>{
        if(last.distanceToSquared(position)<18*18)return;last.copy(position);
        const nearest=deciduous.map(tree=>({tree,d:(tree.x-position.x)**2+(tree.z-position.z)**2})).filter(item=>item.d<110*110).sort((a,b)=>a.d-b.d).slice(0,6).map(item=>item.tree);
        const close=new Set(nearest);
        for(const record of treeCards) {
          treeTransform(dummy,record.tree,!close.has(record.tree));dummy.updateMatrix();record.mesh.setMatrixAt(record.index,dummy.matrix);record.mesh.instanceMatrix.needsUpdate=true;
        }
        for(const mesh of nearMeshes) {
          for(let i=0;i<6;i++) {
            if(nearest[i])treeTransform(dummy,nearest[i]);else dummy.scale.setScalar(0);
            dummy.updateMatrix();mesh.setMatrixAt(i,dummy.matrix);
          }
          mesh.instanceMatrix.needsUpdate=true;mesh.computeBoundingSphere();
        }
      };
      refresh(previousPlayer);sceneryUpdates.push(refresh);
    });
    function bushTransform(object:THREE.Object3D,bush:typeof bushes[number],visible=true) {
      const h=visible ? bush.height : 0;
      object.position.set(bush.x,heightAt(bush.x,bush.z)-.015,bush.z);object.rotation.set(0,bush.rotation,0);
      object.scale.set(h*bush.width,h,h*bush.width);
    }
    const brushTint=new THREE.Color();
    function colorBush(mesh:THREE.InstancedMesh,index:number,{variant,tint}:typeof bushes[number]){
      mesh.setColorAt(index,brushTint.setRGB(.62+tint*.32+variant*.045,.78+tint*.2,.63+(1-tint)*.27));
    }
    const brushCards:{bush:typeof bushes[number];mesh:THREE.InstancedMesh;index:number}[]=[];
    const shrubLeaves=windMaterial('#ffffff',true);
    shrubLeaves.vertexColors=true;shrubLeaves.side=THREE.FrontSide;
    shrubLeaves.emissive.set('#47643b').multiplyScalar(.07);
    for(let variant=0;variant<4;variant++) {
      const basal=basalShrubs.filter(shrub=>shrub.variant===variant);
      const volumes=batch(ownGeometry(createWoodlandShrub(variant,high)),shrubLeaves,basal.length,(object,i)=>bushTransform(object,basal[i]));
      volumes.name='Highland basal shrubs';
      basal.forEach((bush,i)=>colorBush(volumes,i,bush));
      const subset=bushes.filter(bush=>bush.variant===variant),surface=windMaterial('#d1d9b7',true,true);
      surface.map=surfaceMap('bush-atlas','color');surface.alphaTest=.35;surface.alphaToCoverage=high;
      const mesh=batch(atlasCard([1.34,1.15,1.45,1.24][variant],variant),surface,subset.length,(object,i)=>bushTransform(object,subset[i]));
      mesh.name='Highland shrub colonies';
      subset.forEach((bush,index)=>{brushCards.push({bush,mesh,index});colorBush(mesh,index,bush);});
    }
    if(high) loadModel('meadow-bushes',parts=>{
      const surface=windMaterial('#d3d8b8',true,true);surface.map=surfaceMap('bush','color');surface.map.flipY=false;surface.alphaTest=.35;surface.alphaToCoverage=true;
      const meshes=parts.map(part=>batch(part.geometry,surface,5,object=>object.scale.setScalar(0),false,.2));
      const last=new THREE.Vector3(Infinity,0,Infinity);
      const refresh=(position:THREE.Vector3)=>{
        if(last.distanceToSquared(position)<18*18)return;last.copy(position);
        const close=new Set<typeof bushes[number]>();
        meshes.forEach((mesh,variant)=>{
          const nearest=bushes.filter(bush=>bush.variant%parts.length===variant).map(bush=>({bush,d:(bush.x-position.x)**2+(bush.z-position.z)**2})).filter(item=>item.d<45*45).sort((a,b)=>a.d-b.d).slice(0,5).map(item=>item.bush);
          for(let i=0;i<5;i++) {
            if(nearest[i]) {close.add(nearest[i]);bushTransform(dummy,nearest[i]);colorBush(mesh,i,nearest[i]);}else dummy.scale.setScalar(0);
            dummy.updateMatrix();mesh.setMatrixAt(i,dummy.matrix);
          }
          mesh.instanceMatrix.needsUpdate=true;mesh.computeBoundingSphere();
          if(mesh.instanceColor)mesh.instanceColor.needsUpdate=true;
        });
        for(const record of brushCards) {
          bushTransform(dummy,record.bush,!close.has(record.bush));dummy.updateMatrix();record.mesh.setMatrixAt(record.index,dummy.matrix);record.mesh.instanceMatrix.needsUpdate=true;
        }
      };
      refresh(previousPlayer);sceneryUpdates.push(refresh);
    });
    const waterPositions:number[]=[],waterUvs:number[]=[],waterIndices:number[]=[];
    const waterSteps=high ? 640 : 360,waterAcross=high ? 8 : 6,waterRow=waterAcross+1;
    for(let i=0;i<=waterSteps;i++) {
      const z=-EXTENT+i/waterSteps*EXTENT*2,x=brookX(z);
      for(let j=0;j<=waterAcross;j++) {const side=j/waterAcross*2-1;waterPositions.push(x+side*brookWidth(z),brookY(z),z);waterUvs.push(j/waterAcross,i/waterSteps);}
      if(i<waterSteps) for(let j=0;j<waterAcross;j++) {const a=i*waterRow+j;waterIndices.push(a,a+waterRow,a+1,a+1,a+waterRow,a+waterRow+1);}
    }
    const water=new THREE.BufferGeometry();water.setAttribute('position',new THREE.Float32BufferAttribute(waterPositions,3));
    water.setAttribute('uv',new THREE.Float32BufferAttribute(waterUvs,2));water.setIndex(waterIndices);water.computeVertexNormals();addWater(water);
    const pebbles=ownGeometry(new THREE.IcosahedronGeometry(.5,0)),gravel=material('#b5ac8c');gravel.map=cliffColor;
    batch(pebbles,gravel,high ? 90 : 30,object=>{
      const z=-65+(rand()-.5)*26,x=brookX(z)+(rand()-.5)*23,size=.16+rand()*.55;
      object.position.set(x,heightAt(x,z)+.015,z);object.rotation.set(0,rand()*TAU,0);object.scale.set(size,size*.23,size*(.65+rand()*.5));
    },false,.22);
    const fern=new THREE.BufferGeometry(),fernVertices:number[]=[],fernColors:number[]=[];
    const leafletColor=new THREE.Color();
    for(let i=0;i<6;i++) {
      const a=i*2.39996,dx=Math.cos(a),dz=Math.sin(a),length=.66+Math.sin(i*2.9)*.14;
      const point=(t:number,side:number)=>fernVertices.push(dx*t*length-dz*side,Math.sin(t*2.55)*(.32+i*.018),dz*t*length+dx*side);
      for(let j=1;j<6;j++) {
        const t=j/7;
        for(const side of [-1,1]) {
          point(t-.09,0);point(t+.085,side*Math.sin(t*Math.PI)*.17);point(t+.095,0);
          leafletColor.setHSL(.22+i*.012,.31,.25+j*.021);
          for(let k=0;k<3;k++) fernColors.push(leafletColor.r,leafletColor.g,leafletColor.b);
        }
      }
    }
    fern.setAttribute('position',new THREE.Float32BufferAttribute(fernVertices,3));
    fern.setAttribute('color',new THREE.Float32BufferAttribute(fernColors,3));fern.computeVertexNormals();ownGeometry(fern);
    const fernSurface=windMaterial('#ffffff',false,true);fernSurface.vertexColors=true;
    fernSurface.emissive.set('#6a844b').multiplyScalar(.055);
    batch(fern,fernSurface,ferns.length,(object,i)=>{
      const {x,z,height,width,rotation}=ferns[i];
      object.position.set(x,heightAt(x,z)-.12,z);object.rotation.y=rotation;object.scale.set(width*.88,height/.38,width*.88);
    },false,.22).name='Highland woodland-edge ferns';
  }

  const moteCount=high ? 320 : 100,motePositions=new Float32Array(moteCount*3);
  for(let i=0;i<moteCount;i++) {motePositions[i*3]=(rand()-.5)*180;motePositions[i*3+1]=1+rand()*9;motePositions[i*3+2]=(rand()-.5)*180;}
  const moteGeometry=ownGeometry(new THREE.BufferGeometry());moteGeometry.setAttribute('position',new THREE.BufferAttribute(motePositions,3));
  const moteSurface=ownMaterial(new THREE.ShaderMaterial({
    uniforms:{uWorldTime:time,uTint:{value:new THREE.Color(sand ? '#ddbb8c' : '#cbd1a9')}},
    vertexShader:`uniform float uWorldTime;varying float vFade;void main(){vec3 p=position;
      p.x=mod(p.x+uWorldTime*${sand ? '1.8' : '.5'}+90.,180.)-90.;p.y+=sin(uWorldTime*.5+position.x)*.5;
      vec4 view=modelViewMatrix*vec4(p,1.);vFade=(1.-smoothstep(40.,85.,length(p.xz)))*smoothstep(0.,4.,-view.z);
      gl_Position=projectionMatrix*view;gl_PointSize=clamp(30./max(-view.z,1.),1.,3.);}`,
    fragmentShader:`uniform vec3 uTint;varying float vFade;void main(){float a=1.-smoothstep(.1,.5,length(gl_PointCoord-.5));
      gl_FragColor=vec4(uTint,a*vFade*.24);#include <tonemapping_fragment>\n#include <colorspace_fragment>}`.replace(';#include',';\n#include'),
    transparent:true,depthWrite:false,
  }));
  const motes=new THREE.Points(moteGeometry,moteSurface);motes.frustumCulled=false;group.add(motes);
  const landmark=(x:number,z:number,label:string)=>({position:new THREE.Vector3(x,heightAt(x,z),z),label});
  const landmarks=sand ? [landmark(0,-130,'Redwater Canyon'),landmark(150,-230,'The Windcarved Arch'),landmark(-58,-285,'Stillwater Oasis'),landmark(-470,560,'Copperhead Rim')]
    : [landmark(0,-100,'Silverpine Forest'),landmark(brookX(-65),-65,'Willowbrook Ford'),landmark(-650,-650,'The Greyfang'),landmark(720,-820,'Snowcap Ridge')];
  landmarks.push(...(architecture?.landmarks??[]));
  return {
    group,heightAt,landmarks,colliders,spawn:new THREE.Vector3(0,heightAt(0,8),8),
    update:(dt,elapsed,playerPosition)=>{
      if(disposed)return;time.value=elapsed;
      const speed=Math.hypot(playerPosition.x-previousPlayer.x,playerPosition.z-previousPlayer.z)/Math.max(dt,1/120);
      waterMotion.value=THREE.MathUtils.damp(waterMotion.value,Math.min(speed*.18,1),5,Math.min(dt,.1));
      waterPlayer.value.copy(playerPosition);previousPlayer.copy(playerPosition);
      for(const refresh of sceneryUpdates)refresh(playerPosition);
      motes.position.set(playerPosition.x,heightAt(playerPosition.x,playerPosition.z),playerPosition.z);
    },
    dispose:()=>{if(disposed)return;disposed=true;architecture?.dispose();for(const g of geometries)g.dispose();for(const m of materials)m.dispose();for(const t of textures)t.dispose();for(const b of batches)b.dispose();group.clear();group.removeFromParent();},
  };
}
