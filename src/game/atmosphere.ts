import * as T from 'three';
import type { WorldId } from './types';

const highlands = {
  horizon: '#9eafb4', zenith: '#365f8b', cloudShade: '#768088', cloudLight: '#c5c5b4',
  cloudEdge: .42, cloudOpacity: .85,
  fogDensity: .00112, exposure: .97,
  skyFill: '#b4c8e4', groundFill: '#849070', fillIntensity: 1.22, environmentIntensity: .29,
  sunColor: '#ffebc1', sunDirection: [-.65,.50,.38], sunIntensity: 2.85,
};
const desert = {
  horizon: '#bfae99', zenith: '#587a98', cloudShade: '#9e9189', cloudLight: '#d3c3a5',
  cloudEdge: .49, cloudOpacity: .63,
  fogDensity: .00105, exposure: .88,
  skyFill: '#b5c2d6', groundFill: '#d2b290', fillIntensity: 1.42, environmentIntensity: .27,
  sunColor: '#ffe0aa', sunDirection: [-.65,.37,.38], sunIntensity: 2.8,
};

export function atmosphereFor(id: WorldId) {
  return id === 'outlaw' ? desert : highlands;
}

function cloudCoverage() {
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

export function createSky(style: ReturnType<typeof atmosphereFor>, horizon: T.Color,
  sunDirection: T.Vector3, time: T.IUniform<number>, withClouds: boolean) {
  const clouds=withClouds ? cloudCoverage() : undefined;
  const material=new T.ShaderMaterial({
    name: 'Regional atmosphere',
    side: T.BackSide, depthWrite: false, fog: false,
    defines: clouds ? { SKY_CLOUDS: 1 } : {},
    uniforms: {
      horizon: {value:horizon}, zenith: {value:new T.Color(style.zenith)},
      sunDirection: {value:sunDirection}, sunColor: {value:new T.Color(style.sunColor)},
      cloudNoise: {value:clouds}, cloudTime: time,
      cloudShade: {value:new T.Color(style.cloudShade)}, cloudLight: {value:new T.Color(style.cloudLight)},
      cloudEdge: {value:style.cloudEdge}, cloudOpacity: {value:style.cloudOpacity},
    },
    vertexShader: `
      varying vec3 skyDirection;
      void main() {
        skyDirection = mat3(modelMatrix) * position;
        gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        gl_Position.z = gl_Position.w;
      }
    `,
    fragmentShader: `
      varying vec3 skyDirection;
      uniform vec3 horizon, zenith, sunDirection, sunColor;
      #ifdef SKY_CLOUDS
        uniform sampler2D cloudNoise;
        uniform float cloudTime, cloudEdge, cloudOpacity;
        uniform vec3 cloudShade, cloudLight;
      #endif
      void main() {
        vec3 direction = normalize(skyDirection);
        float elevation = max(direction.y, 0.);
        float aboveHorizon = smoothstep(0., .12, elevation);
        float towardsSun = max(dot(direction, sunDirection), 0.);
        // Keep the terrain's linear fog color at the horizon before tone mapping.
        vec3 color = mix(horizon, zenith, 1. - exp(-elevation * 4.2));
        float halo = pow(towardsSun, 10.) * .19 + pow(towardsSun, 96.) * .40;
        color += aboveHorizon * sunColor * (halo + smoothstep(.99972, .99991, towardsSun) * 2.);
        #ifdef SKY_CLOUDS
          vec2 uv = direction.xz / (elevation + .18) * .46 + vec2(cloudTime * .00075, 0.);
          float coverage = texture2D(cloudNoise, uv).r * .72
            + texture2D(cloudNoise, uv * 2.31 + vec2(.34, .16)).r * .28;
          float cloud = smoothstep(cloudEdge, cloudEdge + .13, coverage);
          float silver = .38 + towardsSun * towardsSun * .32
            + (1. - smoothstep(cloudEdge, cloudEdge + .22, coverage)) * .30;
          color = mix(color, mix(cloudShade, cloudLight, silver),
            cloud * cloudOpacity * smoothstep(.015, .16, elevation));
        #endif
        gl_FragColor = vec4(color, 1.);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }
    `,
  });
  const sky=new T.Mesh(new T.SphereGeometry(200000,24,12),material);
  sky.name='Atmospheric dome';
  sky.frustumCulled=false;
  return {sky,clouds};
}
