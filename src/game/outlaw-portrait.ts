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
function makeMaterials() {
  // Pores are micro-relief only, not the cracked leather normal used for gloves.
  const size=128,data=new Uint8Array(size*size*4),albedo=new Uint8Array(size*size*4);
  for(let y=0;y<size;y++)for(let x=0;x<size;x++){
    const n=Math.sin(x*17.19+y*91.71)*43758.5453, f=n-Math.floor(n),i=(y*size+x)*4;
    data[i]=121+f*14;data[i+1]=121+(1-f)*14;data[i+2]=255;data[i+3]=255;
    const value=(f>.985?.955:.98+f*.02)*255;
    albedo[i]=value;albedo[i+1]=value*.995;albedo[i+2]=value*.985;albedo[i+3]=255;
  }
  const normal=new T.DataTexture(data,size,size);normal.wrapS=normal.wrapT=T.RepeatWrapping;
  normal.magFilter=T.LinearFilter;normal.minFilter=T.LinearMipmapLinearFilter;normal.generateMipmaps=true;normal.needsUpdate=true;
  const skinMap=new T.DataTexture(albedo,size,size);skinMap.wrapS=skinMap.wrapT=T.RepeatWrapping;
  skinMap.magFilter=T.LinearFilter;skinMap.minFilter=T.LinearMipmapLinearFilter;skinMap.generateMipmaps=true;skinMap.colorSpace=T.SRGBColorSpace;skinMap.needsUpdate=true;
  const skin=new T.MeshStandardMaterial({color:'#ffffff',vertexColors:true,roughness:.8,map:skinMap,normalMap:normal,normalScale:new T.Vector2(.14,.14)});
  const felt=surface('#66503a','cloth').clone();felt.vertexColors=true;felt.normalScale.setScalar(.09);
  const band=surface('#352b23','leather');
  const scarf=surface('#94876d','cloth').clone();scarf.vertexColors=true;scarf.normalScale.setScalar(.13);
  const eye=new T.MeshPhysicalMaterial({color:'#a09c83',roughness:.32,clearcoat:.6,clearcoatRoughness:.14});
  return {skin,felt,band,scarf,eye,hair:surface('#514334','hair'),crease:surface('#967159'),iris:surface('#615238'),pupil:surface('#171a16')};
}

function faceColor(_u:number,_v:number,[x,y,z]:Point) {
  const front=clamp((-z+.02)/.15,0,1),sun=gauss(y,.24,.06);
  const shadow=gauss(Math.abs(x),.066,.044)*gauss(y,.144,.04)*front;
  const warmth=gauss(Math.abs(x),.1,.04)*gauss(y,.099,.04)*front;
  const c=new T.Color('#b58a66');c.multiplyScalar(1-.15*shadow-.045*sun);
  c.lerp(new T.Color('#ac7558'),warmth*.25);
  return c;
}

