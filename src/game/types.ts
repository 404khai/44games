import type * as THREE from 'three';

export type WorldId = 'outlaw' | 'knight';
export type Quality = 'low' | 'high';
export interface World {
  group: THREE.Group;
  heightAt: (x: number, z: number) => number;
  update: (dt: number, elapsed: number, playerPosition: THREE.Vector3) => void;
  spawn: THREE.Vector3;
  landmarks: { position: THREE.Vector3; label: string }[];
  colliders?: { x: number; z: number; radius: number }[];
  dispose?: () => void;
}
export type SoundName = 'mount' | 'dismount' | 'shot' | 'sword' | 'lance' | 'hit' | 'complete' | 'ui' | 'jump' | 'land';
export interface AudioState { speed: number; mounted: boolean; world: WorldId; horseSpeed?:number; grounded?:boolean; }
