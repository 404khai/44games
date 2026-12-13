import * as T from 'three';
import { surface, type Fabric } from './model-geometry';
import type { WorldId } from './types';

export interface RiderCloak extends Fabric {
  /** Bend the tails over the tack. A 0..1 value also supports mount transitions. */
  setMounted: (mounted: boolean | number) => void;
  /** Releases this cloak, not the shared wool textures or the caller's material. */
  dispose: () => void;
}

const COLUMNS = 16, ROWS = 32;
const smooth = T.MathUtils.smoothstep;

// Body-local coordinates: -Z is forward. The yoke cups the neck and rolls over
// the shoulders, then gathers at the waist before opening into two riding tails.
// Separate centre vertices let the vent open without stretching a triangle
// across it. Above the vent, the panels meet exactly.
function cutPoint(u: number, v: number, side: number, knight: boolean): T.Vector3 {
  const s = u * 2 - 1, edge = Math.abs(s);
  const shoulder = Math.sin(Math.PI * Math.min(v / .46, 1));
  const width = (knight ? .265 : .27) + shoulder * .09
    + smooth(v, .42, 1) * (knight ? .165 : .21);
  // Extend the outlaw's left shoulder cap around the bandolier return. Merely
  // moving cloth aft leaves the strap visible through the open neckline edge.
  const shoulderEase = knight ? 0 : Math.pow(Math.max(0, -s), 2) * (1 - smooth(v, 0, .35));
  const vent = smooth(v, knight ? .73 : .57, 1);
  const x = s * width + side * vent * vent * (knight ? .018 : .045) - .12 * shoulderEase;
  const notch = Math.exp(-edge * 15) * (knight ? .10 : .20);
  const hem = knight
    ? .045 * Math.pow(edge, 4) + .018 * s + notch
    : .046 * Math.sin(u * 57) + .026 * Math.sin(u * 113 + .6) + .025 * s + notch;
  const y = .72 - v * (knight ? 1.13 : 1.04)
    - .11 * Math.pow(edge, 1.7) * Math.pow(1 - v, 3) + hem * Math.pow(v, 8) + .10 * shoulderEase;
  // Long, unequal folds originate at the shoulder gathers, not a flat plane.
  const folds = (Math.cos(s * 13.5 + v * 1.8) * .028
    + Math.sin(s * 24 - v * 2.1) * .012) * smooth(v, 0, .35);
  // The outlaw's rear leather bandolier returns over the left shoulder at
  // z=.14 with a .043 radius. Gather the yoke over it instead of through it.
  // Roll the outside edge forward around the shoulder. A rear-only bulge
  // hides the strap from behind but leaves its end exposed in profile.
  const shoulderRoll = knight ? 0 : .19 * Math.pow(Math.max(0, -s), 8) * (1 - smooth(v, 0, .35));
  const z = .14 + .075 * (1 - s * s) - .085 * s * s * Math.pow(1 - v, 3)
    + v * .20 + Math.sin(v * Math.PI) * .045 + folds + .20 * shoulderEase - shoulderRoll;
  return new T.Vector3(x, y, z);
}

