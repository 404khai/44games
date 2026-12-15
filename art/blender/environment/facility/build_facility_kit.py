"""Build the modular facility kit for DROP.

A 4 m grid kit: floors, walls, feature walls, doorway + clearance reader, sliding door leaf,
ceiling with light trough, stairs, catwalks and rails, columns and beams, a shaft wall with a
ladder, industrial dressing (racks, pipes, crates, barrels) and the two exterior set pieces the
brief asks for in Marathon's graphic-realism language (a brutalist concrete emplacement and a
rusted industrial spur).

Every piece is origin-at-bottom, centred on the module, and exports as its own object in
`game/assets/environment/facility/facility_kit.glb` so the level builder can instance meshes by
name.  Dimensions follow docs/style-guide.md §8.1 (4 m bays, 2.6 x 3.0 m doors, 0.25/0.40 stairs).

Run (visible Blender window, per CREW.md):
    /Applications/Blender.app/Contents/MacOS/Blender --python \
        art/blender/environment/facility/build_facility_kit.py
"""

import math
import os

import bpy
import bmesh
from mathutils import Euler, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "environment", "facility", "facility_kit.glb")
BLEND_OUT = os.path.join(HERE, "facility_kit.blend")

MODULE = 4.0
WALL_H = 4.0
WALL_T = 0.25
BEVEL = 0.02

PALETTE = {
    "M_HullWhite": ((0.851, 0.863, 0.839, 1.0), 0.70, 0.0),
    "M_Concrete": ((0.420, 0.443, 0.467, 1.0), 0.72, 0.0),
    "M_ConcreteDark": ((0.263, 0.278, 0.294, 1.0), 0.74, 0.0),
    "M_Graphite": ((0.110, 0.118, 0.129, 1.0), 0.30, 0.4),
    "M_Steel": ((0.557, 0.580, 0.600, 1.0), 0.35, 1.0),
    "M_Cobalt": ((0.118, 0.208, 0.784, 1.0), 0.50, 0.0),
    "M_Teal": ((0.208, 0.835, 0.820, 1.0), 0.50, 0.0),
    "M_Orange": ((1.0, 0.416, 0.102, 1.0), 0.45, 0.0),
    "M_Hazard": ((1.0, 0.824, 0.122, 1.0), 0.40, 0.0),
    "M_Void": ((0.039, 0.043, 0.051, 1.0), 0.30, 0.0),
    "M_Rust": ((0.659, 0.353, 0.180, 1.0), 0.55, 0.5),
    "M_StripCool": ((0.910, 0.957, 0.973, 1.0), 0.40, 0.0),
    "M_StripCyan": ((0.133, 0.878, 0.839, 1.0), 0.40, 0.0),
    "M_StripAcid": ((0.784, 1.0, 0.118, 1.0), 0.40, 0.0),
    "M_StripRed": ((1.0, 0.165, 0.239, 1.0), 0.40, 0.0),
}
EMISSIVE = {"M_StripCool": 4.0, "M_StripCyan": 3.5, "M_StripAcid": 3.5, "M_StripRed": 3.5}


def mat(name: str):
    existing = bpy.data.materials.get(name)
    if existing:
        return existing
    color, rough, metal = PALETTE[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if name in EMISSIVE:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = EMISSIVE[name]
    return m


class Piece:
    """One kit module: a set of primitives sharing a bmesh, with per-face material slots."""

    def __init__(self, name: str, materials):
        self.name = name
        self.materials = list(materials)
        self.bm = bmesh.new()
        self.index = {m: i for i, m in enumerate(self.materials)}

    def _tag(self, before_v, before_f, material):
        if material not in self.index:
            self.index[material] = len(self.materials)
            self.materials.append(material)
        idx = self.index[material]
        for f in self.bm.faces:
            if f not in before_f:
                f.material_index = idx

    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), material="M_HullWhite", bevel=BEVEL):
        bv, bf = set(self.bm.verts), set(self.bm.faces)
        bmesh.ops.create_cube(self.bm, size=1.0)
        newv = [v for v in self.bm.verts if v not in bv]
        for v in newv:
            v.co.x *= size[0]
            v.co.y *= size[1]
            v.co.z *= size[2]
        if bevel > 0:
            ns = set(newv)
            newe = [e for e in self.bm.edges if e.verts[0] in ns and e.verts[1] in ns]
            bmesh.ops.bevel(self.bm, geom=newv + newe, offset=bevel, segments=1, affect='EDGES',
                            profile=0.5, clamp_overlap=True)
        rot_m = Euler(rot, 'XYZ').to_matrix()
        for v in self.bm.verts:
            if v not in bv:
                v.co = rot_m @ v.co + Vector(loc)
        self._tag(bv, bf, material)
        return self

    def cyl(self, radius, depth, loc=(0, 0, 0), rot=(0, 0, 0), segments=10,
            material="M_Steel", radius_top=None):
        bv, bf = set(self.bm.verts), set(self.bm.faces)
        bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segments,
                              radius1=radius, radius2=radius if radius_top is None else radius_top,
                              depth=depth)
        rot_m = Euler(rot, 'XYZ').to_matrix()
        for v in self.bm.verts:
            if v not in bv:
                v.co = rot_m @ v.co + Vector(loc)
        self._tag(bv, bf, material)
        return self

    def hazard_band(self, length, thickness, loc, axis="x", stripe=0.24, gap=0.24,
                    material_a="M_Hazard", material_b="M_Void"):
        """Alternating tabs: the geometric version of hazard striping, no texture needed."""
        n = max(2, int(length / (stripe + gap)))
        step = length / n
        for i in range(n):
            off = -length * 0.5 + step * (i + 0.5)
            if axis == "x":
                pos = (loc[0] + off, loc[1], loc[2])
                size = (step * 0.55, thickness, 0.14)
            else:
                pos = (loc[0], loc[1] + off, loc[2])
                size = (thickness, step * 0.55, 0.14)
            self.box(size, pos, material=material_a if i % 2 == 0 else material_b, bevel=0.004)
        return self

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for m in self.materials:
            mesh.materials.append(mat(m))
        self.bm.normal_update()
        self.bm.to_mesh(mesh)
        self.bm.free()
        for poly in mesh.polygons:
            poly.use_smooth = False
        return obj


# --- modules ------------------------------------------------------------------------------------

def floor_tile(name="floor_4x4", hazard_edge=False):
    p = Piece(name, ["M_Concrete", "M_ConcreteDark", "M_Hazard", "M_Void", "M_Graphite"])
    p.box((MODULE, MODULE, 0.26), (0, 0, -0.13), material="M_ConcreteDark", bevel=0.015)
    # Graphite deck panels over a concrete slab, with a groove between them: the style guide's
    # "hull-white walls, graphite floors" pairing, and its 1-2 m panel lines.
    for ix in (-1, 1):
        for iy in (-1, 1):
            p.box((1.94, 1.94, 0.06), (ix * 1.0, iy * 1.0, -0.03), material="M_Graphite", bevel=0.012)
    if hazard_edge:
        p.hazard_band(MODULE, 0.30, (0, -MODULE * 0.5 + 0.15, 0.02), axis="x")
        p.hazard_band(MODULE, 0.30, (0, MODULE * 0.5 - 0.15, 0.02), axis="x")
    return p.finish()


