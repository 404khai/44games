import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

const TAU = Math.PI * 2;
type Point = {x: number; z: number};
type Habitat = (x: number, z: number) => boolean;
export type Plant = Point & {height: number; width: number; rotation: number; variant: number; tint: number; basal?: boolean};
export const highlandTrunkRadius = (height: number) => height*.038;

function sample(x: number, z: number, channel: number) {
  let n = Math.imul(x, 0x1f123bb5) ^ Math.imul(z, 0x5f356495) ^ Math.imul(channel, 0x6d2b79f5);
  n = Math.imul(n ^ (n >>> 16), 0x7feb352d);
  n = Math.imul(n ^ (n >>> 15), 0x846ca68b);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

function field(x: number, z: number, channel: number) {
  const ix = Math.floor(x), iz = Math.floor(z);
  const u = THREE.MathUtils.smoothstep(x - ix, 0, 1), v = THREE.MathUtils.smoothstep(z - iz, 0, 1);
  const {lerp} = THREE.MathUtils;
  return lerp(lerp(sample(ix, iz, channel), sample(ix+1, iz, channel), u),
    lerp(sample(ix, iz+1, channel), sample(ix+1, iz+1, channel), u), v);
}

export const meadowBands = (high: boolean) => high
  ? [{spacing: .37, inner: 0, fade: 21, outer: 32}, {spacing: 1.07, inner: 20, fade: 61, outer: 83}]
  : [{spacing: .44, inner: 0, fade: 16, outer: 26}, {spacing: 1.18, inner: 15, fade: 48, outer: 66}];
export type MeadowBand = ReturnType<typeof meadowBands>[number];
export const MEADOW_SEED_STRIDE = 13;
const MEADOW_PADDING = 6;
const tileCells = (band: MeadowBand) => band.inner ? 4 : 8;

export function visitMeadowTile(tile: Point, band: MeadowBand, allowed: Habitat, visit: (plant: Plant) => void) {
  const {spacing,inner}=band, cells=tileCells(band);
  const left=tile.x*cells, top=tile.z*cells;
  for(let iz=top;iz<top+cells;iz++) {
    for(let ix=left;ix<left+cells;ix++) {
      const x=(ix+sample(ix,iz,1))*spacing, z=(iz+sample(ix,iz,2))*spacing;
      const patch=field(x*.115,z*.115,3), tuft=field(x*.28,z*.28,4);
      const mottled=THREE.MathUtils.smoothstep(patch*.76+tuft*.24,.18,.72);
      const cover=inner ? .44+.5*mottled : .81+.19*mottled;
      if (sample(ix,iz,5)>cover || !allowed(x,z)) continue;
      const height=(.46+patch*.58)*(.69+sample(ix,iz,6)*.65);
      const seed=!inner && (ix+3*iz)%MEADOW_SEED_STRIDE===0 && sample(ix,iz,62)>.28;
      visit({x,z,height,width:(.9+sample(ix,iz,7)*.42)*(inner ? 1.57 : 1),
        rotation:sample(ix,iz,8)*TAU,variant:Number(seed),tint:field(x*.07,z*.07,9)*.68+sample(ix,iz,10)*.32});
    }
  }
}

export function createMeadowTileStream<T>(band: MeadowBand, load: (tile: Point) => T, unload: (tile: T) => void) {
  const cells=tileCells(band), size=cells*band.spacing;
  const outer=band.outer+MEADOW_PADDING, inner=Math.max(0,band.inner-MEADOW_PADDING);
  const reach=Math.ceil(outer/size), offsets: Point[]=[];
  // Test against the full rider tile so crossing a cell boundary cannot expose an empty strip.
  for(let z=-reach;z<=reach;z++) for(let x=-reach;x<=reach;x++) {
    if (Math.hypot(Math.max(0,Math.abs(x)-1),Math.max(0,Math.abs(z)-1))*size>=outer) continue;
    if (Math.hypot(Math.abs(x)+1,Math.abs(z)+1)*size<=inner) continue;
    offsets.push({x,z});
  }
  const loaded = new Map<string,T>();
  let cx=Infinity,cz=Infinity, builds: [string,Point][]=[], drops:string[]=[];
  function setCenter(position: Point) {
    const x=Math.floor(position.x/size), z=Math.floor(position.z/size);
    if(x===cx && z===cz) return;
    cx=x;cz=z;
    const wanted=new Set<string>();
    builds=[];
    for(const offset of offsets) {
      const tile={x:x+offset.x,z:z+offset.z}, key=`${tile.x}:${tile.z}`;
      wanted.add(key);
      if(!loaded.has(key)) builds.push([key,tile]);
    }
    const gap=({x,z}:Point)=>{
      const distance=Math.hypot((x+.5)*size-position.x,(z+.5)*size-position.z);
      return Math.max(distance-band.outer,band.inner-distance,0);
    };
    builds.sort((a,b)=>gap(b[1])-gap(a[1]));
    drops=Array.from(loaded.keys()).filter(key=>!wanted.has(key));
  }
  function step() {
    const drop=drops.pop();
    if(drop!==undefined) {
      unload(loaded.get(drop)!);loaded.delete(drop);
      return true;
    }
    const build=builds.pop();
    if(!build) return false;
    const [key,tile]=build;
    loaded.set(key,load(tile));
    return true;
  }
  return {setCenter,step,capacity:offsets.length*cells*cells,
    seedCapacity:offsets.length*cells*Math.ceil(cells/MEADOW_SEED_STRIDE)};
}

export function budgetMeadowUpdates(streams: readonly Pick<ReturnType<typeof createMeadowTileStream>,'setCenter'|'step'>[],
  now=()=>performance.now(), budget=3.2) {
  let next=0;
  return (position: Point) => {
    const deadline=now()+budget;
    for(const stream of streams) stream.setCenter(position);
    for(let i=0;i<streams.length && now()<deadline;i++) {
      const band=(next+i)%streams.length, stream=streams[band];
      if(!stream.step()) continue;
      next=(band+1)%streams.length;
      while(now()<deadline && stream.step()) {}
      break;
    }
  };
}

export function planHighlandUnderstory(trees: readonly Point[], high: boolean, allowed: Habitat, tallAllowed: Habitat) {
  const shrubs: Plant[] = [], ferns: Plant[] = [], saplings: Plant[] = [];
  const canopyDistance = (x: number, z: number) => {
    let d2 = Infinity;
    for (const tree of trees) d2 = Math.min(d2,(x-tree.x)**2+(z-tree.z)**2);
    return Math.sqrt(d2);
  };
  function patch(x: number, z: number, seed: number, woodland: boolean) {
    const woody = tallAllowed(x,z);
    const count = (woodland ? 2 : 1) + Math.floor(sample(seed,0,17)*(high ? 5 : 3));
    for (let i=0; i<count; i++) {
      const angle = sample(seed,i,18)*TAU, spread = Math.sqrt(sample(seed,i,19))*(woodland ? 5.1 : 4.2);
      const px = x+Math.cos(angle)*spread, pz = z+Math.sin(angle)*spread;
      if (!allowed(px,pz)) continue;
      const size = sample(seed,i,20), style = sample(seed,0,21);
      const plant = {x:px,z:pz,height: .28+.65*size**1.7+(woodland ? .24 : 0),
        width:.73+sample(seed,i,22)*.95,rotation:sample(seed,i,23)*TAU,
        variant:Math.floor(((style*.8+sample(seed,i,24)*.45)%1)*4),tint:sample(seed,i,25)};
      if (woody && tallAllowed(px,pz) && (i===0 || sample(seed,i,26)<(woodland ? .61 : .40))) shrubs.push(plant);
      else ferns.push({...plant,height:plant.height*.64});
    }
    if (woodland && woody && sample(seed,0,27)<.44) {
      saplings.push({x,z,height:1.35+sample(seed,0,28)*3.4,width:.74+sample(seed,0,29)*.38,
        variant:Math.floor(sample(seed,0,30)*3), rotation:sample(seed,0,31)*TAU,tint:sample(seed,0,32)});
    }
  }
  trees.forEach((tree,i) => {
    const seed = i+1;
    const local = Math.hypot(tree.x,tree.z+45)<240;
    const spin = sample(seed,0,63)*TAU;
    const neighbors = local ? (high ? 8 : 6) : (high ? 4 : 3);
    for (let j=0;j<neighbors;j++) {
      const angle=spin+j*2.39996+(sample(seed,j,64)-.5)*.8;
      const reach=1.9+sample(seed,j,65)*(local ? 5.4 : 3.8);
      const x=tree.x+Math.cos(angle)*reach, z=tree.z+Math.sin(angle)*reach;
      if(!allowed(x,z)) continue;
      const shrub=j%3!==1 && tallAllowed(x,z);
      const vigor=sample(seed,j,66);
      const plant={x,z,height:shrub ? .86+vigor*.92 : .62+vigor*.62,width:1+sample(seed,j,67)*.81,
        rotation:angle,variant:Math.floor(sample(seed,j,68)*4),tint:sample(seed,j,69),basal:local};
      (shrub ? shrubs : ferns).push(plant);
    }
    if (sample(seed,0,11)>(high ? .70 : .8)) return;
    const angle=sample(seed,0,12)*TAU, reach=7+sample(seed,0,13)*(local ? 20 : 28);
    const x=tree.x+Math.cos(angle)*reach, z=tree.z+Math.sin(angle)*reach;
    const distance=canopyDistance(x,z);
    if (distance<5 || !allowed(x,z)) return;
    const edge=THREE.MathUtils.smoothstep(distance,5,12)*(1-THREE.MathUtils.smoothstep(distance,20,35));
    if (sample(seed,0,14)<.25+edge*.75) patch(x,z,seed,true);
  });
  for (let iz=-15; iz<=10; iz++) for (let ix=-10; ix<=10; ix++) {
    const x=(ix+sample(ix,iz,33))*22, z=(iz+sample(ix,iz,34))*22;
    if (sample(ix,iz,35)>(high ? .16 : .11)*field(x*.025,z*.025,36) || canopyDistance(x,z)<24) continue;
    if (allowed(x,z)) patch(x,z,-1-(iz+15)*21-(ix+10),false);
  }
  return {shrubs,ferns,saplings};
}

export function createWoodlandShrub(variant: number, high: boolean) {
  const shade=new THREE.Color(), dark=new THREE.Color('#2c4932');
  const young=new THREE.Color(['#6b8248','#66783f','#777c48','#50754b'][variant]);
  const lobes: THREE.BufferGeometry[]=[];
  for(let i=0;i<(high ? 5 : 4);i++) {
    const lobe=new THREE.IcosahedronGeometry(1), positions=lobe.attributes.position;
    const colors: number[]=[];
    const angle=i*2.39996+variant*.81;
    const offset=i===0 ? 0 : .23+sample(i,variant,75)*.14;
    const width=i===0 ? .42 : .24+sample(i,variant,76)*.13;
    const height=i===0 ? .49 : .22+sample(i,variant,77)*.21;
    for(let j=0;j<positions.count;j++) {
      const x=positions.getX(j), y=positions.getY(j), z=positions.getZ(j);
      const r=1+.14*Math.sin(x*7+y*8+z*5+i);
      const top=(y+1)*.5;
      positions.setXYZ(j,x*r*width+Math.cos(angle)*offset,height+height*y*r,z*r*width+Math.sin(angle)*offset);
      shade.copy(dark).lerp(young,.18+.75*top).multiplyScalar(.84+Math.cos(x*6+z*8)*.13);
      colors.push(shade.r,shade.g,shade.b);
    }
    lobe.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));
    lobe.computeVertexNormals();lobes.push(lobe);
  }
  const geometry=mergeGeometries(lobes)!;
  for(const lobe of lobes) lobe.dispose();
  return geometry;
}

