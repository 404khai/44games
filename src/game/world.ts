import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { createHighlandLandmarks, HIGHLAND_SITES } from './highland-landmarks';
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
export function createWorld(id: WorldId, quality: Quality = 'high', softwareRenderer = false): World & { colliders: Collider[] } {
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
  function collider(x: number, z: number, radius: number) {
    if (Math.abs(x) <= 1000 && Math.abs(z) <= 1000 && Math.hypot(x, z - 8) > 12) colliders.push({ x, z, radius });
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
        vec3 ground=groundScan*mix(vec3(.45,.6,.37),vec3(.69,.77,.54),n);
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
  const architecture = sand ? null : createHighlandLandmarks({heightAt,quality,softwareRenderer});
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
  function windMaterial(color: THREE.ColorRepresentation, crown = false, diffuse = false) {
    const surface = ownMaterial(high && !diffuse ? new THREE.MeshStandardMaterial({ color, roughness: 1, side: THREE.DoubleSide })
      : new THREE.MeshLambertMaterial({ color, side: THREE.DoubleSide }));
    surface.emissive.set(color).multiplyScalar(crown ? .08 : .025);
    surface.onBeforeCompile = shader => {
      shader.uniforms.uWorldTime = time;
      shader.vertexShader = 'uniform float uWorldTime;\nvarying float vTip;\n' + shader.vertexShader;
      shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', `
        #include <begin_vertex>
        vec3 anchor=vec3(0.);
        #ifdef USE_INSTANCING
          anchor=instanceMatrix[3].xyz;
        #endif
        float wave=sin(uWorldTime*1.6+anchor.x*.045+anchor.z*.06+position.y*2.);
        float gust=sin(uWorldTime*.63+anchor.x*.012+anchor.z*.018);
        float tip=max(position.y,0.);
        transformed.x+=(wave*.12+gust*.17)*tip*tip*${crown ? '.035' : '1.'};
        transformed.z+=sin(uWorldTime*1.3+anchor.x*.08)*tip*tip*${crown ? '.02' : '.1'};
        vTip=clamp(position.y,0.,1.);
      `);
      shader.fragmentShader = 'varying float vTip;\n' + shader.fragmentShader;
      shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>',
        '#include <color_fragment>\ndiffuseColor.rgb*=mix(.62,1.08,vTip);');
    };
    surface.customProgramCacheKey = () => `roaming-wind-${crown}`;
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
  function placeGrass(object: THREE.Object3D) {
    const near = rand() < (sand ? .68 : .91), radius = near ? (sand ? 165 : 65) : 620;
    let x = (rand() - .5) * radius * 2, z = (rand() - .5) * radius * 2 - (near ? 25 : 150);
    if (Math.abs(x - pathX(z)) < (sand ? 2.6 : .85) && rand() > .18) x += x < pathX(z) ? -2 : 2;
    if (!sand && Math.abs(x - brookX(z)) < brookWidth(z)+.5) x = brookX(z) + (x < brookX(z) ? -1 : 1)*(brookWidth(z)+1.5);
    const y = heightAt(x, z);
    object.position.set(x, y - .035, z); object.rotation.y = rand() * TAU;
    object.scale.set(.65 + rand() * .7, (sand ? .2 : .42) + rand() * (sand ? .45 : .68), .65+rand()*.7);
    if(!sand&&reserved(x,z,-2)) object.scale.multiplyScalar(.25);
  }
  if(sand) batch(blade,windMaterial('#8a7651'),high ? 2600 : 250,placeGrass,false,.3);
  else for(let variant=0;variant<4;variant++) {
    const grass=windMaterial('#d5d8b8',false,true);grass.map=surfaceMap('grass-atlas','color');grass.alphaTest=.32;grass.alphaToCoverage=high;
    grass.emissive.set('#7c8655').multiplyScalar(.12);
    batch(atlasCard([1.38,1.11,.55,1.79][variant],variant,high),grass,high ? 6000 : 600,placeGrass,false,.2);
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
    // Irregular needle boughs, not solid cones. Alpha test writes normal depth
    // and shadows, avoiding the sorting and overdraw of blended tree sprites.
    const leafSize=high ? 128 : 64,leafPixels=new Uint8Array(leafSize*leafSize*4);
    for(let y=0;y<leafSize;y++) for(let x=0;x<leafSize;x++) {
      const u=x/(leafSize-1)*2-1,v=y/(leafSize-1),i=(y*leafSize+x)*4;
      const needle=Math.sin(v*100+Math.abs(u)*25)>.03;
      const inside=Math.abs(u)<Math.pow(Math.sin(v*Math.PI),.7);
      const shade=rand()*45;
      leafPixels[i]=155+shade;leafPixels[i+1]=185+shade;leafPixels[i+2]=120+shade;
      leafPixels[i+3]=inside&&(Math.abs(u)<.035||needle&&rand()>.12) ? 255 : 0;
    }
    const needleTexture=new THREE.DataTexture(leafPixels,leafSize,leafSize,THREE.RGBAFormat);
    needleTexture.colorSpace=THREE.SRGBColorSpace;needleTexture.magFilter=THREE.LinearFilter;
    needleTexture.minFilter=THREE.LinearMipmapLinearFilter;needleTexture.generateMipmaps=true;
    needleTexture.needsUpdate=true;textures.add(needleTexture);
    const pineVertices:number[]=[],pineUvs:number[]=[],pineIndices:number[]=[];
    const branches=high ? 8 : 4;
    for(let layer=0;layer<(high ? 8 : 6);layer++) for(let branch=0;branch<branches;branch++) {
      const a=branch/branches*TAU+layer*.83,r=(.4-layer*.043)*(1+Math.sin(a*3+layer)*.12);
      const h=.32+layer*.085,dx=Math.cos(a),dz=Math.sin(a),w=r*.42,n=pineVertices.length/3;
      pineVertices.push(0,h,0,dx*r*.55-dz*w,h-.04,dz*r*.55+dx*w,dx*r,h-.09,dz*r,dx*r*.55+dz*w,h-.04,dz*r*.55-dx*w);
      pineUvs.push(.5,0,0,.55,.5,1,1,.55);pineIndices.push(n,n+1,n+2,n,n+2,n+3);
    }
    const pineGeometry=ownGeometry(new THREE.BufferGeometry());
    pineGeometry.setAttribute('position',new THREE.Float32BufferAttribute(pineVertices,3));
    pineGeometry.setAttribute('uv',new THREE.Float32BufferAttribute(pineUvs,2));
    pineGeometry.setIndex(pineIndices);pineGeometry.computeVertexNormals();
    const pineShapes=[pineGeometry];
    for(let variant=1;variant<3;variant++) {
      const shape=ownGeometry(pineGeometry.clone()),vertices=shape.attributes.position;
      for(let i=0;i<vertices.count;i++) {
        const x=vertices.getX(i),y=vertices.getY(i),z=vertices.getZ(i);
        const spread=(variant===1 ? .78 : 1.16)*(1+noise(x*11+variant,y*7+z*8)*.35);
        vertices.setXYZ(i,x*spread+(y-.3)**2*(variant===1 ? -.2 : .18),y+noise(x*14+variant,z*9)*.025,z*spread);
      }
      shape.computeVertexNormals();pineShapes.push(shape);
    }
    const trees: {x:number;z:number;h:number;pine:boolean;variant:number;width:number}[]=[];
    const count=high ? 1250 : 320;
    const groves=[[-29,-32],[-64,-82],[48,-123],[-136,-186],[128,-205],[40,45]];
    for(let i=0;i<count;i++) {
      const near=i<(high ? 400 : 110), radius=near ? 380 : 1150;
      const patch=Math.floor(i/7),angle=rand()*TAU,spread=Math.sqrt(rand())*(near ? 34 : 90);
      let x=noise(patch*1.37,18)*radius+Math.cos(angle)*spread;
      let z=noise(patch*1.13,57)*radius+Math.sin(angle)*spread-(near ? 110 : 40);
      if(i<18) {const grove=groves[Math.floor(i/3)];x=grove[0]+Math.cos(angle)*9;z=grove[1]+Math.sin(angle)*9;}
      const viewOpening=z<10&&z>-500&&Math.abs(x-(8-z*.04))<18+Math.max(0,-z)*.075;
      if(viewOpening||vista(x,z)||reserved(x,z,5)||Math.hypot(x,z-8)<18||Math.abs(x-brookX(z))<16||Math.abs(x-pathX(z))<2.5) continue;
      const y=heightAt(x,z);if(y>145) continue;
      const h=8+Math.pow(rand(),.7)*(near ? 14 : 24),pine=rand()<(near ? .14 : .52),variant=Math.floor(rand()*3),width=.74+rand()*.5;
      trees.push({x,z,h,pine,variant,width});collider(x,z,h*.038);
    }
    const pines=trees.filter(tree=>tree.pine),deciduous=trees.filter(tree=>!tree.pine);
    batch(trunkGeometry,bark,pines.length,(object,i)=>{
      const {x,z,h}=pines[i];object.position.set(x,heightAt(x,z)+h*.31,z);object.scale.set(h*.029,h*.62,h*.029);
    },high,.25);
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
    for(let variant=0;variant<3;variant++) {
      const subset=pines.filter(t=>t.variant===variant);
      const leaves=windMaterial('#657854',true);
      leaves.map=needleTexture;leaves.alphaTest=.4;leaves.alphaToCoverage=high;
      batch(pineShapes[variant],leaves,subset.length,(object,i)=>{
        const {x,z,h,width}=subset[i];object.position.set(x,heightAt(x,z),z);object.rotation.y=rand()*TAU;
        object.scale.set(h*.65*width,h,h*.65*width*(.8+rand()*.35));
      },high,.35);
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
    const bushes:{x:number;z:number;h:number;rotation:number;variant:number}[]=[];
    const brushPatches=[[-8,-8],[12,-18],[-21,-34],[29,-49],[-38,-65],[8,28]];
    for(let i=0;i<(high ? 420 : 150);i++) {
      const patch=Math.floor(i/7),angle=rand()*TAU,radius=Math.sqrt(rand())*(i<60 ? 4.5 : 8);
      const center=i<60 ? brushPatches[Math.floor(i/10)] : [noise(patch*1.7,30)*270,noise(patch*1.3,76)*330-65];
      const x=center[0]+Math.cos(angle)*radius,z=center[1]+Math.sin(angle)*radius;
      if(reserved(x,z,2)||Math.hypot(x,z-8)<6||Math.abs(x-brookX(z))<16||Math.abs(x-pathX(z))<1.6)continue;
      bushes.push({x,z,h:.65+rand()*1.05,rotation:rand()*TAU,variant:i%7});
    }
    function bushTransform(object:THREE.Object3D,bush:typeof bushes[number],visible=true) {
      object.position.set(bush.x,heightAt(bush.x,bush.z)-.015,bush.z);object.rotation.set(0,bush.rotation,0);object.scale.setScalar(visible ? bush.h : 0);
    }
    const brushCards:{bush:typeof bushes[number];mesh:THREE.InstancedMesh;index:number}[]=[];
    for(let variant=0;variant<4;variant++) {
      const subset=bushes.filter((_,i)=>i%4===variant),surface=windMaterial('#c2d0a8',true,true);
      surface.map=surfaceMap('bush-atlas','color');surface.alphaTest=.35;surface.alphaToCoverage=high;
      const mesh=batch(atlasCard(1,variant,high),surface,subset.length,(object,i)=>bushTransform(object,subset[i]),false,.18);
      subset.forEach((bush,index)=>brushCards.push({bush,mesh,index}));
    }
    if(high) loadModel('meadow-bushes',parts=>{
      const surface=windMaterial('#d3d8b8',true,true);surface.map=surfaceMap('bush','color');surface.map.flipY=false;surface.alphaTest=.35;surface.alphaToCoverage=true;
      const meshes=parts.map(part=>batch(part.geometry,surface,5,object=>object.scale.setScalar(0),false,.2));
      const last=new THREE.Vector3(Infinity,0,Infinity);
      const refresh=(position:THREE.Vector3)=>{
        if(last.distanceToSquared(position)<18*18)return;last.copy(position);
        const close=new Set<typeof bushes[number]>();
        meshes.forEach((mesh,variant)=>{
          const nearest=bushes.filter(bush=>bush.variant%parts.length===variant).map(bush=>({bush,d:(bush.x-position.x)**2+(bush.z-position.z)**2})).filter(item=>item.d<100*100).sort((a,b)=>a.d-b.d).slice(0,5).map(item=>item.bush);
          for(let i=0;i<5;i++) {
            if(nearest[i]) {close.add(nearest[i]);bushTransform(dummy,nearest[i]);}else dummy.scale.setScalar(0);
            dummy.updateMatrix();mesh.setMatrixAt(i,dummy.matrix);
          }
          mesh.instanceMatrix.needsUpdate=true;mesh.computeBoundingSphere();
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
    // Fern-like fronds provide low undergrowth without transparent leaf overdraw.
    const fern=new THREE.BufferGeometry(),fernVertices:number[]=[];
    for(let i=0;i<7;i++) {
      const a=i/7*TAU,dx=Math.cos(a),dz=Math.sin(a);
      fernVertices.push(0,0,0,dx*.7,.25,dz*.7,dx*.42-dz*.18,.33,dz*.42+dx*.18);
      fernVertices.push(0,0,0,dx*.42+dz*.18,.33,dz*.42-dx*.18,dx*.7,.25,dz*.7);
    }
    fern.setAttribute('position',new THREE.Float32BufferAttribute(fernVertices,3));fern.computeVertexNormals();ownGeometry(fern);
    batch(fern,windMaterial('#426141'),high ? 3500 : 250,object=>{
      const x=(rand()-.5)*760,z=(rand()-.5)*760-110;
      object.position.set(x,heightAt(x,z),z);object.rotation.y=rand()*TAU;object.scale.setScalar(.65+rand());
      if(reserved(x,z,1)||Math.abs(x-brookX(z))<12||Math.abs(x-pathX(z))<1.5) object.scale.setScalar(0);
    });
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