def wall(name="wall_4x4", feature=None, door=False, height=WALL_H, door_height=3.0):
    mats = ["M_HullWhite", "M_Graphite", "M_Steel"]
    if feature:
        mats.append(feature)
    if door:
        mats += ["M_StripCyan", "M_Teal"]
    p = Piece(name, mats)
    if door:
        opening = 2.6
        side = (MODULE - opening) * 0.5
        for sx in (-1, 1):
            p.box((side, WALL_T, height), (sx * (opening + side) * 0.5, 0, height * 0.5),
                  material="M_HullWhite")
        p.box((opening, WALL_T, height - door_height),
              (0, 0, door_height + (height - door_height) * 0.5), material="M_HullWhite")
        # Steel frame around the opening.
        for sx in (-1, 1):
            p.box((0.14, WALL_T + 0.1, door_height), (sx * (opening * 0.5 - 0.05), 0,
                  door_height * 0.5), material="M_Steel", bevel=0.01)
        p.box((opening + 0.2, WALL_T + 0.1, 0.14), (0, 0, door_height - 0.05),
              material="M_Steel", bevel=0.01)
        # Clearance reader: housing + emissive slot, on the wall beside the opening.
        p.box((0.28, 0.14, 0.52), (opening * 0.5 + 0.34, -WALL_T * 0.5 - 0.07, 1.32),
              material="M_Graphite", bevel=0.012)
        p.box((0.16, 0.05, 0.05), (opening * 0.5 + 0.34, -WALL_T * 0.5 - 0.15, 1.46),
              material="M_StripCyan", bevel=0.005)
        p.box((0.10, 0.05, 0.10), (opening * 0.5 + 0.34, -WALL_T * 0.5 - 0.15, 1.22),
              material="M_Teal", bevel=0.005)
    else:
        for sx in (-1, 1):
            color = feature if feature else "M_HullWhite"
            p.box((1.94, WALL_T - 0.02, height - 0.1), (sx * 1.0, 0, height * 0.5),
                  material=color)
        if feature:
            p.box((MODULE, WALL_T, 0.62), (0, 0, height - 0.31), material="M_HullWhite",
                  bevel=0.012)
    # Base skirt (graphite) and the steel trim line follow construction lines.
    p.box((MODULE, WALL_T + 0.06, 0.30), (0, 0, 0.15), material="M_Graphite", bevel=0.012)
    p.box((MODULE, WALL_T + 0.04, 0.06), (0, 0, height - 0.38), material="M_Steel",
          bevel=0.008)
    return p.finish()


def ceiling(name="ceiling_4x4", strip="M_StripCool"):
    p = Piece(name, ["M_ConcreteDark", "M_HullWhite", strip])
    p.box((MODULE, MODULE, 0.26), (0, 0, 0.13), material="M_ConcreteDark", bevel=0.015)
    p.box((MODULE - 0.3, MODULE - 0.3, 0.06), (0, 0, 0.0), material="M_HullWhite", bevel=0.01)
    # Recessed trough with the light strip inside.
    p.box((3.2, 0.52, 0.12), (0, 0, -0.02), material="M_ConcreteDark", bevel=0.008)
    p.box((3.0, 0.34, 0.05), (0, 0, -0.055), material=strip, bevel=0.004)
    return p.finish()


def door_leaf(name="door_leaf"):
    p = Piece(name, ["M_Graphite", "M_Hazard", "M_Void", "M_Steel", "M_StripAcid"])
    p.box((2.56, 0.12, 2.94), (0, 0, 1.47), material="M_Graphite", bevel=0.015)
    p.box((2.30, 0.16, 0.5), (0, 0, 1.6), material="M_Steel", bevel=0.01)
    p.hazard_band(2.56, 0.16, (0, 0, 0.30), axis="x", stripe=0.3, gap=0.3)
    p.box((2.2, 0.17, 0.06), (0, 0, 2.94 - 0.28), material="M_StripAcid", bevel=0.005)
    return p.finish()


def stairs(name="stair_flight", steps=16):
    p = Piece(name, ["M_Concrete", "M_Graphite", "M_Steel", "M_Hazard"])
    rise, run, width = 0.25, 0.40, 3.2
    for i in range(steps):
        z = rise * (i + 0.5)
        p.box((width, run, rise), (0, run * (i + 0.5), z), material="M_Concrete", bevel=0.01)
    # Stringers.
    for sx in (-1, 1):
        p.box((0.24, run * steps, 0.5), (sx * (width * 0.5 + 0.12), run * steps * 0.5, 0.25),
              material="M_Graphite", bevel=0.01)
    # Nosing strip on every fourth step: safety marking to real industrial practice.
    for i in range(0, steps, 4):
        p.box((width, 0.08, 0.03), (0, run * i + 0.06, rise * (i + 1) + 0.015),
              material="M_Hazard", bevel=0.004)
    return p.finish()


def catwalk(name="catwalk_4m", length=4.0, width=1.2, rail=True):
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Hazard", "M_Rust"])
    slats = int(length / 0.16)
    for i in range(slats):
        x = -length * 0.5 + (i + 0.5) * (length / slats)
        p.box((length / slats * 0.62, width, 0.06), (x, 0, 0.03), material="M_Steel", bevel=0.004)
    for sy in (-1, 1):
        p.box((length, 0.08, 0.16), (0, sy * (width * 0.5 - 0.04), 0.10), material="M_Graphite",
              bevel=0.008)
    p.box((length, width, 0.05), (0, 0, -0.03), material="M_Rust", bevel=0.006)
    if rail:
        for i in range(int(length / 2.0) + 1):
            x = -length * 0.5 + i * 2.0
            p.box((0.07, 0.07, 1.1), (x, width * 0.5 - 0.05, 0.61), material="M_Graphite",
                  bevel=0.006)
        for z in (1.12, 0.62):
            p.box((length, 0.06, 0.06), (0, width * 0.5 - 0.05, z), material="M_Steel", bevel=0.006)
        p.hazard_band(length, 0.1, (0, width * 0.5 - 0.05, 0.16), axis="x", stripe=0.3, gap=0.3)
    return p.finish()


def rail(name="rail_4m", length=4.0):
    p = Piece(name, ["M_Graphite", "M_Steel", "M_Hazard"])
    for i in range(int(length / 2.0) + 1):
        p.box((0.07, 0.07, 1.1), (-length * 0.5 + i * 2.0, 0, 0.55), material="M_Graphite",
              bevel=0.006)
    for z in (1.12, 0.62):
        p.box((length, 0.06, 0.06), (0, 0, z), material="M_Steel", bevel=0.006)
    p.hazard_band(length, 0.1, (0, 0, 0.10), axis="x", stripe=0.3, gap=0.3)
    return p.finish()


