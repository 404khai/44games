# Killshot's rifle (references/rifle1-3.webp: one rifle shown in left/right/top/iso/first-person views).
# Profile measured from the LEFT orthographic view: 1 px = 1.1 mm, origin at the pistol grip.
import bpy, math
exec(compile(open(os.path.realpath(os.path.expanduser("~/.capy/work/ksg")) + "/art/scripts/weapons/wp_lib.py").read(), "wp_lib.py", "exec"), globals())
new_file("Rifle"); O = bpy.data.objects; weapon_materials()
FOAM = speckle_material("Foam_Speckle")
S = 0.0011
def P(px, py): return ((px - 735)*S, (235 - py)*S)
def Y(px): return (px - 735)*S
def Z(py): return (235 - py)*S
G = coll("Rifle"); D = coll("Rifle_Decals", G)
BK, CH, WH, OR, TG = "Polymer_Black", "Polymer_Charcoal", "Accent_White", "Accent_Orange", "Tape_Gray"
def foam(o): o.data.materials[0] = FOAM; uv_box(o, 6.0); return o
# ---- barrel housing with white tension band and gray top rail
side_prism("Barrel_Housing", [P(150, 132), P(662, 132), P(662, 182), P(150, 182)], (-0.024, 0.024), BK, G, 0.0012)
for sx in (1, -1):
    side_prism(f"Tension_Band_{'L' if sx > 0 else 'R'}", [P(118, 136), P(655, 136), P(655, 178), P(118, 178)], (0.024, 0.0262) if sx > 0 else (-0.0262, -0.024), WH, G, 0.0008)
side_prism("Top_Rail", [P(140, 128), P(662, 128), P(662, 134), P(140, 134)], (-0.021, 0.021), TG, G, 0.0006)
# ---- muzzle unit (front block, front sight with blue panel facing the shooter, white top tab)
side_prism("Muzzle_Block", [P(76, 108), P(124, 108), P(124, 214), P(90, 214), P(76, 200)], (-0.031, 0.031), BK, G, 0.0015)
side_prism("Front_Sight", [P(82, 84), P(122, 84), P(122, 110), P(82, 110)], (-0.026, 0.026), BK, G, 0.0012)
side_prism("Front_Sight_Tab", [P(100, 72), P(132, 72), P(132, 85), P(100, 85)], (-0.012, 0.012), WH, G, 0.0006)
side_prism("Muzzle_Latch", [P(96, 212), P(128, 212), P(146, 238), P(132, 244), P(112, 226)], (-0.012, 0.012), BK, G, 0.0008)
side_prism("Muzzle_Latch_Tab", [P(128, 232), P(146, 238), P(140, 250), P(124, 244)], (-0.0125, 0.0125), WH, G, 0.0005)
cyl("Muzzle_Bore", 0.009, 0.004, (0, Y(76) - 0.0015, Z(160)), (90, 0, 0), BK, None, G, 24, 0.0004)
# ---- under-barrel foam block, vertical foregrip
# open truss under the receiver: rails plus diagonals, with visible cut-outs between them
for sx in (1, -1):
    xa, xb = (0.019, 0.022) if sx > 0 else (-0.022, -0.019)
    side_prism("Truss_Rail", [P(404, 176), P(524, 176), P(524, 190), P(404, 190)], (xa, xb), BK, G, 0.0008)
    side_prism("Truss_Rail_Low", [P(414, 226), P(516, 226), P(516, 240), P(414, 240)], (xa, xb), BK, G, 0.0008)
    for k, (a, b) in enumerate(((404, 240), (446, 226), (488, 240))):
        o = side_prism("Truss_Strut", [P(a, 190), P(a+8, 190), P(b+8, 226), P(b, 226)], (xa, xb), BK, G, 0.0006)
        o.name = f"Truss_Strut_{sx}_{k}"
    side_prism("Truss_End", [P(398, 176), P(410, 176), P(410, 240), P(398, 240)], (xa, xb), BK, G, 0.0008)
    side_prism("Truss_End_R", [P(512, 176), P(524, 176), P(524, 240), P(512, 240)], (xa, xb), BK, G, 0.0008)
