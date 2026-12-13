import * as THREE from 'three';
import { createHighlandStoneTextures, createWornBlockGeometry } from './highland-stone';

export interface HighlandSite {
  readonly id: 'abbey' | 'aqueduct' | 'beacon';
  readonly label: string;
  readonly x: number;
  readonly z: number;
  readonly yaw: number;
  /** Vegetation should leave this radius clear; terrain need not be flattened. */
  readonly radius: number;
}

/** Shared layout contract: import before scattering trees, rocks and undergrowth. */
export const HIGHLAND_SITES: readonly HighlandSite[] = Object.freeze([
  Object.freeze({ id: 'abbey', label: 'Asterfall Abbey', x: -96, z: -176, yaw: -.28, radius: 47 }),
  Object.freeze({ id: 'aqueduct', label: 'The Pilgrim Span', x: 176, z: -348, yaw: .36, radius: 64 }),
  Object.freeze({ id: 'beacon', label: 'Emberwatch', x: -370, z: -510, yaw: .12, radius: 23 }),
]);

export interface HighlandArchitectureOptions {
  heightAt: (x: number, z: number) => number;
  quality?: 'low' | 'high';
  /** CPU software-renderer simplification; never inferred from hardware quality. */
  softwareRenderer?: boolean;
  /** Relocate whole sites without editing their geometry or the terrain module. */
  sites?: readonly HighlandSite[];
}

type Stone = { matrix: THREE.Matrix4; color: THREE.Color };
type Collider = { x: number; z: number; radius: number };
const TAU = Math.PI * 2;

