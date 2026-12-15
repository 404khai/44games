# Killshot's pistol ("Blank Slate" reference, references/pistol.jpeg), built at real scale.
# Profile measured from the reference side view: 1 px = 0.75 mm, origin at the grip centre.
import bpy, math
from mathutils import Vector, Matrix
exec(compile(open(os.path.realpath(os.path.expanduser("~/.capy/work/ksg")) + "/art/scripts/weapons/wp_lib.py").read(), "wp_lib.py", "exec"), globals())
new_file("Pistol"); O = bpy.data.objects; weapon_materials()
S = 0.00075
def P(px, py): return ((px - 535)*S, (270 - py)*S)
def Y(px): return (px - 535)*S
def Z(py): return (270 - py)*S
G = coll("Pistol"); D = coll("Pistol_Decals", G)
LG, CH, BK = "Polymer_LightGray", "Polymer_Charcoal", "Polymer_Black"
# ---- body
side_prism("Front_Block", [P(215, 245), P(440, 245), P(440, 490), P(262, 490), P(215, 445)], (-0.042, 0.042), LG, G, 0.0015)
side_prism("Front_Block_Panel", [P(330, 255), P(438, 255), P(438, 488), P(330, 488)], (0.042, 0.0445), LG, G, 0.0008)
side_prism("Frame_Plate", [P(436, 240), P(462, 240), P(462, 410), P(436, 410)], (-0.022, 0.022), LG, G, 0.0012)
side_prism("Upper_Housing", [P(228, 135), P(442, 135), P(442, 250), P(228, 250)], (-0.028, 0.028), LG, G, 0.0012)
side_prism("Ejection_Cover", [P(322, 147), P(434, 147), P(434, 248), P(322, 248)], (0.028, 0.034), LG, G, 0.0012)
side_prism("Ejection_Cover_Edge", [P(316, 147), P(323, 147), P(323, 248), P(316, 248)], (0.028, 0.0335), "Accent_Orange", G, 0.0006)
side_prism("Top_Shroud", [P(230, 60), P(244, 45), P(398, 45), P(398, 132), P(230, 132)], (-0.025, 0.025), CH, G, 0.0015)
side_prism("Rear_Frame", [P(436, 102), P(560, 102), P(582, 128), P(582, 150), P(560, 168), P(556, 200), P(436, 200)], (-0.022, 0.022), LG, G, 0.0012)
side_prism("Rear_Sight", [P(482, 92), P(540, 92), P(540, 104), P(482, 104)], (-0.016, 0.016), BK, G, 0.0008)
side_prism("Rear_Sight_Post", [P(552, 96), P(574, 96), P(574, 112), P(552, 112)], (-0.012, 0.012), BK, G, 0.0006)
side_prism("Tang_Stripe", [P(560, 150), P(582, 150), P(582, 162), P(560, 162)], (-0.0225, 0.0225), BK, G, 0.0004)
side_prism("Frame_Seam", [P(434, 102), P(438, 102), P(438, 410), P(434, 410)], (-0.023, 0.023), BK, G, 0.0003)
side_prism("Grip", [P(492, 198), P(556, 198), P(584, 332), P(578, 342), P(516, 342), P(510, 330)], (-0.0175, 0.0175), LG, G, 0.003, seg=3)
side_prism("Trigger_Guard_Back", [P(492, 198), P(500, 198), P(500, 262), P(492, 262)], (-0.012, 0.012), BK, G, 0.0006)
side_prism("Trigger_Housing", [P(458, 200), P(494, 200), P(494, 262), P(458, 262)], (-0.016, 0.016), BK, G, 0.0006)
side_prism("Trigger", [P(462, 206), P(476, 206), P(482, 236), P(480, 262), P(468, 262), P(470, 236)], (-0.0045, 0.0045), "Accent_Green", G, 0.0008)
side_prism("Trigger_Safety", [P(480, 214), P(490, 214), P(490, 250), P(480, 250)], (-0.006, 0.006), "Accent_Orange", G, 0.0006)
side_prism("Muzzle", [P(214, 186), P(332, 186), P(332, 248), P(228, 248), P(214, 234)], (-0.03, 0.038), BK, G, 0.0012)
side_prism("Muzzle_Notch", [P(204, 200), P(216, 200), P(216, 224), P(204, 224)], (-0.012, 0.012), BK, G, 0.0006)
cyl("Muzzle_Bore", 0.0055, 0.004, (0, Y(204)-0.0018, Z(212)), (90, 0, 0), "Metal_Black", None, G, 24, 0.0003)
O["Muzzle_Bore"].data.materials[0] = M("Polymer_Black")
# orange button (rounded) on the left side
side_prism("Mag_Release", [P(502, 167), P(530, 167), P(534, 175), P(530, 184), P(502, 184), P(498, 175)], (0.022, 0.0245), "Accent_Orange", G, 0.0012)
# ---- magazine: slides out of the grip base (separate object for the reload animation)
mag = side_prism("Magazine", [P(514, 300), P(574, 300), P(584, 342), P(518, 352), P(512, 344)], (-0.0145, 0.0145), CH, G, 0.0012)
side_prism("Magazine_Base", [P(510, 342), P(586, 336), P(588, 350), P(514, 358)], (-0.0175, 0.0175), BK, G, 0.0012)
# ---- markings (left side = +X; mirrored essentials on the right)
x = 0.028
text_decal("Dec_ATD", "ATD://443", "+X", (x, Y(372), Z(140)+0.0002), 0.0085, col=D, fnt=FONT_MONO)
stroke_mesh("Dec_Crosses_Top", [(-0.007, 0, 0.007, 0), (0, -0.007, 0, 0.007), (0.06, 0, 0.074, 0), (0.067, -0.007, 0.067, 0.007)], 0.0007, "+X", (x, Y(300), Z(140)), col=D)
ring_mesh("Dec_Port_Ring", 0.0045, 0.0007, "+X", (0.034, Y(352), Z(196)), col=D)
stroke_mesh("Dec_Port_Ring_X", [(-0.0045, 0, 0.0045, 0), (0, -0.0045, 0, 0.0045)], 0.0006, "+X", (0.034, Y(352), Z(196)), col=D)
flat_decal("Dec_Port_Bar", [(-0.0, -0.0013, 0.044, 0.0013)], "+X", (0.034, Y(372), Z(196)), col=D)
stroke_mesh("Dec_Asterisk", [(math.cos(a)*-0.0075, math.sin(a)*-0.0075, math.cos(a)*0.0075, math.sin(a)*0.0075) for a in [i*math.pi/4 for i in range(4)]], 0.0011, "+X", (0.022, Y(463), Z(167)), col=D)
text_decal("Dec_dS", "\u2202S", "+X", (0.022, Y(497), Z(122)), 0.009, col=D, fnt=FONT_DINA)
flat_decal("Dec_Rear_Bar", [(-0.0, -0.0008, 0.04, 0.0008)], "+X", (0.022, Y(520), Z(140)), col=D)
# lower block: squares + cross on the front face, ext ring, 2C crosshair, diagonal stripes on the panel
for i, py in enumerate((285, 415)):
    flat_decal(f"Dec_Sq_{i}", line_rects([(-0.007, -0.007), (0.007, -0.007), (0.007, 0.007), (-0.007, 0.007), (-0.007, -0.007)], 0.0012) + [(-0.004, -0.004, 0.004, 0.004)], "-Y", (0.02, Y(215), Z(py)), col=D)
