import assert from 'node:assert/strict';
import test from 'node:test';
import { budgetMeadowUpdates, createMeadowBlades, createMeadowSeedHeads, createMeadowTileStream, createPineCrown, createWoodlandShrub, highlandTrunkRadius, meadowBands, planHighlandUnderstory, visitMeadowTile, type Plant } from './highland-vegetation';
import { moveCircle } from './rules';

test('meadow bands follow the rider with bounded, stable world-space clumps', () => {
  const habitat = (x: number, z: number) => Math.abs(x-210)>1.5 && Math.abs(z+183)>3;
  for (const high of [true,false]) for (const band of meadowBands(high)) {
    const sample = (x: number, z: number) => {
      const plants: Plant[] = [];
      const stream=createMeadowTileStream(band,tile=>visitMeadowTile(tile,band,habitat,plant=>plants.push(plant)),()=>{});
      stream.setCenter({x,z});
      while(stream.step()) {}
      return {plants:plants.filter(p=>Math.hypot(p.x-x,p.z-z)<=band.outer+5),...stream};
    };
    const {plants,capacity,seedCapacity}=sample(210,-183), {plants:moved}=sample(214,-183);
    assert.ok(plants.length>1000 && plants.length<=capacity);
    const seedHeads=plants.filter(p=>p.variant===1).length;
    if (band.inner===0) {
      assert.ok(plants.filter(p=>Math.hypot(p.x-210,p.z+183)<band.fade).length>=(band.fade/band.spacing)**2*1.7);
      assert.ok(seedHeads>0 && seedHeads<=seedCapacity);
    } else assert.equal(seedHeads,0);
    const key = (p: Plant) => `${p.x}:${p.z}`;
    const movedByLocation=new Map(moved.map(p=>[key(p),p]));
    for (const plant of plants) {
      assert.ok(habitat(plant.x,plant.z));
      if (Math.hypot(plant.x-214,plant.z+183)<band.outer &&
        Math.hypot(plant.x-214,plant.z+183)>=band.inner) {
        assert.deepEqual(movedByLocation.get(key(plant)),plant);
      }
      assert.ok(Math.hypot(plant.x-210,plant.z+183)<=band.outer+5);
    }
    assert.ok(plants.some(p=>p.height>.75) && plants.some(p=>p.height<.4));
  }
});

test('meadow refreshes at most one due band per frame and yields at the time budget', () => {
  const builds: number[]=[];
  let now=0;
  const update=budgetMeadowUpdates([0,1].map(band=>{
    let pending=0,last=0;
    return {
      setCenter:({x}:{x:number})=>{if(x!==last) {pending=8;last=x;}},
      step:()=>{
        if(!pending) return false;
        pending--;now++;builds.push(band);return true;
      }
    };
  }),()=>now,4);
  update({x:0,z:0});assert.deepEqual(builds,[]);
  update({x:4,z:0});assert.deepEqual(builds,[0,0,0,0]);
  update({x:4,z:0});assert.deepEqual(builds.slice(4),[1,1,1,1]);
  update({x:4,z:0});assert.deepEqual(builds.slice(8),[0,0,0,0]);
  update({x:4,z:0});assert.deepEqual(builds.slice(12),[1,1,1,1]);
  update({x:4,z:0});assert.equal(builds.length,16);
});

test('streamed meadow tiles retain visible clumps and only regenerate the exposed strip', () => {
  for(const high of [true,false]) for(const band of meadowBands(high)) {
    const active=new Map<string,Plant[]>();
    let now=0,loads=0;
    const stream=createMeadowTileStream(band,tile=>{
      const key=`${tile.x}:${tile.z}`, plants:Plant[]=[];
      assert.ok(!active.has(key));
      visitMeadowTile(tile,band,()=>true,plant=>plants.push(plant));
      active.set(key,plants);now++;loads++;
      return key;
    },key=>{assert.ok(active.delete(key));now++;});
    const start={x:-2,z:8};
    stream.setCenter(start);
    while(stream.step()) {}
    const initialLoads=loads, initial=new Set(active.values());
    const tick=budgetMeadowUpdates([stream],()=>now,48);
    for(let i=1;i<=12;i++) {
      const position={x:start.x+i*.65,z:start.z-i*.3};
      tick(position);
      const visible=({x,z}:Plant)=>{
        const distance=Math.hypot(x-position.x,z-position.z);
        return distance>band.inner && distance<band.outer;
      };
      const expected:Plant[]=[];
      const reference=createMeadowTileStream(band,tile=>visitMeadowTile(tile,band,()=>true,
        plant=>{if(visible(plant)) expected.push(plant);}),()=>{});
      reference.setCenter(position);
      while(reference.step()) {}
      const compare=(a:Plant,b:Plant)=>a.x-b.x || a.z-b.z;
      const actual=[...active.values()].flat().filter(visible).sort(compare);
      assert.deepEqual(actual,expected.sort(compare));
    }
    assert.ok(loads-initialLoads>0 && loads-initialLoads<initialLoads/3);
    assert.ok([...active.values()].filter(plants=>initial.has(plants)).length>initialLoads*2/3);
  }
});