# handguard vents: dark slots along the barrel housing sides
for sx in (1, -1):
    xa, xb = (0.024, 0.0252) if sx > 0 else (-0.0252, -0.024)
    for k in range(6):
        yy = 392 + k*22
        side_prism("Vent", [P(yy, 140), P(yy+12, 140), P(yy+12, 176), P(yy, 176)], (xa, xb), "Polymer_Black", G, 0.0004)
side_prism("Foregrip", [P(532, 182), P(600, 182), P(604, 290), P(586, 300), P(548, 300), P(540, 230)], (-0.018, 0.018), BK, G, 0.0018)
side_prism("Foregrip_Latch", [P(560, 286), P(590, 280), P(612, 318), P(598, 328)], (-0.0125, 0.0125), BK, G, 0.0008)
side_prism("Foregrip_Latch_Tab", [P(598, 312), P(612, 318), P(606, 332), P(592, 326)], (-0.013, 0.013), WH, G, 0.0005)
# ---- receiver, orange checker block, scope
side_prism("Receiver", [P(650, 120), P(800, 120), P(800, 192), P(650, 192)], (-0.03, 0.03), BK, G, 0.0015)
side_prism("Receiver_Top", [P(650, 95), P(742, 95), P(742, 132), P(650, 132)], (-0.0315, 0.0315), OR, G, 0.0012)
side_prism("Receiver_Rear_Top", [P(740, 98), P(800, 98), P(800, 140), P(740, 140)], (-0.03, 0.03), BK, G, 0.0012)
side_prism("Receiver_Plate", [P(657, 132), P(728, 132), P(728, 182), P(657, 182)], (0.03, 0.0318), WH, G, 0.0006)
# ---- the optic: a cage with a screen you can see the world through, raised to its own sight line.
# The sight camera seats the eye on the rear->front marker axis, so that axis has to be the screen's
# and the front sight's white tab has to sit under it: at the modelled height the tab was 7.7 mm above
# the screen's centre, an opaque block across the reticle. OPTIC_RISE lifts the whole optic on a
# stretched mount until the tab reads ~25 px below the middle at the aim field. The screen is a
# window, not a panel over a solid box: the body is four bars around the glass. `wp_sights.py`
# applies exactly these numbers to a built file, so a rebuild and the shipped asset agree.
OPTIC_RISE = 0.030
def RZ(py): return py - OPTIC_RISE/0.0011          # a screen-pixel row, lifted with the optic
side_prism("Scope_Mount", [P(590, RZ(83.6)), P(642, RZ(83.6)), P(642, 132), P(590, 132)], (-0.016, 0.016), BK, G, 0.0008)
for _n, _pts, _x in (("Scope_Wall_L", [P(582, RZ(18.7)), P(648, RZ(18.7)), P(648, RZ(84.7)), P(582, RZ(84.7))], (-0.024, -0.020)),
                     ("Scope_Wall_R", [P(582, RZ(18.7)), P(648, RZ(18.7)), P(648, RZ(84.7)), P(582, RZ(84.7))], (0.020, 0.024)),
                     ("Scope_Rail_B", [P(582, RZ(76.7)), P(648, RZ(76.7)), P(648, RZ(84.7)), P(582, RZ(84.7))], (-0.020, 0.020)),
                     ("Scope_Rail_T", [P(582, RZ(18.7)), P(648, RZ(18.7)), P(648, RZ(26.7)), P(582, RZ(26.7))], (-0.020, 0.020))):
    side_prism(_n, _pts, _x, BK, G, 0.0010)