function cloakGeometry(knight: boolean, base: T.Color): T.BufferGeometry {
  const positions: number[] = [], normals: number[] = [], uvs: number[] = [];
  const tangentU: number[] = [], tangentV: number[] = [], colors: number[] = [], indices: number[] = [];
  const trim = new T.Color(knight ? '#b9b79b' : '#8b7c5e');
  for (const side of [-1, 1]) {
    const start = positions.length / 3;
    for (let row = 0; row <= ROWS; row++) for (let col = 0; col <= COLUMNS; col++) {
      const u = (col / COLUMNS + (side > 0 ? 1 : 0)) * .5, v = row / ROWS;
      const p = cutPoint(u, v, side, knight), epsilon = .0001;
      // Derivatives are with respect to actual UVs (UV.y runs upward).
      const ua = Math.max(0, u - epsilon), ub = Math.min(1, u + epsilon);
      const va = Math.max(0, v - epsilon), vb = Math.min(1, v + epsilon);
      const du = cutPoint(ub, v, side, knight).sub(cutPoint(ua, v, side, knight)).divideScalar(ub - ua);
      const dv = cutPoint(u, va, side, knight).sub(cutPoint(u, vb, side, knight)).divideScalar(vb - va);
      const normal = new T.Vector3().crossVectors(du, dv).normalize();
      positions.push(p.x, p.y, p.z); normals.push(normal.x, normal.y, normal.z);
      tangentU.push(du.x, du.y, du.z); tangentV.push(dv.x, dv.y, dv.z); uvs.push(u, 1 - v);
      const edgeDistance = Math.min(u, 1 - u);
      const border = knight ? Math.max(1 - smooth(edgeDistance, .005, .035), smooth(v, .955, .98)) : 0;
      const wear = .92 + .045 * Math.sin(u * 28 + v * 11) - .12 * Math.pow(v, 5);
      const color = base.clone().multiplyScalar(wear).lerp(trim, border * .8);
      colors.push(color.r, color.g, color.b);
      if (row < ROWS && col < COLUMNS) {
        const a = start + row * (COLUMNS + 1) + col, b = a + COLUMNS + 1;
        indices.push(a, b, a + 1, a + 1, b, b + 1);
      }
    }
  }
  const geometry = new T.BufferGeometry();
  for (const [name, values, size] of [
    ['position', positions, 3], ['normal', normals, 3], ['uv', uvs, 2],
    ['cloakTangentU', tangentU, 3], ['cloakTangentV', tangentV, 3], ['color', colors, 3],
  ] as const) geometry.setAttribute(name, new T.Float32BufferAttribute(values, size));
  geometry.setIndex(indices);
  geometry.computeBoundingBox(); geometry.computeBoundingSphere();
  // Wind is shader-only; conservative bounds cover its maximum displacement.
  geometry.boundingBox!.expandByScalar(1.5); geometry.boundingSphere!.radius += 1.5;
  return geometry;
}

// All passes share this exact deformation. The root is pinned, the heavy body
// billows slowly, and the two free edges carry smaller delayed ripples. Nothing
// rebuilds/uploads vertices or normals on the CPU during the game loop.
const WIND = /* glsl */ `
uniform float uCloakTime;
uniform float uCloakWind;
uniform float uCloakPhase;
uniform float uCloakMounted;
uniform float uCloakClearance;
uniform float uCloakLift;
vec3 cloakOffset(vec2 st) {
  float drop = 1.0 - st.y;
  float s = st.x * 2.0 - 1.0;
  float weight = drop * drop;
  float t = uCloakTime + uCloakPhase;
  float swell = sin(t * 2.7 - drop * 5.2 + s * 1.3);
  float ripple = sin(t * 6.3 - drop * 10.0 + s * 6.5);
  float edge = pow(abs(s), 3.0);
  vec3 wind = vec3(
    (.024 * swell + .018 * ripple * edge) * weight,
    (.038 + .023 * swell + .014 * ripple * edge) * weight * drop,
    (.125 + .045 * swell + .017 * ripple) * weight
  ) * uCloakWind;
  // A riding cloak rests OVER the cantle/bedroll, not through it. Keep the
  // neckline pinned and bend the lower cloth aft before it reaches the tack.
  // This is a pose, independent of wind strength, so idle riders clear it too.
  vec3 riding = vec3(0.0, uCloakLift * weight, uCloakClearance * weight);
  return wind + riding * uCloakMounted;
}
`;

/**
 * Drop-in for the main cape Fabric in createRider. Attach to the breathing
 * chest, push into its fabrics list, and use .mesh as Rider.cape. Replaces the
 * old rectangular cape AND the outlaw's two flat shoulder sheets.
 * update(time, breeze) uses the existing Fabric contract (breeze 0..2.2).
 * Call setMounted(mounted) in the rider updater; during mountPose, pass the
 * seated blend (0..1) so the cloth follows the transition without snapping.
 */