def column(name="column_4m"):
    p = Piece(name, ["M_Graphite", "M_Steel"])
    p.box((0.42, 0.42, WALL_H), (0, 0, WALL_H * 0.5), material="M_Graphite", bevel=0.03)
    for z in (0.18, WALL_H - 0.18):
        p.box((0.5, 0.5, 0.1), (0, 0, z), material="M_Steel", bevel=0.012)
    return p.finish()


def beam(name="beam_4m"):
    p = Piece(name, ["M_Graphite", "M_Steel"])
    p.box((MODULE, 0.34, 0.46), (0, 0, 0.23), material="M_Graphite", bevel=0.02)
    p.box((MODULE, 0.40, 0.06), (0, 0, 0.46), material="M_Steel", bevel=0.008)
    return p.finish()


def shaft_wall(name="shaft_wall_4x4"):
    p = Piece(name, ["M_Concrete", "M_Steel", "M_Graphite", "M_Hazard"])
    p.box((MODULE, WALL_T, WALL_H), (0, 0, WALL_H * 0.5), material="M_Concrete")
    p.box((MODULE, WALL_T + 0.06, 0.3), (0, 0, 0.15), material="M_Graphite", bevel=0.01)
    # Climbable ladder, inset steel rungs, 0.32 spacing (real practice is 0.30).
    for sx in (-1, 1):
        p.box((0.06, 0.06, WALL_H - 0.4), (sx * 0.24, -WALL_T * 0.5 - 0.10, WALL_H * 0.5),
              material="M_Steel", bevel=0.004)
    rungs = int((WALL_H - 0.6) / 0.32)
    for i in range(rungs):
        p.box((0.52, 0.05, 0.05), (0, -WALL_T * 0.5 - 0.10, 0.35 + i * 0.32), material="M_Steel",
              bevel=0.004)
    p.hazard_band(MODULE, 0.1, (0, -WALL_T * 0.5 - 0.03, 0.45), axis="x", stripe=0.3, gap=0.3)
    return p.finish()


def rack(name="rack_industrial"):
    p = Piece(name, ["M_Graphite", "M_Steel", "M_StripCyan", "M_StripRed", "M_Void"])
    p.box((1.0, 0.9, 2.1), (0, 0, 1.05), material="M_Void", bevel=0.01)
    p.box((1.04, 0.94, 0.08), (0, 0, 2.14), material="M_Steel", bevel=0.008)
    p.box((1.04, 0.94, 0.08), (0, 0, 0.04), material="M_Steel", bevel=0.008)
    for i in range(7):
        p.box((0.9, 0.04, 0.10), (0, -0.47, 0.35 + i * 0.24), material="M_Graphite", bevel=0.005)
    for i in range(4):
        p.box((0.16, 0.03, 0.03), (-0.3 + i * 0.2, -0.49, 1.92), material="M_StripCyan",
              bevel=0.003)
    p.box((0.06, 0.03, 0.06), (0.36, -0.49, 1.30), material="M_StripRed", bevel=0.003)
    return p.finish()


def pipes(name="pipe_bundle_4m"):
    p = Piece(name, ["M_Rust", "M_Steel", "M_Graphite"])
    for i, (y, z, r) in enumerate(((-0.22, 0.22, 0.14), (0.20, 0.24, 0.11), (0.0, 0.52, 0.09))):
        p.cyl(r, MODULE, (0, y, z), rot=(0, math.pi * 0.5, 0), segments=10, material="M_Rust")
    for x in (-1.3, 0.0, 1.3):
        p.box((0.12, 0.7, 0.12), (x, 0, 0.12), material="M_Steel", bevel=0.008)
        p.box((0.1, 0.12, 0.7), (x, -0.02, 0.42), material="M_Graphite", bevel=0.006)
    return p.finish()


def crate(name="crate_1_2"):
    p = Piece(name, ["M_HullWhite", "M_Graphite", "M_Steel", "M_Orange"])
    s = 1.2
    p.box((s, s, s), (0, 0, s * 0.5), material="M_HullWhite", bevel=0.02)
    p.box((s * 0.86, s * 0.86, 0.06), (0, 0, s + 0.01), material="M_Graphite", bevel=0.008)
    for sx in (-1, 1):
        p.box((0.05, 0.42, 0.1), (sx * (s * 0.5 + 0.01), 0, s * 0.72), material="M_Graphite",
              bevel=0.006)
    for sz in (0.12, s - 0.12):
        p.box((s + 0.02, s * 0.12, 0.08), (0, 0, sz), material="M_Steel", bevel=0.006)
    p.box((s * 0.3, 0.02, 0.16), (0, -s * 0.5 - 0.01, s * 0.55), material="M_Orange", bevel=0.004)
    return p.finish()


def barrel(name="barrel"):
    p = Piece(name, ["M_Orange", "M_Steel", "M_Graphite", "M_Void"])
    p.cyl(0.30, 0.88, (0, 0, 0.44), segments=12, material="M_Orange")
    for z in (0.18, 0.44, 0.70):
        p.cyl(0.315, 0.05, (0, 0, z), segments=12, material="M_Steel")
    p.cyl(0.31, 0.04, (0, 0, 0.89), segments=12, material="M_Graphite")
    p.hazard_band(1.6, 0.02, (0, 0, 0.56), axis="x", stripe=0.1, gap=0.1)
    return p.finish()


def emplacement(name="emplacement"):
    """Brutalist concrete gun emplacement: the exterior landmark the player approaches."""
    p = Piece(name, ["M_Concrete", "M_ConcreteDark", "M_Graphite", "M_Hazard", "M_Void",
                     "M_Rust", "M_Steel"])
    w, d, h = 7.0, 5.0, 3.4
    p.box((w, d, h), (0, 0, h * 0.5), material="M_Concrete", bevel=0.03)
    # Angled front face, cut with a wide firing slit.
    p.box((w * 0.9, 0.5, 0.9), (0, -d * 0.5 - 0.15, 2.35), rot=(0.35, 0, 0), material="M_Concrete",
          bevel=0.02)
    p.box((2.4, 0.7, 0.42), (0, -d * 0.5 - 0.30, 1.95), material="M_Void", bevel=0.01)
    p.box((w + 0.6, d + 0.6, 0.35), (0, 0, h + 0.14), material="M_ConcreteDark", bevel=0.02)
    # Corner chamfer blocks and buttresses, plus the strip of hazard paint on the base.
    for sx in (-1, 1):
        p.box((0.9, 0.9, h + 0.3), (sx * (w * 0.5 - 0.35), -d * 0.5 + 0.35, (h + 0.3) * 0.5),
              material="M_ConcreteDark", bevel=0.02)
        p.box((0.5, d * 0.8, 0.8), (sx * (w * 0.5 + 0.1), 0.2, 0.4), material="M_Concrete",
              bevel=0.015)
    p.hazard_band(w, 0.1, (0, -d * 0.5 - 0.02, 0.55), axis="x", stripe=0.34, gap=0.34)
    # Rusted spur: pipe stubs and a rusty bracket hanging off the flank.
    for i in range(3):
        p.cyl(0.10, 2.2, (w * 0.5 + 0.5, -1.0 + i * 0.5, 2.4), rot=(0, math.pi * 0.5, 0),
              segments=8, material="M_Rust")
    p.box((0.3, 2.0, 0.3), (w * 0.5 + 0.15, 0.0, 2.2), material="M_Rust", bevel=0.02)
    p.box((1.6, 0.16, 0.5), (w * 0.5 + 0.9, -1.0, 1.35), material="M_Steel", bevel=0.01)
    return p.finish()


