import * as T from 'three';

export const DEFAULT_CAMERA_ZOOM=1.9;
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
    focus:height*(mounted?.54:.63),ahead:height*(mounted?.6:.7)};
}