function randomSource(seed: number) {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let n = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    n = (n + Math.imul(n ^ (n >>> 7), 61 | n)) ^ n;
    return ((n ^ (n >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * Original, peaceful highland landmarks. Standard PBR materials work in WebGL
 * and WebGPU; no renderer hooks, lights, fetches, terrain edits or per-frame work.
 * Add group / colliders / landmarks to World, then call dispose on world exit.
 */
export function createHighlandLandmarks({ heightAt, quality = 'high', softwareRenderer = false, sites = HIGHLAND_SITES }: HighlandArchitectureOptions) {
  const group = new THREE.Group(); group.name = 'The Asterfall remnants';
  const colliders: Collider[] = [], landmarks: { position: THREE.Vector3; label: string }[] = [];
  const clearings = sites.map(({ x, z, radius }) => ({ x, z, radius }));
  const high = quality === 'high' && !softwareRenderer, detailed = !softwareRenderer;
  const geometries = new Set<THREE.BufferGeometry>();
  const materials = new Set<THREE.Material>();
  const batches: THREE.InstancedMesh[] = [];
  const textures = createHighlandStoneTextures(high ? 256 : 128);
  const worn = createWornBlockGeometry(), box = new THREE.BoxGeometry(1, 1, 1);
  const rubbleShape = new THREE.DodecahedronGeometry(.65, 0);
  // Five-lobed ivy leaves, not alpha cards or opaque rectangular planes.
  const leafOutline = new THREE.Shape();
  leafOutline.moveTo(0, -.46); leafOutline.lineTo(-.2, -.12);
  leafOutline.lineTo(-.48, -.05); leafOutline.lineTo(-.28, .17);
  leafOutline.lineTo(-.32, .4); leafOutline.lineTo(-.08, .27);
  leafOutline.lineTo(0, .5); leafOutline.lineTo(.08, .27);
  leafOutline.lineTo(.32, .4); leafOutline.lineTo(.28, .17);
  leafOutline.lineTo(.48, -.05); leafOutline.lineTo(.2, -.12); leafOutline.closePath();
  const leafShape = new THREE.ShapeGeometry(leafOutline);
  for (const geometry of [worn, box, rubbleShape, leafShape]) geometries.add(geometry);
  const stone = detailed
    ? new THREE.MeshStandardMaterial({
      ...textures, color: '#d3cbb9', roughness: .94, normalScale: new THREE.Vector2(.55, .55),
    })
    : new THREE.MeshLambertMaterial({ map: textures.map, color: '#d3cbb9' });
  const distantStone = detailed
    ? new THREE.MeshStandardMaterial({ color: '#9f9c88', roughness: 1 })
    : new THREE.MeshLambertMaterial({ color: '#9f9c88' });
  const ivy = detailed
    ? new THREE.MeshStandardMaterial({ color: '#596444', roughness: 1, side: THREE.DoubleSide })
    : new THREE.MeshLambertMaterial({ color: '#596444', side: THREE.DoubleSide });
  materials.add(stone); materials.add(distantStone); materials.add(ivy);
  let disposed = false;

  function batch(parent: THREE.Object3D, name: string, geometry: THREE.BufferGeometry, material: THREE.Material, pieces: Stone[], shadows: boolean) {
    if (!pieces.length) return;
    const mesh = new THREE.InstancedMesh(geometry, material, pieces.length);
    mesh.name = name; mesh.castShadow = shadows; mesh.receiveShadow = true;
    pieces.forEach((piece, i) => { mesh.setMatrixAt(i, piece.matrix); mesh.setColorAt(i, piece.color); });
    mesh.instanceMatrix.needsUpdate = true;
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
    mesh.computeBoundingBox(); mesh.computeBoundingSphere();
    parent.add(mesh); batches.push(mesh);
  }

  for (const site of sites) {
    const rand = randomSource(site.id === 'abbey' ? 40811 : site.id === 'aqueduct' ? 91493 : 71821);
    const masonry: Stone[] = [], rubble: Stone[] = [], leaves: Stone[] = [];
    const object = new THREE.Object3D(), co = Math.cos(site.yaw), si = Math.sin(site.yaw);
    const world = (x: number, z: number) => ({ x: site.x + x * co + z * si, z: site.z - x * si + z * co });
    const ground = (x: number, z: number) => { const p = world(x, z); return heightAt(p.x, p.z); };
    const base = ground(0, 0);
    const groundLocal = (x: number, z: number) => ground(x, z) - base;
    const solid = (x: number, z: number, radius: number) => {
      const p = world(x, z); colliders.push({ ...p, radius });
    };
    const tint = (moss = false) => {
      const shade = .68 + rand() * .32;
      return new THREE.Color().setRGB(shade * (moss ? .68 : 1),
        shade * (moss ? .75 : .985), shade * (moss ? .48 : .91));
    };
    const piece = (list: Stone[], x: number, y: number, z: number, sx: number, sy: number, sz: number, ry = 0, rz = 0, rx = 0, moss = false) => {
      object.position.set(x, y, z); object.rotation.set(rx, ry, rz); object.scale.set(sx, sy, sz);
      object.updateMatrix(); list.push({ matrix: object.matrix.clone(), color: tint(moss) });
    };
    const block = (x: number, y: number, z: number, sx: number, sy: number, sz: number, ry = 0, rz = 0) =>
      piece(masonry, x, y, z, sx, sy, sz, ry, rz, 0, y < 2 && rand() < .52);

    /** Squared foundations reach to the actual ground without a floating platform. */
    function footing(x: number, z: number, width: number, depth: number, top: number) {
      const bottom = Math.min(groundLocal(x, z), top) - .7;
      block(x, (top + bottom) / 2, z, width, top - bottom, depth);
    }

    function wall(x1: number, z1: number, x2: number, z2: number, courses: number, thickness = 1.5, broken = true) {
      const length = Math.hypot(x2 - x1, z2 - z1), yaw = -Math.atan2(z2 - z1, x2 - x1);
      const count = Math.ceil(length / 1.7), dx = (x2 - x1) / count, dz = (z2 - z1) / count;
      for (let i = 0; i < count; i++) {
        const x = x1 + dx * (i + .5), z = z1 + dz * (i + .5), floor = groundLocal(x, z);
        const rows = Math.max(2, courses - (broken ? Math.floor(rand() * 2 + (i / count) ** 3 * 3) : 0));
        if (detailed) {
          for (let j = 0; j < rows; j++) {
            const offset = (j % 2 ? .16 : -.16);
            block(x + Math.cos(yaw) * offset, floor + .46 + j * .87, z - Math.sin(yaw) * offset,
              length / count - .035, .83 + rand() * .035, thickness, yaw, (rand() - .5) * .025);
          }
        } else {
          const height = rows * .87;
          block(x, floor + .04 + height / 2, z, length / count - .035, height, thickness, yaw, (rand() - .5) * .015);
        }
        solid(x, z, thickness * .52 + .3);
      }
    }

    /** True open arches: radial voussoirs, imposts, keystone and twin piers. */
    function arch(x: number, z: number, radius: number, spring: number, depth: number, yaw = 0, broken = false, bottom = 0, groundCollision = true) {
      const c = Math.cos(yaw), s = Math.sin(yaw), thickness = radius * .2 + .22;
      const at = (u: number, y: number, sx: number, sy: number, roll = 0) => {
        block(x + u * c, y, z - u * s, sx, sy, depth, yaw, roll);
      };
      for (const side of [-1, 1]) {
        const u = side * (radius + thickness / 2), px = x + u * c, pz = z - u * s;
        const floor = Math.min(bottom, groundLocal(px, pz)), rows = Math.max(1, Math.ceil((spring - floor) / .85));
        if (detailed) {
          for (let j = 0; j < rows; j++) at(u, floor + (j + .5) / rows * (spring - floor), thickness, (spring - floor) / rows - .025);
        } else {
          const height = Math.max(.2, spring - floor);
          at(u, floor + height / 2, thickness, height);
        }
        at(u, spring - .06, thickness + .35, .24);
        if (groundCollision) for (let d = -depth * .4; d <= depth * .4; d += .8) solid(px + d * s, pz + d * c, thickness * .54 + .18);
      }
      const steps = detailed ? Math.max(13, Math.ceil(radius * 5)) : Math.max(7, Math.ceil(radius * 2.2)), arc = Math.PI / steps;
      for (let i = 0; i < steps; i++) {
        if (broken && i > steps * .48 && i < steps * .77) continue;
        const angle = (i + .5) * arc, r = radius + thickness / 2;
        at(Math.cos(angle) * r, spring + Math.sin(angle) * r,
          r * arc * .96, thickness, angle - Math.PI / 2);
      }
      if (!broken) at(0, spring + radius + thickness * .6, thickness * .85, thickness * 1.18);
    }

    function scatter(cx: number, cz: number, radius: number, count: number) {
      for (let i = 0; i < count; i++) {
        const a = rand() * TAU, r = Math.sqrt(rand()) * radius;
        const x = cx + Math.cos(a) * r, z = cz + Math.sin(a) * r, scale = .25 + rand() ** 2 * 1.1;
        // Keep nave, all six aqueduct openings and the beacon approach rideable.
        if (site.id === 'abbey' && Math.abs(x) < 4.8 && z > -40 && z < 44) continue;
        if (site.id === 'aqueduct' && Math.abs(z) < 11) continue;
        if (site.id === 'beacon' && x > -2.5 && x < 2.5 && z > 1) continue;
        piece(rubble, x, groundLocal(x, z) + scale * .22, z, scale * 1.7, scale * .8, scale,
          rand() * TAU, rand() * .9, rand() * .6, true);
        if (scale > .65) solid(x, z, scale * .65);
      }
    }

    function ivyCurtain(x: number, z: number, top: number, width: number, yaw = 0) {
      if (!high) return;
      for (let strand = 0; strand < width * 3; strand++) {
        const u = (rand() - .5) * width, length = 1.4 + rand() * top * .6;
        for (let step = 0; step < length / .3; step++) {
          const y = top - step * .3, side = u + Math.sin(step * .7 + strand) * .15;
          piece(leaves, x + side * Math.cos(yaw), y, z - side * Math.sin(yaw),
            .24 + rand() * .24, .28 + rand() * .25, 1, yaw + (rand() - .5) * .5,
            (rand() - .5) * 1.2, (rand() - .5) * .3, true);
        }
      }
    }

    if (site.id === 'abbey') {
      // Roofless nave. Incomplete side arcades frame the landscape, not a box.
      for (const side of [-1, 1]) {
        wall(side * 9.2, -18, side * 9.2, 20, 3);
        for (let bay = 0; bay < 4; bay++) {
          const z = -13.4 + bay * 9.2;
          const floor = Math.max(groundLocal(side * 9.2, z - 4), groundLocal(side * 9.2, z + 4));
          arch(side * 9.2, z, 3.4, floor + 5.4, 1.25, Math.PI / 2, side === 1 && bay > 1, floor);
          // Stepped external buttresses and a weathered cornice.
          const x = side * 10.7, bz = z - 4.3;
          footing(x, bz, 2.2, 2.1, floor + .5);
          solid(x + side * .9, bz, 1.65);
          if (detailed) {
            for (let tier = 0; tier < 5; tier++) block(x + side * (.9 - tier * .16), floor + .7 + tier * 1.12,
              bz, 2.8 - tier * .32, 1.04, 1.65);
          } else {
            for (const tier of [0, 2, 4]) block(x + side * (.9 - tier * .16), floor + .95 + tier * 1.12,
              bz, 2.8 - tier * .32, 1.85, 1.65);
          }
          ivyCurtain(side * 9.9, z - 3.8, floor + 7, 2.6, side > 0 ? Math.PI / 2 : -Math.PI / 2);
        }
      }
      const front = Math.max(groundLocal(-10, 22), groundLocal(10, 22));
      arch(0, 22, 4.3, front + 6.1, 2.3, 0, false, front);
      for (const side of [-1, 1]) {
        wall(side * 5.5, 22, side * 9.8, 22, 12, 2);
      }
      // A fractured triangular gable actually supports the rose window. Its
      // opening is empty geometry, not a ring hovering above the doorway.
      const gableStep = detailed ? 1 : 2;
      for (let row = 0; row < 11; row += gableStep) {
        const y = 11.4 + row * .74 + (detailed ? 0 : .35), half = 9.3 - row * .73;
        const count = Math.ceil(half * 2 / (detailed ? 1.15 : 2.2)), width = half * 2 / count;
        for (let column = 0; column < count; column++) {
          const x = -half + (column + .5) * width;
          if (Math.hypot(x, y - 14.4) < 2.95) continue;
          if (row > 7 && x > half * .2 && rand() < .5) continue;
          block(x, front + y, 22, width - .025, detailed ? .7 : 1.44, 1.7);
        }
      }
      // Circular rose window with radial tracery spokes; no opaque disc.
      const roseY = front + 14.4, roseCount = detailed ? 24 : 12;
      for (let i = 0; i < roseCount; i++) {
        const a = i / roseCount * TAU;
        block(Math.cos(a) * 2.75, roseY + Math.sin(a) * 2.75, 22, detailed ? .72 : 1.42, .48, 1.02, 0, a - Math.PI / 2);
        if (i % 2 === 0) block(Math.cos(a) * 1.68, roseY + Math.sin(a) * 1.68, 22, .16, 1.9, .3, 0, a - Math.PI / 2);
      }
      arch(0, -18, 3.1, groundLocal(0, -18) + 5, 1.8, 0, true, groundLocal(0, -18));
      // Octagonal bell tower, offset from the open nave. Slit windows are gaps
      // in the coursing, and the belfry has open arches instead of black decals.
      const tx = -15, tz = -11, towerBase = Math.max(...[-1, 1].flatMap(x => [-1, 1].map(z => groundLocal(tx + x * 5, tz + z * 5))));
      footing(tx, tz, 11.5, 11.5, towerBase + .1);
      if (detailed) {
        for (let row = 0; row < 24; row++) for (let side = 0; side < 8; side++) {
          const a = side / 8 * TAU;
          for (let brick = 0; brick < 3; brick++) {
            if (brick === 1 && row > 9 && row < 16 && side % 2 === 0) continue;
            const offset = (brick - 1) * 1.5 + (row % 2 ? .09 : -.09);
            block(tx + Math.cos(a) * 5 + Math.sin(a) * offset, towerBase + .44 + row * .87,
              tz + Math.sin(a) * 5 - Math.cos(a) * offset, 1.48, .83, 1.12, Math.PI / 2 - a);
          }
        }
      } else {
        for (let side = 0; side < 8; side++) {
          const a = side / 8 * TAU, cx = tx + Math.cos(a) * 5, cz = tz + Math.sin(a) * 5, ry = Math.PI / 2 - a;
          block(cx, towerBase + 4.35, cz, 4.55, 8.7, 1.12, ry);
          if (side % 2 === 0) {
            for (const dir of [-1, 1]) {
              const off = dir * 1.5;
              block(cx + Math.sin(a) * off, towerBase + 11.31, cz - Math.cos(a) * off, 1.48, 5.22, 1.12, ry);
            }
          } else {
            block(cx, towerBase + 11.31, cz, 4.55, 5.22, 1.12, ry);
          }
          block(cx, towerBase + 17.4, cz, 4.55, 6.96, 1.12, ry);
        }
      }
      for (let side = 0; side < 8; side++) {
        const a = side / 8 * TAU;
        block(tx + Math.cos(a) * 5, towerBase + 21.2, tz + Math.sin(a) * 5, 4.7, .45, 1.7, Math.PI / 2 - a);
        arch(tx + Math.cos(a) * 5, tz + Math.sin(a) * 5, 1.45, towerBase + 26, 1.05, Math.PI / 2 - a, side === 3, towerBase + 21.4, false);
        block(tx + Math.cos(a) * 5, towerBase + 28.5, tz + Math.sin(a) * 5, 4.7, .6, 1.6, Math.PI / 2 - a);
        if (side !== 3 && side !== 4) {
          block(tx + Math.cos(a) * 5, towerBase + 29.5 + rand() * .5, tz + Math.sin(a) * 5, 1.3, 1.5, 1.6, Math.PI / 2 - a);
        }
      }
      for (let i = 0; i < 30; i++) { const a = i / 30 * TAU; solid(tx + Math.cos(a) * 5.4, tz + Math.sin(a) * 5.4, 1.1); }
      ivyCurtain(tx, tz + 5.65, towerBase + 17, 5.2);
      // Sunken flagstones follow the terrain; they do not create a raised floor
      // that would disagree with the engine's terrain-only riding height.
      const flagStep = detailed ? 2.4 : 3.6;
      for (let z = -15; z < 22; z += flagStep) for (let x = -3.6; x <= 3.6; x += flagStep) {
        if (rand() < .28) continue;
        block(x, groundLocal(x, z) - .08, z, detailed ? 2.2 : 3.2, .18, detailed ? 2.15 : 3.1, (rand() - .5) * .07);
      }
      scatter(-12, -3, 28, softwareRenderer ? 28 : high ? 190 : 65);
    } else if (site.id === 'aqueduct') {
      // A broken, double-tier processional watercourse. Six 8m-wide openings
      // provide routes through it; one lost upper bay breaks the skyline.
      const floor = Math.max(...[-46, -23, 0, 23, 46].map(x => groundLocal(x, 0)));
      for (let bay = 0; bay < 6; bay++) {
        const x = -40 + bay * 16;
        arch(x, 0, 6.4, floor + 10.2, 3.2, 0, false, floor);
        arch(x, 0, 5.4, floor + 22.2, 2.4, 0, bay === 4, floor + 17.2, false);
        // Load-bearing spandrels tie the lower arch shoulders into a continuous
        // string course. Without these, the upper piers would hang in midair.
        const spStep = detailed ? 1 : 2;
        for (let row = 0; row < 9; row += spStep) for (let column = 0; column < 10; column += spStep) {
          const u = -7.2 + (column + (detailed ? 0 : .5)) * 1.6, y = 10.8 + (row + (detailed ? 0 : .5)) * .78;
          if (Math.hypot(u, y - 10.2) < 7.65) continue;
          block(x + u, floor + y, 0, detailed ? 1.57 : 3.15, detailed ? .74 : 1.52, 3.05);
        }
        if (detailed) {
          for (let j = 0; j < 8; j++) block(x - 7 + j * 2, floor + 17.85, 0, 1.97, .55, 3.55);
          for (const side of [-1, 1]) {
            footing(x + side * 7.3, 0, 3.2, 4.8, floor + .3);
            for (let row = 0; row < 8; row++) block(x + side * 7.3, floor + 17.5 + row * .72, 0, 3.25, .69, 2.6);
          }
          if (bay !== 4) for (let j = 0; j < 8; j++) {
            block(x - 7 + j * 2, floor + 28.5, 0, 1.96, .65, 3.2);
            for (const side of [-1, 1]) block(x - 7 + j * 2, floor + 29.25, side * 1.5, 1.96, .9, .5);
          }
        } else {
          block(x, floor + 17.85, 0, 15.96, .55, 3.55);
          for (const side of [-1, 1]) {
            footing(x + side * 7.3, 0, 3.2, 4.8, floor + .3);
            block(x + side * 7.3, floor + 20.02, 0, 3.25, 5.76, 2.6);
          }
          if (bay !== 4) {
            block(x, floor + 28.5, 0, 15.96, .65, 3.2);
            for (const side of [-1, 1]) block(x, floor + 29.25, side * 1.5, 15.96, .9, .5);
          }
        }
        if (bay % 2 === 0) ivyCurtain(x + 7, 1.8, floor + 18, 2.8);
      }
      // Leaning terminal stumps make the ruin read from either approach.
      wall(-51, -1, -51, 5, 9, 2.5);
      wall(50, -2, 50, 4, 5, 2.5);
      scatter(-10, 0, 55, softwareRenderer ? 24 : high ? 180 : 60);
    } else {
      // Empty watch beacon: three ribs surround a stone cradle and a split
      // vertical fin. No fire, enemies, combat props or fantasy particle lights.
      const floor = Math.max(...[0, 1, 2, 3].map(i => groundLocal(Math.cos(i * Math.PI / 2) * 5, Math.sin(i * Math.PI / 2) * 5)));
      for (let i = 0; i < 18; i++) {
        const a = i / 18 * TAU, x = Math.cos(a) * 5.8, z = Math.sin(a) * 5.8;
        footing(x, z, 2.1, 2.1, floor + .3);
        if (detailed) {
          for (let tier = 0; tier < 3; tier++) block(x, floor + .45 + tier * .65, z, 2.15, .61, 2.1, -a);
        } else {
          block(x, floor + 1.1, z, 2.15, 1.95, 2.1, -a);
        }
        solid(x, z, 1.1);
      }
      for (let rib = 0; rib < 3; rib++) {
        const a = rib / 3 * TAU + .4;
        const ribStep = detailed ? 1 : 4;
        for (let row = 0; row < 16; row += ribStep) {
          const rRow = row + (detailed ? 0 : 1.5), radius = 4.4 - rRow * .11;
          block(Math.cos(a) * radius, floor + 2.4 + rRow * .85, Math.sin(a) * radius,
            1.45 - rRow * .024, detailed ? .81 : 3.35, 1.7, -a, (rand() - .5) * .035);
        }
        arch(Math.cos(a) * 3.2, Math.sin(a) * 3.2, 1.9, floor + 15.5, .85, -a + Math.PI / 2, rib === 1, floor + 13, false);
      }
      // Radial stone lintels carry the split fin from the three supporting ribs.
      block(0, floor + 13.7, 0, 6.2, .65, 1.3);
      block(0, floor + 13.7, 0, 1.3, .65, 6.2);
      block(-.25, floor + 14.35, -.7, 2.1, .7, 2.1);
      const finStep = detailed ? 1 : 3;
      for (let row = 0; row < 9; row += finStep) {
        const rRow = row + (detailed ? 0 : 1);
        block(-.5 + rRow * .06, floor + 14.9 + rRow * .85, -.9,
          1.9 - rRow * .13, detailed ? .8 : 2.5, 1.5 - rRow * .06, -.3);
      }
      for (let i = 0; i < 12; i++) {
        const a = i / 12 * TAU;
        block(Math.cos(a) * 2.5, floor + 13.7, Math.sin(a) * 2.5, 1.4, .55, 1.4, -a);
      }
      // Approach stones end before the solid foundation ring.
      for (let step = 0; step < 8; step++) {
        const z = 9 + step * 1.3; block(0, groundLocal(0, z) - .08, z, 2.8, .2, 1.1);
      }
      scatter(0, 0, 17, softwareRenderer ? 14 : high ? 75 : 30);
    }

    const lod = new THREE.LOD(); lod.name = site.label;
    lod.position.set(site.x, base, site.z); lod.rotation.y = site.yaw;
    const near = new THREE.Group(), far = new THREE.Group();
    near.name = `${site.label} · dressed stone`; far.name = `${site.label} · distant silhouette`;
    batch(near, 'Chamfered limestone masonry', high ? worn : box, stone, masonry, high);
    batch(near, 'Collapsed masonry', rubbleShape, stone, rubble, high);
    batch(near, 'Clinging ivy', leafShape, ivy, leaves, false);
    batch(far, 'Low-cost limestone silhouette', box, distantStone, masonry, false);
    lod.addLevel(near, 0); lod.addLevel(far, high ? 210 : 125, .12);
    group.add(lod);
    landmarks.push({ position: new THREE.Vector3(site.x, base, site.z), label: site.label });
  }

  return {
    group, colliders, landmarks, clearings,
    /** Idempotent, including GPU instance buffers; no ownership of terrain resources. */
    dispose() {
      if (disposed) return;
      disposed = true;
      for (const mesh of batches) mesh.dispose();
      for (const geometry of geometries) geometry.dispose();
      for (const material of materials) material.dispose();
      for (const texture of Object.values(textures)) texture.dispose();
      group.clear(); group.removeFromParent();
    },
  };
}
