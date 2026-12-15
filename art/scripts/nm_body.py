"""NEUROMANCER body: modelled to references/neuromancer.jpeg.

Read off the sheet: a heavy, continuous UESC armour silhouette — wide trapezoid
chest, narrow waist, thick thighs, small boxy helmet with a red glyph face plate,
lime faction pack on the back (C-1/C-4, hazard chevrons, U/E/S/C crosses), pale
sage glyph plates, grey boots, and the deck cradle on the left forearm.

Construction: every region is a closed lofted shell so the body never breaks into
floating plates; shells overlap 2-3 cm across joints (hips/spine/chest, thigh/knee/
calf) so a bend stays sealed. Plate detail lives as shallow insets and prints that
sit exactly on the shell faces they belong to.

Rigid 100 % binding, one bone per part, shared SkeletonProfileHumanoid skeleton
plus Deck_Dock / Deck_Deploy / Tablet_Holster.
"""
import math
import bpy
from mathutils import Vector, Matrix

import nm_lib as NM
from nm_lib import box, cyl, ball, loft, loft_pts, mk, R, Vector  # noqa: F401

J = NM.JOINTS
S = 1.0
SH_Z = 1.545
R_UPARM, R_ELBOW, R_WRIST = 0.086, 0.070, 0.056

# shell half-widths (X), half-depths (Y) keyed by height
TORSO = [
    (0.920, 0.132, 0.098),
    (0.960, 0.156, 0.110),
    (1.010, 0.162, 0.114),
    (1.070, 0.146, 0.104),
    (1.100, 0.140, 0.100),
    (1.160, 0.134, 0.096),
    (1.240, 0.146, 0.100),
    (1.310, 0.158, 0.108),
    (1.400, 0.172, 0.114),
    (1.470, 0.186, 0.118),
    (1.530, 0.196, 0.120),
    (1.575, 0.188, 0.114),
    (1.612, 0.150, 0.100),
]


