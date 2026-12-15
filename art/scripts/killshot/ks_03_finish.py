# Stage 3: weapon sockets on the hands, export-safe PBR materials, tidy names and collections.
import bpy, math
import numpy as np
from mathutils import Vector, Matrix
RIG = O["Killshot_Rig"]; C = bpy.data.collections
# ---- hand sockets: a weapon's "Grip" empty aligns to these (Godot imports them as BoneAttachment3D children)
# frame: -Y = barrel forward (along the hand), +Z = grip axis toward the index finger, origin under the palm
for side, sx in (("Right", -1), ("Left", 1)):
    b = RIG.data.bones[side + "Hand"]
    d = (b.tail_local - b.head_local); d.z = 0; d.normalize()          # along the hand (±X in T-pose)
    # pistol/rifle frame in the hand: gun +Z (top) points to the index side, gun -Y (muzzle) out of the palm
    yg = -d if side == "Right" else d; zg = Vector((0, -1, 0)); xg = yg.cross(zg)
    # sit the socket so the grip's back strap rests on the palm surface (the palm block is thick)
    loc = b.head_local + d*0.085 + Vector((0, 0, -0.044)) + yg*0.05
    mw = Matrix.Translation(loc) @ Matrix((xg, yg, zg)).transposed().to_4x4()
    name = f"{side}Hand_Grip"
    e = O.get(name) or bpy.data.objects.new(name, None)
    if not e.users_collection: C["Killshot"].objects.link(e)
    e.empty_display_type = 'ARROWS'; e.empty_display_size = 0.05
    e.parent = RIG; e.parent_type = 'BONE'; e.parent_bone = side + "Hand"
    bpy.context.view_layer.update()
    pb_rest = RIG.matrix_world @ b.matrix_local @ Matrix.Translation((0, b.length, 0))
    e.matrix_parent_inverse = Matrix.Identity(4)
    e.matrix_basis = pb_rest.inverted() @ mw
# ---- blue midsection: baked perforation (albedo + normal) so it survives glTF export
def perforation_images(size=256, cells=16):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    c = size/cells; fx = (xx % c)/c - 0.5; fy = (yy % c)/c - 0.5
    r = np.sqrt(fx*fx + fy*fy); hole = np.clip((0.3 - r)/0.06, 0, 1)
    base = np.array(srgb("2f63c8")); dark = np.array(srgb("1a2f6b"))
    alb = base[None, None, :]*(1-hole[..., None]) + dark[None, None, :]*hole[..., None]
    h = -hole; gy, gx = np.gradient(h); s = 2.0
    n = np.dstack((-gx*s, -gy*s, np.ones_like(h))); n /= np.linalg.norm(n, axis=2, keepdims=True)
    def img(name, arr, noncolor=False):
        im = bpy.data.images.get(name) or bpy.data.images.new(name, size, size, alpha=False)
        px = np.ones((size, size, 4), np.float32); px[..., :3] = arr; im.pixels = px.ravel()
        if noncolor: im.colorspace_settings.name = 'Non-Color'
        im.pack(); return im
    # image pixels are linear floats; the albedo image is tagged sRGB, so store sRGB-encoded values
    enc = np.where(alb <= 0.0031308, alb*12.92, 1.055*np.power(alb, 1/2.4) - 0.055)
    return img("KS_Blue_Perforation_Albedo", enc), img("KS_Blue_Perforation_Normal", n*0.5 + 0.5, True)
alb, nrm = perforation_images()
m = M("Blue"); nt = m.node_tree
for n in [n for n in nt.nodes if n.type not in ('BSDF_PRINCIPLED', 'OUTPUT_MATERIAL')]: nt.nodes.remove(n)
b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = 0.55
ta = nt.nodes.new("ShaderNodeTexImage"); ta.image = alb; nt.links.new(ta.outputs["Color"], b.inputs["Base Color"])
tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = nrm
nm = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(tn.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
mb = O["Midsection_Blue"].data
if not mb.uv_layers: mb.uv_layers.new(name="UVMap")
uv = mb.uv_layers.active.data
for p in mb.polygons:
    ax = max(range(3), key=lambda i: abs(p.normal[i]))
    for li in p.loop_indices:
        co = mb.vertices[mb.loops[li].vertex_index].co
        u, v = [(co[1], co[2]), (co[0], co[2]), (co[0], co[1])][ax]
        uv[li].uv = (u*6.0, v*6.0)
# ---- material names in the game idiom
REN = {"Red": "KS_Red", "Charcoal": "KS_Charcoal_Joint", "DarkGray": "KS_DarkGray", "Glove": "KS_Glove", "LightGray": "KS_LightGray",
       "Blue": "KS_Blue_Perforated", "LightBlue": "KS_LightBlue", "Yellow": "KS_Yellow", "White": "KS_Decal_White", "FacePlane": "KS_FacePlane"}
for a, bname in REN.items():
    if bpy.data.materials.get(a): bpy.data.materials[a].name = bname
for mm in list(bpy.data.materials):
    if mm.users == 0: bpy.data.materials.remove(mm)
# crimson tuned toward the reference (deeper, less pink)
r = M("KS_Red").node_tree.nodes["Principled BSDF"]; r.inputs["Base Color"].default_value = (*srgb("b0101f"), 1); r.inputs["Roughness"].default_value = 0.42
for c in list(C):
    if c.name in ("Robot",): c.name = "Killshot"
print("finish ok", [o.name for o in RIG.children if o.type == 'EMPTY'])