def spur(name="spur_rusted"):
    """A rusted industrial spur: inclined support frame with pipe runs and a work platform."""
    p = Piece(name, ["M_Rust", "M_Graphite", "M_Steel", "M_Hazard", "M_ConcreteDark"])
    p.box((0.4, 0.4, 5.4), (-1.6, 0, 2.7), material="M_Rust", bevel=0.02)
    p.box((0.4, 0.4, 5.4), (1.6, 0, 2.7), material="M_Rust", bevel=0.02)
    p.box((3.8, 0.5, 0.3), (0, 0, 5.2), material="M_Rust", bevel=0.02)
    for i in range(3):
        p.cyl(0.13, 3.6, (0, -0.15 + i * 0.18, 5.5 + i * 0.02), rot=(0, math.pi * 0.5, 0),
              segments=8, material="M_Rust")
    p.box((3.4, 1.6, 0.14), (0, 0.4, 3.4), material="M_ConcreteDark", bevel=0.01)
    p.box((3.4, 0.06, 1.05), (0, 1.15, 3.95), material="M_Graphite", bevel=0.006)
    for x in (-1.4, 0.0, 1.4):
        p.box((0.08, 0.08, 1.05), (x, 1.15, 3.95), material="M_Graphite", bevel=0.005)
    p.hazard_band(3.4, 0.1, (0, 1.12, 3.5), axis="x", stripe=0.3, gap=0.3)
    return p.finish()


def cover(name: str, height: float):
    """Combat cover block: low (1.0 m) and high (1.6 m), the two heights the style guide calls for.
    The high one is also the mantle target: 1.6 m is under the 1.7 m mantle limit and above the
    1.27 m jump apex, so the player must mantle it."""
    p = Piece(name, ["M_Concrete", "M_ConcreteDark", "M_Hazard", "M_Steel"])
    w, d = 2.4, 0.9
    p.box((w, d, height - 0.1), (0, 0, (height - 0.1) * 0.5), material="M_Concrete", bevel=0.03)
    p.box((w + 0.12, d + 0.12, 0.12), (0, 0, height - 0.06), material="M_ConcreteDark", bevel=0.015)
    p.box((w * 0.86, d * 0.4, height * 0.55), (0, -d * 0.32, height * 0.30),
          material="M_ConcreteDark", bevel=0.02)
    p.hazard_band(w, 0.1, (0, -d * 0.5 - 0.02, height * 0.62), axis="x", stripe=0.3, gap=0.3)
    for sx in (-1, 1):
        p.box((0.08, d + 0.1, 0.06), (sx * (w * 0.5 - 0.12), 0, height - 0.14), material="M_Steel",
              bevel=0.008)
    return p.finish()


def terminal(name="terminal_console"):
    p = Piece(name, ["M_Graphite", "M_Steel", "M_StripCyan", "M_Void", "M_Hazard"])
    p.box((1.5, 0.7, 0.95), (0, 0, 0.475), material="M_Graphite", bevel=0.02)
    p.box((1.5, 0.5, 0.42), (0, 0.1, 1.15), rot=(0.42, 0, 0), material="M_Steel", bevel=0.012)
    p.box((1.2, 0.06, 0.3), (0, 0.02, 1.16), rot=(0.42, 0, 0), material="M_StripCyan", bevel=0.005)
    p.box((1.4, 0.1, 0.06), (0, -0.33, 0.96), material="M_Hazard", bevel=0.004)
    return p.finish()




# --- compound: perimeter, fence, yards and the ground-level complex ---------------------------------

FENCE_H = 4.3
WALK_H = 4.05
ARM_TILT = math.radians(38.0)


def perimeter_wall(name="perimeter_wall_4x4", height=5.0):
    """Poured perimeter wall: a 5 m slab on a battered plinth with a coping course, a stencilled
    unit plate and a hazard band at hand height. 4 m module, origin at the bottom centre."""
    p = Piece(name, ["M_Concrete", "M_ConcreteDark", "M_Hazard", "M_Void", "M_Steel",
                     "M_HullWhite"])
    p.box((MODULE, 0.46, height), (0, 0, height * 0.5), material="M_Concrete", bevel=0.02)
    p.box((MODULE, 0.60, 0.26), (0, 0, height + 0.11), material="M_ConcreteDark", bevel=0.015)
    p.box((MODULE, 0.66, 1.0), (0, 0, 0.5), material="M_ConcreteDark", bevel=0.02)
    p.hazard_band(MODULE, 0.06, (0, -0.25, 1.30), axis="x", stripe=0.3, gap=0.3)
    # Stencilled plate: the unit number goes on the wall, not on a floating label.
    p.box((1.30, 0.05, 0.56), (0.30, -0.25, 3.42), material="M_HullWhite", bevel=0.006)
    p.box((1.16, 0.06, 0.10), (0.30, -0.27, 3.42), material="M_Steel", bevel=0.004)
    for x in (-1.55, 1.55):
        p.box((0.34, 0.07, 0.34), (x, -0.27, 2.35), material="M_ConcreteDark", bevel=0.008)
    return p.finish()


def perimeter_footing(name="perimeter_footing_4x4", height=4.5):
    """The battered concrete footing under the perimeter: the compound stands on it, so the wall
    never floats where the ground falls away to the marsh. Origin at the bottom, 4 m module."""
    p = Piece(name, ["M_ConcreteDark", "M_Concrete", "M_Hazard", "M_Void"])
    p.box((MODULE + 0.1, 1.5, height), (0, 0, height * 0.5), material="M_ConcreteDark",
          bevel=0.02)
    p.box((MODULE + 0.2, 1.1, height * 0.7), (0, 0, height * 0.35), material="M_Concrete",
          bevel=0.02)
    p.box((MODULE + 0.05, 1.05, 0.30), (0, 0, height - 0.15), material="M_ConcreteDark",
          bevel=0.012)
    # Weathering: two water-line courses and a drain slot, so a tall footing reads as poured.
    for z in (1.4, 2.6):
        p.box((MODULE + 0.12, 1.06, 0.06), (0, 0, z), material="M_Void", bevel=0.004)
    p.box((0.5, 1.2, 0.5), (-1.4, 0, height - 0.55), material="M_Void", bevel=0.01)
    p.hazard_band(MODULE, 0.06, (0, -0.56, height - 0.42), axis="x", stripe=0.3, gap=0.3)
    return p.finish()


