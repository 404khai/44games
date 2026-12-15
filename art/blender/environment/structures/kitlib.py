"""kitlib — shared authoring library for the DROP structure kits.

Four modular kits are built from this library (CAPY-20): the oil platform, the abandoned brutalist
towers, the Wardens' facility towers and the free-span futuristic structures. Everything it makes
follows docs/style-guide.md: real scale in metres, two to four materials per piece, flat colour
blocks that change at a seam, crisp 1-2 cm chamfers, function labels as texture quads from
`art/scripts/environment/make_structure_decals.py`, and emissive strips as their own materials so
Godot can drive them.

Conventions every kit keeps, because the Godot `StructureKit`/`StructureBuilder` pair depends on
them:

* Z up in Blender, exported +Y up (glTF). A piece's origin sits at the bottom of the piece and is
  centred on its module footprint, so the level builder places it by its floor point.
* A piece named `door_leaf_*` is a leaf hinged at its own origin, extending along +X, thickness in
  Y. The builder parents it to a node called `Door_Pivot`, so rotating that node about Y swings it.
* A piece named `light_*` is a luminaire (a body plus an emissive diffuser). It is instanced as its
  own node so lighting can be driven, and gets a light at `LampPivot`.
* A piece named `reader_*` is a powered panel (clearance reader, status lamp, terminal face).
* A piece named `beacon_*` is a signal light on the skyline.
* Every other piece is static and is merged per material by the builder.

    blender -b --factory-startup -P art/blender/environment/structures/build_oil_platform_kit.py
"""

import math
import os
from contextlib import contextmanager

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
DECAL_DIR = os.path.join(ROOT, "game", "assets", "environment", "structures", "decals")

BEVEL = 0.02
DYNAMIC_PREFIXES = ("door_leaf", "light_", "reader_", "beacon_")


def srgb(hex_string: str) -> tuple:
    """Palette hex (sRGB, the way the style guide writes it) to linear RGBA for Blender."""
    h = hex_string.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], 1.0)