test('woodland transitions favor clustered shrubs and saplings, and preserve clearings', () => {
  const trees=Array.from({length:35},(_,i)=>({x:(i%5)*17,z:Math.floor(i/5)*17}));
  const allowed = (x: number, z: number) => Math.abs(x-31)>4 && Math.abs(z-47)>3;
  const tall = (x: number, z: number) => allowed(x,z) && z>16;
  const plan=planHighlandUnderstory(trees,true,allowed,tall);
  assert.deepEqual(plan,planHighlandUnderstory(trees,true,allowed,tall));
  assert.ok(plan.ferns.length>0 && plan.saplings.length>0 && plan.shrubs.length>0);
  assert.ok(plan.ferns.every(p=>allowed(p.x,p.z)));
  assert.ok([...plan.shrubs,...plan.saplings].every(p=>tall(p.x,p.z)));
  const distanceToCanopy = (p: Plant) => Math.min(...trees.map(t=>Math.hypot(p.x-t.x,p.z-t.z)));
  assert.ok(plan.saplings.every(p=>distanceToCanopy(p)>=5 && distanceToCanopy(p)<=35));
  assert.ok(plan.ferns.filter(p=>distanceToCanopy(p)<7).length>=trees.length);
  assert.ok(plan.shrubs.filter(p=>distanceToCanopy(p)<7).length>=trees.length);
  assert.ok(plan.shrubs.filter(p=>p.basal).every(p=>distanceToCanopy(p)<8 && p.height>=.86));
  assert.ok(plan.shrubs.some(p=>distanceToCanopy(p)>40));
  const edge=plan.shrubs.filter(p=>distanceToCanopy(p)<24);
  const open=planHighlandUnderstory([],true,allowed,tall).shrubs
    .filter(p=>distanceToCanopy(p)<24);
  assert.ok(edge.length>open.length*3);
  assert.equal(new Set(plan.shrubs.map(p=>p.variant)).size,4);
});

test('performance vegetation uses simpler geometry without losing rooted blades or crown volume', () => {
  const grass=createMeadowBlades(5);
  grass.computeBoundingBox();
  assert.equal(grass.boundingBox!.min.y,0);
  assert.ok(grass.boundingBox!.max.y>.9);
  assert.equal(grass.attributes.position.count,grass.attributes.color.count);
  assert.ok(grass.boundingBox!.max.x-grass.boundingBox!.min.x>.6);
  const seeds=createMeadowSeedHeads();
  seeds.computeBoundingBox();
  assert.ok(seeds.boundingBox!.max.y>grass.boundingBox!.max.y);
  const shrub=createWoodlandShrub(0,false);
  shrub.computeBoundingBox();
  assert.ok(shrub.boundingBox!.max.y>.8 && shrub.boundingBox!.min.y<.25);
  assert.ok(shrub.attributes.position.count/3<=80);
  for(let variant=0;variant<3;variant++) {
    const low=createPineCrown(variant,false), high=createPineCrown(variant,true);
    assert.ok(low.index!.count<high.index!.count);
    low.computeBoundingBox();
    assert.ok(low.boundingBox!.max.y>=1 && low.boundingBox!.min.y<.24);
    assert.ok(low.boundingBox!.max.x-low.boundingBox!.min.x>.24);
    assert.ok(low.boundingBox!.max.z-low.boundingBox!.min.z>.24);
    assert.equal(low.attributes.position.count,low.attributes.color.count);
    const skirt=Array.from({length:10},(_,i)=>low.attributes.position.getY(i+10));
    assert.ok(Math.max(...skirt)-Math.min(...skirt)>.05);
    assert.ok(low.attributes.color.getY(0)<low.attributes.color.getY(20));
  }
});

test('the mounted movement sweep blocks a sapling with a scaled-down trunk radius', () => {
  const radius=highlandTrunkRadius(3);
  assert.equal(radius*4,highlandTrunkRadius(12));
  const sapling={x:0,z:0,radius};
  const stopped=moveCircle(0,4,0,-8,.9,[sapling]);
  assert.ok(stopped.z>=.9+radius && stopped.z<1.3);
  const clear=moveCircle(.91+radius,4,0,-8,.9,[sapling]);
  assert.equal(clear.z,-4);
});