def fence(name="fence_4m"):
    """A 4.3 m fence bay: two posts, three rails, 18 vertical bars and four wire courses, so the
    panel reads as mesh at 20 m and as structure at 1 m. This is the climbable piece."""
    p = Piece(name, ["M_Graphite", "M_Steel", "M_Hazard", "M_Void"])
    for sx in (-1, 1):
        p.box((0.14, 0.14, FENCE_H), (sx * 1.93, 0, FENCE_H * 0.5), material="M_Graphite",
              bevel=0.01)
        p.box((0.36, 0.36, 0.08), (sx * 1.93, 0, 0.04), material="M_Steel", bevel=0.005)
    for z in (0.34, 2.30, FENCE_H - 0.08):
        p.box((MODULE - 0.26, 0.07, 0.10), (0, 0, z), material="M_Steel", bevel=0.004)
    bars = 18
    for i in range(bars):
        x = -1.70 + i * (3.40 / (bars - 1))
        p.box((0.028, 0.028, FENCE_H - 0.56), (x, 0, (FENCE_H - 0.56) * 0.5 + 0.30),
              material="M_Steel", bevel=0.0)
    for z in (1.02, 1.70, 3.02, 3.68):
        p.box((MODULE - 0.40, 0.022, 0.022), (0, 0, z), material="M_Steel", bevel=0.0)
    p.hazard_band(MODULE - 0.30, 0.11, (0, -0.07, 0.34), axis="x", stripe=0.28, gap=0.28)
    return p.finish()


def fence_arm(name="fence_arm_4m"):
    """The angled top: two 38-degree outriggers with three wire courses and a spike comb, leaning
    away from the compound. Mount on top of a fence bay."""
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Hazard"])
    # The arm leans away from the compound: on a north-edge bay that is Blender +Y, which
    # exports to Godot -Z, the approach side.
    for sx in (-1, 1):
        p.box((0.09, 1.30, 0.09), (sx * 1.90, 0.38, FENCE_H + 0.40), rot=(-ARM_TILT, 0, 0),
              material="M_Graphite", bevel=0.006)
    for (y, z) in ((0.11, FENCE_H + 0.12), (0.52, FENCE_H + 0.42), (0.93, FENCE_H + 0.70)):
        p.box((MODULE - 0.22, 0.05, 0.05), (0, y, z), material="M_Steel", bevel=0.0)
    for i in range(7):
        x = -1.62 + i * 0.54
        p.box((0.04, 0.04, 0.24), (x, 0.94, FENCE_H + 0.80), rot=(-ARM_TILT * 0.7, 0, 0),
              material="M_Graphite", bevel=0.0)
    return p.finish()


def fence_walk(name="fence_walk_4m"):
    """The interior service walkway on gantry feet: 1 m deep deck at 4.05 m, handrail on the
    compound side, angled brackets down to the fence line. This is where a Warden is posted."""
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Hazard", "M_Rust"])
    for i in range(12):
        x = -1.85 + i * (3.70 / 11)
        p.box((0.22, 2.02, 0.06), (x, 1.04, WALK_H), material="M_Steel", bevel=0.003)
    for y in (0.03, 2.05):
        p.box((MODULE, 0.08, 0.15), (0, y, WALK_H - 0.06), material="M_Graphite", bevel=0.006)
    for sx in (-1, 1):
        p.box((0.10, 0.10, 1.55), (sx * 1.86, 0.30, WALK_H - 0.74),
              rot=(math.radians(28), 0, 0), material="M_Graphite", bevel=0.004)
        p.box((0.10, 2.00, 0.10), (sx * 1.86, 1.02, WALK_H - 0.10), material="M_Graphite",
              bevel=0.004)
    for i in range(3):
        p.box((0.06, 0.06, 1.02), (-1.88 + i * 1.88, 2.05, WALK_H + 0.53), material="M_Graphite",
              bevel=0.004)
    for z in (WALK_H + 1.02, WALK_H + 0.58):
        p.box((MODULE, 0.05, 0.05), (0, 2.05, z), material="M_Steel", bevel=0.0)
    p.hazard_band(MODULE, 0.09, (0, 2.09, WALK_H + 0.14), axis="x", stripe=0.3, gap=0.3)
    return p.finish()


def fence_ladder(name="fence_ladder_4m"):
    """A caged service ladder hung on the outside face of a fence bay: 13 rungs from 0.4 m to
    4.0 m, stringers to 4.6 m, and a hazard stencil over the top. The level flags it as a
    ClimbSurface of kind LADDER, so it is the second way over the fence."""
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Hazard"])
    for sx in (-1, 1):
        p.box((0.06, 0.06, 4.30), (sx * 0.24, -0.30, 2.13), material="M_Steel", bevel=0.0)
    for i in range(13):
        p.box((0.56, 0.05, 0.05), (0, -0.30, 0.40 + i * 0.30), material="M_Steel", bevel=0.0)
    for sx in (-1, 1):
        p.box((0.05, 0.05, 0.60), (sx * 0.24, -0.30, 4.40), material="M_Steel", bevel=0.0)
    p.box((1.05, 0.05, 0.22), (0, -0.33, 4.46), material="M_Hazard", bevel=0.004)
    return p.finish()


def fence_gate(name="fence_gate_4m"):
    """The service gate in the perimeter fence: 4 m frame with a top beam and a hazard head, one
    vehicle leaf shut and the pedestrian leaf parked open against the run. The gate is how the
    compound lets you in on foot; the fence is how you get in without using it."""
    p = Piece(name, ["M_Graphite", "M_Steel", "M_Hazard", "M_Orange", "M_ConcreteDark"])
    for sx in (-1, 1):
        p.box((0.22, 0.22, FENCE_H), (sx * 1.95, 0, FENCE_H * 0.5), material="M_Graphite",
              bevel=0.01)
        p.box((0.44, 0.44, 0.10), (sx * 1.95, 0, 0.05), material="M_ConcreteDark", bevel=0.006)
    p.box((MODULE, 0.26, 0.26), (0, 0, FENCE_H - 0.10), material="M_Graphite", bevel=0.008)
    p.box((1.10, 0.06, 0.22), (0, -0.16, FENCE_H - 0.10), material="M_Hazard", bevel=0.004)

    def leaf(cx, depth_sign):
        """One bar leaf: rails, 9 bars and a kicked hazard plate."""
        for z in (0.34, 1.35, 2.32):
            p.box((1.86, 0.07, 0.09), (cx, 0, z), material="M_Steel", bevel=0.004)
        for i in range(9):
            p.box((0.045, 0.045, 2.20), (cx - 0.82 + i * 0.205, 0, 1.30), material="M_Steel",
                  bevel=0.0)
        p.box((1.86, 0.05, 0.26), (cx, 0, 0.20), material="M_Hazard", bevel=0.004)
        p.box((0.18, 0.10, 0.18), (cx + 0.80 * depth_sign, 0, 2.42), material="M_Orange",
              bevel=0.008)

    # Vehicle leaf, shut on the west half.
    leaf(-0.95, 1)
    # Pedestrian leaf, swung open: built along Z against the run.
    p.box((0.09, 0.07, 2.20), (1.86, -0.10, 1.30), material="M_Steel", bevel=0.0)
    for i in range(7):
        p.box((0.045, 0.045, 2.20), (1.86, -0.30 - i * 0.26, 1.30), material="M_Steel",
              bevel=0.0)
    for z in (0.34, 2.32):
        p.box((0.09, 1.90, 0.09), (1.86, -1.00, z), material="M_Steel", bevel=0.0)
    p.box((0.10, 0.10, 0.20), (1.95, -0.10, 2.44), material="M_Orange", bevel=0.006)
    # Reader pedestal on the approach side.
    p.box((0.30, 0.24, 1.24), (-1.55, -0.42, 0.62), material="M_Graphite", bevel=0.01)
    p.box((0.18, 0.06, 0.10), (-1.55, -0.55, 1.10), material="M_StripAcid", bevel=0.004)
    return p.finish()


