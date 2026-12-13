import * as T from 'three';
import { batchRigid, fabric, mesh, surface, type Fabric } from './model-geometry';

type Point = [number, number, number];
type Profile = [number, number, number, number][];

/** Head-local artwork: +Y up, -Z forward, origin at the existing Head pivot.
 * Keep the rig's (.86, .8, .86) Head scale; this group must not be rescaled.
 * Add group to Head and call update(time, breeze) alongside the rider's fabrics.
 * Owns no rig pivots and makes no network/canvas/DOM calls.
 */
export interface OutlawPortrait {
  group: T.Group;
  fabrics: Fabric[];
  update: (time: number, breeze?: number) => void;
}

const gauss = (x: number, center: number, width: number) => Math.exp(-(((x - center) / width) ** 2));
const clamp = T.MathUtils.clamp;

// Cubic cross-sections retain a chin, jaw, temples and domed cranium instead of
// the old straight cylinder. Nose, cheek and socket volumes share this surface.
const skull: Profile = [
  [-.145,.015,.027,-.003],[-.12,.071,.087,-.009],[-.08,.113,.113,.002],
  [-.015,.139,.136,.014],[.055,.148,.145,.014],[.12,.146,.15,.015],
  [.18,.134,.145,.019],[.235,.14,.143,.022],[.29,.132,.131,.026],
  [.335,.098,.1,.03],[.36,.008,.01,.03],
];

function section(profile: Profile, y: number) {
  let i = 0;
  while (i < profile.length - 2 && y > profile[i + 1][0]) i++;
  const t = clamp((y - profile[i][0]) / (profile[i + 1][0] - profile[i][0]), 0, 1);
  return [1, 2, 3].map(c => {
    const a = profile[Math.max(0, i - 1)][c], b = profile[i][c];
    const d = profile[i + 1][c], e = profile[Math.min(profile.length - 1, i + 2)][c];
    return .5 * ((2*b) + (d-a)*t + (2*a-5*b+4*d-e)*t*t + (-a+3*b-3*d+e)*t*t*t);
  });
}

function skinDepth(x: number, y: number) {
  const [rx, rz, center] = section(skull, y);
  const front = Math.sqrt(Math.max(0, 1 - (x/rx) ** 2));
  const socket = .019 * gauss(Math.abs(x), .064, .037) * gauss(y, .154, .027);
  const orbital = -.018 * gauss(Math.abs(x), .067, .046) * gauss(y, .184, .017);
  const cheek = -.014 * gauss(Math.abs(x), .102, .032) * gauss(y, .105, .027);
  const bridge = -.034 * gauss(x, 0, .018) * gauss(y, .144, .066);
  const tip = -.038 * gauss(x, 0, .026) * gauss(y, .088, .021);
  const ala = -.013 * gauss(Math.abs(x), .026, .013) * gauss(y, .079, .017);
  const temple = .009 * gauss(Math.abs(x), .126, .019) * gauss(y, .175, .044);
  const glabella=-.007*gauss(x,0,.024)*gauss(y,.197,.033);
  const weather=.0016*gauss(Math.abs(x),.112,.021)*gauss(y,.144-(Math.abs(x)-.094)*.37,.0018)
    +.001*gauss(x,0,.087)*gauss(y,.228+Math.abs(x)*.045,.0018);
  return center-rz*front + (socket+orbital+cheek+bridge+tip+ala+temple+glabella+weather)*front;
}

function grid(cols: number, rows: number, point: (u:number,v:number)=>Point,
  tint?: (u:number,v:number,p:Point)=>T.Color, reverse = false, seam = false) {
  const positions:number[] = [], uv:number[] = [], colors:number[] = [], index:number[] = [];
  for (let j=0;j<=rows;j++) for (let i=0;i<=cols;i++) {
    const u=i/cols,v=j/rows,p=point(u,v);positions.push(...p);uv.push(u,1-v);
    if(tint){const c=tint(u,v,p);colors.push(c.r,c.g,c.b);}
    if(j<rows&&i<cols){const k=j*(cols+1)+i,s=cols+1;
      if(reverse)index.push(k,k+1,k+s,k+1,k+s+1,k+s);
      else index.push(k,k+s,k+1,k+1,k+s,k+s+1);
    }
  }
  const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(positions,3));
  g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setIndex(index);
  if(tint)g.setAttribute('color',new T.Float32BufferAttribute(colors,3));g.computeVertexNormals();
  // Duplicate UV seam vertices have identical normals: no vertical lighting cut.
  if(seam){const n=g.attributes.normal;for(let j=0;j<=rows;j++){
    const a=j*(cols+1),b=a+cols,v=new T.Vector3().fromBufferAttribute(n,a).add(new T.Vector3().fromBufferAttribute(n,b)).normalize();
    n.setXYZ(a,v.x,v.y,v.z);n.setXYZ(b,v.x,v.y,v.z);
  }}
  return g;
}

