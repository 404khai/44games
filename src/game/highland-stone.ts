import * as THREE from 'three';

/** Original, seamless limestone assets. No DOM, network, shader patches or copied artwork. */
export function createHighlandStoneTextures(size: 128 | 256 = 256) {
  const albedo = new Uint8Array(size * size * 4);
  const normals = new Uint8Array(size * size * 4);
  const roughness = new Uint8Array(size * size * 4);
  const height = new Float32Array(size * size);
  const hash = (x: number, y: number) => {
    let n = Math.imul(x + 179, 374761393) ^ Math.imul(y + 631, 668265263);
    n = Math.imul(n ^ (n >>> 13), 1274126177);
    return ((n ^ (n >>> 16)) >>> 0) / 4294967295;
  };
  const noise = (u: number, v: number, cells: number) => {
    const x = u * cells, y = v * cells, ix = Math.floor(x), iy = Math.floor(y);
    let fx = x - ix, fy = y - iy;
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy);
    const h = (a: number, b: number) => hash((a + cells) % cells, (b + cells) % cells);
    return THREE.MathUtils.lerp(THREE.MathUtils.lerp(h(ix, iy), h(ix + 1, iy), fx),
      THREE.MathUtils.lerp(h(ix, iy + 1), h(ix + 1, iy + 1), fx), fy);
  };
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const u = x / size, v = y / size, i = y * size + x, p = i * 4;
    const broad = noise(u, v, 8), grain = noise(u, v, 64), fine = hash(x, y);
    const mineral = Math.max(0, noise(u, v, 16) - .58) * 2.5;
    const pit = fine > .965 ? .15 : 0;
    height[i] = grain * .035 + broad * .025 - pit;
    const shade = broad * 35 + grain * 19 + fine * 7 - pit * 85;
    albedo[p] = 112 + shade + mineral * 20;
    albedo[p + 1] = 111 + shade + mineral * 24;
    albedo[p + 2] = 99 + shade - mineral * 7;
    albedo[p + 3] = 255;
    roughness[p] = roughness[p + 1] = roughness[p + 2] = 207 + grain * 41;
    roughness[p + 3] = 255;
  }
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const p = (y * size + x) * 4;
    const h = (a: number, b: number) => height[((b + size) % size) * size + (a + size) % size];
    const normal = new THREE.Vector3((h(x - 1, y) - h(x + 1, y)) * 4,
      (h(x, y - 1) - h(x, y + 1)) * 4, 1).normalize();
    normals[p] = (normal.x * .5 + .5) * 255;
    normals[p + 1] = (normal.y * .5 + .5) * 255;
    normals[p + 2] = (normal.z * .5 + .5) * 255;
    normals[p + 3] = 255;
  }
  const make = (pixels: Uint8Array, color = false) => {
    const texture = new THREE.DataTexture(pixels, size, size, THREE.RGBAFormat);
    texture.name = color ? 'Asterfall limestone · original albedo' : 'Asterfall limestone · original surface';
    texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
    texture.magFilter = THREE.LinearFilter;
    texture.minFilter = THREE.LinearMipmapLinearFilter;
    texture.generateMipmaps = true;
    if (color) texture.colorSpace = THREE.SRGBColorSpace;
    texture.needsUpdate = true;
    return texture;
  };
  return { map: make(albedo, true), normalMap: make(normals), roughnessMap: make(roughness) };
}

/** A 44-triangle chamfered block: broad worn faces, softened edges, no tessellation. */
export function createWornBlockGeometry(bevel = .065) {
  const vertices: number[] = [], uvs: number[] = [];
  const b = .5 - bevel;
  const face = (points: THREE.Vector3[], outward: THREE.Vector3) => {
    const cross = new THREE.Vector3().subVectors(points[1], points[0])
      .cross(new THREE.Vector3().subVectors(points[2], points[0]));
    if (cross.dot(outward) < 0) points.reverse();
    for (let i = 1; i < points.length - 1; i++) {
      for (const j of [0, i, i + 1]) {
        const p = points[j]; vertices.push(p.x, p.y, p.z);
        const a = Math.abs(outward.x), c = Math.abs(outward.z);
        uvs.push((a > .5 ? p.z : p.x) + .5, (c > .5 ? p.y : a > .5 ? p.y : p.z) + .5);
      }
    }
  };
  const v = (values: number[]) => new THREE.Vector3(...values as [number, number, number]);
  // Six inset faces, twelve sloping edge faces and eight triangular corners.
  for (let axis = 0; axis < 3; axis++) for (const s of [-1, 1]) {
    const a = (axis + 1) % 3, c = (axis + 2) % 3;
    const points = [[-b, -b], [b, -b], [b, b], [-b, b]].map(([u, w]) => {
      const p = [0, 0, 0]; p[axis] = s * .5; p[a] = u; p[c] = w; return v(p);
    });
    const n = [0, 0, 0]; n[axis] = s; face(points, v(n));
  }
  for (let axis = 0; axis < 3; axis++) for (const s of [-1, 1]) for (const t of [-1, 1]) {
    const a = (axis + 1) % 3, c = (axis + 2) % 3;
    const points = [[-b, .5, b], [b, .5, b], [b, b, .5], [-b, b, .5]].map(([u, w, q]) => {
      const p = [0, 0, 0]; p[axis] = u; p[a] = s * w; p[c] = t * q; return v(p);
    });
    const n = [0, 0, 0]; n[a] = s; n[c] = t; face(points, v(n).normalize());
  }
  for (const x of [-1, 1]) for (const y of [-1, 1]) for (const z of [-1, 1]) {
    face([v([x * .5, y * b, z * b]), v([x * b, y * .5, z * b]), v([x * b, y * b, z * .5])],
      new THREE.Vector3(x, y, z).normalize());
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(vertices, 3));
  geometry.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
  geometry.computeVertexNormals(); geometry.computeBoundingSphere();
  return geometry;
}