def guard_post(name="guard_post"):
    """A gatehouse sentry box: concrete plinth, painted cabin with a glazed band, strip light,
    cantilevered roof. 2.6 m to the roof."""
    p = Piece(name, ["M_HullWhite", "M_Graphite", "M_Concrete", "M_ConcreteDark", "M_Hazard",
                     "M_StripCyan", "M_Steel", "M_Orange"])
    p.box((1.50, 1.50, 0.26), (0, 0, 0.13), material="M_ConcreteDark", bevel=0.015)
    p.box((1.26, 1.26, 2.10), (0, 0, 1.31), material="M_HullWhite", bevel=0.012)
    p.box((1.30, 1.30, 0.52), (0, 0, 1.78), material="M_Graphite", bevel=0.008)
    p.box((1.32, 0.62, 0.03), (0, -0.34, 1.78), material="M_StripCyan", bevel=0.0)
    p.box((1.60, 1.60, 0.14), (0, 0, 2.44), material="M_Concrete", bevel=0.012)
    p.box((0.86, 0.06, 0.86), (0, -0.64, 1.02), material="M_Graphite", bevel=0.008)
    p.box((0.20, 0.05, 0.20), (0.0, -0.66, 1.92), material="M_Orange", bevel=0.006)
    p.hazard_band(1.50, 0.05, (0, -0.76, 0.34), axis="x", stripe=0.22, gap=0.22)
    for sx in (-1, 1):
        p.box((0.10, 0.10, 0.42), (sx * 0.62, -0.62, 2.15), material="M_Steel", bevel=0.006)
    return p.finish()


def cable_trench(name="cable_trench_4m"):
    """A covered cable trench: two poured kerbs, ten grate slats and hazard ends. Walks level, so
    it is cover on the ground plane rather than a hole in it."""
    p = Piece(name, ["M_ConcreteDark", "M_Steel", "M_Hazard", "M_Void", "M_Rust"])
    for sy in (-1, 1):
        p.box((MODULE, 0.18, 0.26), (0, sy * 0.62, 0.13), material="M_ConcreteDark",
              bevel=0.008)
    p.box((MODULE - 0.10, 1.06, 0.12), (0, 0, 0.10), material="M_Void", bevel=0.004)
    for i in range(10):
        x = -1.80 + i * 0.40
        p.box((0.30, 1.06, 0.05), (x, 0, 0.20), material="M_Steel", bevel=0.002)
    for i in range(3):
        p.cyl(0.035, MODULE - 0.2, (0, -0.30 + i * 0.30, 0.06), rot=(0, math.pi * 0.5, 0),
              segments=6, material="M_Rust")
    p.hazard_band(1.2, 0.06, (0, 0.0, 0.26), axis="y", stripe=0.2, gap=0.2)
    return p.finish()


def road_tile(name="road_4x4"):
    """A 4 m road tile: graphite deck with a hazard-yellow centre line, a bone edge dash and a
    drainage slot. Visual only; the yard's floor modules carry the collision."""
    p = Piece(name, ["M_Graphite", "M_Hazard", "M_HullWhite", "M_ConcreteDark", "M_Void"])
    p.box((MODULE, MODULE, 0.10), (0, 0, 0.05), material="M_Graphite", bevel=0.006)
    p.box((0.14, MODULE - 0.2, 0.02), (1.10, 0, 0.10), material="M_Hazard", bevel=0.0)
    p.box((0.10, 1.0, 0.02), (-1.70, 0, 0.10), material="M_HullWhite", bevel=0.0)
    p.box((1.20, 0.10, 0.02), (0, -1.80, 0.10), material="M_ConcreteDark", bevel=0.0)
    return p.finish()


def floodlight_mast(name="floodlight_mast", height=9.0):
    """A yard floodlight: raked mast on a plinth, lattice foot, three-lamp head aimed into the
    compound. The level adds the matching SpotLight3D."""
    p = Piece(name, ["M_Graphite", "M_Steel", "M_ConcreteDark", "M_StripCool", "M_Hazard"])
    p.box((0.86, 0.86, 0.30), (0, 0, 0.15), material="M_ConcreteDark", bevel=0.012)
    p.cyl(0.15, height, (0, 0, height * 0.5 + 0.20), segments=8, material="M_Graphite")
    p.cyl(0.26, 0.35, (0, 0, 0.42), segments=8, material="M_Steel")
    for i in range(4):
        p.box((0.05, 0.05, 1.9), (0.16, 0, 1.5 + i * 1.9), material="M_Steel", bevel=0.0)
    p.box((0.90, 0.34, 0.50), (0, 0, height + 0.30), rot=(math.radians(-24), 0, 0),
          material="M_Graphite", bevel=0.01)
    for i in range(3):
        p.box((0.22, 0.24, 0.14), (-0.28 + i * 0.28, -0.22, height + 0.14),
              rot=(math.radians(-24), 0, 0), material="M_StripCool", bevel=0.004)
    p.hazard_band(0.86, 0.05, (0, -0.44, 0.62), axis="x", stripe=0.18, gap=0.18)
    return p.finish()


def gantry(name="gantry_4m", height=6.0):
    """A pipe/conveyor gantry: two legs on base plates, a cross beam and knee braces, spanning
    the road so the yard reads as a working plant."""
    p = Piece(name, ["M_Graphite", "M_Steel", "M_Hazard", "M_ConcreteDark"])
    for sx in (-1, 1):
        p.box((0.18, 0.18, height), (sx * 1.70, 0, height * 0.5), material="M_Graphite",
              bevel=0.008)
        p.box((0.50, 0.50, 0.16), (sx * 1.70, 0, 0.08), material="M_ConcreteDark", bevel=0.008)
        p.box((0.14, 0.14, 1.35), (sx * 1.10, 0, height - 0.66), rot=(0, math.radians(sx * 42),
              0), material="M_Steel", bevel=0.004)
    p.box((MODULE, 0.34, 0.40), (0, 0, height - 0.20), material="M_Graphite", bevel=0.012)
    p.hazard_band(MODULE, 0.05, (0, -0.19, height - 0.20), axis="x", stripe=0.24, gap=0.24)
    return p.finish()