let cached: ReturnType<typeof makeMaterials> | undefined;
// Periodic value noise keeps the cylindrical skin UV seam invisible. Coarse
// pigment, sun spots and fine pores have different scales, not one leather grain.
function noise(x:number,y:number,period:number) {
  const hash=(a:number,b:number)=>{
    const n=Math.imul((a+period)%period,374761393)^Math.imul((b+period)%period,668265263);
    return ((Math.imul(n^(n>>>13),1274126177)>>>0)/4294967295);
  };
  const ix=Math.floor(x),iy=Math.floor(y),fx=x-ix,fy=y-iy;
  const sx=fx*fx*(3-2*fx),sy=fy*fy*(3-2*fy);
  return T.MathUtils.lerp(T.MathUtils.lerp(hash(ix,iy),hash(ix+1,iy),sx),
    T.MathUtils.lerp(hash(ix,iy+1),hash(ix+1,iy+1),sx),sy);
}

function skinTextures() {
  const size=512,heights=new Float32Array(size*size);
  const albedo=new Uint8Array(size*size*4),normal=new Uint8Array(size*size*4),rough=new Uint8Array(size*size*4);
  for(let y=0;y<size;y++)for(let x=0;x<size;x++){
    const u=x/size,v=y/size,i=(y*size+x)*4;
    const broad=noise(u*9,v*9,9),mottle=noise(u*32,v*32,32),pore=noise(u*192,v*192,192);
    const freckle=Math.max(0,noise(u*224,v*224,224)-.78)*.25;
    const pigment=.93+.055*broad+.035*mottle-freckle;
    // Clamp before Uint8 storage: bright red wrapping to zero makes green skin.
    albedo[i]=255*clamp(pigment,0,1);albedo[i+1]=255*clamp(pigment-.015*mottle,0,1);
    albedo[i+2]=255*clamp(pigment-.025*mottle,0,1);albedo[i+3]=255;
    heights[y*size+x]=pore*.13+mottle*.025;
    const r=(.85+.12*mottle-.07*pore)*255;
    rough[i]=rough[i+1]=rough[i+2]=r;rough[i+3]=255;
  }
  for(let y=0;y<size;y++)for(let x=0;x<size;x++){
    const sample=(dx:number,dy:number)=>heights[((y+dy+size)%size)*size+(x+dx+size)%size];
    const n=new T.Vector3((sample(-1,0)-sample(1,0))*2,(sample(0,-1)-sample(0,1))*2,1).normalize(),i=(y*size+x)*4;
    normal[i]=(n.x*.5+.5)*255;normal[i+1]=(n.y*.5+.5)*255;normal[i+2]=(n.z*.5+.5)*255;normal[i+3]=255;
  }
  const texture=(data:Uint8Array)=>{
    const t=new T.DataTexture(data,size,size);t.wrapS=t.wrapT=T.RepeatWrapping;
    t.magFilter=T.LinearFilter;t.minFilter=T.LinearMipmapLinearFilter;t.generateMipmaps=true;t.needsUpdate=true;return t;
  };
  const map=texture(albedo);map.colorSpace=T.SRGBColorSpace;
  return {map,normalMap:texture(normal),roughnessMap:texture(rough)};
}