class Kit:
    """A palette, a decal library and the pieces that belong to one structure kit."""

    def __init__(self, name: str, palette: dict, emissive: dict = None):
        self.name = name
        self.palette = palette
        self.emissive = emissive or {}
        self.pieces = []
        self._mats = {}
        self._decals = {}
        self.collection = bpy.context.scene.collection

    # --- materials ---------------------------------------------------------------------------

    def mat(self, name: str):
        existing = self._mats.get(name)
        if existing:
            return existing
        if name not in self.palette:
            raise KeyError("kit %s has no palette entry %s" % (self.name, name))
        colour, rough, metal = self.palette[name]
        m = bpy.data.materials.get("M_%s_%s" % (self.name, name))
        if m is None:
            m = bpy.data.materials.new("M_%s_%s" % (self.name, name))
            m.use_nodes = True
            bsdf = m.node_tree.nodes["Principled BSDF"]
            rgba = srgb(colour) if isinstance(colour, str) else colour
            bsdf.inputs["Base Color"].default_value = rgba
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
            m.diffuse_color = rgba
            if name in self.emissive:
                bsdf.inputs["Emission Color"].default_value = rgba
                bsdf.inputs["Emission Strength"].default_value = self.emissive[name]
        self._mats[name] = m
        return m

    def decal(self, image: str, strength: float = 1.4, tint: str = None):
        """An alpha decal material: the PNG's own colours, lightly emissive so it reads in fog."""
        key = (image, strength, tint)
        if key in self._decals:
            return self._decals[key]
        path = os.path.join(DECAL_DIR, image)
        img = bpy.data.images.get(image)
        if img is None and os.path.exists(path):
            img = bpy.data.images.load(path, check_existing=True)
        if img is None:
            raise FileNotFoundError(path)
        m = bpy.data.materials.new("D_%s_%s" % (self.name, os.path.splitext(image)[0]))
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = 0.45
        bsdf.inputs["Metallic"].default_value = 0.0
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.location = (-520, 260)
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        if tint:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[6].default_value = srgb(tint)
            nt.links.new(tex.outputs["Color"], mix.inputs[7])
            source = mix.outputs[2]
        else:
            source = tex.outputs["Color"]
        nt.links.new(source, bsdf.inputs["Base Color"])
        nt.links.new(source, bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = strength
        for attr, value in (("blend_method", "CLIP"), ("shadow_method", "CLIP")):
            if hasattr(m, attr):
                try:
                    setattr(m, attr, value)
                except (TypeError, AttributeError):
                    pass
        self._decals[key] = m
        return m

    # --- pieces ------------------------------------------------------------------------------

    def piece(self, name: str) -> "Piece":
        p = Piece(name, self)
        self.pieces.append(p)
        return p

    def find(self, name: str):
        return next((p for p in self.pieces if p.name == name), None)

    # --- output ------------------------------------------------------------------------------

    def build(self) -> list:
        objs = []
        total = 0
        for p in self.pieces:
            if p.faces == 0:
                print("   %-28s (empty)" % p.name)
                continue
            obj = p.object()
            obj.data.calc_loop_triangles()
            tris = len(obj.data.loop_triangles)
            total += tris
            objs.append(obj)
            print("   %-28s %5d tris  %4d verts  %d mats" % (p.name, tris, len(obj.data.vertices),
                                                             len(obj.data.materials)))
        print("%s: %d pieces, %d tris" % (self.name, len(objs), total))
        return objs

    def export(self, glb_path: str, blend_path: str) -> None:
        os.makedirs(os.path.dirname(glb_path), exist_ok=True)
        bpy.ops.object.select_all(action="SELECT")
        export_glb(glb_path)
        if blend_path:
            os.makedirs(os.path.dirname(blend_path), exist_ok=True)
            bpy.ops.wm.save_as_mainfile(filepath=blend_path)
            print("saved " + blend_path)
        print("exported %s" % glb_path)


class Piece:
    """One kit module: primitives accumulated into a single bmesh with per-face materials."""

    def __init__(self, name: str, kit: Kit):
        self.name = name
        self.kit = kit
        self.materials = []
        self.bm = bmesh.new()
        self.faces = 0
        self._xform = Matrix.Identity(4)
        self._uv = self.bm.loops.layers.uv.verify()

    # --- plumbing ----------------------------------------------------------------------------

    def _resolve(self, material):
        return self.kit.mat(material) if isinstance(material, str) else material

    def _slot(self, material) -> int:
        if material not in self.materials:
            self.materials.append(material)
        return self.materials.index(material)

    def _place(self, verts, loc, rot, material):
        m = Euler(rot, "XYZ").to_matrix()
        origin = Vector(loc)
        slot = self._slot(self._resolve(material))
        for v in verts:
            v.co = self._xform @ (m @ v.co + origin)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = slot
        self.faces += len(faces)
        return faces

    def _bevel(self, verts, offset):
        if offset <= 0:
            return
        own = set(verts)
        edges = {e for v in verts for e in v.link_edges if e.other_vert(v) in own}
        bmesh.ops.bevel(self.bm, geom=list(verts) + list(edges), offset=offset, segments=1,
                        affect="EDGES", profile=0.5, clamp_overlap=True)

    @contextmanager
    def local(self, loc=(0, 0, 0), rot=(0, 0, 0)):
        """Draw a composite in a local frame, so helpers can be reused at any angle."""
        previous = self._xform
        self._xform = previous @ (Matrix.Translation(Vector(loc))
                                  @ Euler(rot, "XYZ").to_matrix().to_4x4())
        try:
            yield self
        finally:
            self._xform = previous

    # --- primitives --------------------------------------------------------------------------

    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), material="M_Base", bevel=BEVEL):
        ret = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = ret["verts"]
        for v in verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        self._place(verts, loc, rot, material)
        self._bevel(verts, bevel)
        return self

    def cyl(self, radius, depth, loc=(0, 0, 0), rot=(0, 0, 0), segments=12,
            material="M_Base", radius_top=None):
        ret = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segments,
                                    radius1=radius, radius2=radius if radius_top is None else radius_top,
                                    depth=depth)
        self._place(ret["verts"], loc, rot, material)
        return self

    def bar(self, a, b, thickness, material="M_Base", square=False, segments=8):
        """A straight member between two points: pipes, rails, cables, truss chords."""
        a, b = Vector(a), Vector(b)
        delta = b - a
        length = delta.length
        if length < 1e-5:
            return self
        mid = (a + b) * 0.5
        rot = Vector((0, 0, 1)).rotation_difference(delta.normalized()).to_euler()
        if square:
            self.box((thickness, thickness, length), loc=mid, rot=rot, material=material,
                     bevel=thickness * 0.15)
        else:
            self.cyl(thickness * 0.5, length, loc=mid, rot=rot, segments=segments,
                     material=material)
        return self

    def quad(self, w, h, loc=(0, 0, 0), rot=(0, 0, 0), material=None, flip=False, mirror=False):
        """A decal quad in the local XZ plane facing +Y, with UVs covering the whole image."""
        m = Euler(rot, "XYZ").to_matrix()
        corners = [(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, 0, h), (-w / 2, 0, h)]
        verts = [self.bm.verts.new(self._xform @ (m @ Vector(c) + Vector(loc))) for c in corners]
        order = [0, 1, 2, 3] if not flip else [0, 3, 2, 1]
        face = self.bm.faces.new([verts[i] for i in order])
        face.material_index = self._slot(self._resolve(material))
        uvs = {0: (0.0, 0.0), 1: (1.0, 0.0), 2: (1.0, 1.0), 3: (0.0, 1.0)}
        if mirror:
            uvs = {k: (1.0 - u, v) for k, (u, v) in uvs.items()}
        for loop in face.loops:
            loop[self._uv].uv = uvs[verts.index(loop.vert)]
        self.faces += 1
        return self

    def band(self, width, height, z, material, thickness=0.2, proud=0.04):
        """A bold accent band across a module: one slab standing proud of both faces.

        Distance graphics, not a decal: a painted colour block survives fog and a 30 m read where
        a small stencil turns to mush.
        """
        self.box((width, thickness + proud * 2, height), loc=(0, 0, z + height / 2),
                 material=material, bevel=0.005)
        return self

    def mark(self, w, h, centre, material, thickness=0.06, lift=0.008):
        """A lettered decal on both faces of a slab: reads correctly from either side.

        Wall and door modules are placed on all four sides of a room, so a one-sided decal is
        mirrored from two of them. `centre` is (x, y_mid, z_bottom) and `thickness` the slab's
        depth; the two quads face out of each face with opposite U so both read.
        """
        x, y, z = centre
        self.quad(w, h, loc=(x, y - thickness / 2 - lift, z), material=material)
        self.quad(w, h, loc=(x, y + thickness / 2 + lift, z), rot=(0, math.pi, 0),
                  mirror=True, material=material)
        return self

    # --- composites --------------------------------------------------------------------------

    def rail(self, length, loc=(0, 0, 0), rot=(0, 0, 0), height=1.1, material="M_Base",
             post_material=None, spacing=2.0, toe=True):
        """A handrail run along local +X: top rail, mid rail, posts and a toe board."""
        post_material = post_material or material
        with self.local(loc, rot):
            posts = max(2, int(round(length / spacing)) + 1)
            for i in range(posts):
                x = -length / 2 + length * i / (posts - 1)
                self.box((0.075, 0.075, height), loc=(x, 0, height / 2), material=post_material,
                         bevel=0.008)
            self.box((length, 0.07, 0.07), loc=(0, 0, height), material=material, bevel=0.008)
            self.box((length, 0.055, 0.055), loc=(0, 0, height * 0.52), material=material,
                     bevel=0.006)
            if toe:
                self.box((length, 0.012, 0.14), loc=(0, 0, 0.09), material=post_material,
                         bevel=0.004)
        return self

    def ladder(self, height, loc=(0, 0, 0), rot=(0, 0, 0), width=0.55, cage=False,
               material="M_Base", rung_material=None):
        """A vertical ladder rising along local +Z, rungs on the -Y face, optional safety cage."""
        rung_material = rung_material or material
        with self.local(loc, rot):
            for sx in (-1, 1):
                self.box((0.06, 0.06, height + 0.9), loc=(sx * width / 2, 0, (height + 0.9) / 2),
                         material=material, bevel=0.008)
            count = max(2, int(height / 0.3))
            for i in range(count):
                z = 0.3 + i * (height / count)
                self.bar((-width / 2, 0, z), (width / 2, 0, z), 0.034, material=rung_material)
            if cage:
                hoops = max(3, int(height / 0.85))
                for i in range(hoops):
                    z = 1.4 + i * 0.85
                    if z > height + 0.6:
                        break
                    pts = []
                    for k in range(9):
                        a = -math.pi * 0.5 + math.pi * k / 8
                        pts.append((math.sin(a) * 0.44, -math.cos(a) * 0.44, z))
                    for k in range(8):
                        self.bar(pts[k], pts[k + 1], 0.028, material=material)
                    for sx in (-1, 1):
                        self.bar((sx * 0.44, 0, z), (sx * 0.44, 0, max(0.4, z - 0.85)), 0.028,
                                 material=material)
        return self

    def stairs(self, width, rise, run, steps, loc=(0, 0, 0), rot=(0, 0, 0), material="M_Base",
               stringer_material=None):
        """A straight flight rising along local +Y from the piece origin."""
        stringer_material = stringer_material or material
        with self.local(loc, rot):
            for i in range(steps):
                z = rise * (i + 1)
                self.box((width, run, 0.06), loc=(0, run * (i + 0.5), z - 0.03),
                         material=material, bevel=0.008)
                self.box((width, 0.05, rise * 0.62), loc=(0, run * (i + 0.5), z - 0.03 - rise * 0.31),
                         material=stringer_material, bevel=0.006)
            total_run = run * steps
            for sx in (-1, 1):
                self.bar((sx * width / 2, 0, 0), (sx * width / 2, total_run, rise * steps), 0.16,
                         material=stringer_material, square=True)
        return self

    def grating(self, w, d, thickness=0.06, loc=(0, 0, 0), material="M_Base",
                frame_material=None, bars=8):
        """Walkable grating: a frame, cross bars and a lip so it reads at distance."""
        frame_material = frame_material or material
        with self.local(loc, (0, 0, 0)):
            self.box((w, d, thickness), loc=(0, 0, -thickness / 2 - 0.02), material=frame_material,
                     bevel=0.006)
            for i in range(bars):
                x = -w / 2 + w * (i + 0.5) / bars
                self.box((0.03, d - 0.04, 0.05), loc=(x, 0, 0.012), material=material, bevel=0.004)
            for sy in (-1, 1):
                self.box((w, 0.05, 0.05), loc=(0, sy * (d / 2 - 0.03), 0.012), material=material,
                         bevel=0.004)
        return self

    def pipe(self, a, b, radius, material="M_Base", flange_material=None, flanges=2, segments=12):
        """A pipe between two points with slip-on flanges."""
        flange_material = flange_material or material
        self.bar(a, b, radius * 2, material=material, segments=segments)
        a, b = Vector(a), Vector(b)
        for i in range(flanges):
            t = (i + 0.6) / (flanges + 0.2)
            c = a.lerp(b, t)
            rot = Vector((0, 0, 1)).rotation_difference((b - a).normalized()).to_euler()
            self.cyl(radius * 1.3, 0.09, loc=c, rot=rot, segments=segments,
                     material=flange_material)
        return self

    # --- output ------------------------------------------------------------------------------

    def object(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.materials:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(self.name, mesh)
        self.kit.collection.objects.link(obj)
        return obj


# --- scene and export ------------------------------------------------------------------------

def clear_scene() -> None:
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def export_glb(filepath: str) -> None:
    """glTF export that works both from `blender -b` and from a live session with a window."""
    kwargs = dict(filepath=filepath, export_format="GLB", use_selection=True,
                  export_apply=True, export_yup=True, export_materials="EXPORT",
                  export_image_format="AUTO")
    windows = bpy.context.window_manager.windows
    if windows:
        win = windows[0]
        screen = win.screen
        area = next((a for a in screen.areas if a.type == "VIEW_3D"), screen.areas[0])
        ctx = dict(window=win, screen=screen, area=area, region=area.regions[-1],
                   scene=bpy.context.scene, view_layer=bpy.context.view_layer,
                   collection=bpy.context.scene.collection)
        objs = [o for o in bpy.context.scene.objects if o.select_get()]
        if objs:
            ctx.update(object=objs[0], active_object=objs[0], selected_objects=objs,
                       selected_editable_objects=objs)
        with bpy.context.temp_override(**ctx):
            bpy.ops.export_scene.gltf(**kwargs)
    else:
        bpy.ops.export_scene.gltf(**kwargs)


def run(kit: Kit, glb_path: str, blend_path: str) -> None:
    # Only clear objects here: the kit's materials already exist and purging zero-user materials
    # would invalidate every piece's material slots.
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    kit.build()
    kit.export(glb_path, blend_path)
