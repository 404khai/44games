import * as THREE from 'three';

const TAU = Math.PI * 2;
type Point = {x: number; z: number};
type Habitat = (x: number, z: number) => boolean;
export type Plant = Point & {height: number; width: number; rotation: number; variant: number; tint: number};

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
  ? [{spacing: .47, inner: 0, fade: 27, outer: 42}, {spacing: 1.45, inner: 25, fade: 65, outer: 83}]
  : [{spacing: .61, inner: 0, fade: 22, outer: 35}, {spacing: 1.62, inner: 21, fade: 49, outer: 65}];
type MeadowBand = ReturnType<typeof meadowBands>[number];
export const MEADOW_REFRESH = 4;
export const meadowCapacity = ({spacing, outer}: MeadowBand) => (Math.ceil(2 * (outer + MEADOW_REFRESH) / spacing) + 1) ** 2;

export function visitMeadowPlants(center: Point, band: MeadowBand, allowed: Habitat, visit: (plant: Plant) => void) {
  const {spacing, inner, outer} = band, reach = outer + MEADOW_REFRESH;
  for (let iz=Math.floor((center.z-reach)/spacing); iz<=Math.floor((center.z+reach)/spacing); iz++) {
    for (let ix=Math.floor((center.x-reach)/spacing); ix<=Math.floor((center.x+reach)/spacing); ix++) {
      const x=(ix+sample(ix,iz,1))*spacing, z=(iz+sample(ix,iz,2))*spacing;
      const d2=(x-center.x)**2+(z-center.z)**2;
      if (d2>reach**2 || d2<Math.max(0,inner-MEADOW_REFRESH)**2) continue;
      const patch=field(x*.115,z*.115,3), tuft=field(x*.28,z*.28,4);
      const cover=.12+.83*THREE.MathUtils.smoothstep(patch*.76+tuft*.24,.23,.65);
      if (sample(ix,iz,5)>cover || !allowed(x,z)) continue;
      const height=(.35+patch*.48)*(.72+sample(ix,iz,6)*.55);
      visit({x,z,height,width:(.76+sample(ix,iz,7)*.48)*(inner ? 1.65 : 1),
        rotation:sample(ix,iz,8)*TAU,variant:0,tint:THREE.MathUtils.clamp(field(x*.07,z*.07,9)*.76+sample(ix,iz,10)*.24,0,1)});
    }
  }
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
    if (sample(seed,0,11)>(high ? .70 : .8)) return;
    const angle=sample(seed,0,12)*TAU, reach=8+sample(seed,0,13)*27;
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

export function createMeadowBlades(stems: number) {
  const positions: number[] = [], colors: number[] = [], indices: number[] = [];
  const root = new THREE.Color('#4e572b'), middle = new THREE.Color('#75844c'), tip = new THREE.Color('#b2ae70');
  const color = new THREE.Color();
  for (let stem=0; stem<stems; stem++) {
    const angle=stem*2.39996, dx=Math.cos(angle), dz=Math.sin(angle);
    const offset=.045+sample(stem,0,37)*.19, height=.63+sample(stem,0,38)*.47;
    const lean=.09+sample(stem,0,39)*.31, width=.016+sample(stem,0,40)*.025;
    const vertex = (level: number, side: number) => {
      const radius=offset+level*level*lean, edge=side*width*(1-.63*level);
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

export function createPineCrown(variant: number, high: boolean) {
  const positions: number[] = [], colors: number[] = [], indices: number[] = [];
  const tiers=high ? 8 : 6, sides=high ? 12 : 8;
  const palette = ['#36452f','#586b44','#6e8050','#889662'].map(color=>new THREE.Color(color));
  const color=new THREE.Color();
  for (let tier=0;tier<tiers;tier++) {
    const t=tier/(tiers-1), base=.25+.57*t+(sample(tier,0,52+variant)-.5)*.026;
    const width=(.24-.192*t)*[1,.76,1.17][variant]*(.82+sample(tier,0,55+variant)*.34);
    const n=positions.length/3, flare=variant===1 ? .025 : .045, top=tier===tiers-1 ? 1.05 : base+.23;
    for (let ring=0;ring<4;ring++) for (let i=0;i<sides;i++) {
      const angle=i/sides*TAU+tier*1.19+variant*.63;
      const jagged=(i%2 ? 1.14 : .66)*(.78+sample(i,tier,42+variant)*.45);
      const dx=Math.cos(angle), dz=Math.sin(angle), lean=(variant-1)*base*base*.065;
      const radius=width*[.13,1,.62,.065][ring]*(ring===1 || ring===2 ? jagged : 1);
      const droop=(sample(i,tier,58+variant)-.5)*.052;
      const y=[base-.047,base-(i%2 ? flare : 0)+droop,base+.067+droop*.6,top][ring];
      positions.push(dx*radius+lean,y,dz*radius);
      color.copy(palette[ring]).multiplyScalar(.79+sample(i,tier,47+variant)*.27+t*.12);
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
