import * as T from 'three';

export const DEFAULT_CAMERA_ZOOM=1.65;
export const DEFAULT_CAMERA_PITCH=.04;

export function riderHeadHeight(rider:T.Object3D) {
  const head=rider.getObjectByName('Head');
  if(!head)return 2.4;
  rider.updateWorldMatrix(true,true);
  return new T.Box3().setFromObject(head).max.y-rider.getWorldPosition(new T.Vector3()).y;
}

/** Scale the riding composition with the actual model instead of a fixed world-space boom. */
export function cameraFraming(mounted:boolean,height:number,zoom=DEFAULT_CAMERA_ZOOM,pitch=DEFAULT_CAMERA_PITCH) {
  const distance=height*zoom*(mounted?1:1.3);
  return {distance,eye:height*(mounted?.89:1.06)+pitch*distance*.7,
    focus:height*(mounted?.68:.63),ahead:height*(mounted?.6:.7)};
}

/** Small, tileable cloud coverage texture; generated once, with no extra render pass. */
export function cloudCoverage() {
  const size=128,data=new Uint8Array(size*size);
  const hash=(x:number,y:number,period:number)=>{
    let n=Math.imul((x+period)%period,374761393)^Math.imul((y+period)%period,668265263);
    n=Math.imul(n^(n>>>13),1274126177);return ((n^(n>>>16))>>>0)/4294967295;
  };
  for(let y=0;y<size;y++)for(let x=0;x<size;x++) {
    let value=0,weight=.5,total=0;
    for(let cells=2;cells<=32;cells*=2) {
      const u=x/size*cells,v=y/size*cells,ix=Math.floor(u),iy=Math.floor(v);
      const a=u-ix,b=v-iy,s=a*a*(3-2*a),t=b*b*(3-2*b);
      value+=T.MathUtils.lerp(T.MathUtils.lerp(hash(ix,iy,cells),hash(ix+1,iy,cells),s),
        T.MathUtils.lerp(hash(ix,iy+1,cells),hash(ix+1,iy+1,cells),s),t)*weight;
      total+=weight;weight*=.5;
    }
    data[y*size+x]=Math.round(value/total*255);
  }
  const texture=new T.DataTexture(data,size,size,T.RedFormat);
  texture.wrapS=texture.wrapT=T.RepeatWrapping;texture.magFilter=T.LinearFilter;
  texture.minFilter=T.LinearMipmapLinearFilter;texture.generateMipmaps=true;texture.needsUpdate=true;
  return texture;
}

export const cloudFragment=`
uniform sampler2D cloudCoverage;
uniform float cloudTime;
`;
export const shadeClouds=`
if(direction.y>.04){
  vec2 cloudUv=direction.xz/(direction.y+.15)*.6+vec2(cloudTime*.0008,0.);
  float coverage=texture2D(cloudCoverage,cloudUv).r*.7+texture2D(cloudCoverage,cloudUv*2.17+.3).r*.3;
  float cloud=smoothstep(.43,.65,coverage)*smoothstep(.04,.2,direction.y);
  float rim=pow(max(dot(direction,vSunDirection),0.),3.);
  vec3 light=mix(vec3(.52,.62,.64),vec3(1.6,1.55,1.36),.45+rim*.4);
  gl_FragColor.rgb=mix(gl_FragColor.rgb,light,cloud*.82);
}
`;