function makeFace(parent:T.Group,m:ReturnType<typeof makeMaterials>){
  const head=grid(80,48,(u,v)=>{
    const y=-.145+v*.505,a=u*Math.PI*2,[rx,rz,cz]=section(skull,y),x=Math.sin(a)*rx;
    const z=cz-Math.cos(a)*rz;
    // skinDepth already includes the frontal falloff; applying it twice flattens
    // the sockets and moves the skull in front of the lateral eye apertures.
    return [x,y,Math.cos(a)>0?skinDepth(x,y):z];
  },faceColor,false,true);
  mesh(parent,head,m.skin).name='Continuous skull · brow sockets cheekbones nose';
  // A fitted hairline and sideburns break the bald cylindrical silhouette.
  mesh(parent,grid(48,12,(u,v)=>{
    const edgeAngle=1.05+.4*(1-v)**2,a=edgeAngle+u*(Math.PI*2-2*edgeAngle);
    const edge=.025+.06*Math.sin(a)**2+.004*Math.sin(a*19);
    const y=edge+v*(.289-edge),[rx,rz,cz]=section(skull,y);
    return [Math.sin(a)*(rx+.0018),y,cz-Math.cos(a)*(rz+.0018)];
  }),m.hair).name='Fitted hairline and sideburns';
  for(const side of [-1,1]){
    // Closed auricle: a rolled helix, recessed concha and softened attached lobe.
    const ear=new T.SphereGeometry(1,24,16),ep=ear.attributes.position,ec:number[]=[];
    for(let i=0;i<ep.count;i++){
      const px=ep.getX(i),py=ep.getY(i),pz=ep.getZ(i);
      const bowl=.011*gauss(py,.15,.5)*gauss(pz,-.12,.6)*Math.max(0,px);
      const p:Point=[side*(.147+px*.025-bowl),.105+py*.048,.014+pz*.028];
      ep.setXYZ(i,...p);const c=faceColor(0,0,p).multiplyScalar(1-bowl*15);ec.push(c.r,c.g*.96,c.b*.96);
    }
    if(side<0){const index=ear.index!;for(let i=0;i<index.count;i+=3){const a=index.getX(i);index.setX(i,index.getX(i+1));index.setX(i+1,a);}}
    ear.setAttribute('color',new T.Float32BufferAttribute(ec,3));ear.computeVertexNormals();
    mesh(parent,ear,m.skin).name='Sculpted ear';
    // Only an almond of wet sclera is exposed; the globe stays behind the socket.
    const eyeX=side*.064,eyeY=.151;
    const eyePoint=(u:number,v:number):Point=>{
      const t=u*2-1,x=eyeX+t*.031,y=eyeY+Math.sin(u*Math.PI)*(.0005+(v*2-1)*.0045)-.002*side*t;
      return [x,y,skinDepth(x,y)-.001-gauss(t,0,.8)*.0025];
    };
    mesh(parent,grid(24,4,eyePoint),m.eye).name='Recessed almond eye';
    // Skin ribbons bury the eye perimeter in upper/lower lids, no eyeball bulge.
    for(const upper of [false,true]){
      const lid=grid(28,4,(u,v)=>{
        const p=eyePoint(u,upper?1:0),s=Math.sin(u*Math.PI),dy=(upper?1:-1)*v*.006*s;
        const y=p[1]+dy,x=p[0];return [x,y,T.MathUtils.lerp(p[2]-.0015,skinDepth(x,y)-.0008,v)];
      },faceColor,!upper);
      mesh(parent,lid,m.skin).name=upper?'Upper eyelid':'Lower eyelid';
    }
    // Iris and pupil are curved patches sitting on the eye, never sphere props.
    for(const [radius,mat] of [[.0043,m.iris],[.002,m.pupil]] as const){
      const patch=grid(20,4,(u,v)=>{
        const a=u*Math.PI*2,r=v*radius,x=eyeX+Math.sin(a)*r,y=eyeY+.0005+Math.cos(a)*r;
        return [x,y,skinDepth(x,y)-.004-(radius<.004?.0004:0)];
      },undefined,false,true);mesh(parent,patch,mat);
    }
    // Tapered brow, packed close against the brow ridge, not thick tube eyebrows.
    mesh(parent,grid(28,3,(u,v)=>{
      const x=side*(.027+u*.083),y=.187+Math.sin(u*Math.PI)*.004+(v-.5)*.0035*Math.sin(u*Math.PI);
      return [x,y,skinDepth(x,y)-.0018];
    },undefined,side<0),m.hair).name='Tapered brow';
    mesh(parent,grid(22,2,(u,v)=>{
      const x=side*(.031+u*.073),y=.136-Math.sin(u*Math.PI)*.008+v*.0007;
      return [x,y,skinDepth(x,y)-.0006];
    },undefined,side<0),m.crease).name='Under-eye crease';
  }
}

function makeHat(parent:T.Group,m:ReturnType<typeof makeMaterials>){
  const dust=(u:number,v:number)=>new T.Color('#ffffff').multiplyScalar(.83+.12*Math.sin(u*11+v*6)**2+.05*v);
  const brim=(u:number,v:number,under=0):Point=>{
    const a=u*Math.PI*2,rx=.193+v*.242,rz=.17+v*.205,x=Math.sin(a)*rx;
    const y=.283+v**2*(.058*Math.sin(a)**4-.034*Math.max(0,Math.cos(a))+.012*Math.sin(a*3))-.009*under;
    return [x,y,-Math.cos(a)*rz-.008];
  };
  mesh(parent,grid(80,9,(u,v)=>brim(u,v),dust,true,true),m.felt).name='Swept felt brim';
  mesh(parent,grid(80,4,(u,v)=>brim(u,v,1),(u,v)=>dust(u,v).multiplyScalar(.61),false,true),m.felt);
  mesh(parent,grid(80,2,(u,v)=>{
    const p=brim(u,1);return [p[0],p[1]-v*.009,p[2]];
  },dust,false,true),m.felt).name='Bound brim edge';
  const crown:Profile=[[.277,.196,.173,0],[.32,.195,.172,0],[.43,.178,.158,.006],
    [.52,.158,.139,.016],[.563,.125,.11,.018],[.58,.05,.047,.019],[.581,.002,.002,.019]];
  mesh(parent,grid(64,22,(u,v)=>{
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