export function createRiderCloak(parent: T.Object3D, id: WorldId, source?: T.MeshStandardMaterial): RiderCloak {
  const knight = id === 'knight';
  const wool = source ?? surface(knight ? '#263f63' : '#504b3b', 'cloth');
  const geometry = cloakGeometry(knight, wool.color);
  const material = wool.clone();
  material.color.set('#ffffff'); material.vertexColors = true;
  material.side = T.DoubleSide; material.shadowSide = T.DoubleSide;
  const depth = new T.MeshDepthMaterial({ depthPacking: T.RGBADepthPacking, side: T.DoubleSide });
  const distance = new T.MeshDistanceMaterial({ side: T.DoubleSide });
  // Per-cloak uniforms: a nearby NPC cannot change the player's wind response.
  const time = { value: 0 }, wind = { value: .3 }, phase = { value: knight ? .2 : 1.7 };
  const mounted = { value: 0 }, clearance = { value: knight ? .40 : .84 }, lift = { value: knight ? .18 : .32 };
  const patch = (shader: Parameters<T.Material['onBeforeCompile']>[0], lighting: boolean) => {
    shader.uniforms.uCloakTime = time; shader.uniforms.uCloakWind = wind; shader.uniforms.uCloakPhase = phase;
    shader.uniforms.uCloakMounted = mounted; shader.uniforms.uCloakClearance = clearance;
    shader.uniforms.uCloakLift = lift;
    shader.vertexShader = WIND + (lighting ? '\nattribute vec3 cloakTangentU;\nattribute vec3 cloakTangentV;\n' : '') + shader.vertexShader;
    shader.vertexShader = shader.vertexShader.replace('#include <begin_vertex>', `
      #include <begin_vertex>
      transformed += cloakOffset(uv);
    `);
    if (lighting) shader.vertexShader = shader.vertexShader.replace('#include <beginnormal_vertex>', `
      #include <beginnormal_vertex>
      vec2 cloakUv = uv;
      float cloakStep = 0.001;
      vec3 cloakDu = (cloakOffset(cloakUv + vec2(cloakStep, 0.0))
                   - cloakOffset(cloakUv - vec2(cloakStep, 0.0))) / (2.0 * cloakStep);
      vec3 cloakDv = (cloakOffset(cloakUv + vec2(0.0, cloakStep))
                   - cloakOffset(cloakUv - vec2(0.0, cloakStep))) / (2.0 * cloakStep);
      objectNormal = normalize(cross(cloakTangentU + cloakDu, cloakTangentV + cloakDv));
    `);
  };
  material.onBeforeCompile = shader => patch(shader, true);
  depth.onBeforeCompile = distance.onBeforeCompile = shader => patch(shader, false);
  material.customProgramCacheKey = () => 'tailored-rider-cloak-v1';
  depth.customProgramCacheKey = () => 'tailored-rider-cloak-depth-v1';
  distance.customProgramCacheKey = () => 'tailored-rider-cloak-distance-v1';
  const mesh = new T.Mesh(geometry, material);
  mesh.name = knight ? 'Blue Order · gathered wool riding mantle' : 'Outlaw · split weatherworn shoulder cloak';
  mesh.castShadow = mesh.receiveShadow = true;
  mesh.customDepthMaterial = depth; mesh.customDistanceMaterial = distance;
  mesh.userData.deforming = true;
  parent.add(mesh);
  return {
    mesh, rest: new Float32Array(geometry.attributes.position.array),
    setMounted(value) {
      mounted.value = typeof value === 'boolean' ? Number(value) : Number.isFinite(value) ? T.MathUtils.clamp(value, 0, 1) : 0;
    },
    update(nextTime, breeze) {
      time.value = Number.isFinite(nextTime) ? nextTime : 0;
      wind.value = Number.isFinite(breeze) ? T.MathUtils.clamp(breeze, 0, 2.2) : .3;
    },
    dispose() { mesh.removeFromParent(); geometry.dispose(); material.dispose(); depth.dispose(); distance.dispose(); },
  };
}
