import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, ring, lathe, prism, text, bolt, bool_cut
import bpy
from mathutils import Vector, Euler

L.G["_script"] = __file__
L.begin("Airship")

FZ = 1.68          # fuselage axis height
NX, NZ = 3.20, 1.28  # nacelle axis
FSQ = (1.0, 0.70)    # fuselage cross-section squash (X, Z)
NSQ = (1.0, 0.84)


def conform(obj, target, axis='X', offset=0.006):
    m = obj.modifiers.new("Conf", 'SHRINKWRAP')
    m.target = target
    m.wrap_method = 'PROJECT'
    m.use_project_x = axis == 'X'
    m.use_project_y = axis == 'Y'
    m.use_project_z = axis == 'Z'
    m.use_negative_direction = True
    m.use_positive_direction = True
    m.offset = offset
    bpy.context.view_layer.objects.active = obj
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=m.name)
    return obj


# ---------------------------------------------------------------- fuselage
fuse_prof = [(-3.80, 0.04), (-3.55, 0.26), (-3.20, 0.46), (-2.70, 0.66), (-2.00, 0.83),
             (-1.00, 0.92), (0.20, 0.96), (1.40, 0.94), (2.40, 0.86), (3.30, 0.70),
             (4.10, 0.46), (4.60, 0.22), (4.78, 0.04)]
fuse = lathe("Air_Fuse", fuse_prof, M("warmwhite"), segs=64, axis='Y',
             origin=(0, 0, FZ), squash=FSQ)


def fuse_r(y):
    for (y0, r0), (y1, r1) in zip(fuse_prof, fuse_prof[1:]):
        if y0 - 1e-6 <= y <= y1 + 1e-6:
            t = 0.0 if abs(y1 - y0) < 1e-9 else (y - y0) / (y1 - y0)
            return r0 + (r1 - r0) * t
    return fuse_prof[0][1] if y < fuse_prof[0][0] else fuse_prof[-1][1]
# orange belly band + spine stripe
lathe("Air_FuseBand", [(y, fuse_r(y) + 0.006) for y in
                        (-2.30, -2.05, -1.80, -1.55, -1.30, -1.06)],
      M("orange"), segs=64, axis='Y', origin=(0, 0, FZ), squash=FSQ)
box("Air_Spine", (0, 1.2, FZ + 0.66), (0.34, 4.4, 0.08), M("orange"), 0.02)
# panel seams
def fuse_r(y):
    for (y0, r0), (y1, r1) in zip(fuse_prof, fuse_prof[1:]):
        if y0 - 1e-6 <= y <= y1 + 1e-6:
            t = 0.0 if abs(y1 - y0) < 1e-9 else (y - y0) / (y1 - y0)
            return r0 + (r1 - r0) * t
    return fuse_prof[0][1] if y < fuse_prof[0][0] else fuse_prof[-1][1]


# nose detail: intake slot + sensor block + docking collar
box("Air_NoseSlot", (0, -3.62, FZ + 0.10), (0.62, 0.10, 0.16), M("graphite"), 0.012)
box("Air_NoseLip", (0, -3.66, FZ + 0.10), (0.70, 0.06, 0.22), M("gunmetal"), 0.012)
box("Air_NoseSensor", (0, -3.45, FZ - 0.24), (0.30, 0.34, 0.20), M("gunmetal"), 0.014)
cyl("Air_NoseEye", (0, -3.63, FZ - 0.24), 0.075, 0.06, M("glass"), axis='Y', segs=20)
cyl("Air_NoseEyeGlow", (0, -3.66, FZ - 0.24), 0.040, 0.02, M("cyan_glow"), axis='Y', segs=16)

# ---------------------------------------------------------------- canopy
cy0 = -1.55
dome = lathe("Air_Canopy", [(0.0, 0.62), (0.08, 0.61), (0.18, 0.56), (0.29, 0.45),
                            (0.39, 0.30), (0.46, 0.14), (0.49, 0.0)],
             M("glass"), segs=48, axis='Z', origin=(0, cy0, FZ + 0.55), squash=(1.0, 1.42),
             smooth=True)