export function createMeadowBlades(stems: number) {
  const positions: number[] = [], colors: number[] = [], indices: number[] = [];
  const root = new THREE.Color('#626c38'), middle = new THREE.Color('#778b47'), tip = new THREE.Color('#9aa560');
  const color = new THREE.Color();
  for (let stem=0; stem<stems; stem++) {
    const angle=stem*2.39996, dx=Math.cos(angle), dz=Math.sin(angle);
    const offset=.045+sample(stem,0,37)*.25, height=.58+sample(stem,0,38)*.56;
    const lean=.15+sample(stem,0,39)*.35, width=.032+sample(stem,0,40)*.032;
    const vertex = (level: number, side: number) => {
      const radius=offset+level*level*lean, edge=side*width*(1-.45*level);
      positions.push(dx*radius-dz*edge, level*height, dz*radius+dx*edge);
      color.copy(level===0 ? root : level===1 ? tip : middle).multiplyScalar(.76+sample(stem,0,41)*.37);
      colors.push(color.r,color.g,color.b);
    };
    const n=positions.length/3;
    vertex(0,-1);vertex(0,1);vertex(.56,-1);vertex(.56,1);vertex(1,0);
    indices.push(n,n+1,n+2,n+1,n+3,n+2,n+2,n+3,n+4);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  geometry.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
}

export function createMeadowSeedHeads() {
  const positions: number[] = [], colors: number[] = [], indices: number[] = [];
  const stemColor=new THREE.Color('#7a8648'), seedColor=new THREE.Color('#b6a474');
  for(let side=0;side<2;side++) {
    const n=positions.length/3, dx=1-side, dz=side;
    for(const [x,y,reach,head] of [[-.011,0,.03,0],[.011,0,.03,0],[.025,.91,.1,0],[.043,.91,.1,0],
      [.032,.8,.12,1],[-.004,.93,.12,1],[.069,.95,.12,1],[.046,1.16,.12,1]]) {
      positions.push(reach+dx*x,y,.06+dz*x);
      const color=head ? seedColor : stemColor;
      colors.push(color.r,color.g,color.b);
    }
    indices.push(n,n+1,n+2,n+1,n+3,n+2,n+4,n+5,n+6,n+5,n+7,n+6);
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  geometry.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));
  geometry.setIndex(indices);geometry.computeVertexNormals();
  return geometry;
}

