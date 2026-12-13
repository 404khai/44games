import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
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
const canyonX = (z: number) => Math.sin(z * .005) * 30 + Math.sin(z * .012) * 18;

/** ±1,000m is the playable square; the extra 600m is horizon terrain. */
export function createWorld(id: WorldId, quality: Quality = 'high'): World & { colliders: Collider[] } {
  const sand = id === 'outlaw', high = quality === 'high';
  const group = new THREE.Group(); group.name = sand ? 'Redwater Canyons' : 'Silverpine Wilds';
  const rand = randomSource(sand ? 40441 : 19492), time = { value: 0 };
  const geometries = new Set<THREE.BufferGeometry>(), materials = new Set<THREE.Material>();
  const textures = new Set<THREE.Texture>();
  const batches: THREE.InstancedMesh[] = [], colliders: Collider[] = [];
  const dummy = new THREE.Object3D();
  let disposed = false;
  const ownGeometry = <T extends THREE.BufferGeometry>(g: T): T => { geometries.add(g); return g; };
  const ownMaterial = <T extends THREE.Material>(m: T): T => { materials.add(m); return m; };
  const material = (color: THREE.ColorRepresentation, roughness = 1) => ownMaterial(new THREE.MeshStandardMaterial({ color, roughness }));
  function collider(x: number, z: number, radius: number) {
    if (Math.abs(x) <= 1000 && Math.abs(z) <= 1000 && Math.hypot(x, z - 8) > 12) colliders.push({ x, z, radius });
  }

  function rawHeight(x: number, z: number) {
    const d = x - trailX(z), path = 1 - Math.exp(-d * d / 1200);
    let h = Math.sin(x * .013) * 1.2 + Math.cos(z * .018) * 1.4;
    if (sand) {
      const canyonDistance = Math.abs(x - canyonX(z));
      const terraces = smooth(63, 94, canyonDistance) * .66 + smooth(101, 117, canyonDistance) * .22 + smooth(126, 146, canyonDistance) * .12;
      const wall = terraces * (53 + noise(x * .009, z * .014) * 21 + Math.sin(z * .009) * 9);
      const mesas = smooth(330, 650, canyonDistance) * (22 + Math.abs(noise(x * .004, z * .004)) * 78);
      h += path * (Math.sin(x * .019 + Math.sin(z * .008) * 2.2) * 3 + noise(x * .037, z * .025) * 1.3) + wall + mesas;
      const oasis = Math.hypot(x + 58, z + 285);
      h = THREE.MathUtils.lerp(h, -2.5 + oasis * oasis * .003, 1 - smooth(20, 44, oasis));
    } else {
      const peak = (px: number, pz: number, width: number, height: number) =>
        Math.exp(-((x - px) ** 2 + (z - pz) ** 2) / (width * width)) * height;
      const mountains = peak(-650, -650, 230, 215) + peak(720, -820, 290, 285)
        + peak(-950, 400, 250, 190) + peak(670, 850, 270, 240);
      h += path * (noise(x * .008, z * .008) * 12 + noise(x * .027, z * .027) * 1.8);
      h += mountains * (1 + noise(x * .018, z * .018) * .18 + noise(x * .055, z * .055) * .045);
      const bank = Math.abs(x - brookX(z)), influence = Math.exp(-bank * bank / 1050);
      const ford = Math.exp(-(((z + 65) / 17) ** 2));
      const bed = brookY(z) + 1.25 - (2.5 - ford * 1.1) * Math.exp(-bank * bank / 130);
      h = THREE.MathUtils.lerp(h, bed, influence);
    }
    return h;
  }

  // A nonuniform grid concentrates vertices around the roaming start/stream.
  // heightAt interpolates the SAME triangles, preventing floating feet on slopes.
  const segments = high ? 320 : 220, row = segments + 1;
  const coordinate = (i: number) => {
    const n = i / segments * 2 - 1;
    return Math.sign(n) * Math.pow(Math.abs(n), 1.35) * EXTENT;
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
    const index = (v: number) => (Math.sign(v) * Math.pow(Math.min(Math.abs(v) / EXTENT, 1), 1 / 1.35) + 1) * segments * .5;
    const ix = Math.min(Math.floor(index(x)), segments - 1), iz = Math.min(Math.floor(index(z)), segments - 1);
    const u = THREE.MathUtils.clamp((x - coords[ix]) / (coords[ix + 1] - coords[ix]), 0, 1);
    const v = THREE.MathUtils.clamp((z - coords[iz]) / (coords[iz + 1] - coords[iz]), 0, 1);
    const a = heights[iz * row + ix], b = heights[iz * row + ix + 1];
    const c = heights[(iz + 1) * row + ix], d = heights[(iz + 1) * row + ix + 1];
    return u + v <= 1 ? a + u * (b - a) + v * (c - a) : d + (1 - u) * (c - d) + (1 - v) * (b - d);
  };

  const terrainMaterial = material(sand ? '#c49a70' : '#5b6739');
  terrainMaterial.onBeforeCompile = shader => {
    shader.uniforms.uWorldTime = time;
    shader.vertexShader = 'varying vec3 vGround;\nvarying vec3 vSlope;\n' + shader.vertexShader;
    shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvGround=position;vSlope=normal;');
    shader.fragmentShader = `
      varying vec3 vGround; varying vec3 vSlope; uniform float uWorldTime;
      float gHash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
      float gNoise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
        return mix(mix(gHash(i),gHash(i+vec2(1.,0.)),f.x),mix(gHash(i+vec2(0.,1.)),gHash(i+1.),f.x),f.y);}
    ` + shader.fragmentShader;
    shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>', `
      #include <color_fragment>
      vec2 p=vGround.xz; float n=gNoise(p*.035),grain=gNoise(p*2.8);
      float slope=1.-clamp(vSlope.y,0.,1.);
      float trail=1.-smoothstep(1.8,4.,abs(p.x-sin(p.y*.007)*14.));
      ${sand ? `
        float phase=p.x*3.1+sin(p.y*.19)*1.7;
        float ripple=sin(phase)*(1.-smoothstep(.4,2.,fwidth(phase)));
        vec3 ground=mix(vec3(.55,.32,.16),vec3(.84,.65,.39),n*.55+.3);
        ground*=.94+ripple*.025+grain*.07;
        float strata=sin(vGround.y*1.8+p.x*.018+sin(p.y*.03)*.25)*.5+.5;
        vec3 cliff=mix(vec3(.31,.14,.075),vec3(.64,.34,.19),strata*.48+n*.3);
        ground=mix(ground,cliff,smoothstep(.07,.35,slope));
        ground=mix(ground,vec3(.58,.39,.23),trail*.12);
      ` : `
        vec3 ground=mix(vec3(.13,.19,.075),vec3(.36,.38,.17),n);
        ground*=.92+grain*.16+sin(p.x*.07+p.y*.12-uWorldTime*1.7)*.015;
        ground=mix(ground,vec3(.29,.24,.16)*(.92+grain*.12),trail*.75);
        vec3 rock=mix(vec3(.24,.25,.23),vec3(.41,.4,.35),n);
        ground=mix(ground,rock,smoothstep(.12,.4,slope)*.9+smoothstep(135.,205.,vGround.y)*.3);
        float snow=smoothstep(175.,235.,vGround.y+n*22.)*(1.-smoothstep(.25,.65,slope));
        ground=mix(ground,vec3(.76,.81,.8),snow);
      `}
      diffuseColor.rgb=ground*${sand ? '.72' : '.82'};
    `);
    shader.fragmentShader=shader.fragmentShader.replace('#include <normal_fragment_maps>', `
      #include <normal_fragment_maps>
      float microHeight=gNoise(vGround.xz*1.4)*.045+gNoise(vGround.xz*7.)*.008;
      vec2 heightGradient=vec2(dFdx(microHeight),dFdy(microHeight));
      vec3 sx=dFdx(-vViewPosition),sy=dFdy(-vViewPosition);
      vec3 rx=cross(sy,normal),ry=cross(normal,sx);
      float determinant=dot(sx,rx);
      normal=normalize(abs(determinant)*normal-sign(determinant)*(heightGradient.x*rx+heightGradient.y*ry));
    `);
  };
  terrainMaterial.customProgramCacheKey = () => `roaming-terrain-${id}`;
  const terrain = new THREE.Mesh(terrainGeometry, terrainMaterial);
  terrain.name = 'Continuous mountain and valley terrain'; terrain.receiveShadow = true; group.add(terrain);

  function batch(geometry: THREE.BufferGeometry, surface: THREE.Material, count: number,
    place: (object: THREE.Object3D, index: number) => void, shadow = false) {
    const objects = new THREE.InstancedMesh(geometry, surface, count);
    for (let i = 0; i < count; i++) {
      dummy.position.set(0, 0, 0); dummy.rotation.set(0, 0, 0); dummy.scale.set(1, 1, 1);
      place(dummy, i); dummy.updateMatrix(); objects.setMatrixAt(i, dummy.matrix);
    }
    objects.instanceMatrix.needsUpdate = true; objects.castShadow = shadow;
    objects.receiveShadow = true; objects.computeBoundingSphere(); batches.push(objects); group.add(objects); return objects;
  }
  const rockGeometry = ownGeometry(new THREE.IcosahedronGeometry(1, high ? 1 : 0));
  const rockMaterial = material(sand ? '#9c664b' : '#71766b');
  batch(rockGeometry, rockMaterial, high ? 600 : 260, (object, i) => {
    const radius = i < 110 ? 190 : 1150;
    let x = (rand() - .5) * radius * 2, z = (rand() - .5) * radius * 2 - 80;
    if (Math.abs(x - trailX(z)) < 7) x += x < trailX(z) ? -13 : 13;
    if (!sand && Math.abs(x - brookX(z)) < 15) x += 20;
    const size = .35 + Math.pow(rand(), 3) * (sand ? 7 : 3.8);
    object.position.set(x, heightAt(x, z) + size * .2, z);
    object.rotation.set(rand() * .4, rand() * TAU, rand() * .3);
    object.scale.set(size * (1 + rand() * .6), size * (.6 + rand() * .45), size);
    if (size > .85) collider(x, z, Math.max(object.scale.x, object.scale.z) * .82);
  }, high);

  // Both grass and crowns sway in one shader; rooted geometry stays anchored.
  function windMaterial(color: THREE.ColorRepresentation, crown = false) {
    const surface = ownMaterial(new THREE.MeshStandardMaterial({ color, roughness: 1, side: THREE.DoubleSide }));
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
  for(let stem=0;stem<2;stem++) {
    const angle=stem*2.2,base=bladeVertices.length/3,dx=Math.cos(angle),dz=Math.sin(angle);
    for(let level=0;level<4;level++) {
      const y=level*.27,width=.026*(1-level/4),bend=y*y*.13;
      for(const side of [-1,1]) bladeVertices.push((bend+side*width)*dx+stem*.07,y,(bend+side*width)*dz);
      if(level<3){const n=base+level*2;bladeIndices.push(n,n+1,n+2,n+1,n+3,n+2);}
    }
    bladeVertices.push(.19*dx+stem*.07,1,.19*dz);bladeIndices.push(base+6,base+7,base+8);
  }
  blade.setAttribute('position',new THREE.Float32BufferAttribute(bladeVertices,3));blade.setIndex(bladeIndices);blade.computeVertexNormals();
  batch(blade, windMaterial(sand ? '#9e966c' : '#697d3c'), sand ? (high ? 2600 : 900) : (high ? 42000 : 14000), object => {
    const near = rand() < (sand ? .68 : .86), radius = near ? (sand ? 165 : 85) : 620;
    let x = (rand() - .5) * radius * 2, z = (rand() - .5) * radius * 2 - (near ? 25 : 150);
    if (Math.abs(x - trailX(z)) < 3.5) x += x < trailX(z) ? -5 : 5;
    if (!sand && Math.abs(x - brookX(z)) < 12) x = brookX(z) + (x < brookX(z) ? -15 : 15);
    const y = heightAt(x, z);
    object.position.set(x, y - .035, z); object.rotation.y = rand() * TAU;
    object.scale.set(.8 + rand(), (sand ? .2 : .25) + rand() * (sand ? .45 : .65), 1);
  });

  // Clear, flowing water uses small PBR geometry, not a screen-space reflection pass.
  function addWater(geometry: THREE.BufferGeometry) {
    ownGeometry(geometry);
    const surface = ownMaterial(new THREE.MeshPhysicalMaterial({ color: '#3e7770', roughness: .23, metalness: .14, clearcoat: .8, side: THREE.DoubleSide }));
    surface.onBeforeCompile = shader => {
      shader.uniforms.uWorldTime = time;
      shader.vertexShader = 'varying vec3 vWater;\nvarying vec2 vWaterUv;\n' + shader.vertexShader;
      shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvWater=position;vWaterUv=uv;');
      shader.fragmentShader = 'uniform float uWorldTime;\nvarying vec3 vWater;\nvarying vec2 vWaterUv;\n' + shader.fragmentShader;
      shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>', `
        #include <color_fragment>
        float wave=sin(vWater.z*1.7+vWater.x*.8+uWorldTime*2.7)*sin(vWater.x*2.2-uWorldTime*1.8);
        float edge=smoothstep(.67,1.,abs(vWaterUv.x*2.-1.));
        diffuseColor.rgb=mix(vec3(.07,.22,.2),vec3(.26,.4,.28),edge)+wave*.018;
        float foam=edge*smoothstep(.4,.88,sin(vWater.z*2.+uWorldTime*2.)*.5+.5);
        diffuseColor.rgb=mix(diffuseColor.rgb,vec3(.64,.72,.64),foam*.32);
      `);
      shader.fragmentShader = shader.fragmentShader.replace('#include <normal_fragment_maps>', `
        #include <normal_fragment_maps>
        normal=normalize(normal+vec3(sin(vWater.x*2.4+uWorldTime*2.)*.055,0.,cos(vWater.z*2.-uWorldTime*2.8)*.055));
      `);
    };
    surface.customProgramCacheKey = () => 'roaming-water';
    const water = new THREE.Mesh(geometry, surface); water.name = 'Flowing water'; water.receiveShadow = true; group.add(water);
  }

  if (sand) {
    const cactusGeometry = ownGeometry(new THREE.CylinderGeometry(.8, 1, 1, 9));
    const cacti: {x:number;z:number;h:number;side:number}[] = [];
    for (let i = 0; i < (high ? 200 : 85); i++) {
      let x = (rand() - .5) * 1500, z = (rand() - .5) * 1800;
      if (Math.abs(x - trailX(z)) < 12) x += 22;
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
    const trunkGeometry=ownGeometry(new THREE.CylinderGeometry(.48,1,1,high ? 9 : 6));
    const bark=material('#655444');
    bark.onBeforeCompile=shader=>{
      shader.vertexShader='varying vec2 vBarkUv;\n'+shader.vertexShader;
      shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvBarkUv=uv;');
      shader.fragmentShader='varying vec2 vBarkUv;\n'+shader.fragmentShader;
      shader.fragmentShader=shader.fragmentShader.replace('#include <color_fragment>',`#include <color_fragment>
        float furrow=sin(vBarkUv.x*120.+sin(vBarkUv.y*27.)*2.2)*.5+.5;
        diffuseColor.rgb*=.7+furrow*.5+sin(vBarkUv.y*110.+vBarkUv.x*24.)*.06;`);
    };
    bark.customProgramCacheKey=()=> 'roaming-bark';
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
    const branches=high ? 8 : 6;
    for(let layer=0;layer<8;layer++) for(let branch=0;branch<branches;branch++) {
      const a=branch/branches*TAU+layer*.83,r=(.4-layer*.043)*(1+Math.sin(a*3+layer)*.12);
      const h=.32+layer*.085,dx=Math.cos(a),dz=Math.sin(a),w=r*.42,n=pineVertices.length/3;
      pineVertices.push(0,h,0,dx*r*.55-dz*w,h-.04,dz*r*.55+dx*w,dx*r,h-.09,dz*r,dx*r*.55+dz*w,h-.04,dz*r*.55-dx*w);
      pineUvs.push(.5,0,0,.55,.5,1,1,.55);pineIndices.push(n,n+1,n+2,n,n+2,n+3);
    }
    const pineGeometry=ownGeometry(new THREE.BufferGeometry());
    pineGeometry.setAttribute('position',new THREE.Float32BufferAttribute(pineVertices,3));
    pineGeometry.setAttribute('uv',new THREE.Float32BufferAttribute(pineUvs,2));
    pineGeometry.setIndex(pineIndices);pineGeometry.computeVertexNormals();
    const oakPixels=new Uint8Array(leafSize*leafSize*4);
    for(let leaf=0;leaf<(high ? 230 : 150);leaf++) {
      const a=rand()*TAU,r=Math.sqrt(rand())*leafSize*.4,cx=leafSize*.5+Math.cos(a)*r,cy=leafSize*.5+Math.sin(a)*r;
      const length=leafSize*(.025+rand()*.036),width=length*.48,rotation=rand()*TAU;
      const co=Math.cos(rotation),si=Math.sin(rotation),shade=rand()*55;
      for(let y=Math.max(0,Math.floor(cy-length));y<Math.min(leafSize,Math.ceil(cy+length));y++) {
        for(let x=Math.max(0,Math.floor(cx-length));x<Math.min(leafSize,Math.ceil(cx+length));x++) {
          const dx=x-cx,dy=y-cy,u=(dx*co+dy*si)/length,v=(-dx*si+dy*co)/width;
          if(u*u+v*v>1)continue;
          const i=(y*leafSize+x)*4;oakPixels[i]=100+shade;oakPixels[i+1]=135+shade;oakPixels[i+2]=65+shade;oakPixels[i+3]=255;
        }
      }
    }
    const oakTexture=new THREE.DataTexture(oakPixels,leafSize,leafSize,THREE.RGBAFormat);
    oakTexture.colorSpace=THREE.SRGBColorSpace;oakTexture.magFilter=THREE.LinearFilter;oakTexture.minFilter=THREE.LinearMipmapLinearFilter;
    oakTexture.generateMipmaps=true;oakTexture.needsUpdate=true;textures.add(oakTexture);
    const oakParts: THREE.BufferGeometry[]=[];
    for(let i=0;i<5;i++) for(let side=0;side<3;side++) {
      const crown=new THREE.PlaneGeometry(.68,.63);
      crown.rotateY(side/3*Math.PI+i*.8);crown.rotateX(.18);
      crown.translate(Math.sin(i*2.2)*.19,.66+i*.068,Math.cos(i*2.2)*.17);oakParts.push(crown.toNonIndexed());crown.dispose();
    }
    const oakGeometry=ownGeometry(mergeGeometries(oakParts)!);oakParts.forEach(g=>g.dispose());
    const trees: {x:number;z:number;h:number;pine:boolean}[]=[];
    const count=high ? 2200 : 950;
    for(let i=0;i<count;i++) {
      const near=i<(high ? 950 : 450), radius=near ? 310 : 1150;
      let x=(rand()-.5)*radius*2,z=(rand()-.5)*radius*2-(near ? 100 : 40);
      if(Math.abs(x-trailX(z))<7) x=trailX(z)+(x<trailX(z) ? -11 : 11);
      if(Math.hypot(x,z-8)<16) x+=x<0 ? -20 : 20;
      if(Math.abs(x-brookX(z))<17) x=brookX(z)+(x<brookX(z) ? -21 : 21);
      const y=heightAt(x,z);if(y>145) continue;
      const h=10+rand()*16,pine=rand()<.72;
      trees.push({x,z,h,pine});collider(x,z,h*.038);
    }
    batch(trunkGeometry,bark,trees.length,(object,i)=>{
      const {x,z,h}=trees[i];object.position.set(x,heightAt(x,z)+h*.31,z);object.scale.set(h*.029,h*.62,h*.029);
    },high);
    for(const pine of [true,false]) {
      const subset=trees.filter(t=>t.pine===pine);
      const leaves=windMaterial(pine ? '#85976d' : '#abc18d',true);
      leaves.map=pine ? needleTexture : oakTexture;leaves.alphaTest=.4;leaves.alphaToCoverage=high;
      batch(pine ? pineGeometry : oakGeometry,leaves,subset.length,(object,i)=>{
        const {x,z,h}=subset[i];object.position.set(x,heightAt(x,z),z);object.rotation.y=rand()*TAU;
        object.scale.set(h*(pine ? .65 : 1),h,h*(pine ? .65 : 1));
      },high);
    }
    const waterPositions:number[]=[],waterUvs:number[]=[],waterIndices:number[]=[];
    const waterSteps=high ? 640 : 360;
    for(let i=0;i<=waterSteps;i++) {
      const z=-EXTENT+i/waterSteps*EXTENT*2,x=brookX(z);
      for(const side of [-1,1]) {waterPositions.push(x+side*10,brookY(z),z);waterUvs.push((side+1)*.5,i/waterSteps);}
      if(i<waterSteps) {const a=i*2;waterIndices.push(a,a+2,a+1,a+1,a+2,a+3);}
    }
    const water=new THREE.BufferGeometry();water.setAttribute('position',new THREE.Float32BufferAttribute(waterPositions,3));
    water.setAttribute('uv',new THREE.Float32BufferAttribute(waterUvs,2));water.setIndex(waterIndices);water.computeVertexNormals();addWater(water);
    // Fern-like fronds provide low undergrowth without transparent leaf overdraw.
    const fern=new THREE.BufferGeometry(),fernVertices:number[]=[];
    for(let i=0;i<7;i++) {
      const a=i/7*TAU,dx=Math.cos(a),dz=Math.sin(a);
      fernVertices.push(0,0,0,dx*.7,.25,dz*.7,dx*.42-dz*.18,.33,dz*.42+dx*.18);
      fernVertices.push(0,0,0,dx*.42+dz*.18,.33,dz*.42-dx*.18,dx*.7,.25,dz*.7);
    }
    fern.setAttribute('position',new THREE.Float32BufferAttribute(fernVertices,3));fern.computeVertexNormals();ownGeometry(fern);
    batch(fern,windMaterial('#426141'),high ? 3500 : 1000,object=>{
      const x=(rand()-.5)*760,z=(rand()-.5)*760-110;
      object.position.set(x,heightAt(x,z),z);object.rotation.y=rand()*TAU;object.scale.setScalar(.65+rand());
      if(Math.abs(x-brookX(z))<12||Math.abs(x-trailX(z))<4) object.scale.setScalar(0);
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
  return {
    group,heightAt,landmarks,colliders,spawn:new THREE.Vector3(0,heightAt(0,8),8),
    update:(_dt,elapsed,playerPosition)=>{if(disposed)return;time.value=elapsed;motes.position.set(playerPosition.x,heightAt(playerPosition.x,playerPosition.z),playerPosition.z);},
    dispose:()=>{if(disposed)return;disposed=true;for(const g of geometries)g.dispose();for(const m of materials)m.dispose();for(const t of textures)t.dispose();for(const b of batches)b.dispose();group.clear();group.removeFromParent();},
  };
}
