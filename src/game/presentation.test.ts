import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import { cameraFraming, riderHeadHeight } from './presentation';
import { createRider, SADDLE_ROOT_HEIGHT } from './models';

test('framing measures posed head height independently of terrain elevation and ignores stowed lances',()=>{
  for(const id of ['outlaw','knight'] as const) {
    const rider=createRider(id);rider.group.position.set(120,35,-85);rider.update(0,0,false,0,false,false);
    const standing=riderHeadHeight(rider.group);
    assert.ok(standing>2.2&&standing<3.2);
    rider.group.position.y+=40;assert.ok(Math.abs(riderHeadHeight(rider.group)-standing)<1e-8);
    rider.update(0,0,true,0,false,false);
    const riding=SADDLE_ROOT_HEIGHT+riderHeadHeight(rider.group);
    assert.ok(riding>3&&riding<4.5);
  }
});

test('mounted composition keeps head and hooves in frame across model scales and desktop/phone viewports',()=>{
  for(const height of [3.1,3.5,4.4])for(const aspect of [16/9,390/844]) {
    const view=cameraFraming(true,height),camera=new T.PerspectiveCamera(50,aspect,.15,3000);
    camera.position.set(0,view.eye,view.distance);camera.lookAt(0,view.focus,-view.ahead);camera.updateMatrixWorld(true);
    const head=new T.Vector3(0,height,0).project(camera),hooves=new T.Vector3(0,0,0).project(camera);
    assert.ok(head.y<.8&&hooves.y>-.98,'The default view must not clip head or hooves');
    assert.ok((head.y-hooves.y)/2>.6,'Mounted character should fill the lower two-thirds, not a distant third');
    for(const side of [-.6,.6])assert.ok(Math.abs(new T.Vector3(side,1,0).project(camera).x)<.95);
  }
});