stroke_mesh("Dec_Front_Cross", [(-0.012, 0, 0.012, 0), (0, -0.014, 0, 0.014)], 0.0009, "-Y", (0.02, Y(215), Z(350)), col=D)
text_decal("Dec_ext", "ext.", "+X", (0.042, Y(258), Z(306)), 0.0085, col=D, fnt=FONT_DINA)
ring_mesh("Dec_ext_Ring", 0.0045, 0.0008, "+X", (0.042, Y(286), Z(306)), col=D)
flat_decal("Dec_ext_Line", [(0, -0.0004, 0.022, 0.0004)], "+X", (0.042, Y(292), Z(306)), col=D)
flat_decal("Dec_Panel_Black", [(0, 0, 0.0115, 0.034)], "+X", (0.0445, Y(331), Z(330)), col=D)
stripes = []
for k in range(16):
    v = -0.088 + k*0.0118
    stripes.append((-0.0365, v, 0.0365, v + 0.0365*0.62))
o = stroke_mesh("Dec_Stripes", stripes, 0.0042, "+X", (0.0445, Y(392), Z(372)), col=D)
# clip the stripes to the panel rectangle
for a, b, val in (("Y", 0, Y(347)), ("Y", 1, Y(436)), ("Z", 0, Z(486)), ("Z", 1, Z(258))):
    bmx = bmesh.new(); bmx.from_mesh(o.data)
    no = Vector((0, 1, 0)) if a == "Y" else Vector((0, 0, 1))
    if b == 0: no = -no
    co = Vector((0, val, 0)) if a == "Y" else Vector((0, 0, val))
    bmesh.ops.bisect_plane(bmx, geom=bmx.verts[:]+bmx.edges[:]+bmx.faces[:], plane_co=co, plane_no=no, clear_outer=True)
    bmesh.ops.contextual_create(bmx, geom=[e for e in bmx.edges if e.is_boundary])
    bmx.to_mesh(o.data); bmx.free()
