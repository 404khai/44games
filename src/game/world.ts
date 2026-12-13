import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import type { World, WorldId, Quality } from './types';

const TAU = Math.PI * 2;

function randomSource(seed: number) {
  return () => {
    seed |= 0;
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const roadX = (z: number) => Math.sin(z * .009) * 10;

export function createWorld(id: WorldId, quality: Quality = 'high'): World {
  const sand = id === 'outlaw', high = quality === 'high';
  const group = new THREE.Group();
  group.name = sand ? 'The Sundered Expanse' : 'The Verdant March';
  const rand = randomSource(sand ? 40441 : 19492);
  const time = { value: 0 };
  const geometries = new Set<THREE.BufferGeometry>();
  const materials = new Set<THREE.Material>();
  const instances: THREE.InstancedMesh[] = [];
  const dummy = new THREE.Object3D();
  let disposed = false;
  const ownGeometry = <T extends THREE.BufferGeometry>(g: T): T => { geometries.add(g); return g; };
  const ownMaterial = <T extends THREE.Material>(m: T): T => { materials.add(m); return m; };
  const material = (color: THREE.ColorRepresentation, roughness = .95, metalness = 0) =>
    ownMaterial(new THREE.MeshStandardMaterial({ color, roughness, metalness }));

  // Continuous, gently undulating encounter corridor; bigger dunes/hills at its sides.
  const heightAt = (x: number, z: number) => {
    const d = x - roadX(z), shoulder = 1 - Math.exp(-d * d / 3800);
    const base = Math.sin(x * .013) * 1.2 + Math.cos(z * .018) * 1.4;
    return base + shoulder * (sand
      ? Math.sin(x * .019 + Math.sin(z * .008) * 2.2) * 6 + Math.sin(x * .032 + z * .017) * 2.6
      : Math.sin(x * .012 + z * .006) * 6.5 + Math.cos(z * .015 - x * .004) * 3.5);
  };

  // Keep standard PBR lights, shadow maps and scene fog; only vary the surface color.
  const terrainMaterial = material(sand ? '#d6b079' : '#6f7c42');
  terrainMaterial.onBeforeCompile = shader => {
    shader.uniforms.uWorldTime = time;
    shader.vertexShader = 'varying vec3 vGround;\n' + shader.vertexShader;
    shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvGround = position;');
    shader.fragmentShader = `
      varying vec3 vGround;
      uniform float uWorldTime;
      float gHash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
      float gNoise(vec2 p) {
        vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
        return mix(mix(gHash(i),gHash(i+vec2(1.,0.)),f.x),
                   mix(gHash(i+vec2(0.,1.)),gHash(i+1.),f.x),f.y);
      }
    ` + shader.fragmentShader;
    shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>', `
      #include <color_fragment>
      vec2 p = vGround.xz;
      float grain = gNoise(p * 2.8), variation = gNoise(p * .035);
      float road = 1. - smoothstep(4.,13.,abs(p.x-sin(p.y*.009)*10.));
      ${sand ? `
        float phase=p.x*3.1+sin(p.y*.19)*1.7;
        float ripple=sin(phase)*(1.-smoothstep(.4,2.,fwidth(phase)));
        float drift=sin(p.x*.18+p.y*.27-uWorldTime*.32);
        vec3 ground=mix(vec3(.55,.32,.16),vec3(.91,.73,.46),variation*.65+.25);
        ground *= .94+ripple*.035+grain*.08+drift*.012;
        ground=mix(ground,vec3(.69,.48,.28)*(.94+grain*.07),road*.45);
      ` : `
        float breeze=sin(p.x*.07+p.y*.12-uWorldTime*1.7);
        vec3 ground=mix(vec3(.19,.27,.12),vec3(.48,.52,.24),variation);
        ground *= .89+grain*.18+breeze*.025;
        ground=mix(ground,vec3(.45,.37,.23)*(.93+grain*.1),road*.86);
      `}
      diffuseColor.rgb=ground;
    `);
  };
  terrainMaterial.customProgramCacheKey = () => `saddlebound-terrain-${id}`;
  const terrainGeometry = ownGeometry(new THREE.PlaneGeometry(2400, 2400, high ? 240 : 150, high ? 240 : 150));
  terrainGeometry.rotateX(-Math.PI / 2);
  const positions = terrainGeometry.attributes.position;
  for (let i = 0; i < positions.count; i++) positions.setY(i, heightAt(positions.getX(i), positions.getZ(i)));
  terrainGeometry.computeVertexNormals();
  const terrain = new THREE.Mesh(terrainGeometry, terrainMaterial);
  terrain.name = 'Continuous rideable terrain'; terrain.receiveShadow = true; group.add(terrain);

  const box = ownGeometry(new THREE.BoxGeometry(1, 1, 1));
  const cylinder = ownGeometry(new THREE.CylinderGeometry(1, 1, 1, 8));
  const rockGeometry = ownGeometry(new THREE.IcosahedronGeometry(1, 0));
  const wood = material(sand ? '#544134' : '#493c2d');
  const stone = material(sand ? '#a96f45' : '#858579');
  const darkStone = material(sand ? '#8a553b' : '#62675d');
  const metal = material('#494a43', .65, .48);
  const cloth = material(sand ? '#ae6c45' : '#34596b');
  function mesh(geometry: THREE.BufferGeometry, surface: THREE.Material, parent: THREE.Object3D,
    x: number, y: number, z: number, sx: number, sy: number, sz: number) {
    const object = new THREE.Mesh(geometry, surface);
    object.position.set(x, y, z); object.scale.set(sx, sy, sz);
    object.castShadow = true; object.receiveShadow = true; parent.add(object); return object;
  }
  function batch(geometry: THREE.BufferGeometry, surface: THREE.Material, count: number,
    place: (object: THREE.Object3D, index: number) => void, shadow = false) {
    const objects = new THREE.InstancedMesh(geometry, surface, count);
    for (let i = 0; i < count; i++) {
      dummy.position.set(0, 0, 0); dummy.rotation.set(0, 0, 0); dummy.scale.set(1, 1, 1);
      place(dummy, i); dummy.updateMatrix(); objects.setMatrixAt(i, dummy.matrix);
    }
    objects.instanceMatrix.needsUpdate = true;
    objects.castShadow = shadow; objects.receiveShadow = true; objects.computeBoundingSphere();
    instances.push(objects); group.add(objects); return objects;
  }
  // Decorations do not obstruct the spawn or approach to the encounter at (0,-95).
  function scattering(radius: number, clearance: number, centreZ = -120): [number, number] {
    const x = (rand() - .5) * radius * 2, z = (rand() - .5) * radius * 2 + centreZ;
    const side = x < roadX(z) ? -1 : 1;
    return [Math.abs(x - roadX(z)) < clearance ? roadX(z) + side * (clearance + rand() * 30) : x, z];
  }
  batch(rockGeometry, stone, high ? 290 : 125, object => {
    const [x, z] = scattering(650, 20), size = .5 + Math.pow(rand(), 3) * (sand ? 9 : 4);
    object.position.set(x, heightAt(x, z) + size * .3, z);
    object.rotation.set(rand() * .5, rand() * TAU, rand() * .4);
    object.scale.set(size * (.8 + rand()), size * (.5 + rand() * .6), size);
  }, high);
  const mesaGeometry = ownGeometry(new THREE.CylinderGeometry(sand ? .56 : .1, 1, 1, sand ? 7 : 9));
  const horizonCount = sand ? 28 : 22;
  batch(mesaGeometry, darkStone, horizonCount, (object, i) => {
    const angle = i / horizonCount * TAU, radius = 650 + rand() * 240;
    const x = Math.sin(angle) * radius, z = Math.cos(angle) * radius - 140;
    const width = 45 + rand() * 90, h = (sand ? 32 : 45) + rand() * 70;
    object.position.set(x, heightAt(x, z) + h * .42 - 8, z);
    object.rotation.y = rand() * TAU; object.scale.set(width, h, width * (.6 + rand() * .5));
  });

  // Wind bends anchored geometry on the GPU, never one JS update per blade/flag.
  function windMaterial(color: THREE.ColorRepresentation, fabric = false) {
    const surface = ownMaterial(new THREE.MeshStandardMaterial({ color, roughness: 1, side: THREE.DoubleSide }));
    surface.onBeforeCompile = shader => {
      shader.uniforms.uWorldTime = time;
      shader.vertexShader = 'uniform float uWorldTime;\nvarying float vWindTip;\n' + shader.vertexShader;
      shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', `
        #include <begin_vertex>
        vec3 anchor=vec3(0.);
        #ifdef USE_INSTANCING
          anchor=instanceMatrix[3].xyz;
        #endif
        float wave=sin(uWorldTime*1.8+anchor.x*.045+anchor.z*.06+position.y*1.5);
        float gust=sin(uWorldTime*.63+anchor.x*.012+anchor.z*.018);
        ${fabric ? `
          float edge=uv.x*uv.x;
          transformed.z+=(sin(uv.x*9.-uWorldTime*4.4)*.16+wave*.12)*edge;
          transformed.y+=sin(uv.x*5.-uWorldTime*3.)*.055*edge;
          vWindTip=.5;
        ` : `
          float tip=max(position.y,0.);
          transformed.x+=(wave*.16+gust*.18)*tip*tip;
          transformed.z+=sin(uWorldTime*1.4+anchor.x*.08)*.1*tip*tip;
          vWindTip=clamp(position.y,0.,1.);
        `}
      `);
      shader.fragmentShader = 'varying float vWindTip;\n' + shader.fragmentShader;
      shader.fragmentShader = shader.fragmentShader.replace('#include <color_fragment>',
        '#include <color_fragment>\ndiffuseColor.rgb *= mix(.62,1.15,vWindTip);');
    };
    surface.customProgramCacheKey = () => `saddlebound-wind-${fabric ? 'fabric' : 'grass'}`;
    return surface;
  }
  const blade = ownGeometry(new THREE.BufferGeometry());
  blade.setAttribute('position', new THREE.Float32BufferAttribute([
    -.095,0,0, .095,0,0, -.055,.55,0, .055,.55,0, .02,1,0,
  ], 3));
  blade.setIndex([0,1,2, 1,3,2, 2,3,4]); blade.computeVertexNormals();
  batch(blade, windMaterial(sand ? '#a39a66' : '#8d9953'), sand ? (high ? 1800 : 650) : (high ? 26000 : 8000), object => {
    const near = !sand && rand() < .75;
    const [x,z] = scattering(sand ? 260 : near ? 85 : 235, sand ? 16 : 9, near ? -55 : -120);
    object.position.set(x, heightAt(x,z) - .04, z); object.rotation.y = rand() * TAU;
    object.scale.set(.8 + rand(), sand ? .3 + rand() * .55 : .45 + rand() * 1.05, 1);
  });
  const flagSurface = windMaterial(sand ? '#b65c32' : '#315569', true);
  const flagGeometry = ownGeometry(new THREE.PlaneGeometry(1, 1, high ? 12 : 6, 3));
  flagGeometry.translate(.5, -.5, 0);
  function flag(parent: THREE.Object3D, x: number, y: number, z: number, scale = 1) {
    mesh(cylinder, wood, parent, x,y + 2.5 * scale,z, .055 * scale,5 * scale,.055 * scale);
    mesh(flagGeometry, flagSurface, parent, x,y + 4.9 * scale,z, 1.9 * scale,1.1 * scale,1).castShadow = false;
  }
  function grounded(name: string, x: number, z: number) {
    const object = new THREE.Group(); object.name = name;
    object.position.set(x,heightAt(x,z),z); group.add(object); return object;
  }

  if (sand) {
    const cacti: { x: number; z: number; h: number; side: number }[] = [];
    for (let i=0; i < (high ? 90 : 40); i++) {
      const [x,z] = scattering(460,27);
      cacti.push({ x,z,h:1.8 + rand()*3.5,side:rand() < .5 ? -1 : 1 });
    }
    batch(cylinder, material('#65735a'), cacti.length * 3, (object,i) => {
      const {x,z,h,side} = cacti[Math.floor(i/3)], part=i%3;
      const y=heightAt(x,z), r=h*.07;
      if (!part) { object.position.set(x,y+h*.5,z); object.scale.set(r,h,r); }
      else if (part===1) {
        object.position.set(x+side*h*.16,y+h*.52,z); object.rotation.z=Math.PI/2;
        object.scale.set(r*.72,h*.34,r*.72);
      } else { object.position.set(x+side*h*.32,y+h*.66,z); object.scale.set(r*.72,h*.3,r*.72); }
    }, high);

    // The hijacked convoy is gameplay-owned; this is its roadside station.
    const station=grounded('Rustwater caravan station',-49,-126);
    mesh(box,wood,station, 0,2.4,0, 13,4.8,7);
    mesh(box,darkStone,station, 0,5,0, 14.5,.4,8.5);
    mesh(box,metal,station, 0,1.7,3.56, 2.4,3.4,.13);
    for (const x of [-4.2,4.2]) mesh(box,metal,station, x,2.8,3.57, 2.1,1.25,.15);
    mesh(box,cloth,station, 0,3.6,6, 14,.13,4.8).rotation.x=-.12;
    for (const x of [-6.4,6.4]) mesh(cylinder,wood,station, x,1.75,8, .12,3.5,.12);
    mesh(cylinder,metal,station, -12,5.9,-2, 2.7,4.4,2.7);
    for (const x of [-13.8,-10.2]) for (const z of [-3.8,-.2]) mesh(box,wood,station, x,2.1,z, .25,4.2,.25);
    for (let i=0;i<9;i++) mesh(box,i%3 ? wood : metal,station,
      -9+rand()*18,.55,9+rand()*4, 1.1,1.1,1.1).rotation.y=rand();
    flag(station,9,0,4,1.3);
    const arch=grounded('The Broken Gate',145,-235);
    for (const side of [-1,1]) mesh(rockGeometry,stone,arch, side*10,13,0, 6,20,8).rotation.z=side*.12;
    mesh(rockGeometry,stone,arch, 0,28,0, 13.5,4.8,7);
    for (let i=0;i<13;i++) {
      const z=30-i*21, post=grounded('Trail marker',roadX(z)+17,z);
      mesh(box,wood,post, 0,.9,0, .13,1.8,.13).rotation.z=.12;
      mesh(box,cloth,post, -.24,1.4,0, .65,.16,.09);
    }
  } else {
    const trees: { x: number; z: number; h: number }[] = [];
    for (let i=0;i<(high ? 125 : 60);i++) {
      const [x,z]=scattering(640,65);
      if (Math.hypot(x-125,z+315)<68) continue;
      trees.push({x,z,h:4+rand()*6});
    }
    batch(cylinder,wood,trees.length,(object,i) => {
      const {x,z,h}=trees[i]; object.position.set(x,heightAt(x,z)+h*.4,z); object.scale.set(h*.075,h*.8,h*.075);
    },high);
    batch(rockGeometry,material('#485e36'),trees.length*3,(object,i) => {
      const {x,z,h}=trees[Math.floor(i/3)], part=i%3;
      object.position.set(x+Math.sin(part*2.1)*h*.22,heightAt(x,z)+h*(.75+part*.08),z+Math.cos(part*2.1)*h*.2);
      object.scale.set(h*.5,h*.43,h*.48); object.rotation.y=rand()*TAU;
    },high);

    const castle=grounded('The Borderland keep',125,-315);
    mesh(box,darkStone,castle, 0,2,0, 92,9,68);
    for (const x of [-24,24]) mesh(box,stone,castle, x,12.5,27, 30,15,5);
    mesh(box,stone,castle, 0,18,27, 18,4,5);
    mesh(box,stone,castle, 0,12.5,-27, 82,15,5);
    for (const x of [-39,39]) mesh(box,stone,castle, x,12.5,0, 5,15,54);
    for (const x of [-39,39]) for (const z of [-27,27]) {
      mesh(cylinder,darkStone,castle, x,16,z, 7,29,7);
      mesh(cylinder,stone,castle, x,30.7,z, 7.8,2,7.8);
      for (let i=0;i<8;i++) {
        const a=i*TAU/8; mesh(box,stone,castle, x+Math.cos(a)*7,32.3,z+Math.sin(a)*7, 2.4,2,2.4);
      }
      flag(castle,x,31,z,1.5);
    }
    mesh(box,stone,castle, 0,22,-7, 24,39,23);
    const roofGeometry=ownGeometry(new THREE.ConeGeometry(19,17,4));
    mesh(roofGeometry,material('#414e56'),castle, 0,49,-7, 1,1,1).rotation.y=Math.PI/4;
    flag(castle,0,57,-7,1.6);
    for (let i=0;i<23;i++) {
      const x=-38+i*3.5;
      if (Math.abs(x)>9) mesh(box,stone,castle, x,21.5,27, 1.8,3,5.3);
    }
    for (const x of [-7,0,7]) for (const y of [21,32]) mesh(box,metal,castle, x,y,4.56, 1.2,4,.15);

    const tentGeometry=ownGeometry(new THREE.CylinderGeometry(0,1,1,4));
    const tentMaterial=material('#a09b7b');
    for (let i=0;i<10;i++) {
      const x=(i%2 ? -1 : 1)*(35+Math.floor(i/2)%2*13), z=-35-Math.floor(i/2)*22;
      const tent=grounded('March camp',x,z);
      mesh(tentGeometry,tentMaterial,tent, 0,2.2,0, 4.5,4.4,6).rotation.y=Math.PI/4;
      mesh(box,wood,tent, 0,1.8,3.9, .12,3.6,.12);
      mesh(box,metal,tent, 4.5,.55,1, 1.7,1.1,1.1);
      if (i%3===0) flag(tent,5.8,0,0);
    }
    for (let i=0;i<12;i++) {
      const z=20-i*21; flag(grounded('March standard',roadX(z)+(i%2 ? -19 : 19),z),0,0,0,.95);
    }
    batch(ownGeometry(new THREE.OctahedronGeometry(.1,0)),material('#d1bb7c'),high ? 900 : 280,object => {
      const [x,z]=scattering(150,11); object.position.set(x,heightAt(x,z)+.35+rand()*.3,z); object.scale.set(1,.45,1);
    });
  }

  // Bake static architecture by material. A crenellated keep should not mean
  // hundreds of individual draw calls, especially when shadow maps are enabled.
  group.updateMatrixWorld(true);
  const architecture = new Map<THREE.Material, THREE.Mesh[]>();
  group.traverse(object => {
    if (!(object instanceof THREE.Mesh) || object instanceof THREE.InstancedMesh
      || object === terrain || object.material === flagSurface || Array.isArray(object.material)) return;
    const parts = architecture.get(object.material) ?? [];
    parts.push(object); architecture.set(object.material, parts);
  });
  for (const [surface, parts] of architecture) {
    const shapes = parts.map(part => {
      const shape = part.geometry.index ? part.geometry.toNonIndexed() : part.geometry.clone();
      return shape.applyMatrix4(part.matrixWorld);
    });
    const combined = mergeGeometries(shapes);
    for (const shape of shapes) shape.dispose();
    if (!combined) continue;
    const building = new THREE.Mesh(ownGeometry(combined), surface);
    building.name = 'Batched architecture'; building.castShadow = true; building.receiveShadow = true;
    group.add(building);
    for (const part of parts) part.removeFromParent();
  }

  // Only a few hundred small points, not a full-screen transparent dust layer.
  const moteCount=high ? 300 : 100, motePositions=new Float32Array(moteCount*3);
  for (let i=0;i<moteCount;i++) {
    motePositions[i*3]=(rand()-.5)*210; motePositions[i*3+1]=1+rand()*8; motePositions[i*3+2]=(rand()-.5)*210;
  }
  const moteGeometry=ownGeometry(new THREE.BufferGeometry());
  moteGeometry.setAttribute('position',new THREE.BufferAttribute(motePositions,3));
  const moteMaterial=ownMaterial(new THREE.ShaderMaterial({
    uniforms:{ uWorldTime:time, uTint:{value:new THREE.Color(sand ? '#e4c08e' : '#e4d7a2')}, uOpacity:{value:sand ? .22 : .38} },
    vertexShader:`
      uniform float uWorldTime;
      varying float vFade;
      void main() {
        vec3 p=position;
        p.x=mod(p.x+uWorldTime*${sand ? '2.1' : '.8'}+105.,210.)-105.;
        p.z=mod(p.z+uWorldTime*.4+105.,210.)-105.;
        p.y+=sin(uWorldTime*.6+position.x)*.4;
        vec4 view=modelViewMatrix*vec4(p,1.);
        vFade=(1.-smoothstep(55.,100.,length(p.xz)))*smoothstep(0.,5.,-view.z);
        gl_Position=projectionMatrix*view;
        gl_PointSize=clamp(30./max(-view.z,1.),1.,3.);
      }
    `,
    fragmentShader:`
      uniform vec3 uTint;
      uniform float uOpacity;
      varying float vFade;
      void main() {
        float dotShape=1.-smoothstep(.1,.5,length(gl_PointCoord-.5));
        gl_FragColor=vec4(uTint,dotShape*vFade*uOpacity);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }
    `,
    transparent:true, depthWrite:false,
  }));
  const motes=new THREE.Points(moteGeometry,moteMaterial);
  motes.name=sand ? 'Windblown sand' : 'Drifting pollen'; motes.frustumCulled=false; group.add(motes);
  const landmark=(x:number,z:number,label:string) => ({position:new THREE.Vector3(x,heightAt(x,z),z),label});
  const landmarks=sand ? [landmark(0,-95,'The Iron Caravan'),landmark(-49,-126,'Rustwater Station'),landmark(145,-235,'The Broken Gate')]
    : [landmark(0,-95,'The Borderland'),landmark(125,-315,'Borderland Keep'),landmark(-35,-57,'The March Camp')];
  return {
    group,heightAt,landmarks,spawn:new THREE.Vector3(0,heightAt(0,8),8),
    update:(_dt,elapsed,playerPosition) => {
      if (disposed) return;
      time.value=elapsed; motes.position.set(playerPosition.x,heightAt(playerPosition.x,playerPosition.z),playerPosition.z);
    },
    dispose:() => {
      if (disposed) return;
      disposed=true;
      for (const g of geometries) g.dispose();
      for (const m of materials) m.dispose();
      for (const object of instances) object.dispose();
      group.clear(); group.removeFromParent();
    },
  };
}