box("Air_CanopyBase", (0, cy0, FZ + 0.55), (1.24, 1.74, 0.06), M("warmwhite"), 0.02)
o = ring("Air_CanopyRing", (0, cy0, FZ + 0.60), 0.635, 0.575, 0.05, M("warmwhite"), axis='Z', segs=48)
o.scale = (1.0, 1.45, 1.0)
o = ring("Air_CanopySplit", (0, cy0, FZ + 0.80), 0.50, 0.465, 0.035, M("graphite"), axis='Z', segs=48)
o.scale = (1.0, 1.42, 1.0)
box("Air_CanopySpineBar", (0, cy0, FZ + 0.82), (0.05, 1.60, 0.26), M("warmwhite"), 0.008)
# cockpit interior hint
box("Air_CockpitFloor", (0, cy0, FZ + 0.60), (0.90, 1.30, 0.04), M("graphite"), 0.01)
box("Air_CockpitSeat", (0.24, cy0 + 0.10, FZ + 0.72), (0.34, 0.34, 0.26), M("black"), 0.03)
box("Air_CockpitSeatBack", (0.24, cy0 + 0.28, FZ + 0.86), (0.34, 0.09, 0.32), M("black"), 0.03)
box("Air_CockpitHUD", (-0.15, cy0 - 0.26, FZ + 0.76), (0.28, 0.03, 0.20), M("cyan_glow"), 0.004)
box("Air_CockpitHUDb", (0.10, cy0 - 0.30, FZ + 0.74), (0.22, 0.03, 0.16), M("amber_glow"), 0.004)
box("Air_CockpitConsole", (-0.02, cy0 - 0.26, FZ + 0.66), (0.50, 0.12, 0.06), M("gunmetal"), 0.010)

# ---------------------------------------------------------------- nacelles
nac_prof = [(-6.70, 0.06), (-6.50, 0.28), (-6.15, 0.48), (-5.55, 0.66), (-4.75, 0.80),
            (-3.65, 0.89), (-2.30, 0.93), (-0.70, 0.92), (0.70, 0.87), (1.85, 0.77),
            (2.75, 0.59), (3.25, 0.36), (3.42, 0.10)]
def nac_r(y):
    for (y0, r0), (y1, r1) in zip(nac_prof, nac_prof[1:]):
        if y0 - 1e-6 <= y <= y1 + 1e-6:
            t = 0.0 if abs(y1 - y0) < 1e-9 else (y - y0) / (y1 - y0)
            return r0 + (r1 - r0) * t
    return nac_prof[0][1] if y < nac_prof[0][0] else nac_prof[-1][1]


