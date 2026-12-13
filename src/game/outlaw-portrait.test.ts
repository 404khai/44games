import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { createOutlawPortrait } from './outlaw-portrait';

test('standalone outlaw fits the existing head pivot and stays within the rider budget',()=>{
  const {group}=createOutlawPortrait();let draws=0,triangles=0;
  group.traverse(o=>{
    if(!(o instanceof T.Mesh))return;
    draws++;triangles+=(o.geometry.index?.count??o.geometry.attributes.position.count)/3;
    for(const a of ['position','normal','uv'])for(const value of o.geometry.attributes[a].array)
      assert.ok(Number.isFinite(value),`${a} contains a non-finite value`);
  });
  assert.ok(draws<=12,`${draws} submissions`);
  assert.ok(triangles<=24000,`${triangles} triangles`);
  const bounds=new T.Box3().setFromObject(group);
  assert.ok(bounds.min.y>=-.3&&bounds.max.y<=.36,'Adult skull and fitted crown must fit the head-space envelope');
  assert.ok(bounds.min.x>=-.3&&bounds.max.x<=.3,'Brim must stay proportional to the adult head');
});

test('eye apertures face forward and remain recessed behind the brow',()=>{
  const {group}=createOutlawPortrait();group.updateMatrixWorld(true);
  const eye=group.children.find(o=>o instanceof T.Mesh&&o.material instanceof T.MeshPhysicalMaterial) as T.Mesh;
  assert.ok(eye);
  for(const x of [-.052,.052]){
    const hits=new T.Raycaster(new T.Vector3(x,.1,-.4),new T.Vector3(0,0,1)).intersectObject(eye);
    assert.ok(hits.length>0,'Eye must have outward-facing front triangles');
    const socketZ=hits[0].point.z;
    const browHits=new T.Raycaster(new T.Vector3(x,.129,-.4),new T.Vector3(0,0,1)).intersectObject(group,true);
    assert.ok(browHits.length>0);
    assert.ok(socketZ>browHits[0].point.z+.004,'Eye must sit behind its brow, not on top of the face');
  }
  // Cast against the whole portrait, not just the eyes: the skull must not
  // occlude the sclera on either side of either iris.
  for(const x of [-.066,-.038,.038,.066]){
    const hits=new T.Raycaster(new T.Vector3(x,.099,-.4),new T.Vector3(0,0,1)).intersectObject(group,true);
    assert.ok(hits[0]?.object===eye,`Skin clips eye aperture at x=${x}`);
  }
});

test('human-sized irises and pupils stay visible in front of the curved sclera',()=>{
  const {group}=createOutlawPortrait();group.updateMatrixWorld(true);
  const materialAt=(x:number,y:number)=>{
    const hit=new T.Raycaster(new T.Vector3(x,y,-.4),new T.Vector3(0,0,1)).intersectObject(group,true)[0];
    return ((hit?.object as T.Mesh)?.material as T.Material)?.name;
  };
  for(const x of [-.052,.052]){
    assert.equal(materialAt(x,.1),'Pupil and limbal ring','Pupil must not sink behind the eye');
    for(const dx of [-.006,.006])
      assert.equal(materialAt(x+dx,.102),'Hazel radial iris','Visible iris must surround the pupil, not a pinpoint');
  }
});

test('irises face forward inside bony orbits, not out through the temples',()=>{
  const {group}=createOutlawPortrait();group.updateMatrixWorld(true);
  const iris=group.children.find(o=>o instanceof T.Mesh&&(o.material as T.Material).name==='Hazel radial iris') as T.Mesh;
  iris.geometry.computeBoundingBox();const bounds=iris.geometry.boundingBox!;
  assert.ok(bounds.max.z-bounds.min.z<.002,'Iris must form a forward-facing corneal cap, not wrap around the face');
  for(const side of [-1,1])for(const z of [-.103,-.102,-.101])for(const y of [.096,.1,.104]){
    const hit=new T.Raycaster(new T.Vector3(side*.4,y,z),new T.Vector3(-side,0,0)).intersectObject(group,true)[0];
    const name=((hit?.object as T.Mesh)?.material as T.Material)?.name;
    assert.ok(name!=='Hazel radial iris'&&name!=='Pupil and limbal ring','Lateral orbital wall must shield the iris in profile');
  }
});

test('weathered skin pigment never wraps into green or blue texels',()=>{
  const {group}=createOutlawPortrait();
  const mesh=group.children.find(o=>o instanceof T.Mesh&&(o.material as T.Material).name.startsWith('Weathered skin')) as T.Mesh;
  const data=((mesh.material as T.MeshStandardMaterial).map!.image.data as Uint8Array);
  for(let i=0;i<data.length;i+=4)
    assert.ok(data[i]>=data[i+1]&&data[i+1]>=data[i+2],`Non-skin pigment at texel ${i/4}`);
});

test('bandanna follows the broad cheek plane without skin punching through its upper folds',()=>{
  const {group}=createOutlawPortrait();group.updateMatrixWorld(true);
  const bandanna=group.getObjectByName('Fitted bandanna')!;
  for(const side of [-1,1])for(const x of [.075,.09,.102])for(const y of [.005,.02,.03]){
    const hit=new T.Raycaster(new T.Vector3(side*x,y,-.4),new T.Vector3(0,0,1)).intersectObject(group,true)[0];
    assert.ok(hit&&bandanna.getObjectById(hit.object.id),`Cheek clips bandanna at ${side*x},${y}`);
  }
});

test('wind preserves buffers and has a matching custom depth shader on both tails',()=>{
  const portrait=createOutlawPortrait();
  const versions=portrait.fabrics.map(f=>{
    assert.ok(f.mesh.customDepthMaterial,'Wind shadow must follow the scarf');
    const p=f.mesh.geometry.attributes.position as T.BufferAttribute,n=f.mesh.geometry.attributes.normal as T.BufferAttribute;
    f.mesh.geometry.computeVertexNormals=()=>{throw new Error('Per-frame normal rebuild');};
    return [p.version,n.version];
  });
  assert.equal(portrait.fabrics.length,2);
  for(let i=0;i<120;i++)portrait.update(i/60,i/60);
  portrait.fabrics.forEach((f,i)=>{
    assert.equal((f.mesh.geometry.attributes.position as T.BufferAttribute).version,versions[i][0]);
    assert.equal((f.mesh.geometry.attributes.normal as T.BufferAttribute).version,versions[i][1]);
  });
});