function makeMaterials() {
  const skin=new T.MeshStandardMaterial({color:'#ffffff',vertexColors:true,roughness:.96,...skinTextures(),normalScale:new T.Vector2(.55,.55)});
  skin.name='Weathered skin · pigment / pores / variable roughness';
  const felt=surface('#66503a','cloth').clone();felt.vertexColors=true;felt.normalScale.setScalar(.09);
  const band=surface('#352b23','leather');
  const scarf=surface('#94876d','cloth').clone();scarf.vertexColors=true;scarf.normalScale.setScalar(.13);
  const eye=new T.MeshPhysicalMaterial({color:'#c2b8a2',roughness:.23,clearcoat:.42,clearcoatRoughness:.12});
  const hair=surface('#4a392b','hair').clone();hair.vertexColors=true;hair.roughness=.96;hair.normalScale.set(.34,.16);hair.envMapIntensity=.1;
  const iris=new T.MeshStandardMaterial({color:'#ffffff',vertexColors:true,roughness:.42});iris.name='Hazel radial iris';
  const pupil=surface('#151a13').clone();pupil.roughness=.18;pupil.name='Pupil and limbal ring';
  return {skin,felt,band,scarf,eye,hair,crease:surface('#967159'),iris,pupil};
}

function faceColor(_u:number,_v:number,[x,y,z]:Point) {
  const front=clamp((-z+.02)/.15,0,1),sun=gauss(y,.24,.06);
  const shadow=gauss(Math.abs(x),.066,.044)*gauss(y,.144,.04)*front;
  const warmth=gauss(Math.abs(x),.1,.04)*gauss(y,.099,.04)*front;
  const c=new T.Color('#b49377');c.multiplyScalar(1-.18*shadow-.07*sun);
  c.lerp(new T.Color('#a86e57'),warmth*.42);
  const stubble=gauss(y,-.015,.07)*front;
  c.lerp(new T.Color('#796e60'),stubble*.23);
  const temple=gauss(Math.abs(x),.124,.025)*gauss(y,.205,.056);
  c.lerp(new T.Color('#876b53'),temple*.16);
  return c;
}