def conveyor(name="conveyor_4m"):
    """An overhead conveyor run: boxed belt housing, visible belt, side rails and a hazard skirt.
    Place on a gantry; 4 m module running along X."""
    p = Piece(name, ["M_Graphite", "M_Steel", "M_Hazard", "M_Void", "M_Orange"])
    p.box((MODULE, 1.05, 0.86), (0, 0, 0.43), material="M_Graphite", bevel=0.012)
    p.box((MODULE - 0.06, 0.68, 0.06), (0, 0, 0.90), material="M_Void", bevel=0.004)
    for sy in (-1, 1):
        p.box((MODULE, 0.07, 0.24), (0, sy * 0.56, 0.86), material="M_Steel", bevel=0.004)
    p.hazard_band(MODULE, 0.06, (0, -0.54, 0.20), axis="x", stripe=0.26, gap=0.26)
    p.box((0.24, 0.24, 0.10), (1.30, 0.0, 0.96), material="M_Orange", bevel=0.006)
    return p.finish()


# --- underground: low-ceiling utility and secure levels ------------------------------------------

def wall_low(name="wall_4x4_low", feature=None):
    return wall(name, feature=feature, height=3.0)


def wall_low_door(name="wall_low_door_4x4"):
    return wall(name, door=True, height=3.0, door_height=2.45)


def ceiling_low(name="ceiling_low_4x4"):
    """A 3 m ceiling for the sub-levels: thin slab, two conduit runs, a duct stub and a clipped
    strip light, so the service decks read as a space with no height to spare."""
    p = Piece(name, ["M_ConcreteDark", "M_Concrete", "M_Rust", "M_StripCool", "M_HullWhite",
                     "M_Steel"])
    p.box((MODULE, MODULE, 0.20), (0, 0, 0.10), material="M_ConcreteDark", bevel=0.012)
    p.box((MODULE - 0.4, MODULE - 0.4, 0.04), (0, 0, -0.02), material="M_Concrete", bevel=0.006)
    for sy in (-1, 1):
        p.cyl(0.075, MODULE - 0.1, (0, sy * 1.10, -0.10), rot=(0, math.pi * 0.5, 0),
              segments=8, material="M_Rust")
        for sx in (-1, 1):
            p.box((0.07, 0.07, 0.34), (sx * 1.55, sy * 1.10, 0.16), material="M_Steel",
                  bevel=0.0)
    p.box((2.30, 0.30, 0.06), (0, -0.35, -0.06), material="M_StripCool", bevel=0.004)
    p.box((MODULE, 0.62, 0.34), (0, 0.85, -0.18), material="M_HullWhite", bevel=0.008)
    return p.finish()


def duct(name="duct_4m"):
    """Rectangular service duct with flanged ends and hanger rods, 4 m module running along X."""
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Hazard"])
    p.box((MODULE, 1.05, 0.68), (0, 0, 0.34), material="M_Steel", bevel=0.008)
    for sx in (-1, 1):
        p.box((0.10, 1.16, 0.79), (sx * (MODULE * 0.5 - 0.05), 0, 0.34), material="M_Graphite",
              bevel=0.006)
    for x in (-1.2, 0.2):
        p.box((0.05, 0.05, 0.34), (x, -0.30, 0.84), material="M_Steel", bevel=0.0)
    p.hazard_band(MODULE, 0.05, (0, -0.54, 0.34), axis="x", stripe=0.26, gap=0.26)
    return p.finish()


def cable_tray(name="cable_tray_4m"):
    """Ceiling cable tray: ladder tray, six runs bedded in it and drop brackets."""
    p = Piece(name, ["M_Steel", "M_Rust", "M_Graphite", "M_Orange", "M_StripCyan"])
    p.box((MODULE, 0.56, 0.05), (0, 0, 0.025), material="M_Steel", bevel=0.004)
    for sy in (-1, 1):
        p.box((MODULE, 0.04, 0.14), (0, sy * 0.28, 0.07), material="M_Steel", bevel=0.002)
    for i in range(4):
        p.cyl(0.032, MODULE - 0.06, (0, -0.18 + i * 0.12, 0.10), rot=(0, math.pi * 0.5, 0),
              segments=6, material="M_Rust" if i % 2 == 0 else "M_Orange")
    for x in (-1.5, 0.4):
        p.box((0.05, 0.05, 0.30), (x, 0.0, 0.20), material="M_Graphite", bevel=0.0)
    p.box((0.16, 0.03, 0.03), (-0.4, -0.29, 0.13), material="M_StripCyan", bevel=0.0)
    return p.finish()


def pump_skid(name="pump_skid"):
    """A service-level pump set: skid, pump body, motor, valve wheel, riser and bypass. The damp
    decks are dressed with these, with a spark emitter on the terminal box."""
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Orange", "M_Rust", "M_Hazard", "M_StripRed"])
    p.box((2.00, 1.16, 0.14), (0, 0, 0.07), material="M_Graphite", bevel=0.01)
    p.cyl(0.36, 0.95, (0.05, 0, 0.60), rot=(0, math.pi * 0.5, 0), segments=12,
          material="M_Steel")
    p.box((0.62, 0.52, 0.50), (-0.72, 0, 0.60), material="M_Graphite", bevel=0.012)
    p.box((0.20, 0.16, 0.22), (-0.72, -0.28, 1.02), material="M_Steel", bevel=0.006)
    p.box((0.10, 0.04, 0.10), (-0.72, -0.36, 1.02), material="M_StripRed", bevel=0.002)
    p.cyl(0.10, 0.70, (0.45, 0, 1.30), segments=8, material="M_Rust")
    p.cyl(0.075, 1.10, (0.45, 0.0, 0.62), rot=(0, math.pi * 0.5, 0), segments=8,
          material="M_Rust")
    p.cyl(0.17, 0.05, (0.45, 0, 1.62), rot=(math.pi * 0.5, 0, 0), segments=10,
          material="M_Orange")
    p.hazard_band(1.60, 0.05, (0, -0.58, 0.22), axis="x", stripe=0.2, gap=0.2)
    return p.finish()