export function createPineCrown(variant: number, high: boolean) {
  const positions: number[] = [], colors: number[] = [], indices: number[] = [];
  const tiers=high ? 8 : 6, sides=high ? 14 : 10;
  const palette = ['#233126','#475c39','#657749','#536641'].map(color=>new THREE.Color(color));
  const color=new THREE.Color();
  for (let tier=0;tier<tiers;tier++) {
    const t=tier/(tiers-1), base=.28+.57*t+(sample(tier,0,52+variant)-.5)*.052;
    const width=(.25-.199*t)*[1,.76,1.17][variant]*(.71+sample(tier,0,55+variant)*.54);
    const n=positions.length/3, top=tier===tiers-1 ? 1.05 : base+.20;
    const bearing=sample(tier,variant,70)*TAU;
    const leanX=(variant-1)*base*base*.1+Math.cos(bearing)*width*.19;
    const leanZ=Math.sin(bearing)*width*.22;
    for (let ring=0;ring<4;ring++) for (let i=0;i<sides;i++) {
      const angle=i/sides*TAU+tier*1.19+variant*.63+(sample(i,tier,71+variant)-.5)*.25;
      const aspect=.63+.4*sample(i,tier,42+variant)+.32*Math.cos(angle-bearing);
      const reach=(i%2 ? 1.37 : .62)*aspect;
      const dx=Math.cos(angle), dz=Math.sin(angle);
      const radius=width*[.11,reach,.42+.26*reach,.073][ring];
      const droop=width*(.42*reach+(sample(i,tier,58+variant)-.5)*.47);
      const y=[base-.048,base+.022-droop,base+.074-droop*.33,top][ring];
      positions.push(dx*radius+leanX,y,dz*radius+leanZ);
      color.copy(palette[ring]).multiplyScalar(.61+.34*sample(i,tier,47+variant)+.21*t+(ring===1 ? reach*.16 : 0));
      colors.push(color.r,color.g,color.b);
      if (ring<3) {
        const a=n+ring*sides+i,b=n+ring*sides+(i+1)%sides;
        indices.push(a,a+sides,b,b,a+sides,b+sides);
      }
    }
    for (let i=1;i<sides-1;i++) indices.push(n,n+i,n+i+1,n+3*sides,n+3*sides+i+1,n+3*sides+i);
  }
  const geometry=new THREE.BufferGeometry();
  geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
  geometry.setAttribute('color',new THREE.Float32BufferAttribute(colors,3));
  geometry.setIndex(indices);geometry.computeVertexNormals();
  return geometry;
}