side_prism("Scope_Screen", [P(646, RZ(26.7)), P(651, RZ(26.7)), P(651, RZ(76.7)), P(646, RZ(76.7))], (-0.02, 0.02), "Glass_Screen", G, 0.0004)
# ---- magazine: side-mounted "R05 K26" box on the right of the receiver (separate for reload)
mag = wbox("Magazine", (-0.07, -0.031), (Y(560), Y(650)), (Z(190), Z(118)), "Tape_Gray", G, 0.002)
O["Magazine"].data.materials[0] = M("Polymer_LightGray")
wbox("Mag_Well", (-0.034, -0.03), (Y(568), Y(642)), (Z(180), Z(128)), BK, G, 0.0008)
# ---- stock: top strut, lower strut, latches, foam butt pad
side_prism("Stock_Top_Strut", [P(798, 128), P(942, 140), P(942, 176), P(798, 176)], (-0.018, 0.018), BK, G, 0.0012)
side_prism("Stock_Top_Tape", [P(800, 124), P(940, 136), P(940, 141), P(800, 129)], (-0.015, 0.015), TG, G, 0.0005)
side_prism("Stock_Lower_Strut", [P(748, 262), P(792, 262), P(942, 206), P(942, 250), P(792, 308), P(748, 308)], (-0.016, 0.016), BK, G, 0.0012)
side_prism("Stock_Lower_Tape", [P(792, 258), P(942, 202), P(942, 208), P(792, 264)], (-0.013, 0.013), TG, G, 0.0005)
for i, (a, b) in enumerate(((860, 140), (812, 268))):
    side_prism(f"Stock_Latch_{i}", [P(a, b), P(a+22, b-6), P(a+50, b-48), P(a+38, b-54), P(a+14, b-22)], (-0.0195, 0.0195), BK, G, 0.0008)
    side_prism(f"Stock_Latch_Tab_{i}", [P(a+36, b-40), P(a+50, b-48), P(a+44, b-58), P(a+30, b-50)], (-0.02, 0.02), WH, G, 0.0005)
foam(side_prism("Butt_Pad", [P(938, 128), P(994, 128), P(994, 282), P(938, 282)], (-0.03, 0.03), CH, G, 0.004))
# ---- pistol grip, trigger, white bottom bar
side_prism("Pistol_Grip", [P(700, 188), P(748, 188), P(792, 268), P(778, 286), P(752, 286), P(716, 214)], (-0.017, 0.017), BK, G, 0.003, seg=3)
side_prism("Trigger", [P(668, 192), P(678, 192), P(682, 232), P(672, 232)], (-0.004, 0.004), WH, G, 0.0006)
side_prism("Trigger_Bar", [P(648, 204), P(696, 204), P(696, 211), P(648, 211)], (-0.004, 0.004), WH, G, 0.0004)
side_prism("Bottom_Bar", [P(596, 268), P(750, 268), P(750, 304), P(608, 304)], (-0.015, 0.015), WH, G, 0.0015)
# ---- markings
for sx, face in ((1, "+X"), (-1, "-X")):
    x = 0.0262*sx; d = 1 if sx > 0 else -1   # reading direction along +Y on the left, -Y on the right
    ring_rounded(f"Dec_Racetrack_{face}", face, (x, Y(415), Z(157)), 0.385, 0.03, 0.0088, "Decal_Orange", D)
    chevrons(f"Dec_Chev_Front_{face}", face, (x, Y(204), Z(157)), 0.032, 2, 0.0095, 0.013, -d, "Decal_Orange", D)
    chevrons(f"Dec_Chev_Rear_{face}", face, (x, Y(614), Z(157)), 0.032, 2, 0.0095, 0.013, d, "Decal_Orange", D)
    for k, yy in enumerate((Y(150), Y(692))):
        xx = x if k == 0 else (0.0318 if sx > 0 else -0.0300)
        text_decal(f"Dec_DOC_{face}_{k}", "DOC", face, (xx, yy, Z(150)), 0.016, col=D, fnt=FONT_DINA)
        text_decal(f"Dec_Spec1_{face}_{k}", "TENSION SPEC BAND", face, (xx, yy, Z(163)), 0.0042, col=D, fnt=FONT_DINA)
        text_decal(f"Dec_Spec2_{face}_{k}", "GH-C13K-ET982-550", face, (xx, yy, Z(170)), 0.0042, col=D, fnt=FONT_DINA)