def vault_door(name="vault_door"):
    """A heavy disc vault door standing open in its frame: poured jambs, steel ring, four spokes,
    hazard ring and an orange hub. The level's SectorDoor sits behind it as the live lock."""
    p = Piece(name, ["M_ConcreteDark", "M_Steel", "M_Graphite", "M_Hazard", "M_Orange", "M_Void"])
    for sx in (-1, 1):
        p.box((0.42, 0.70, 3.30), (sx * 1.72, 0, 1.65), material="M_ConcreteDark", bevel=0.015)
    p.box((3.86, 0.70, 0.42), (0, 0, 3.14), material="M_ConcreteDark", bevel=0.015)
    p.box((3.10, 0.16, 2.60), (0, 0.30, 1.58), material="M_Void", bevel=0.008)
    # The leaf itself, swung open against the east jamb.
    p.cyl(1.34, 0.42, (2.94, -0.10, 1.58), rot=(math.pi * 0.5, 0, 0), segments=24,
          material="M_Graphite")
    p.cyl(1.42, 0.12, (2.94, -0.30, 1.58), rot=(math.pi * 0.5, 0, 0), segments=24,
          material="M_Steel")
    for i in range(8):
        a = i * math.pi * 0.25
        p.box((0.16, 0.16, 0.72), (2.94 + math.cos(a) * 1.05, -0.34, 1.58 + math.sin(a) * 1.05),
              rot=(0, 0, a), material="M_Hazard", bevel=0.004)
    for a in (0.0, math.pi * 0.5):
        p.box((0.26, 0.10, 2.50), (2.94, -0.36, 1.58), rot=(0, a, 0), material="M_Steel",
              bevel=0.004)
    p.cyl(0.28, 0.30, (2.94, -0.44, 1.58), rot=(math.pi * 0.5, 0, 0), segments=12,
          material="M_Orange")
    p.hazard_band(3.0, 0.06, (0, -0.36, 0.12), axis="x", stripe=0.26, gap=0.26)
    return p.finish()


def containment_cell(name="containment_cell_4m"):
    """A containment front for the secure level: heavy frame, twelve bars, sill and a red cell
    lamp. Set it into a wall; the cell behind is dark, not modelled."""
    p = Piece(name, ["M_Graphite", "M_Steel", "M_Hazard", "M_Void", "M_StripRed"])
    for sx in (-1, 1):
        p.box((0.20, 0.24, 3.00), (sx * 1.92, 0, 1.50), material="M_Graphite", bevel=0.008)
    p.box((4.04, 0.26, 0.30), (0, 0, 2.86), material="M_Graphite", bevel=0.008)
    p.box((4.04, 0.34, 0.22), (0, 0, 0.11), material="M_Steel", bevel=0.006)
    for i in range(12):
        x = -1.62 + i * (3.24 / 11)
        p.box((0.05, 0.05, 2.50), (x, 0, 1.36), material="M_Steel", bevel=0.0)
    p.box((3.9, 0.10, 0.08), (0, 0, 1.80), material="M_Steel", bevel=0.0)
    p.box((0.14, 0.08, 0.14), (1.55, -0.14, 2.55), material="M_StripRed", bevel=0.004)
    p.hazard_band(3.8, 0.05, (0, -0.14, 0.30), axis="x", stripe=0.26, gap=0.26)
    return p.finish()


def lift_cage(name="lift_cage"):
    """An open lift cage parked at a landing: floor, roof, corner posts, a bar front and a lit
    ceiling. The shaft around it is built from shaft_wall_4x4."""
    p = Piece(name, ["M_Steel", "M_Graphite", "M_Hazard", "M_StripCool", "M_Orange"])
    p.box((2.60, 2.60, 0.14), (0, 0, 0.07), material="M_Steel", bevel=0.008)
    p.box((2.70, 2.70, 0.14), (0, 0, 2.92), material="M_Graphite", bevel=0.008)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box((0.12, 0.12, 2.86), (sx * 1.24, sy * 1.24, 1.50), material="M_Graphite",
                  bevel=0.006)
    for i in range(9):
        x = -1.10 + i * 0.275
        p.box((0.05, 0.05, 2.30), (x, -1.24, 1.42), material="M_Steel", bevel=0.0)
    for sy in (-1, 1):
        p.box((2.60, 0.10, 0.18), (0, sy * 1.24, 2.70), material="M_Steel", bevel=0.004)
    p.box((1.70, 0.34, 0.06), (0, 0, 2.83), material="M_StripCool", bevel=0.004)
    p.box((2.20, 1.60, 0.04), (0, 0.10, 0.16), material="M_Hazard", bevel=0.0)
    p.box((0.34, 0.12, 0.42), (1.05, 1.20, 1.30), material="M_Orange", bevel=0.008)
    return p.finish()


def clear_scene() -> None:
    """Empty the file without a factory-settings reload, which disturbs a live session."""
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)

def export_glb(filepath: str, use_selection: bool = True) -> None:
    """glTF export that also works from a timer-driven session (Blender 5.x needs a full context)."""
    win = bpy.context.window_manager.windows[0]
    screen = win.screen
    area = next((a for a in screen.areas if a.type == 'VIEW_3D'), screen.areas[0])
    region = area.regions[-1]
    objs = [o for o in bpy.context.scene.objects if o.select_get()]
    ctx = dict(window=win, screen=screen, area=area, region=region, scene=bpy.context.scene,
               view_layer=bpy.context.view_layer, collection=bpy.context.scene.collection)
    if objs:
        ctx.update(object=objs[0], active_object=objs[0], selected_objects=objs,
                   selected_editable_objects=objs)
    with bpy.context.temp_override(**ctx):
        bpy.ops.export_scene.gltf(filepath=filepath, export_format='GLB',
                                  use_selection=use_selection, export_apply=True,
                                  export_yup=True)


def build() -> None:
    clear_scene()
    objs = [
        floor_tile("floor_4x4"),
        floor_tile("floor_4x4_hazard", hazard_edge=True),
        wall("wall_4x4"),
        wall("wall_4x4_concrete", feature="M_Concrete"),
        wall("wall_4x4_concrete_dark", feature="M_ConcreteDark"),
        wall("wall_4x4_cobalt", feature="M_Cobalt"),
        wall("wall_4x4_teal", feature="M_Teal"),
        wall("wall_4x4_orange", feature="M_Orange"),
        wall("wall_door_4x4", door=True),
        door_leaf(),
        ceiling("ceiling_4x4"),
        ceiling("ceiling_4x4_warm", strip="M_StripAcid"),
        stairs(),
        catwalk(),
        rail(),
        column(),
        beam(),
        shaft_wall(),
        rack(),
        pipes(),
        crate(),
        barrel(),
        emplacement(),
        spur(),
        terminal(),
        cover("cover_low", 1.0),
        cover("cover_high", 1.6),
        perimeter_wall(),
        perimeter_footing(),
        fence(),
        fence_arm(),
        fence_walk(),
        fence_ladder(),
        fence_gate(),
        guard_post(),
        cable_trench(),
        road_tile(),
        floodlight_mast(),
        gantry(),
        conveyor(),
        wall_low(),
        wall_low_door(),
        ceiling_low(),
        stairs("stair_flight_3m", steps=12),
        duct(),
        cable_tray(),
        pump_skid(),
        vault_door(),
        containment_cell(),
        lift_cage(),
    ]

    bpy.ops.object.select_all(action='SELECT')
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    export_glb(OUT, True)
    total = 0
    for obj in objs:
        obj.data.calc_loop_triangles()
        tris = len(obj.data.loop_triangles)
        total += tris
        print("   %-22s %5d tris  %4d verts  %d mats" % (obj.name, tris, len(obj.data.vertices),
                                                         len(obj.data.materials)))
    print("exported %s  (%d pieces, %d tris)" % (OUT, len(objs), total))
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print("saved " + BLEND_OUT)


if __name__ == "__main__":
    build()