NACS = []
for sx in (-1, 1):
    n = lathe("Air_Nacelle%d" % sx, nac_prof, M("warmwhite"), segs=56, axis='Y',
              origin=(sx * NX, 0, NZ), squash=NSQ)
    NACS.append((sx, n))
    # orange forward section
    front = [(y, r + 0.008) for y, r in nac_prof if y <= -2.55]
    front.append((-2.55, 0.925))
    lathe("Air_NacNose%d" % sx, front, M("orange"), segs=56, axis='Y',
          origin=(sx * NX, 0, NZ), squash=NSQ)
    # transition collar + rear bands
    ring("Air_NacCollar%d" % sx, (sx * NX, -2.55, NZ), 0.945, 0.86, 0.075, M("gunmetal"),
         axis='Y', segs=56).scale = (1.0, 0.84, 1.0)
    # flat deck along the top + chiselled glazed nose
    box("Air_NacDeck%d" % sx, (sx * NX, -1.45, NZ + 0.72), (1.24, 7.80, 0.10),
        M("warmwhite"), 0.020)
    box("Air_NacDeckEdge%d" % sx, (sx * NX, -1.45, NZ + 0.78), (1.16, 7.70, 0.03),
        M("offwhite_dk"), 0.008)
    o = box("Air_NacChisel%d" % sx, (sx * NX, -6.52, NZ + 0.02), (1.34, 0.90, 1.05),
            M("orange"), 0.030)
    o.rotation_euler = (math.radians(7), 0, 0)
    box("Air_NacGlass%d" % sx, (sx * NX, -6.93, NZ + 0.04), (1.02, 0.10, 0.62),
        M("glass"), 0.016)
    box("Air_NacGlassRim%d" % sx, (sx * NX, -6.88, NZ + 0.04), (1.12, 0.08, 0.72),
        M("gunmetal"), 0.014)
    box("Air_NacIntake%d" % sx, (sx * NX, -6.60, NZ - 0.52), (0.86, 0.66, 0.22),
        M("graphite"), 0.014)
    # top fins (swept winglets) + mast
    fin_pts = [(0.55, 0.80), (-0.15, 0.78), (-0.60, 0.86), (-0.20, 1.28), (0.30, 1.16)]
    o = prism("Air_NacWinglet%d" % sx, fin_pts, 0.055, M("orange"), axis='X', bev=0.006)
    o.location = (sx * NX, 0, NZ)
    o.rotation_euler = (0, 0, 0)
    cyl("Air_NacMast%d" % sx, (sx * NX, 0.9, NZ + 0.95), 0.022, 0.55, M("chrome"), axis='Z', segs=10)
    box("Air_NacMastBase%d" % sx, (sx * NX, 0.9, NZ + 0.70), (0.14, 0.22, 0.10), M("gunmetal"), 0.01)
    # ventral strake
    prism("Air_NacStrake%d" % sx, [(-0.9, -0.72), (1.7, -0.70), (1.9, -1.02), (-0.6, -0.96)],
          0.04, M("warmwhite"), axis='X', bev=0.006).location = (sx * NX, 0, NZ)
    # markings: manta on the orange, 22 on the white
    faces = ((('+X' if sx > 0 else '-X'), sx * (NX + 1.02)),
             (('-X' if sx > 0 else '+X'), sx * (NX - 1.02)))
    for face, xs in faces:
        t = text("Air_TxtManta%d%s" % (sx, face[1]), "manta", 0.66,
                 (xs, -4.30, NZ + 0.02), face, M("white"), depth=0.006, space=1.02, bold=0.004)
        conform(t, n, offset=0.012)
    for face, xs in faces:
        t = text("Air_Txt22%d%s" % (sx, face[1]), "22", 0.58,
                 (xs, -1.10, NZ + 0.02), face, M("graphite"), depth=0.005, bold=0.004)
        conform(t, n, offset=0.010)
    # hazard band + vents on each nacelle
    for k, y in enumerate((-2.05, 2.10)):
        rr = nac_r(y) + 0.004
        o = ring("Air_NacBand%d_%d" % (sx, k), (sx * NX, y, NZ), rr, rr - 0.016, 0.070,
                 M("graphite"), axis='Y', segs=56)
        o.scale = (1.0, 1.0, 0.84)

# ---------------------------------------------------------------- wing fairing + tail
for sx in (-1, 1):
    pts = [(0.20, -3.05), (3.20, -2.45), (3.20, 1.95), (0.20, 2.75)]
    pts = [(p[0] * sx, p[1]) for p in pts]
    prism("Air_Wing%d" % sx, pts, 0.34, M("warmwhite"), axis='Z',
          origin=(0, 0, FZ - 0.18), bev=0.026)
    epts = [(p[0], p[1]) for p in [(0.20, -3.05), (3.20, -2.45), (3.20, -2.00), (0.20, -2.60)]]
    epts = [(p[0] * sx, p[1]) for p in epts]
    prism("Air_WingEdge%d" % sx, epts, 0.37, M("orange"), axis='Z',
          origin=(0, 0, FZ - 0.18), bev=0.020)
    # rear fairing joining wing to tail plane
    prism("Air_WingRear%d" % sx, [(p[0] * sx, p[1]) for p in
          [(0.25, 1.95), (3.20, 1.95), (3.05, 3.15), (0.25, 3.45)]],
          0.34, M("warmwhite"), axis='Z', origin=(0, 0, FZ - 0.04), bev=0.024)
# tail plane + aft deck
prism("Air_TailPlane", [(-3.25, 2.55), (3.25, 2.55), (3.45, 4.35), (-3.45, 4.35)],
      0.52, M("orange"), axis='Z', origin=(0, 0, FZ + 0.02), bev=0.030)
prism("Air_TailPlaneTop", [(-2.05, 2.75), (2.05, 2.75), (2.20, 4.20), (-2.20, 4.20)],
      0.14, M("warmwhite"), axis='Z', origin=(0, 0, FZ + 0.24), bev=0.020)