text_decal("Dec_TNSN_1", "TNSN SPEC", "+Z", (0, Y(300), Z(128)+0.0004), 0.022, m="Decal_Black", col=D, fnt=FONT_DINA)
text_decal("Dec_TNSN_2", "TNSN SPEC", "+Z", (0, Y(560), Z(128)+0.0004), 0.022, m="Decal_Black", col=D, fnt=FONT_DINA)
text_decal("Dec_TNSN_3", "TNSN", "+Z", (0, Y(870), Z(134)), 0.016, m="Decal_Black", col=D, fnt=FONT_DINA, rot=-4)
stroke_mesh("Dec_Rail_Lines", [(-0.12, 0, -0.07, 0), (0.07, 0.006, 0.12, 0.006), (-0.025, -0.006, 0.025, -0.006), (0.0, -0.012, 0.0, 0.012)], 0.0012, "+Z", (0, Y(430), Z(128)+0.0004), "Decal_Black", D)
text_decal("Dec_DAA_Top", "D:AA", "+Z", (0, Y(696), Z(95)+0.0004), 0.034, m="Decal_Black", col=D, fnt=FONT_DINA, rot=90)
text_decal("Dec_DAA_Under", "*D:AA", "+X", (0.022, Y(462), Z(203)), 0.016, m="Decal_Gray", col=D, fnt=FONT_DINA)
text_decal("Dec_S", "S*", "+X", (0.024, Y(548), Z(122)), 0.012, m="Decal_Gray", col=D, fnt=FONT_DINA)
ring_mesh("Dec_Scope_Ring", 0.0085, 0.0035, "+X", (0.024, Y(615), Z(RZ(62))), "Decal_White", D)
flat_decal("Dec_Scope_Pixels", [(0.0, 0.0, 0.006, 0.006), (0.006, -0.006, 0.012, 0.0), (0.0, -0.012, 0.006, -0.006), (0.012, -0.012, 0.018, -0.006)], "+X", (0.024, Y(600), Z(RZ(86))), "Decal_Gray", D)
text_decal("Dec_R05", "R05\nK26", "-X", (-0.07, Y(605), Z(154)), 0.018, m="Decal_Black", col=D, fnt=FONT_DINA, rot=90)
# receiver orange checker (darker orange squares)
rects = [(i*0.006, j*0.006, i*0.006+0.006, j*0.006+0.006) for i in range(16) for j in range(6) if (i+j) % 2]
for face, x in (("+X", 0.0315), ("-X", -0.0315)):
    flat_decal(f"Dec_Checker_{face}", [(u-0.05, v-0.019, u2-0.05, v2-0.019) for (u, v, u2, v2) in rects], face, (x, Y(696), Z(114)), "Decal_Black", D, t=0.0002)
for o in [o for o in D.objects if o.name.startswith("Dec_Checker")]:
    o.data.materials[0] = pbr("Decal_DarkOrange", "c23410", 0.5)
