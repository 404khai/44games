import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { atmosphereFor, createSky } from './atmosphere';

test('regional haze keeps landmarks legible while separating the distant terrain',()=>{
  const highlands=atmosphereFor('knight'),desert=atmosphereFor('outlaw');
  for(const profile of [highlands,desert]) {
    const haze=(distance:number)=>1-Math.exp(-((distance*profile.fogDensity)**2));
    assert.ok(haze(130)<.03,'near landmarks should not be washed out');
    assert.ok(haze(900)>.58,'distant silhouettes should recede');
  }
  const highlandSky=new T.Color(highlands.horizon),desertSky=new T.Color(desert.horizon);
  assert.ok(highlandSky.b>highlandSky.r && desertSky.r>desertSky.b);
});

test('dome shares terrain fog color and daylight, with a texture-free fallback',()=>{
  const profile=atmosphereFor('knight'), horizon=new T.Color(profile.horizon);
  const sun=new T.Vector3().fromArray(profile.sunDirection).normalize(),time={value:0};
  for(const useClouds of [false,true]) {
    const {sky,clouds}=createSky(profile,horizon,sun,time,useClouds);
    assert.equal(sky.material.uniforms.horizon.value,horizon);
    assert.equal(sky.material.uniforms.sunDirection.value,sun);
    assert.equal(sky.material.uniforms.cloudTime,time);
    assert.equal(!!clouds,useClouds);
    assert.equal('SKY_CLOUDS' in sky.material.defines,useClouds);
    assert.equal(sky.material.depthWrite,false);
    sky.geometry.dispose();sky.material.dispose();clouds?.dispose();
  }
});
