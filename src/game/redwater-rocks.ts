import * as THREE from 'three';
import { mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';

type Noise = (x: number, z: number) => number;

export function sandstoneScatterSize(size: number, corridorDistance: number) {
  const limit = THREE.MathUtils.lerp(1.15, 2.8, THREE.MathUtils.smoothstep(corridorDistance, 18, 38));
  const radius = Math.min(size, limit);
  return corridorDistance - radius * 1.7 >= 7 ? radius : 0;
}

export function clearsRedwaterNorthLine(x: number, z: number, size: number) {
  return z >= 8 || Math.abs(x) - size * 1.7 >= 7;
}

export function createSandstoneRock(variant: number, detail: number, noise: Noise) {
  const source = new THREE.IcosahedronGeometry(1, detail);
  source.deleteAttribute('uv');
  source.deleteAttribute('normal');
  const rock = mergeVertices(source);
  source.dispose();
  const vertices = rock.attributes.position;
  const seed = variant * 13.7;
  for (let i = 0; i < vertices.count; i++) {
    const x = vertices.getX(i), y = vertices.getY(i), z = vertices.getZ(i);
    const bulge = 1 + noise(x * 1.8 + y * .8 + seed, z * 2.3) * .22
      + noise(z * 5 + y * 2, x * 4 + seed) * .075;
    const sat = (n: number) => Math.sign(n) * Math.pow(Math.abs(n), .79);
    vertices.setXYZ(i, sat(x) * bulge * (1.05 + variant * .045) + .13 * y,
      sat(y) * bulge, sat(z) * bulge * (.91 + variant * .05) + .08 * x);
  }
  rock.computeVertexNormals();
  return rock;
}

export function createSandstoneSkirt(x: number, z: number, size: number, heightAt: Noise, noise: Noise) {
  const segments = 12;
  const positions: number[] = [], indices: number[] = [];
  const rings = [.48, .78, 1.15, 1.55];
  const lifts = [.13, .12, .075, -.052];
  for (let ring = 0; ring < rings.length; ring++) for (let i = 0; i < segments; i++) {
    const angle = i / segments * Math.PI * 2;
    const radius = size * rings[ring] * (1 + noise(x * .33 + i * .31, z * .21) * .1);
    const px = x + Math.cos(angle) * radius, pz = z + Math.sin(angle) * radius;
    positions.push(px, heightAt(px, pz) + lifts[ring] * size, pz);
    if (ring > 0) {
      const next = (i + 1) % segments, inner = (ring - 1) * segments, outer = ring * segments;
      indices.push(inner + i, inner + next, outer + i, inner + next, outer + next, outer + i);
    }
  }
  const skirt = new THREE.BufferGeometry();
  skirt.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  skirt.setIndex(indices);
  skirt.computeVertexNormals();
  return skirt;
}