text("Air_TxtTailManta", "manta", 0.40, (0, 3.45, FZ + 0.29), '+Z', M("white"), depth=0.005,
     space=1.02, bold=0.004)
box("Air_AftDeck", (0, 5.10, FZ + 0.16), (3.70, 2.30, 0.72), M("orange"), 0.055)
for i in range(5):
    box("Air_AftRib%d" % i, (-1.45 + i * 0.72, 5.05, FZ + 0.56), (0.16, 1.90, 0.10),
        M("graphite"), 0.016)
box("Air_AftHatch", (0, 5.05, FZ + 0.57), (1.40, 1.20, 0.08), M("gunmetal"), 0.014)
for i in range(3):
    box("Air_AftVent%d" % i, (-1.05 + i * 1.05, 6.20, FZ + 0.10), (0.60, 0.14, 0.44),
        M("graphite"), 0.018)
    box("Air_AftVentGlow%d" % i, (-1.05 + i * 1.05, 6.20, FZ + 0.10), (0.44, 0.05, 0.28),
        M("amber_soft"), 0.008)
box("Air_AftFin", (0, 4.35, FZ + 0.90), (0.16, 1.30, 1.00), M("orange"), 0.030)
box("Air_AftFinTip", (0, 4.75, FZ + 1.36), (0.20, 0.60, 0.16), M("gunmetal"), 0.016)
box("Air_AftRamp", (0, 3.95, FZ - 0.62), (1.90, 1.60, 0.28), M("warmwhite"), 0.030,
    rot=(math.radians(12), 0, 0))

# ---------------------------------------------------------------- engines
for sx, _ in NACS:
    lathe("Air_Nozzle%d" % sx, [(3.30, 0.38), (3.62, 0.44), (3.86, 0.47)],
          M("gunmetal"), segs=40, axis='Y', origin=(sx * NX, 0, NZ))
    ring("Air_NozzleRim%d" % sx, (sx * NX, 3.87, NZ), 0.485, 0.435, 0.05, M("chrome"),
         axis='Y', segs=40)
    cyl("Air_NozzleCore%d" % sx, (sx * NX, 3.80, NZ), 0.40, 0.16, M("amber_glow"), axis='Y', segs=40)
    cyl("Air_NozzleCoreIn%d" % sx, (sx * NX, 3.86, NZ), 0.26, 0.10, M("cyan_glow"), axis='Y', segs=32)
    # pylon from nacelle to tail plane
    prism("Air_Pylon%d" % sx, [(sx * (NX - 0.30), 1.85), (sx * (NX + 0.30), 1.85),
                               (sx * (NX + 0.24), 2.90), (sx * (NX - 0.24), 2.90)],
          1.05, M("warmwhite"), axis='Z', origin=(0, 0, FZ + 0.34), bev=0.030)

# ---------------------------------------------------------------- landing gear
def gear(sx, y, label):
    x = sx * NX
    box("Air_GearBox%s" % label, (x, y, 0.44), (0.34, 0.52, 0.24), M("gunmetal"), 0.018)
    box("Air_GearFairing%s" % label, (x, y, 0.58), (0.46, 0.68, 0.18), M("warmwhite"), 0.022)
    box("Air_GearFairingRib%s" % label, (x, y, 0.50), (0.20, 0.56, 0.10), M("graphite"), 0.010)
    box("Air_GearDoorF%s" % label, (x, y - 0.36, 0.46), (0.40, 0.06, 0.30), M("warmwhite"), 0.012)
    box("Air_GearDoorB%s" % label, (x, y + 0.36, 0.46), (0.40, 0.06, 0.30), M("warmwhite"), 0.012)
    cyl("Air_GearOleo%s" % label, (x, y, 0.34), 0.062, 0.26, M("chrome"), axis='Z', segs=16)
    box("Air_GearFork%s" % label, (x, y, 0.26), (0.18, 0.26, 0.22), M("gunmetal"), 0.012)
    cyl("Air_GearWheel%s" % label, (x, y, 0.30), 0.30, 0.22, M("rubber"), axis='X', segs=28)
    cyl("Air_GearHub%s" % label, (x, y, 0.30), 0.145, 0.232, M("steel"), axis='X', segs=20)
    cyl("Air_GearHubCap%s" % label, (x, y, 0.30), 0.070, 0.245, M("chrome"), axis='X', segs=14)
    box("Air_GearStripe%s" % label, (x, y, 0.31), (0.13, 0.06, 0.12), M("hazard_y"), 0.008)