function makeFace(parent:T.Group,m:ReturnType<typeof makeMaterials>){
  const head=grid(80,42,(u,v)=>{
    const y=-.145+v*.505,a=u*Math.PI*2,[rx,rz,cz]=section(skull,y),x=Math.sin(a)*rx;
    const z=cz-Math.cos(a)*rz;
    // skinDepth already includes the frontal falloff; applying it twice flattens
    // the sockets and moves the skull in front of the lateral eye apertures.
    return [x,y,Math.cos(a)>0?skinDepth(x,y):z];
  },faceColor,false,true);
  mesh(parent,head,m.skin).name='Continuous skull · brow sockets cheekbones nose';
  // Cover the rig's plain neck cylinder without touching its transform. The
  // tapered nape and paired sternomastoid ridges share the face's skin response.
  const neck=grid(48,8,(u,v)=>{
    const a=u*Math.PI*2,y=-.23+v*.155;
    const tendon=.004*gauss(Math.abs(Math.sin(a)),.66-v*.2,.18);
    const radius=.129-v*.014+tendon;
    return [Math.sin(a)*radius,y,.003-Math.cos(a)*(radius+.002)];
  },(u,v,p)=>faceColor(u,v,p).lerp(new T.Color('#9f8368'),.2).multiplyScalar(.91+.06*v),false,true);
  const neckUV=neck.attributes.uv;
  for(let i=0;i<neckUV.count;i++)neckUV.setY(i,1-(neck.attributes.position.getY(i)+.145)/.505);
  mesh(parent,neck,m.skin).name='Tapered weathered neck and nape';
  makeHair(parent,m);
  for(const side of [-1,1]){
    // Closed auricle: a rolled helix, recessed concha and softened attached lobe.
    const ear=new T.SphereGeometry(1,28,16),ep=ear.attributes.position,ec:number[]=[];
    for(let i=0;i<ep.count;i++){
      const px=ep.getX(i),py=ep.getY(i),pz=ep.getZ(i);
      const r=Math.hypot(py,pz),out=Math.max(0,px),bowl=gauss(py,-.04,.4)*gauss(pz,-.15,.4);
      const helix=.026*gauss(r,.8,.14);
      const antihelix=.013*gauss(pz,.18+py*.3,.16)*gauss(py,.18,.67);
      const tragus=.015*gauss(py,-.2,.22)*gauss(pz,-.63,.2);
      const lobe=.012*gauss(py,-.8,.23);
      const relief=out*(.004+helix+antihelix+tragus+lobe-.007*bowl);
      const p:Point=[side*(.148+(px>0?relief:px*.007)),.103+py*.05,.013+pz*(.028+.004*py)];
      ep.setXYZ(i,...p);
      const c=faceColor(0,0,p).lerp(new T.Color('#ae715e'),.35).multiplyScalar(1-out*bowl*.29);
      ec.push(c.r,c.g,c.b);
    }
    if(side<0){const index=ear.index!;for(let i=0;i<index.count;i+=3){const a=index.getX(i);index.setX(i,index.getX(i+1));index.setX(i+1,a);}}
    ear.setAttribute('color',new T.Float32BufferAttribute(ec,3));ear.computeVertexNormals();
    mesh(parent,ear,m.skin).name='Sculpted ear';
    // Only an almond of wet sclera is exposed; the globe stays behind the socket.
    const eyeX=side*.064,eyeY=.151;
    const eyeDepth=(x:number,y:number)=>{
      const t=(x-eyeX)/.031,d=(y-eyeY)/.017;
      return skinDepth(x,y)-.0015-.005*Math.max(0,1-t*t-d*d);
    };
    const eyePoint=(u:number,v:number):Point=>{
      const t=u*2-1,x=eyeX+t*.031,y=eyeY+Math.sin(u*Math.PI)*T.MathUtils.lerp(-.0085,.012,v)-.002*side*t;
      return [x,y,eyeDepth(x,y)];
    };
    mesh(parent,grid(24,6,eyePoint),m.eye).name='Recessed almond eye';
    // Skin ribbons bury the eye perimeter in upper/lower lids, no eyeball bulge.
    for(const upper of [false,true]){
      const lid=grid(28,4,(u,v)=>{
        const p=eyePoint(u,upper?1:0),s=Math.sin(u*Math.PI),dy=(upper?1:-1)*v*(upper?.009:.006)*s;
        const y=p[1]+dy,x=p[0];return [x,y,T.MathUtils.lerp(p[2]-.0015,skinDepth(x,y)-.0008,v)];
      },(u,v,p)=>faceColor(u,v,p).multiplyScalar(upper?.88+.12*v:.95+.05*v),!upper);
      mesh(parent,lid,m.skin).name=upper?'Upper eyelid':'Lower eyelid';
    }
    // Human-sized irises, partly covered by the lids. Every patch follows the
    // same curved ocular surface; pupils cannot sink behind the sclera.
    for(const [radius,mat,depth] of [[.0104,m.pupil,.00015],[.0097,m.iris,.0003],[.0038,m.pupil,.00045]] as const){
      const patch=grid(24,4,(u,v)=>{
        const a=u*Math.PI*2,r=v*radius,x=eyeX+Math.sin(a)*r,t=(x-eyeX)/.031;
        const aperture=Math.cos(t*Math.PI/2),tilt=-.002*side*t;
        const y=clamp(eyeY+.001+Math.cos(a)*r,eyeY-.0085*aperture+tilt+.0003,eyeY+.012*aperture+tilt-.0003);
        return [x,y,eyeDepth(x,y)-depth];
      },mat===m.iris?(u,v)=>{
        const streak=(Math.sin(u*Math.PI*58+Math.sin(v*14))*.5+.5)*Math.sin(v*Math.PI);
        return new T.Color('#6b7153').lerp(new T.Color('#aa864b'),streak*.72+gauss(v,.4,.19)*.25)
          .multiplyScalar(.73+.27*Math.sin(v*Math.PI));
      }:undefined,false,true);
      mesh(parent,patch,mat).name=mat===m.iris?'Radial hazel iris':'Limbal ring / pupil';
    }
    // Tapered brow, packed close against the brow ridge, not thick tube eyebrows.
    mesh(parent,grid(28,3,(u,v)=>{
      const x=side*(.027+u*.083),y=.187+Math.sin(u*Math.PI)*.004+(v-.5)*.0035*Math.sin(u*Math.PI);
      return [x,y,skinDepth(x,y)-.0018];
    },u=>new T.Color('#c0af94').multiplyScalar(.73+.27*Math.sin(u*73)**2),side<0),m.hair).name='Tapered brow';
    mesh(parent,grid(24,2,(u,v)=>{
      const p=eyePoint(u,1),x=p[0],y=p[1]+Math.sin(u*Math.PI)*(.01+v*.0008);
      return [x,y,skinDepth(x,y)-.0009];
    },undefined,true),m.crease).name='Upper lid fold';
    mesh(parent,grid(22,2,(u,v)=>{
      const x=side*(.031+u*.073),y=.136-Math.sin(u*Math.PI)*.008+v*.0007;
      return [x,y,skinDepth(x,y)-.0006];
    },undefined,side<0),m.crease).name='Under-eye crease';
  }
}