def torso_w(z):
    for (z0, w0, d0), (z1, w1, d1) in zip(TORSO, TORSO[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return w0 + (w1 - w0) * t, d0 + (d1 - d0) * t
    return TORSO[-1][1], TORSO[-1][2]


class Body:
    def __init__(self):
        self.objs = []

    def add(self, o):
        self.objs.append(o)
        return o

    def box(self, name, mat, bone, center, size, rot=(0, 0, 0), bevel=0.004, taper=(1, 1),
            shift=(0, 0), seg=2):
        return self.add(box(name, mat, bone, Vector(center) * S,
                            tuple(x * S for x in size), rot, bevel * S, taper, shift, seg))

    def cyl(self, name, mat, bone, r, h, center, rot=(0, 0, 0), seg=20, bevel=0.0015, r2=None):
        return self.add(cyl(name, mat, bone, r * S, h * S, Vector(center) * S, rot, seg,
                            bevel * S, r2))

    def ball(self, name, mat, bone, r, center, scale=(1, 1, 1), seg=18):
        return self.add(ball(name, mat, bone, r * S, Vector(center) * S, scale, seg))

    def loft(self, name, mat, bone, stations, axis='Z', bevel=0.004, ch=0.28, seg=2):
        st = []
        for s in stations:
            s = list(s) + [0, 0]
            st.append(tuple(x * S for x in s[:5]))
        return self.add(loft(name, mat, bone, st, axis, bevel * S, ch, seg))

    def seg(self, name, mat, bone, p0, p1, r0, r1=None, ch=0.34, bevel=0.003, seg=2):
        a, b = Vector(p0) * S, Vector(p1) * S
        r1 = r0 if r1 is None else r1
        ax = (b - a).normalized()
        up = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((0, 1, 0))
        u = up.cross(ax).normalized()
        v = ax.cross(u).normalized()
        secs = [(tuple(a), 2 * r0 * S, 2 * r0 * S, u, v),
                (tuple(b), 2 * r1 * S, 2 * r1 * S, u, v)]
        return self.add(loft_pts(name, mat, bone, secs, bevel * S, seg, True, True, ch))

    def decal(self, name, bone, rect, center, size, facing='front', tilt=0.0, off=0.0022):
        return self.add(NM.print_quad(name, bone, rect, Vector(center) * S,
                                      (size[0] * S, size[1] * S), facing, tilt, off * S))


def shell(name, mat, bone, b, z0, z1, scale=1.0, grow=0.0, bone_of=None):
    """Closed shell between two heights, following the torso profile."""
    st = []
    for z in (z0, (z0 + z1) / 2, z1):
        w, d = torso_w(z)
        st.append((z, 2 * (w * scale + grow), 2 * (d * scale + grow)))
    return b.loft(name, mat, bone, st, ch=0.26)


# ------------------------------------------------------------------- head ----
def head(b):
    b.loft("NM_Helm", "NM_Plate", "Head", [
        (1.688, 0.170, 0.180, 0.0, 0.010),
        (1.706, 0.188, 0.200, 0.0, 0.004),
        (1.762, 0.198, 0.214, 0.0, 0.000),
        (1.832, 0.198, 0.212, 0.0, 0.000),
        (1.898, 0.190, 0.204, 0.0, 0.004),
        (1.938, 0.166, 0.182, 0.0, 0.012),
    ], ch=0.20)
    # jaw skirt: the helmet sits down over the collar, so no neck shows
    b.loft("NM_HelmSkirt", "NM_PlateD", "Head", [
        (1.618, 0.150, 0.158, 0.0, 0.014),
        (1.660, 0.176, 0.186, 0.0, 0.010),
        (1.700, 0.188, 0.200, 0.0, 0.006)], ch=0.26)
    # khaki crown cap with the N/G stencil, and the same stencil on the front
    b.box("NM_Crown", "NM_Khaki", "Head", (0.0, 0.012, 1.940), (0.170, 0.172, 0.028),
          rot=(R(2), 0, 0), taper=(0.94, 0.94))
    b.decal("NM_Crown_Print", "Head", "crown", (0.0, 0.012, 1.9555), (0.132, 0.120), 'up')
    b.box("NM_CrownFront", "NM_Khaki", "Head", (0.0, -0.086, 1.916), (0.156, 0.026, 0.052),
          rot=(R(-6), 0, 0), taper=(0.96, 1.0), bevel=0.003)
    b.decal("NM_CrownFront_Print", "Head", "crown", (0.0, -0.0995, 1.916), (0.140, 0.046),
            'front', tilt=-6)
    b.decal("NM_CrownSide_Print", "Head", "k1s", (-0.100, 0.010, 1.898), (0.040, 0.040),
            'right')
    # face: slim black recess nearly filling the head front
    b.box("NM_FaceFrame", "NM_PlateD", "Head", (0.0, -0.100, 1.800), (0.170, 0.026, 0.136),
          bevel=0.003)
    b.box("NM_FacePlate", "NM_Ink", "Head", (0.0, -0.110, 1.800), (0.162, 0.020, 0.130),
          bevel=0.002)
    b.add(NM.print_quad("NM_FaceGlyph", "Head", "face", (0.0, -0.1215, 1.800),
                        (0.158, 0.126), 'front', off=0.001, mat="NM_Face"))
    b.box("NM_Brow", "NM_Plate", "Head", (0.0, -0.098, 1.876), (0.176, 0.030, 0.020),
          rot=(R(-12), 0, 0))
    b.box("NM_Chin", "NM_PlateD", "Head", (0.0, -0.094, 1.714), (0.146, 0.030, 0.026),
          rot=(R(14), 0, 0))
    for sgn, side in ((1, "Left"), (-1, "Right")):
        b.box("NM_HelmSide_%s" % side, "NM_PlateL", "Head", (sgn * 0.098, 0.006, 1.812),
              (0.022, 0.150, 0.104), taper=(1.0, 0.94))
        b.cyl("NM_LensHouse_%s" % side, "NM_PlateD", "Head", 0.026, 0.014,
              (sgn * 0.104, -0.050, 1.778), rot=(0, R(90), 0), seg=16)
        b.cyl("NM_Lens_%s" % side, "NM_Ink", "Head", 0.019, 0.012,
              (sgn * 0.110, -0.050, 1.778), rot=(0, R(90), 0), seg=16)
        b.ball("NM_LensGlass_%s" % side, "NM_GreenGlow", "Head", 0.008,
               (sgn * 0.113, -0.050, 1.778), scale=(0.30, 1, 1))
    b.decal("NM_Helm_UEST", "Head", "uest", (0.102, 0.006, 1.816), (0.062, 0.030), 'left')
    b.decal("NM_Helm_K1S", "Head", "k1s", (-0.102, 0.006, 1.816), (0.062, 0.030), 'right')
    # rear block + antennae: plain machined rods on square collars, no tip beads
    b.box("NM_Occiput", "NM_PlateD", "Head", (0.0, 0.100, 1.812), (0.150, 0.040, 0.150),
          taper=(0.92, 1.0))
    for sgn, side in ((1, "Left"), (-1, "Right")):
        a0 = Vector((sgn * 0.068, 0.098, 1.906))
        tip = a0 + Vector((sgn * 0.026, 0.050, 0.170))
        b.box("NM_AntCollar_%s" % side, "NM_Frame", "Head", (sgn * 0.068, 0.098, 1.904),
              (0.018, 0.018, 0.026), bevel=0.002)
        b.seg("NM_Ant_%s" % side, "NM_Frame", "Head", a0, tip, 0.0060, 0.0050)
    # neck: short, thick, buried in the collar and the jaw skirt
    b.loft("NM_Neck", "NM_MeshD", "Neck", [
        (1.560, 0.116, 0.108), (1.610, 0.098, 0.094), (1.672, 0.090, 0.088)], ch=0.32)


# ------------------------------------------------------------------ torso ----
def torso(b):
    # ---- hips -------------------------------------------------------------
    shell("NM_Hips", "NM_Plate", "Hips", b, 0.922, 1.096, scale=1.0, grow=0.004)
    b.box("NM_Belt", "NM_PlateD", "Hips", (0.0, 0.0, 1.046), (0.300, 0.232, 0.036),
          taper=(0.98, 0.98), bevel=0.005)
    b.box("NM_BeltBuckle", "NM_Sage", "Hips", (0.0, -0.108, 1.044), (0.062, 0.020, 0.028),
          bevel=0.003)
    b.decal("NM_Dplate", "Hips", "dplate", (0.0, -0.096, 0.972), (0.070, 0.070), 'front')
    for sgn, side in ((1, "Left"), (-1, "Right")):
        # hip guard plates hug the shell, angled out
        b.box("NM_HipGuard_%s" % side, "NM_PlateD", "Hips", (sgn * 0.188, -0.014, 0.988),
              (0.066, 0.146, 0.148), rot=(0, R(16 * sgn), 0), taper=(0.86, 0.88), bevel=0.004)
        b.box("NM_Pouch_%s" % side, "NM_PlateL", "Hips", (sgn * 0.176, -0.086, 0.952),
              (0.044, 0.048, 0.066), rot=(0, 0, R(-8 * sgn)), taper=(0.9, 1.0), bevel=0.004)
        b.decal("NM_HipPlus_%s" % side, "Hips", "plus", (sgn * 0.238, -0.016, 0.992),
                (0.030, 0.030), 'left' if sgn > 0 else 'right')
    b.decal("NM_Hip_Chev", "Hips", "chev", (0.0, 0.100, 0.978), (0.108, 0.044), 'back')

    # ---- waist ------------------------------------------------------------
    shell("NM_Waist", "NM_MeshD", "Spine", b, 1.078, 1.254, scale=0.97, grow=0.006)
    b.box("NM_WaistPlate", "NM_Plate", "Spine", (0.0, -0.086, 1.166), (0.200, 0.040, 0.146),
          taper=(0.94, 0.96), bevel=0.004)
    b.box("NM_WaistD", "NM_Sage", "Spine", (-0.044, -0.104, 1.158), (0.044, 0.012, 0.048),
          bevel=0.002)
    b.decal("NM_Waist_D", "Spine", "dplate", (-0.044, -0.111, 1.158), (0.040, 0.044), 'front')
    b.decal("NM_Waist_Plus", "Spine", "plus", (0.052, -0.108, 1.158), (0.030, 0.030), 'front')
    for sgn, side in ((1, "Left"), (-1, "Right")):
        b.box("NM_WaistSide_%s" % side, "NM_PlateD", "Spine", (sgn * 0.126, 0.000, 1.164),
              (0.026, 0.132, 0.140), taper=(1.0, 0.94), bevel=0.0035)
    b.cyl("NM_Port", "NM_Gold", "Spine", 0.017, 0.018, (0.122, 0.046, 1.196),
          rot=(0, R(90), 0), seg=14)
    # hazard chevron band at the lower back
    b.box("NM_BackBand", "NM_PlateD", "Spine", (0.0, 0.096, 1.126), (0.208, 0.022, 0.052),
          bevel=0.003)
    b.decal("NM_BackChev", "Spine", "hazard", (0.0, 0.110, 1.126), (0.196, 0.046), 'back')

    # ---- R-S band + rib cage ---------------------------------------------
    shell("NM_RibCage", "NM_Plate", "Chest", b, 1.244, 1.442, scale=1.0, grow=0.002)
    b.box("NM_RSBand", "NM_PlateL", "Chest", (0.0, -0.100, 1.316), (0.330, 0.022, 0.076),
          taper=(0.98, 1.0), bevel=0.004)
    b.decal("NM_RS_Print", "Chest", "rs", (0.0, -0.113, 1.316), (0.300, 0.068), 'front')
    for sgn, side in ((1, "Left"), (-1, "Right")):
        b.box("NM_ChestCorner_%s" % side, "NM_PlateD", "Chest", (sgn * 0.152, -0.038, 1.396),
              (0.038, 0.104, 0.078), rot=(0, R(6 * sgn), 0), taper=(0.9, 0.96), bevel=0.0035)
    b.decal("NM_RS_QR", "Chest", "qr_two", (-0.166, 0.046, 1.352), (0.080, 0.080), 'right')
    b.decal("NM_RS_Lens", "Chest", "lens", (0.166, 0.046, 1.352), (0.080, 0.080), 'left')

    # ---- chest shell (UpperChest) ---------------------------------------
    shell("NM_Chest", "NM_Plate", "UpperChest", b, 1.428, 1.612, scale=1.0, grow=0.006)
    # collar shelf and neck well
    b.box("NM_Collar", "NM_PlateL", "UpperChest", (0.0, -0.048, 1.596), (0.300, 0.150, 0.036),
          rot=(R(-6), 0, 0), taper=(0.9, 0.92), bevel=0.004)
    b.box("NM_NeckWell", "NM_Ink", "UpperChest", (0.0, 0.010, 1.586), (0.130, 0.110, 0.046),
          taper=(0.9, 1.0), bevel=0.003)
    # chest centre: the sheet's pale glyph plate, flush on the shell
    b.box("NM_ChestGlyph_Centre", "NM_Sage", "UpperChest", (0.0, -0.100, 1.518),
          (0.086, 0.016, 0.112), bevel=0.003)
    b.decal("NM_ChestGlyph_Print", "UpperChest", "tplate", (0.0, -0.109, 1.518),
            (0.080, 0.102), 'front')
    # ribbed vent beside it, sunk into the plate
    for i in range(4):
        b.box("NM_ChestRib%d" % i, "NM_Ink", "UpperChest",
              (0.080 + i * 0.009, -0.1105, 1.518), (0.005, 0.010, 0.100), bevel=0.0008)
    # ESC + S on the chest's lower band
    b.decal("NM_Chest_ESC", "UpperChest", "esc", (0.0, -0.1135, 1.452), (0.150, 0.038),
            'front')
    for sgn, side in ((1, "Left"), (-1, "Right")):
        b.box("NM_PecPlate_%s" % side, "NM_Sage", "UpperChest", (sgn * 0.152, -0.090, 1.498),
              (0.056, 0.012, 0.046), rot=(0, R(9 * sgn), 0), bevel=0.002)
        b.decal("NM_PecPlate_Print_%s" % side, "UpperChest", "plus",
                (sgn * 0.152, -0.097, 1.498), (0.040, 0.036), 'front')
        b.box("NM_ChestVent_%s" % side, "NM_PlateD", "UpperChest", (sgn * 0.180, 0.040, 1.512),
              (0.030, 0.100, 0.116), taper=(0.9, 0.94), bevel=0.0035)
        b.decal("NM_ChestVent_Print_%s" % side, "UpperChest", "vent",
                (sgn * 0.196, 0.040, 1.512), (0.048, 0.084), 'left' if sgn > 0 else 'right')
    b.decal("NM_PecSlash", "UpperChest", "slash", (-0.128, -0.1155, 1.480), (0.044, 0.040),
            'front')
    b.decal("NM_PecPlus", "UpperChest", "plus", (0.128, -0.1155, 1.480), (0.040, 0.040), 'front')

    # ---- lime faction pack: three tiers, quadrants, hazard band, lens -----
    b.box("NM_Pack", "NM_Lime", "UpperChest", (0.0, 0.168, 1.570), (0.360, 0.112, 0.140),
          taper=(0.96, 0.98), bevel=0.005)
    b.box("NM_PackLower", "NM_Lime", "UpperChest", (0.0, 0.162, 1.466), (0.318, 0.098, 0.104),
          taper=(0.93, 0.96), bevel=0.004)
    b.box("NM_PackTop", "NM_Lime", "UpperChest", (0.0, 0.164, 1.658), (0.300, 0.098, 0.040),
          taper=(0.92, 0.94), bevel=0.004)
    # U/E/S/C quadrants across the whole upper panel
    b.decal("NM_PackCross", "UpperChest", "lime_cross", (0.0, 0.2255, 1.556), (0.310, 0.098),
            'back')
    # C-1 / C-4 with chg. / Div. along the top tier
    for sgn, side in ((1, "Left"), (-1, "Right")):
        b.decal("NM_Pack_C_%s" % side, "UpperChest", "c1" if sgn > 0 else "c4",
                (sgn * 0.108, 0.2255, 1.622), (0.100, 0.044), 'back')
    # full-width hazard band and the chevron block on the lower tier
    b.box("NM_PackHazBar", "NM_Ink", "UpperChest", (0.0, 0.196, 1.466), (0.296, 0.016, 0.062),
          bevel=0.002)
    b.decal("NM_PackHaz", "UpperChest", "hazard", (0.0, 0.2055, 1.466), (0.288, 0.056), 'back')
    b.box("NM_PackChevBand", "NM_Ink", "UpperChest", (0.0, 0.206, 1.548), (0.132, 0.012, 0.048),
          bevel=0.002)
    b.decal("NM_PackChev", "UpperChest", "chev", (0.0, 0.2145, 1.548), (0.126, 0.042), 'back')
    b.box("NM_PackLatch", "NM_Frame", "UpperChest", (0.0, 0.196, 1.630), (0.054, 0.032, 0.036),
          bevel=0.003)
    b.cyl("NM_PackLens", "NM_Orange", "UpperChest", 0.019, 0.012, (0.0, 0.224, 1.520),
          rot=(R(90), 0, 0), seg=16)
    b.cyl("NM_PackLensRim", "NM_Frame", "UpperChest", 0.026, 0.010, (0.0, 0.218, 1.520),
          rot=(R(90), 0, 0), seg=18)
    b.box("NM_PackWedge", "NM_PlateD", "UpperChest", (0.0, 0.132, 1.418), (0.250, 0.080, 0.048),
          taper=(0.9, 1.0), bevel=0.004)
    # ribbed cable bundles: pack underside -> over each shoulder -> upper arm
    for sgn, side in ((1, "Left"), (-1, "Right")):
        run = [((sgn * 0.156, 0.216, 1.556), (sgn * 0.212, 0.150, 1.576)),
               ((sgn * 0.212, 0.150, 1.576), (sgn * 0.252, 0.078, 1.566)),
               ((sgn * 0.252, 0.078, 1.566), (sgn * 0.330, 0.042, 1.554))]
        for k, (p0, p1) in enumerate(run):
            b.seg("NM_PackCable_%s%d" % (side, k), "NM_RedCable", "UpperChest",
                  p0, p1, 0.016, 0.016, seg=2)
        b.box("NM_PackGuide_%s" % side, "NM_Frame", side + "UpperArm",
              (sgn * 0.268, 0.048, 1.550), (0.030, 0.070, 0.026), bevel=0.003)
    # cable spool on the pack's right flank: drum, stacked windings, axle
    b.cyl("NM_SpoolDrum", "NM_Deck_Shell", "UpperChest", 0.038, 0.078, (0.196, 0.156, 1.516),
          rot=(0, R(90), 0), seg=20)
    for i in range(6):
        b.cyl("NM_SpoolCoil%d" % i, "NM_RedCable" if i % 2 else "NM_GreyD", "UpperChest",
              0.050, 0.0065, (0.168 + i * 0.012, 0.156, 1.516), rot=(0, R(90), 0), seg=20,
              bevel=0.0008)
    b.cyl("NM_SpoolAxle", "NM_Metal", "UpperChest", 0.010, 0.096, (0.196, 0.156, 1.516),
          rot=(0, R(90), 0), seg=12)
    b.cyl("NM_SpoolFlange", "NM_Frame", "UpperChest", 0.044, 0.008, (0.236, 0.156, 1.516),
          rot=(0, R(90), 0), seg=18)


# ------------------------------------------------------------------- arms ----
def arms(b):
    for sgn, side in ((1, "Left"), (-1, "Right")):
        UA, LA, HD, SH = side + "UpperArm", side + "LowerArm", side + "Hand", side + "Shoulder"
        sh = Vector((sgn * 0.212, 0.0, SH_Z)) * S
        el = Vector((sgn * 0.49, 0.0, SH_Z)) * S
        wr = Vector((sgn * 0.76, 0.0, SH_Z)) * S
        # shoulder pad: lime-olive shell over the deltoid, grey end cap
        b.box("NM_Pad_%s" % side, "NM_Plate", SH, (sgn * 0.230, -0.004, 1.556),
              (0.208, 0.176, 0.104), rot=(0, R(24 * sgn), 0), taper=(0.84, 0.88), bevel=0.008)
        b.box("NM_PadInner_%s" % side, "NM_Khaki", SH, (sgn * 0.196, -0.004, 1.520),
              (0.108, 0.148, 0.062), rot=(0, R(24 * sgn), 0), taper=(0.9, 0.94), bevel=0.004)
        b.box("NM_PadLip_%s" % side, "NM_PlateD", SH, (sgn * 0.238, -0.004, 1.494),
              (0.180, 0.150, 0.044), rot=(0, R(24 * sgn), 0), taper=(0.94, 0.94), bevel=0.004)
        b.decal("NM_PadMark_%s" % side, SH, "tplate", (sgn * 0.240, -0.088, 1.582),
                (0.062, 0.050), 'front', tilt=24 * sgn)
        # upper arm: full volume that runs into the pad and the elbow cup
        b.seg("NM_UpArm_%s" % side, "NM_PlateD", UA, sh - Vector((sgn * 0.020, 0, 0)),
              el - Vector((sgn * 0.010, 0, 0)), R_UPARM, R_ELBOW * 0.98, ch=0.28)
        # deltoid bridge + upper-arm sleeve so the pad, arm and elbow read continuous
        b.loft("NM_Deltoid_%s" % side, "NM_PlateD", UA, [
            (sgn * 0.232, 0.150, 0.146, -0.002, SH_Z + 0.002),
            (sgn * 0.282, 0.158, 0.152, -0.002, SH_Z + 0.002),
            (sgn * 0.336, 0.144, 0.138, -0.004, SH_Z + 0.000)], axis='X', ch=0.42, seg=1)
        b.loft("NM_UpArmSleeve_%s" % side, "NM_Plate", UA, [
            (sgn * 0.300, 0.148, 0.142, -0.004, SH_Z + 0.002),
            (sgn * 0.380, 0.142, 0.136, -0.006, SH_Z + 0.000),
            (sgn * 0.452, 0.136, 0.130, -0.004, SH_Z - 0.002)], axis='X', ch=0.42, seg=1)
        b.decal("NM_UpArm_USC_%s" % side, UA, "uscs", (sgn * 0.330, -0.070, 1.546),
                (0.066, 0.032), 'front')
        b.decal("NM_UpArm_N1_%s" % side, UA, "n1", (sgn * 0.412, -0.052, 1.528),
                (0.042, 0.024), 'front', tilt=-8)
        # elbow
        b.cyl("NM_Elbow_%s" % side, "NM_Ink", LA, 0.058, 0.056, (sgn * 0.494, 0.0, SH_Z),
              rot=(0, R(90), 0), seg=18)
        # forearm
        b.seg("NM_Forearm_%s" % side, "NM_PlateD", LA, el - Vector((sgn * 0.012, 0, 0)),
              wr - Vector((sgn * 0.006, 0, 0)), R_ELBOW * 0.96, R_WRIST, ch=0.30)
        b.loft("NM_Gauntlet_%s" % side, "NM_Plate", LA, [
            (sgn * 0.544, 0.142, 0.138, -0.004, SH_Z + 0.004),
            (sgn * 0.616, 0.148, 0.144, -0.006, SH_Z + 0.002),
            (sgn * 0.706, 0.128, 0.124, -0.004, SH_Z + 0.000)], axis='X', ch=0.42, seg=1)
        if side == "Right":
            b.decal("NM_ArmATD_R", LA, "atd", (-0.628, -0.074, 1.560), (0.058, 0.028), 'front')
            b.box("NM_ArmTape_R", "NM_Sage", LA, (-0.694, -0.016, 1.568), (0.034, 0.096, 0.018),
                  bevel=0.003)
        else:
            _deck_dock(b, LA)
        b.cyl("NM_Wrist_%s" % side, "NM_Ink", LA, 0.046, 0.024, (sgn * 0.748, 0.0, SH_Z),
              rot=(0, R(90), 0), seg=16)
        _hand(b, sgn, side, HD)


def _deck_dock(b, LA):
    """Clamp cradle on the outside of the left forearm: rails, jaws, status LED."""
    x = 0.646
    b.box("NM_DockSpine", "NM_Frame", LA, (x, 0.0, 1.598), (0.246, 0.140, 0.014),
          bevel=0.003)
    for sgn, tag in ((1, "b"), (-1, "f")):
        b.box("NM_DockRail_%s" % tag, "NM_PlateD", LA, (x, sgn * 0.074, 1.612),
              (0.240, 0.018, 0.024), bevel=0.003)
        b.box("NM_DockJaw_%s" % tag, "NM_GreyD", LA, (x, sgn * 0.074, 1.630),
              (0.208, 0.014, 0.026), taper=(0.94, 1.0), bevel=0.003)
        b.box("NM_DockClamp_%s" % tag, "NM_Lime", LA, (0.528, sgn * 0.062, 1.628),
              (0.028, 0.032, 0.018), rot=(0, 0, R(10 * sgn)), bevel=0.002)
    b.box("NM_DockLED", "NM_GreenGlow", LA, (0.740, 0.0, 1.628), (0.032, 0.018, 0.008),
          bevel=0.0006)
    b.box("NM_DockStop", "NM_Frame", LA, (0.514, 0.0, 1.616), (0.016, 0.146, 0.042),
          bevel=0.003)
    # the reference's forearm terminal: low grey module clamped in the dock
    b.box("NM_DockModule", "NM_Grey", LA, (0.644, 0.0, 1.636), (0.156, 0.100, 0.036),
          taper=(0.97, 0.97), bevel=0.003)
    b.decal("NM_DockScreen", LA, "screen", (0.644, 0.0, 1.6555), (0.132, 0.044), 'up')
    b.box("NM_DockModuleEdge", "NM_Frame", LA, (0.566, 0.0, 1.636), (0.014, 0.104, 0.040),
          bevel=0.002)
    b.decal("NM_DockMark", LA, "dplate", (0.462, 0.0, 1.598), (0.036, 0.036), 'front')


def _hand(b, sgn, side, HD):
    palm0 = Vector((sgn * 0.762, 0.0, SH_Z)) * S
    palm1 = Vector((sgn * 0.856, 0.0, SH_Z)) * S
    b.seg("NM_Palm_%s" % side, "NM_MeshD", HD, palm0, palm1, 0.058, 0.056, ch=0.55, seg=1)
    b.box("NM_HandBack_%s" % side, "NM_PlateD", HD, (sgn * 0.808, -0.004, 1.580),
          (0.118, 0.118, 0.030), taper=(0.94, 0.94), bevel=0.0045)
    b.box("NM_Knuckle_%s" % side, "NM_PlateD", HD, (sgn * 0.842, -0.002, 1.586),
          (0.038, 0.106, 0.032), taper=(0.92, 0.92), bevel=0.004)
    for f in ("Index", "Middle", "Ring", "Little"):
        for i, (seg, hb, tb) in enumerate((("Proximal", f + "Proximal", f + "Intermediate"),
                                          ("Intermediate", f + "Intermediate", f + "Distal"),
                                          ("Distal", f + "Distal", None))):
            a = Vector(J[side + hb][1])
            c = Vector(J[side + tb][1]) if tb else a + Vector((sgn * 0.030, 0, -0.004))
            # compact the glove: a finger tip that stops short of the bone's full length
            c = a + (c - a) * 0.86
            r = max(0.0118, 0.0186 - i * 0.0030)
            b.seg("NM_%s%s%s" % (side, f, seg), "NM_MeshD" if i else "NM_PlateD",
                  side + f + seg, tuple(a), tuple(c), r, r * 0.90, ch=0.55, seg=1, bevel=0.0018)
    for i, (hb, tb) in enumerate((("ThumbMetacarpal", "ThumbProximal"),
                                  ("ThumbProximal", "ThumbDistal"),
                                  ("ThumbDistal", None))):
        a = Vector(J[side + hb][1]) + Vector((sgn * 0.012, -0.018, 0.0))
        c = Vector(J[side + tb][1]) if tb else a + Vector((sgn * 0.024, -0.014, -0.002))
        c = a + (c - a) * 0.88
        r = max(0.0110, 0.0192 - i * 0.0034)
        b.seg("NM_%sThumb%d" % (side, i), "NM_PlateD" if i == 0 else "NM_MeshD",
              side + hb, tuple(a), tuple(c), r, r * 0.90, ch=0.55, seg=1, bevel=0.0018)


# ------------------------------------------------------------------- legs ----
def legs(b):
    for sgn, side in ((1, "Left"), (-1, "Right")):
        UL, LL, FT, TO = side + "UpperLeg", side + "LowerLeg", side + "Foot", side + "Toes"
        hip = Vector((0.132, 0.0, 0.96)) * S
        knee = Vector((0.146, 0.0, 0.576)) * S
        ank = Vector((0.156, 0.008, 0.230)) * S
        # thigh: one continuous volume from inside the pelvis to the knee cup
        # slim structural leg from the pelvis to the knee
        b.loft("NM_Thigh_%s" % side, "NM_PlateD", UL, [
            (0.578, 0.104, 0.116, sgn * 0.146, -0.004),
            (0.680, 0.110, 0.122, sgn * 0.144, -0.004),
            (0.800, 0.118, 0.130, sgn * 0.140, -0.002),
            (0.930, 0.140, 0.152, sgn * 0.136, 0.000),
            (1.000, 0.152, 0.166, sgn * 0.132, 0.002)], ch=0.34)
        # the big armour mass over it, ending at z 0.80 as on the sheet
        b.loft("NM_ThighPlate_%s" % side, "NM_Plate", UL, [
            (0.748, 0.092, 0.116, sgn * 0.152, -0.012),
            (0.790, 0.126, 0.150, sgn * 0.150, -0.010),
            (0.850, 0.178, 0.204, sgn * 0.140, -0.008),
            (0.930, 0.190, 0.208, sgn * 0.134, -0.004),
            (0.996, 0.166, 0.180, sgn * 0.132, 0.000)], ch=0.34)
        # pale thigh glyph on the front face, ATD//443 vertical inside it
        b.box("NM_ThighGlyph_%s" % side, "NM_Sage", UL, (sgn * 0.108, -0.098, 0.878),
              (0.076, 0.014, 0.084), rot=(0, R(3 * sgn), 0), bevel=0.003)
        b.decal("NM_ThighGlyph_Print_%s" % side, UL, "tplate",
                (sgn * 0.108, -0.1065, 0.878), (0.070, 0.078), 'front')
        b.decal("NM_Thigh_ATD_%s" % side, UL, "atd", (sgn * 0.106, -0.078, 0.730),
                (0.026, 0.092), 'front')
        b.decal("NM_ThighTop_%s" % side, UL, "n3" if sgn > 0 else "n4",
                (sgn * 0.112, -0.100, 0.940), (0.058, 0.030), 'front')
        if side == "Right":
            b.decal("NM_Thigh_QR_R", UL, "qr_plate", (-0.198, -0.024, 0.878),
                    (0.060, 0.060), 'right')
            b.decal("NM_Thigh_Chev_R", UL, "hazard", (-0.146, 0.066, 0.700),
                    (0.062, 0.048), 'back')
        else:
            b.decal("NM_Thigh_N6_L", UL, "n6", (0.146, 0.066, 0.700), (0.070, 0.030), 'back')
        # knee
        b.ball("NM_KneeBall_%s" % side, "NM_Ink", LL, 0.046, (sgn * 0.146, 0.008, 0.574),
               scale=(1.0, 1.0, 0.92))
        b.box("NM_KneeCap_%s" % side, "NM_Plate", LL, (sgn * 0.148, -0.056, 0.590),
              (0.096, 0.042, 0.106), rot=(R(-5), 0, 0), taper=(0.84, 0.9), bevel=0.004)
        # calf
        b.loft("NM_Calf_%s" % side, "NM_Plate", LL, [
            (0.286, 0.084, 0.094, sgn * 0.156, 0.002),
            (0.380, 0.092, 0.104, sgn * 0.152, 0.000),
            (0.470, 0.102, 0.118, sgn * 0.148, -0.002),
            (0.556, 0.108, 0.124, sgn * 0.146, 0.000)], ch=0.30)
        b.box("NM_ShinPlate_%s" % side, "NM_PlateL", LL, (sgn * 0.150, -0.060, 0.398),
              (0.092, 0.036, 0.240), rot=(R(1), 0, 0), taper=(0.80, 0.94), bevel=0.004)
        b.box("NM_ShinSage_%s" % side, "NM_Sage", LL, (sgn * 0.150, -0.078, 0.296),
              (0.058, 0.014, 0.032), bevel=0.002)
        b.decal("NM_Shin_N_%s" % side, LL, "n3" if sgn > 0 else "n4",
                (sgn * 0.150, -0.080, 0.474), (0.070, 0.036), 'front')
        for k, dx in enumerate((-0.018, 0.018)):
            b.seg("NM_CalfCable_%s%d" % (side, k), "NM_RedCable", LL,
                  (sgn * (0.148 + dx), 0.070, 0.512), (sgn * (0.152 + dx), 0.060, 0.296),
                  0.0072, 0.0072, seg=1)
        b.box("NM_CalfBack_%s" % side, "NM_Ink", LL, (sgn * 0.148, 0.048, 0.410),
              (0.078, 0.036, 0.220), taper=(0.9, 0.94), bevel=0.003)
        # boot
        b.cyl("NM_Ankle_%s" % side, "NM_Ink", FT, 0.054, 0.044, (sgn * 0.156, 0.004, 0.256),
              rot=(0, R(90), 0), seg=18)
        b.cyl("NM_BootShaft_%s" % side, "NM_PlateD", FT, 0.062, 0.072, (sgn * 0.156, 0.000, 0.190),
              rot=(0, R(90), 0), seg=18)
        b.box("NM_Boot_%s" % side, "NM_Plate", FT, (sgn * 0.156, -0.020, 0.100),
              (0.142, 0.216, 0.126), rot=(R(-1), 0, 0), taper=(0.92, 0.88), bevel=0.005)
        b.box("NM_BootToe_%s" % side, "NM_Grey", FT, (sgn * 0.156, -0.104, 0.048),
              (0.116, 0.074, 0.060), rot=(R(-4), 0, 0), taper=(0.88, 0.9), bevel=0.004)
        b.box("NM_BootInstep_%s" % side, "NM_Grey", FT, (sgn * 0.156, -0.056, 0.136),
              (0.098, 0.080, 0.048), rot=(R(-8), 0, 0), taper=(0.94, 0.96), bevel=0.003)
        b.box("NM_Sole_%s" % side, "NM_Rubber", FT, (sgn * 0.156, -0.020, 0.013),
              (0.136, 0.222, 0.026), taper=(0.96, 0.94), bevel=0.003)
        b.decal("NM_BootCross_%s" % side, FT, "bootx", (sgn * 0.156, -0.098, 0.140),
                (0.070, 0.070), 'front', tilt=-8)
        b.decal("NM_BootCrossSide_%s" % side, FT, "bootx", (sgn * 0.230, -0.040, 0.104),
                (0.062, 0.086), 'left' if sgn > 0 else 'right')
        b.decal("NM_BootPixel_%s" % side, FT, "checks", (sgn * 0.156, 0.086, 0.090),
                (0.060, 0.066), 'back')
        b.box("NM_BootTab_%s" % side, "NM_Lime", FT, (sgn * 0.156, -0.096, 0.118),
              (0.040, 0.014, 0.014), bevel=0.002)
        b.decal("NM_Toe_Code_%s" % side, TO, "n3", (sgn * 0.156, -0.132, 0.044),
                (0.044, 0.020), 'front')


# ------------------------------------------------------------------ holster --
def holster(b):
    """Right hip holster: the tablet model drops in here (Hips bone)."""
    sgn = -1
    b.box("NM_HolsterPocket", "NM_PlateD", "Hips", (sgn * 0.178, 0.058, 0.918),
          (0.030, 0.148, 0.186), rot=(0, R(-5), R(3)), bevel=0.004)
    b.box("NM_HolsterTablet", "NM_Deck_Shell", "Hips", (sgn * 0.196, 0.058, 0.958),
          (0.014, 0.136, 0.048), rot=(0, R(-5), R(3)), bevel=0.003)
    b.box("NM_HolsterCradle", "NM_Frame", "Hips", (sgn * 0.196, 0.058, 0.856),
          (0.024, 0.140, 0.036), rot=(0, R(-5), 0), bevel=0.003)
    b.box("NM_HolsterCatch", "NM_Lime", "Hips", (sgn * 0.186, -0.012, 0.952),
          (0.020, 0.028, 0.026), bevel=0.002)
    b.decal("NM_HolsterMark", "Hips", "vent", (sgn * 0.192, 0.062, 0.986), (0.030, 0.016),
            'right')


# -------------------------------------------------------------------- build --
def build():
    b = Body()
    head(b)
    torso(b)
    arms(b)
    legs(b)
    holster(b)
    import nm_dagger
    nm_dagger.add_sheath(b)
    return b.objs


if __name__ == "__main__":
    print("nm_body is a module; run build_neuromancer.py")