for sx, _ in NACS:
    gear(sx, -3.55, "%dF" % sx)
    gear(sx, 1.35, "%dB" % sx)

# ---------------------------------------------------------------- open side bay
cut = box("BayCut", (-0.92, 1.85, 1.675), (0.95, 1.62, 0.56), M("graphite"), 0.0)
bool_cut(fuse, cut)
BX0, BX1 = -0.885, -0.02
BY0, BY1 = 1.04, 2.66
BZ0, BZ1 = 1.415, 1.935
midy = (BY0 + BY1) / 2
box("Air_BayFloor", ((BX0 + BX1) / 2, midy, BZ0), (BX1 - BX0, BY1 - BY0, 0.035),
    M("gunmetal"), 0.006)
box("Air_BayCeil", ((BX0 + BX1) / 2, midy, BZ1), (BX1 - BX0, BY1 - BY0, 0.035),
    M("gunmetal"), 0.006)
for i, y in enumerate((BY0 + 0.03, BY1 - 0.03)):
    box("Air_BayWallEnd%d" % i, ((BX0 + BX1) / 2, y, (BZ0 + BZ1) / 2),
        (BX1 - BX0, 0.05, BZ1 - BZ0), M("graphite"), 0.006)
box("Air_BayBack", (BX1, midy, (BZ0 + BZ1) / 2), (0.05, BY1 - BY0, BZ1 - BZ0),
    M("graphite"), 0.006)
for i in range(3):
    y = BY0 + 0.28 + i * 0.52
    box("Air_BayRib%d" % i, ((BX0 + BX1) / 2, y, BZ1 - 0.055), (BX1 - BX0, 0.045, 0.045),
        M("gunmetal"), 0.006)
for i in range(2):
    box("Air_BayLight%d" % i, (-0.44, midy + (i - 0.5) * 0.52, BZ1 - 0.05),
        (0.34, 0.10, 0.022), M("amber_glow"), 0.004)
box("Air_BayBench", (-0.62, midy, BZ0 + 0.17), (0.30, 1.10, 0.07), M("black"), 0.010)
box("Air_BayBenchBack", (-0.76, midy, BZ0 + 0.30), (0.05, 1.10, 0.20), M("black"), 0.010)
box("Air_BayLocker", (-0.70, BY1 - 0.26, BZ0 + 0.22), (0.22, 0.34, 0.34), M("cobalt"), 0.012)
box("Air_BayScreen", (-0.86, BY0 + 0.34, BZ0 + 0.30), (0.03, 0.30, 0.18), M("cyan_glow"), 0.005)
# bay threshold + door swung down and out on its bottom hinge
box("Air_BayThreshold", (-0.90, midy, BZ0 - 0.02), (0.14, BY1 - BY0 + 0.02, 0.05),
    M("steel"), 0.006)
ang = math.radians(-68)
hinge = Vector((-0.875, midy, BZ0 - 0.03))
dlen = (BY1 - BY0) - 0.04
dheight = 0.54
dcenter = hinge + Vector((math.sin(ang) * dheight * 0.5, 0, math.cos(ang) * dheight * 0.5))
door = box("Air_BayDoor", dcenter, (0.045, dlen, dheight), M("warmwhite"), 0.014)
door.rotation_euler = (0, ang, 0)
for i in range(3):
    o = box("Air_BayDoorRib%d" % i, dcenter + Vector((0.030, -dlen * 0.32 + i * dlen * 0.32, 0)),
            (0.016, 0.05, dheight * 0.9), M("offwhite_dk"), 0.005)
    o.rotation_euler = (0, ang, 0)
o = box("Air_BayDoorBand", dcenter + Vector((0.030, 0, 0)), (0.016, dlen, 0.10), M("orange"), 0.005)
o.rotation_euler = (0, ang, 0)
for i in range(3):
    o = box("Air_BayDoorHaz%d" % i, dcenter + Vector((0.034, -dlen * 0.30 + i * dlen * 0.30, -0.14)),
            (0.010, 0.22, 0.09), M("hazard_y"), 0.0)
    o.rotation_euler = (0, ang, 0)
