import * as THREE from 'three';
import type { World, WorldId, Quality } from './types';

export function createWorld(id: WorldId, _quality: Quality = 'high'): World {
  const group = new THREE.Group();
  const sand = id === 'outlaw';
  const heightAt = (x: number, z: number) => Math.sin(x * 0.013) * 1.2 + Math.cos(z * 0.018) * 1.4;
  const geometry = new THREE.PlaneGeometry(2000, 2000, 90, 90);
  geometry.rotateX(-Math.PI / 2);
  const p = geometry.attributes.position;
  for (let i = 0; i < p.count; i++) p.setY(i, heightAt(p.getX(i), p.getZ(i)));
  geometry.computeVertexNormals();
  const terrain = new THREE.Mesh(geometry, new THREE.MeshStandardMaterial({ color: sand ? 0xbd8c57 : 0x798562, roughness: 1 }));
  terrain.receiveShadow = true; group.add(terrain);
  return { group, heightAt, update: () => {}, spawn: new THREE.Vector3(0, heightAt(0, 0), 8), landmarks: [{ position: new THREE.Vector3(0, 0, -95), label: sand ? 'The Iron Caravan' : 'The Borderland' }] };
}