# blue sight panel (rear face of the front sight) with white starburst grid
disc = flat_decal("Dec_Blue_Panel", [(-0.022, -0.012, 0.022, 0.012)], "+Y", (0, Y(122), Z(97)), "Emitter_Blue", D)
stroke_mesh("Dec_Blue_Grid", [(-0.018, 0, 0.018, 0), (0, -0.01, 0, 0.01), (-0.012, -0.009, 0.012, 0.009), (-0.012, 0.009, 0.012, -0.009)], 0.0013, "+Y", (0, Y(122), Z(97)), "Decal_White", D, lift=0.0008)
# rear pixel "face" panel and code on the receiver's rear face (seen by the shooter)
flat_decal("Dec_Rear_White", [(-0.029, -0.02, 0.029, 0.02)], "+Y", (0, Y(800), Z(119)), "Decal_White", D)
pix = [(-4, 1), (-3, 0), (-4, -1), (-2, 1), (-2, -1), (3, 1), (2, 0), (3, -1), (1, 1), (1, -1), (-1, 0), (0, 0)]
flat_decal("Dec_Rear_Pixels", [(i*0.0055-0.00275, j*0.0055-0.00275, i*0.0055+0.00275, j*0.0055+0.00275) for i, j in pix], "+Y", (0, Y(800), Z(117)), "Decal_Black", D, lift=0.0008)
text_decal("Dec_R9K", "R9K-*3", "+Y", (0.012, Y(800), Z(102)), 0.0045, m="Decal_Black", col=D, fnt=FONT_DINA, lift=0.0008)
flat_decal("Dec_IIII", [(i*0.004, -0.004, i*0.004+0.0022, 0.004) for i in range(6)], "+X", (0.015, Y(620), Z(286)), "Decal_Black", D)
# No crosshair decal on the cover: the aiming mark is the optic's own lit reticle, built below.
# ---- assemble
body = join("Rifle_Body", [o for o in G.objects if o.type == 'MESH' and not o.name.startswith("Magazine")])
decs = join("Rifle_Decals", [o for o in D.objects if o.type == 'MESH']); decs.parent = body
magj = join("Rifle_Magazine", [O["Magazine"]]); magj.parent = body
uv_box(body, 6.0)
# The reticle: a cross, a ticked range bar and corner chevrons, lit, on the glass — the reference's
# aiming marks in the weapon's own graphic language. Its object origin is the aiming point itself,
# because that is the pixel the suite projects to check the sight picture.
_ret_z = Z(RZ(79))
_ret_y = Y(651)
_ret_w = 0.0009
pbr("Reticle_Emit", "e8f2fa", 0.35, 0.0, 0.0, "bfe9ff", 3.0)
_ret_segs = [(-0.0090, 0.0, 0.0090, 0.0), (0.0, 0.0060, 0.0, -0.0028)]
_ret_segs += [(-0.0120, -0.0085, 0.0120, -0.0085),
              (-0.0120, -0.0085, -0.0120, -0.0053), (-0.0060, -0.0085, -0.0060, -0.0063),
              (0.0120, -0.0085, 0.0120, -0.0053), (0.0060, -0.0085, 0.0060, -0.0063),
              (0.0032, -0.0093, 0.0058, -0.0093), (0.0032, -0.0077, 0.0058, -0.0077),
              (0.0032, -0.0093, 0.0032, -0.0077), (0.0058, -0.0093, 0.0058, -0.0077)]
for _sx in (-1, 1):
    for _sz in (-1, 1):
        _px, _pz = 0.0158*_sx, 0.0234*_sz
        _ret_segs += [(_px, _pz, _px, _pz - 0.0042*_sz), (_px, _pz, _px - 0.0042*_sx, _pz)]
_ret = stroke_mesh("Optic_Reticle", _ret_segs, _ret_w, "+Y", (0, _ret_y, _ret_z), "Reticle_Emit", D, lift=0.0007)
_ret_at = Vector((0.0, _ret_y + 0.0007, _ret_z))
_ret.data.transform(Matrix.Translation(-_ret_at))
_ret.parent = body
_ret.location = _ret_at
def marker(name, loc, rot=(0, 0, 0), kind='ARROWS', size=0.04):
    e = bpy.data.objects.new(name, None); G.objects.link(e); e.empty_display_type = kind; e.empty_display_size = size
    e.location = loc; e.rotation_euler = tuple(math.radians(a) for a in rot); e.parent = body; return e
marker("Grip", (0, Y(742), Z(236)), (-28, 0, 0))
marker("Grip_Support", (0, Y(628), Z(238)), (-4, 0, 0))
marker("Muzzle", (0, Y(76) - 0.004, Z(160)), (90, 0, 0), 'SINGLE_ARROW')
marker("Magazine_Socket", (-0.05, Y(605), Z(154)), size=0.02)
marker("Stock_Shoulder", (0, Y(994), Z(205)), size=0.03)
for o in G.all_objects:
    if o.type == 'MESH':
        for p in o.data.polygons: p.use_smooth = True
print("rifle ok", len(body.data.polygons) + len(decs.data.polygons), "faces; length", round(body.dimensions.y, 3))