o = box("Air_BayDoorLight", dcenter + Vector((-0.028, 0, -0.18)), (0.016, dlen * 0.86, 0.04),
        M("amber_glow"), 0.0)
o.rotation_euler = (0, ang, 0)

# ---------------------------------------------------------------- greebles & markings
for sx in (-1, 1):
    box("Air_Dock%d" % sx, (sx * 0.92, -2.55, FZ), (0.10, 0.36, 0.36), M("gunmetal"), 0.012)
    cyl("Air_DockRing%d" % sx, (sx * 0.98, -2.55, FZ), 0.16, 0.06, M("steel"), axis='X', segs=20)
    for k in range(3):
        box("Air_Vent%d_%d" % (sx, k), (sx * 0.90, 0.35 + k * 0.36, FZ + 0.30),
            (0.06, 0.26, 0.06), M("graphite"), 0.006)
t = text("Air_TxtFuse", "U.E.S.C.", 0.30, (0.98, 1.95, FZ + 0.18), '+X', M("graphite"),
         depth=0.004, space=1.16, bold=0.003)
conform(t, fuse, offset=0.006)
t = text("Air_TxtFuse22", "22", 0.46, (-0.98, 2.30, FZ + 0.10), '-X', M("graphite"),
         depth=0.004, bold=0.004)
conform(t, fuse, offset=0.006)
t = text("Air_TxtDrop", "DROP SHIP / CLASS 4", 0.11, (-0.98, -1.05, FZ - 0.30), '-X',
         M("graphite"), depth=0.003, space=1.14)
conform(t, fuse, offset=0.006)
box("Air_HazBand", (0, -1.62, FZ - 0.56), (0.44, 0.30, 0.02), M("hazard_y"), 0.0)
for i in range(6):
    box("Air_Ant%d" % i, (0, -2.2 + i * 1.1, FZ + 0.62), (0.035, 0.035, 0.22), M("chrome"), 0.004)

L.marker("BayDoor_Hinge", tuple(hinge), 0.16)
L.marker("Canopy", (0, cy0, FZ + 0.62), 0.20)
L.stats()

# ---------------------------------------------------------------- render
L.setup_render(samples=48, floor_z=0.0, exposure=-0.15)
bay_light = bpy.data.lights.new("BayLight", 'AREA')
bay_light.energy = 900
bay_light.size = 1.4
bay_light.color = (1.0, 0.72, 0.36)
bl = bpy.data.objects.new("BayLight", bay_light)
bl.location = (-0.55, 1.85, 1.95)
bl.rotation_euler = (0, 0, 0)
L.G["env"].objects.link(bl)
L.lights(center=(0, 0, 1.7), scale=7.0)
fig = L.scale_figure(loc=(6.20, -2.20, 0.0))
fig2 = L.scale_figure(loc=(6.60, -0.60, 0.0))
L.camera()
L.shot("airship_3q.png", (13.0, -15.5, 8.2), (0.4, 0.2, 1.9), lens=52, res=(1600, 1000))
L.shot("airship_side.png", (34.0, 0.6, 2.2), (0, 0.6, 2.2), ortho=16.5, res=(1800, 800))
L.shot("airship_top.png", (0.4, 0.2, 26.0), (0.4, 0.2, 0), ortho=16.5, res=(1400, 1100))
L.shot("airship_front.png", (0.0, -24.0, 2.6), (0, 0, 1.9), ortho=11.0, res=(1100, 1000))
L.shot("airship_bay.png", (-4.6, -0.4, 2.6), (-1.5, 1.85, 1.75), lens=46, res=(1300, 1000),
       hide=fig + fig2)
L.shot("airship_gear.png", (-5.4, -6.2, 1.5), (-3.6, -3.4, 0.5), lens=52, res=(1300, 900),
       hide=fig + fig2)
L.sbs(os.path.join(L._root_dir(), "references/airship.jpeg"),
      os.path.join(L.RENDERS, "airship_3q.png"), "airship_ref_sbs.png")
L.save_blend("art/blender/props/airship.blend")
L.export_glb("game/assets/props/airship/airship.glb")
print("AIRSHIP DONE")