function makeHair(parent:T.Group,m:ReturnType<typeof makeMaterials>){
  const edge=(a:number)=>.047+.052*Math.sin(a)**2+.006*Math.sin(a*13);
  const tint=(a:number,v:number)=>new T.Color('#cbbca1').multiplyScalar(.63+.18*Math.sin(a*37)**2+.12*v);
  mesh(parent,grid(48,8,(u,v)=>{
    const edgeAngle=1.03+.25*(1-v)**2,a=edgeAngle+u*(Math.PI*2-2*edgeAngle),low=edge(a);
    const y=low+v*(.29-low),[rx,rz,cz]=section(skull,y);
    return [Math.sin(a)*(rx+.002),y,cz-Math.cos(a)*(rz+.002)];
  },(u,v)=>tint(u*Math.PI*2,v)),m.hair).name='Close hair underlayer';
  // Overlapping, cambered locks end at different heights and taper to points.
  // They are opaque geometry, so both the rear silhouette and its shadow break
  // up without alpha sorting or another draw submission.
  for(let i=0;i<24;i++){
    const angle=1.08+i/23*(Math.PI*2-2.16),low=edge(angle)-.018-.012*Math.sin(i*7.13)**2;
    const root=.235+.035*Math.sin(i*2.1)**2;
    mesh(parent,grid(4,6,(u,v)=>{
      const width=.12*Math.sin(v*Math.PI)**.45*(1-v*.48);
      const a=angle+(u-.5)*width+.08*(1-v)+.02*Math.sin(v*4+i);
      const y=root+(low-root)*v,[rx,rz,cz]=section(skull,y);
      const lift=.003+.006*Math.sin(u*Math.PI)*Math.sin(v*Math.PI)+.008*v**4;
      return [Math.sin(a)*(rx+lift),y,cz-Math.cos(a)*(rz+lift)];
    },(_u,v)=>tint(angle,v)),m.hair).name='Tapered swept hair lock';
  }
  for(let i=0;i<8;i++){
    const angle=1.28+i/7*(Math.PI*2-2.56),low=edge(angle)-.014;
    mesh(parent,grid(2,4,(u,v)=>{
      const a=angle+(u-.5)*.023*(1-v)+.035*v,y=low+.035-v*.065,[rx,rz,cz]=section(skull,y);
      return [Math.sin(a)*(rx+.006+v*.012),y,cz-Math.cos(a)*(rz+.006+v*.012)];
    },(_u,v)=>tint(angle,v).multiplyScalar(1.15)),m.hair).name='Loose nape wisp';
  }
}

function makeHat(parent:T.Group,m:ReturnType<typeof makeMaterials>){
  const dust=(u:number,v:number)=>new T.Color('#ffffff').multiplyScalar(.83+.12*Math.sin(u*11+v*6)**2+.05*v);
  const brim=(u:number,v:number,under=0):Point=>{
    const a=u*Math.PI*2,rx=.193+v*.242,rz=.17+v*.205,x=Math.sin(a)*rx;
    const y=.283+v**2*(.058*Math.sin(a)**4-.034*Math.max(0,Math.cos(a))+.012*Math.sin(a*3))-.009*under;
    return [x,y,-Math.cos(a)*rz-.008];
  };
  mesh(parent,grid(64,8,(u,v)=>brim(u,v),dust,true,true),m.felt).name='Swept felt brim';
  mesh(parent,grid(64,3,(u,v)=>brim(u,v,1),(u,v)=>dust(u,v).multiplyScalar(.61),false,true),m.felt);
  mesh(parent,grid(64,2,(u,v)=>{
    const p=brim(u,1);return [p[0],p[1]-v*.009,p[2]];
  },dust,false,true),m.felt).name='Bound brim edge';
  const crown:Profile=[[.277,.196,.173,0],[.32,.195,.172,0],[.43,.178,.158,.006],
    [.52,.158,.139,.016],[.563,.125,.11,.018],[.58,.05,.047,.019],[.581,.002,.002,.019]];
  mesh(parent,grid(64,17,(u,v)=>{
    const y=.277+v*.304,a=u*Math.PI*2,[rx,rz,cz]=section(crown,y);
    const x=Math.sin(a)*rx,z=cz-Math.cos(a)*rz;
    const dent=.047*gauss(x,0,.043)*clamp((y-.47)/.1,0,1);
    const pinch=.012*gauss(y,.485,.044)*Math.max(0,Math.cos(a))*Math.sin(a*2)**2;
    return [x*(1-pinch*8),y-dent,z+pinch];
  },dust,false,true),m.felt).name='Pinched crown · recessed center crease';
  mesh(parent,grid(64,3,(u,v)=>{
    const y=.293+v*.035,a=u*Math.PI*2,[rx,rz,cz]=section(crown,y);
    return [Math.sin(a)*(rx+.002),y,cz-Math.cos(a)*(rz+.002)];
  },undefined,false,true),m.band).name='Worn leather hatband';
  // Overlapped flat band end on the left, not a bright ornamental buckle.
  const keeper=mesh(parent,new T.BoxGeometry(.006,.044,.027),m.band,[-.199,.31,.035]);keeper.rotation.y=-.12;
}