text_decal("Dec_2C", "2C", "+X", (0.0445, Y(343), Z(462)), 0.009, col=D, fnt=FONT_DINA)
stroke_mesh("Dec_2C_Cross", [(-0.009, 0, 0.009, 0), (0, -0.009, 0, 0.009)], 0.0007, "+X", (0.0445, Y(352), Z(474)), col=D)
# frame plate: rings, STNO / R8E / waves, tiny vertical serial
for i, py in enumerate((248, 335)):
    ring_mesh(f"Dec_Plate_Ring_{i}", 0.0042, 0.0007, "+X", (0.022, Y(447), Z(py)), col=D)
flat_decal("Dec_Plate_Box", line_rects([(0.0, 0.0), (0.012, 0.0)], 0.0006) + line_rects([(0.0, -0.022), (0.042, -0.022)], 0.0006) + line_rects([(0.012, 0.0), (0.012, -0.042)], 0.0006), "+X", (0.022, Y(440), Z(372)), col=D)
text_decal("Dec_STNO", "STNO", "+X", (0.022, Y(468), Z(364)), 0.0065, col=D, fnt=FONT_MONO)
text_decal("Dec_R8E", "R8E", "+X", (0.022, Y(447), Z(380)), 0.008, col=D, fnt=FONT_MONO)
text_decal("Dec_Waves", "\u2248\u2248", "+X", (0.022, Y(446), Z(398)), 0.009, col=D, fnt=FONT_MONO)
text_decal("Dec_Serial", "USI II R30E I I NOWA1", "+X", (0.022, Y(458), Z(300)), 0.0042, col=D, fnt=FONT_MONO, rot=90)
# grip checker gradient (pixel dots denser toward the bottom-back)
rects = []
for i in range(9):
    for j in range(12):
        if (i + j) % 2: continue
        u = -0.01 + i*0.0033; v = -0.045 + j*0.0033
        if u > 0.004 - 0.6*(v+0.045) and u < 0.02: rects.append((u, v, u+0.0026, v+0.0026))
g = flat_decal("Dec_Grip_Checker", rects, "+X", (0.0175, Y(546), Z(288)), m="Decal_Gray", col=D, rot=12)
# top shroud pixel gradient (lighter squares on the front)
px = [(0, 0), (1, 1), (0, 2), (1, 3), (2, 2), (0, 4), (1, 5), (2, 4)]
flat_decal("Dec_Shroud_Pixels", [(-0.024 + i*0.0065, 0.0 - j*0.0065, -0.024 + i*0.0065 + 0.0065, -j*0.0065 + 0.0065) for i, j in px], "-Y", (0.0, Y(230), Z(70)), m="Decal_Gray", col=D)
flat_decal("Dec_Shroud_Pixels_L", [(0 + i*0.0065, -0.008 - j*0.0065, 0.0065 + i*0.0065, -0.0015 - j*0.0065) for i, j in [(0, 0), (1, 1), (0, 2), (1, 3), (0, 4)]], "+X", (0.025, Y(236), Z(72)), m="Decal_Gray", col=D)
flat_decal("Dec_Housing_Checker", [(-0.026, -0.003, -0.019, 0.004), (-0.012, -0.003, -0.005, 0.004), (-0.019, -0.01, -0.012, -0.003), (-0.019, 0.004, -0.012, 0.011)], "-Y", (0.0, Y(228), Z(170)), m="Decal_Black", col=D)
# ---- joins: one mesh per material group keeps the asset light; magazine stays separate
body = [o for o in G.objects if o.type == 'MESH' and not o.name.startswith("Magazine")]
pist = join("Pistol_Body", body)
decs = join("Pistol_Decals", [o for o in D.objects if o.type == 'MESH'])
decs.parent = pist
magj = join("Pistol_Magazine", [O["Magazine"], O["Magazine_Base"]]); magj.parent = pist
# ---- markers
grip = bpy.data.objects.new("Grip", None); G.objects.link(grip); grip.empty_display_size = 0.03; grip.empty_display_type = 'ARROWS'
grip.location = (0, Y(540), Z(268)); grip.rotation_euler = (math.radians(-12), 0, 0); grip.parent = pist
mz = bpy.data.objects.new("Muzzle", None); G.objects.link(mz); mz.empty_display_size = 0.03; mz.empty_display_type = 'SINGLE_ARROW'
mz.location = (0, Y(204) - 0.004, Z(212)); mz.rotation_euler = (math.radians(90), 0, 0); mz.parent = pist
ms = bpy.data.objects.new("Magazine_Socket", None); G.objects.link(ms); ms.empty_display_size = 0.02
ms.location = (0, Y(548), Z(326)); ms.parent = pist
for o in G.all_objects:
    if o.type == 'MESH':
        for p in o.data.polygons: p.use_smooth = True
print("pistol ok", [o.name for o in G.all_objects], len(pist.data.polygons) + len(decs.data.polygons) + len(magj.data.polygons), "faces")