function makeScarf(parent:T.Group,m:ReturnType<typeof makeMaterials>){
  const scarfProfile:Profile=[[-.205,.06,.079,.024],[-.155,.11,.119,.019],[-.085,.153,.156,.008],
    [-.005,.164,.17,.004],[.065,.15,.151,.007]];
  mesh(parent,grid(80,26,(u,v)=>{
    const a=u*Math.PI*2,front=Math.max(0,Math.cos(a)),back=Math.max(0,-Math.cos(a));
    const y0=-.205+v*.27,[rx,rz,cz]=section(scarfProfile,y0);
    // Oblique, uneven tension folds are actual cloth curvature. The top rises
    // over the nose bridge and falls toward the ears; the lower point drapes.
    const y=y0+v**3*(.023*front**8-.027*(1-front)-.018*back)+.012*Math.sin(a+.3)*(1-v)
      +.11*(1-v)**1.7*(1-front**2);
    const pleat=(.004*Math.sin(v*23+Math.sin(a)*5+.8*Math.sin(a*3))+.002*Math.sin(v*43-a*3))*Math.sin(v*Math.PI);
    const radius=pleat+front*.004*gauss(v,.78,.2);
    return [Math.sin(a)*(rx+radius),y,cz-Math.cos(a)*(rz+radius)-front**12*.063*v**3];
  },(u,v)=>{
    const c=new T.Color('#ffffff'),shade=.83+.14*v+.025*Math.sin(u*23+v*17);
    return c.multiplyScalar(shade);
  },false,true),m.scarf).name='Bandanna · continuous diagonal tension folds';
  // Flattened knot and two broad, tapered tails sit behind the right ear.
  const knot=mesh(parent,new T.SphereGeometry(1,16,10),m.scarf,[.118,.005,.12],[.045,.029,.043]);
  const white=new T.Float32BufferAttribute(new Float32Array(knot.geometry.attributes.position.count*3).fill(.82),3);
  knot.geometry.setAttribute('color',white);knot.rotation.z=-.5;knot.name='Cloth knot';
  const tails:Fabric[]=[];
  for(const side of [-1,1]){
    const tailMat=m.scarf.clone();tailMat.vertexColors=false;
    const tail=fabric(parent,tailMat,9,18,(u,v)=>{
      const width=(.064-.042*v)*(u-.5),flutter=Math.sin(v*7+u*3)*.009*v;
      return [.125+width+v*(side>0?.085:-.025),.005-v*(side>0?.28:.205)+width*.5,
        .136+v*(side>0?.19:.24)+Math.sin(u*Math.PI)*.013+flutter];
    });tail.mesh.name='Tapered bandanna tail';tails.push(tail);
  }
  return tails;
}

/** A weathered adult outlaw portrait, ready to attach to the existing rig. */
export function createOutlawPortrait(): OutlawPortrait {
  const group=new T.Group();group.name='Outlaw portrait · sculpted head / felt hat / bandanna';
  const m=cached??=makeMaterials();makeFace(group,m);makeHat(group,m);
  const fabrics=makeScarf(group,m);batchRigid(group);
  return {group,fabrics,update(time,breeze=.35){
    const wind=clamp(Number.isFinite(breeze)?breeze:.35,0,2);
    for(const f of fabrics)f.update(time,wind);
  }};
}
