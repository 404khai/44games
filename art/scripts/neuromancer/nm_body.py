"""NEUROMANCER body: rebuilt to references/neuromancer.jpeg (2026-12 pass).

Read off the sheet at full resolution, view by view (front, both sides, back, the
rear three-quarter hero), and modelled as construction rather than as a shell:

  * small boxy helmet with a layered crown, a sunken black visor band and the big
    red glyph face plate; side pods (K/5 right, UEST left), rear lens, antennae
  * broad layered chest: raised pectorals, the pale UESC psi emblem on a keystone
    plate, register crosshairs, printed microtext, side plates that break the
    silhouette, an "R-| |-S" waist band over a ribbed under-suit
  * the chartreuse pack the design is built around: divided U-E-S-C wings, hazard
    chevrons, C-1 / C-4, the centre module, the ribbed lower module and the
    shoulder-mounted antenna array
  * thin plated arms, the lit cyberdeck dock on the left forearm, the UESC lamp
    and the tendril port on the right
  * long thin legs with printed thigh plates, knee pads, red ankle cables and the
    cream boots with black crosses and thick soles

Scale: metres, Z up, facing -Y, feet at z = 0, T-pose rest. Every part is rigid
100 % bound to one bone of the shared SkeletonProfileHumanoid skeleton, so the
98-clip animation set on main plays unchanged.
"""
import math
import bpy
from mathutils import Vector, Matrix, Euler

import nm_lib as NM
from nm_lib import box, cyl, ball, loft, loft_pts, mk, R, Vector  # noqa: F401

J = NM.JOINTS
S = 1.0
SH_Z = 1.545


class Body:
    def __init__(self):
        self.objs = []

    def add(self, o):
        self.objs.append(o)
        return o

    def box(self, name, mat, bone, center, size, rot=(0, 0, 0), bevel=0.004, taper=(1, 1),
            shift=(0, 0), seg=2):
        return self.add(box(name, mat, bone, Vector(center), tuple(size), rot, bevel, taper,
                            shift, seg))

    def cyl(self, name, mat, bone, r, h, center, rot=(0, 0, 0), seg=20, bevel=0.0015, r2=None):
        return self.add(cyl(name, mat, bone, r, h, Vector(center), rot, seg, bevel, r2))

    def ball(self, name, mat, bone, r, center, scale=(1, 1, 1), seg=18):
        return self.add(ball(name, mat, bone, r, Vector(center), scale, seg))

    def loft(self, name, mat, bone, stations, axis='Z', bevel=0.004, ch=0.28, seg=2):
        return self.add(loft(name, mat, bone, stations, axis, bevel, ch, seg))

    def seg(self, name, mat, bone, p0, p1, r0, r1=None, ch=0.34, bevel=0.003, seg=2):
        a, b = Vector(p0), Vector(p1)
        r1 = r0 if r1 is None else r1
        ax = (b - a).normalized()
        up = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((0, 1, 0))
        u = up.cross(ax).normalized()
        v = ax.cross(u).normalized()
        secs = [(tuple(a), 2 * r0, 2 * r0, u, v), (tuple(b), 2 * r1, 2 * r1, u, v)]
        return self.add(loft_pts(name, mat, bone, secs, bevel, seg, True, True, ch))

    def dq(self, name, bone, rect, center, size, normal=(0, -1, 0), u=None, up=(0, 0, 1),
           off=0.0022, mat=None):
        return self.add(NM.print_quad_n(name, bone, rect, Vector(center),
                                        (size[0], size[1]), normal, u, up, off, mat=mat))

    def decal(self, name, bone, rect, center, size, facing='front', tilt=0.0, off=0.0022):
        return self.add(NM.print_quad(name, bone, rect, Vector(center),
                                      (size[0], size[1]), facing, tilt, off))


def nrm(rot):
    """World normal of a box's +axis after its Euler rotation."""
    M = Euler(tuple(R(a) for a in rot), 'XYZ').to_matrix()

    def f(axis):
        return tuple(M @ Vector(axis))
    return f


# ------------------------------------------------------------------- head ----
def head(b):
    # skull: sits back, so the visor can be a real recess behind the cheeks
    b.loft("NM_Skull", "NM_Plate", "Head", [
        (1.724, 0.156, 0.152, 0.0, 0.030),
        (1.750, 0.184, 0.176, 0.0, 0.024),
        (1.804, 0.194, 0.188, 0.0, 0.020),
        (1.862, 0.190, 0.184, 0.0, 0.022),
        (1.892, 0.170, 0.164, 0.0, 0.030)], ch=0.22)

    # ---- face plate: sunken black band + red glyph -------------------------
    b.box("NM_VisorWell", "NM_Ink", "Head", (0.0, -0.056, 1.810), (0.182, 0.036, 0.142),
          bevel=0.002, taper=(1.0, 1.0))
    b.box("NM_VisorBezel", "NM_Ink", "Head", (0.0, -0.078, 1.810), (0.174, 0.014, 0.132),
          bevel=0.003, taper=(0.985, 0.985))
    b.box("NM_VisorLipL", "NM_PlateD", "Head", (0.086, -0.064, 1.810), (0.022, 0.032, 0.134),
          bevel=0.002)
    b.box("NM_VisorLipR", "NM_PlateD", "Head", (-0.086, -0.064, 1.810), (0.022, 0.032, 0.134),
          bevel=0.002)
    b.dq("NM_FaceGlyph", "Head", "face", (0.0, -0.0855, 1.810), (0.164, 0.122),
         mat="NM_Face", off=0.0016)
    # brow hood over the band, chin shelf under it (the band reads as a slot)
    b.box("NM_Brow", "NM_Plate", "Head", (0.0, -0.088, 1.876), (0.192, 0.042, 0.038),
          rot=(R(-9), 0, 0), taper=(0.96, 1.0), bevel=0.0035)
    b.box("NM_BrowLip", "NM_Ink", "Head", (0.0, -0.090, 1.858), (0.180, 0.028, 0.010),
          bevel=0.0015)
    b.box("NM_Chin", "NM_Plate", "Head", (0.0, -0.086, 1.740), (0.166, 0.042, 0.040),
          rot=(R(11), 0, 0), taper=(0.94, 1.0), bevel=0.0035)
    b.box("NM_ChinLip", "NM_Ink", "Head", (0.0, -0.086, 1.760), (0.144, 0.024, 0.008),
          bevel=0.0015)

    # ---- crown: overhanging slab with the K stencil ------------------------
    b.box("NM_CrownLip", "NM_Ink", "Head", (0.0, -0.010, 1.886), (0.196, 0.206, 0.012),
          bevel=0.002)
    b.box("NM_Crown", "NM_Khaki", "Head", (0.0, -0.006, 1.920), (0.222, 0.246, 0.072),
          rot=(R(2), 0, 0), taper=(0.94, 0.94), bevel=0.005)
    b.box("NM_CrownTop", "NM_Khaki", "Head", (0.0, -0.020, 1.948), (0.196, 0.208, 0.014),
          rot=(R(2), 0, 0), taper=(0.94, 0.94), bevel=0.003)
    b.dq("NM_Crown_K_R", "Head", "crown", (-0.109, -0.010, 1.918), (0.130, 0.048), (-1, 0, 0))
    b.dq("NM_Crown_K_L", "Head", "k1s", (0.109, -0.010, 1.918), (0.130, 0.048), (1, 0, 0))
    b.dq("NM_Crown_SYS", "Head", "sys", (0.0, -0.030, 1.9555), (0.160, 0.076), (0, 0, 1))
    b.box("NM_CrownVent", "NM_Ink", "Head", (0.0, -0.1265, 1.914), (0.058, 0.010, 0.012),
          bevel=0.0015)
    b.box("NM_BrowBand", "NM_PlateD", "Head", (0.0, -0.016, 1.874), (0.198, 0.212, 0.018),
          rot=(R(2), 0, 0), bevel=0.002)
    b.box("NM_CrownSide_L", "NM_Khaki", "Head", (0.112, -0.008, 1.906), (0.014, 0.200, 0.048),
          rot=(R(2), 0, 0), bevel=0.002)
    b.box("NM_CrownSide_R", "NM_Khaki", "Head", (-0.112, -0.008, 1.906), (0.014, 0.200, 0.048),
          rot=(R(2), 0, 0), bevel=0.002)

    # ---- side pods, rear crown, lenses -------------------------------------
    b.box("NM_PodR", "NM_PlateD", "Head", (-0.100, -0.014, 1.826), (0.030, 0.106, 0.070),
          rot=(0, 0, R(-3)), taper=(1.0, 0.92), bevel=0.004)
    b.dq("NM_PodR_K15", "Head", "k15", (-0.117, -0.014, 1.826), (0.074, 0.052), (-1, 0, 0))
    b.box("NM_PodL", "NM_PlateD", "Head", (0.102, 0.004, 1.820), (0.034, 0.118, 0.076),
          rot=(0, 0, R(3)), taper=(1.0, 0.92), bevel=0.004)
    b.dq("NM_PodL_UEST", "Head", "uest", (0.121, 0.004, 1.820), (0.080, 0.058), (1, 0, 0))
    b.box("NM_RearCrown", "NM_PlateD", "Head", (0.0, 0.092, 1.898), (0.152, 0.062, 0.078),
          rot=(R(-4), 0, 0), taper=(0.94, 1.0), bevel=0.004)
    b.dq("NM_Rear_SYS", "Head", "sys", (0.0, 0.1245, 1.900), (0.120, 0.048), (0, 1, 0))
    b.box("NM_RearLPlate", "NM_Khaki", "Head", (0.086, 0.056, 1.858), (0.032, 0.080, 0.062),
          rot=(0, 0, R(6)), bevel=0.003)
    b.dq("NM_RearL_Mark", "Head", "k1s", (0.1035, 0.056, 1.858), (0.060, 0.034), (1, 0, 0))
    for sgn, side, pos, rot in ((-1, "R", (-0.088, -0.046, 1.774), (0, R(90), 0)),
                                (1, "L", (0.086, 0.064, 1.762), (0, R(90), 0))):
        b.cyl("NM_LensHouse_" + side, "NM_Frame", "Head", 0.026, 0.020, pos, rot=rot, seg=18)
        b.cyl("NM_LensRim_" + side, "NM_PlateD", "Head", 0.020, 0.012,
              (pos[0] + sgn * 0.006, pos[1], pos[2]), rot=rot, seg=16)
        b.cyl("NM_LensGlass_" + side, "NM_Ink", "Head", 0.014, 0.010,
              (pos[0] + sgn * 0.010, pos[1], pos[2]), rot=rot, seg=14)
        b.cyl("NM_LensDot_" + side, "NM_GreenGlow", "Head", 0.005, 0.008,
              (pos[0] + sgn * 0.012, pos[1] - 0.004, pos[2] + 0.004), rot=rot, seg=10)

    # ---- jaw and neck ------------------------------------------------------
    b.box("NM_Jaw", "NM_PlateD", "Head", (0.0, -0.020, 1.712), (0.116, 0.132, 0.038),
          taper=(0.88, 0.90), bevel=0.003)
    for sgn in (1, -1):
        b.cyl("NM_JawRoller_%d" % sgn, "NM_Ink", "Head", 0.017, 0.026,
              (sgn * 0.040, -0.076, 1.706), rot=(0, R(90), 0), seg=12)
    b.loft("NM_Neck", "NM_MeshD", "Neck", [
        (1.596, 0.108, 0.104), (1.650, 0.094, 0.092), (1.708, 0.088, 0.088)], ch=0.34)
    for i, z in enumerate((1.616, 1.652, 1.688)):
        b.cyl("NM_NeckRing%d" % i, "NM_Ink", "Neck", 0.052 - i * 0.002, 0.016,
              (0.0, 0.004, z), seg=16)
    b.box("NM_NeckGuard", "NM_PlateD", "Neck", (0.0, 0.052, 1.664), (0.116, 0.036, 0.104),
          rot=(R(6), 0, 0), bevel=0.003)


# ------------------------------------------------------------------- pack ----
def pack(b):
    """The chartreuse back unit: the single most recognisable part of the design.

    Sheet construction: a tall central crate with a raised notched top block, two
    divided wings (U-S / E-C) hanging off its outer edges with their faces to the
    back, a chevron + hazard centre panel, the protruding centre module, a ribbed
    lower module, and shoulder rails that run forward over the deltoids."""
    UC = "UpperChest"
    # ---- central crate ----------------------------------------------------
    b.box("NM_PackBody", "NM_Lime", UC, (0.0, 0.176, 1.586), (0.250, 0.150, 0.334),
          taper=(0.92, 0.94), bevel=0.006)
    b.box("NM_PackEdge", "NM_LimeD", UC, (0.0, 0.252, 1.586), (0.250, 0.010, 0.330),
          bevel=0.002)
    # three tiers, divided by black panel breaks, as on the sheet
    for z, hh in ((1.688, 0.016), (1.472, 0.014)):
        b.box("NM_PackTier%d" % int(z * 1000), "NM_Ink", UC, (0.0, 0.256, z),
              (0.244, 0.012, hh), bevel=0.002)
    b.box("NM_PackSpineCol", "NM_Ink", UC, (0.0, 0.256, 1.586), (0.020, 0.012, 0.200),
          bevel=0.002)
    # raised top block, notched in the middle
    b.box("NM_PackTopBar", "NM_Lime", UC, (0.0, 0.178, 1.766), (0.220, 0.132, 0.048),
          taper=(0.96, 0.96), bevel=0.005)
    for sgn in (1, -1):
        b.box("NM_PackPost_%d" % sgn, "NM_Lime", UC, (sgn * 0.070, 0.168, 1.806),
              (0.078, 0.126, 0.062), rot=(R(-4), 0, 0), taper=(0.94, 0.96), bevel=0.005)
        b.box("NM_PackTag_%d" % sgn, "NM_Lime", UC, (sgn * 0.112, 0.238, 1.762),
              (0.062, 0.012, 0.034), bevel=0.002)
        b.dq("NM_PackTag_%d_Print" % sgn, UC, "c1" if sgn > 0 else "c4",
             (sgn * 0.112, 0.2455, 1.762), (0.056, 0.028), (0, 1, 0))
        for i in range(2):
            b.box("NM_PackSlot_%d_%d" % (sgn, i), "NM_Ink", UC,
                  (sgn * (0.112 + i * 0.022), 0.132, 1.800), (0.009, 0.040, 0.028),
                  bevel=0.001)
    b.box("NM_PackNotch", "NM_Ink", UC, (0.0, 0.176, 1.796), (0.062, 0.108, 0.042),
          bevel=0.002)

    # ---- divided wings: faces to the back, splayed out ---------------------
    for sgn, side, rect in ((1, "L", "lime_l"), (-1, "R", "lime_r")):
        rot = (R(12), 0, R(-13 * sgn))
        f = nrm(rot)
        b.box("NM_Wing_" + side, "NM_Lime", UC, (sgn * 0.180, 0.212, 1.582),
              (0.176, 0.048, 0.268), rot=rot, taper=(0.94, 1.0), bevel=0.005)
        b.dq("NM_Wing_%s_Print" % side, UC, rect, (sgn * 0.180, 0.212, 1.582),
             (0.162, 0.252), f((0, 1, 0)), off=0.026)
        b.box("NM_WingFoot_" + side, "NM_LimeD", UC, (sgn * 0.188, 0.212, 1.452),
              (0.166, 0.050, 0.026), rot=rot, bevel=0.002)
        b.box("NM_WingCrown_" + side, "NM_LimeD", UC, (sgn * 0.174, 0.212, 1.712),
              (0.150, 0.052, 0.024), rot=rot, bevel=0.002)

    # ---- shoulder rails: forward over the deltoid, slotted ----------------
    for sgn, side in ((1, "L"), (-1, "R")):
        b.box("NM_Harness_" + side, "NM_Lime", UC, (sgn * 0.252, -0.004, 1.638),
              (0.126, 0.104, 0.046), rot=(R(10), R(28 * sgn), 0), bevel=0.005)
        for i in range(3):
            b.box("NM_HarnessSlot_%s%d" % (side, i), "NM_Ink", UC,
                  (sgn * (0.216 + i * 0.026), -0.038, 1.644),
                  (0.009, 0.026, 0.026), rot=(R(10), R(26 * sgn), 0), bevel=0.001)
        b.box("NM_HarnessLink_" + side, "NM_LimeD", UC, (sgn * 0.168, 0.098, 1.680),
              (0.064, 0.150, 0.046), rot=(R(-4), R(16 * sgn), 0), bevel=0.003)

    # ---- centre panel: chevrons over a hazard band ------------------------
    b.box("NM_PackCentre", "NM_Ink", UC, (0.0, 0.258, 1.566), (0.152, 0.016, 0.184),
          bevel=0.003)
    b.dq("NM_PackCentre_Chev", UC, "packchev", (0.0, 0.2675, 1.566), (0.144, 0.126),
         (0, 1, 0))
    b.box("NM_PackModule", "NM_Frame", UC, (0.0, 0.272, 1.632), (0.056, 0.048, 0.072),
          taper=(0.9, 0.9), bevel=0.003)
    b.box("NM_PackModuleFace", "NM_GreyD", UC, (0.0, 0.296, 1.632), (0.036, 0.010, 0.050),
          bevel=0.002)
    b.box("NM_PackLED", "NM_RedGlow", UC, (0.0, 0.302, 1.606), (0.014, 0.008, 0.008),
          bevel=0.001)

    # ---- lower module: ribbed spine flanked by hazard blocks --------------
    b.box("NM_PackLower", "NM_PlateD", UC, (0.0, 0.176, 1.346), (0.190, 0.124, 0.190),
          taper=(0.92, 0.94), bevel=0.005)
    for i in range(5):
        b.box("NM_PackRib%d" % i, "NM_Frame", UC, (0.0, 0.242, 1.280 + i * 0.032),
              (0.080, 0.014, 0.019), bevel=0.0015)
    for sgn in (1, -1):
        b.box("NM_PackHazBlock_%d" % sgn, "NM_Hazard", UC,
              (sgn * 0.068, 0.238, 1.346), (0.046, 0.014, 0.158), bevel=0.002)
        b.dq("NM_PackHaz_%d" % sgn, UC, "hazard", (sgn * 0.068, 0.2465, 1.346),
             (0.042, 0.154), (0, 1, 0))
    b.box("NM_PackSpine", "NM_Frame", UC, (0.0, 0.238, 1.346), (0.078, 0.020, 0.164),
          bevel=0.002)

    # ---- outboard equipment ----------------------------------------------
    b.box("NM_PackSideR", "NM_Lime", UC, (-0.142, 0.190, 1.686), (0.040, 0.104, 0.088),
          rot=(0, R(-6), 0), bevel=0.003)
    b.dq("NM_PackSideR_257", UC, "n257", (-0.1645, 0.190, 1.686), (0.078, 0.072), (-1, 0, 0))
    b.box("NM_PackFinR", "NM_Lime", UC, (-0.146, 0.150, 1.764), (0.016, 0.052, 0.140),
          rot=(R(4), R(-8), 0), bevel=0.002)
    b.cyl("NM_PackDialR", "NM_Lime", UC, 0.040, 0.018, (-0.160, 0.232, 1.700),
          rot=(0, R(90), 0), seg=22)
    b.cyl("NM_PackDialRimR", "NM_PlateD", UC, 0.044, 0.010, (-0.150, 0.232, 1.700),
          rot=(0, R(90), 0), seg=22)
    b.cyl("NM_PackDialHubR", "NM_Ink", UC, 0.012, 0.024, (-0.166, 0.232, 1.700),
          rot=(0, R(90), 0), seg=12)
    b.box("NM_PackSideL", "NM_Lime", UC, (0.146, 0.192, 1.674), (0.040, 0.108, 0.100),
          rot=(0, R(6), 0), bevel=0.003)
    b.dq("NM_PackSideL_Print", UC, "pside", (0.1685, 0.192, 1.674), (0.088, 0.088),
         (1, 0, 0))
    b.box("NM_PackFinL", "NM_Lime", UC, (0.150, 0.148, 1.752), (0.016, 0.056, 0.134),
          rot=(R(4), R(8), 0), bevel=0.002)
    b.cyl("NM_PackDialL", "NM_LimeD", UC, 0.032, 0.016, (0.164, 0.234, 1.690),
          rot=(0, R(90), 0), seg=20)
    b.box("NM_PackHazL", "NM_Hazard", UC, (0.158, 0.200, 1.620), (0.030, 0.070, 0.034),
          rot=(0, R(6), 0), bevel=0.002)

    # ---- upper-back plates: the QR block and the UESC port plate -----------
    b.box("NM_BackQR", "NM_Sage", UC, (-0.132, 0.104, 1.512), (0.030, 0.146, 0.196),
          rot=(0, R(-4), R(3)), taper=(1.0, 0.96), bevel=0.004)
    b.dq("NM_BackQR_Print", UC, "qr_big", (-0.1485, 0.104, 1.512), (0.140, 0.186),
         (-1, 0, 0))
    b.box("NM_BackQRFrame", "NM_PlateD", UC, (-0.126, 0.104, 1.512), (0.014, 0.160, 0.208),
          rot=(0, R(-4), R(3)), bevel=0.003)
    b.box("NM_BackPort", "NM_SageD", UC, (0.130, 0.116, 1.500), (0.026, 0.132, 0.180),
          rot=(0, R(4), 0), taper=(1.0, 0.96), bevel=0.004)
    b.dq("NM_BackPort_Print", UC, "uescring", (0.1445, 0.116, 1.500), (0.126, 0.168),
         (1, 0, 0))
    b.box("NM_BackPortPad", "NM_Lime", UC, (0.140, 0.116, 1.404), (0.032, 0.112, 0.032),
          rot=(0, R(4), 0), bevel=0.002)

    # ---- antenna array on the right shoulder ------------------------------
    b.box("NM_AntBracket", "NM_Frame", UC, (-0.118, 0.230, 1.812), (0.036, 0.056, 0.052),
          rot=(R(-8), 0, 0), bevel=0.003)
    # ring boss at the mast foot and a cross-bar, as on the sheet
    b.cyl("NM_AntBoss", "NM_PlateD", UC, 0.030, 0.026, (-0.118, 0.236, 1.824),
          rot=(R(90), 0, 0), seg=18)
    b.cyl("NM_AntBossRing", "NM_Lime", UC, 0.036, 0.008, (-0.118, 0.244, 1.824),
          rot=(R(90), 0, 0), seg=18)
    b.box("NM_AntBar", "NM_Frame", UC, (-0.124, 0.252, 1.860), (0.070, 0.014, 0.014),
          bevel=0.002)
    for i, (tip, r0, r1) in enumerate((((-0.140, 0.304, 2.128), 0.0060, 0.0030),
                                       ((-0.104, 0.276, 2.046), 0.0050, 0.0026))):
        a0 = Vector((-0.118, 0.238, 1.828))
        b.seg("NM_Antenna%d" % i, "NM_Frame", UC, tuple(a0), tip, r0, r1, ch=0.5, seg=1,
              bevel=0.0008)
        b.cyl("NM_AntCollar%d" % i, "NM_PlateD", UC, r0 + 0.004, 0.014,
              tuple(a0 + Vector((0, 0.002, 0.004))), seg=10)
    b.seg("NM_PackCable", "NM_RedCable", UC, (-0.148, 0.206, 1.456), (-0.122, 0.150, 1.364),
          0.011, 0.011, seg=1)


# ------------------------------------------------------------------ chest ----
def chest(b):
    """The chest reads as a vest of layered plates over a dark frame, not a card.

    Sheet construction: two big chest panels meeting under a raised centre keystone
    that carries the UESC mark, a V of clavicle rails at the neck, a stepped lower
    edge that overhangs the waist, and side plates breaking the silhouette."""
    UC = "UpperChest"
    # dark frame the plates sit on
    b.loft("NM_ChestFrame", "NM_PlateD", UC, [
        (1.300, 0.330, 0.196, 0.0, 0.004),
        (1.400, 0.368, 0.212, 0.0, 0.000),
        (1.510, 0.386, 0.216, 0.0, 0.000),
        (1.596, 0.336, 0.196, 0.0, 0.006),
        (1.648, 0.268, 0.168, 0.0, 0.014)], ch=0.28)
    # main vest panels: wide, chamfered, angled slightly back at the outer edge
    for sgn, side in ((1, "L"), (-1, "R")):
        b.box("NM_Vest_" + side, "NM_Plate", UC, (sgn * 0.112, -0.096, 1.508),
              (0.212, 0.062, 0.244), rot=(R(-3), R(-9 * sgn), 0), taper=(0.94, 0.94),
              bevel=0.008)
        # chamfered shoulder corner of the vest
        b.box("NM_VestCorner_" + side, "NM_Plate", UC, (sgn * 0.164, -0.062, 1.614),
              (0.108, 0.074, 0.052), rot=(R(-20), 0, R(-24 * sgn)), taper=(0.8, 0.9),
              bevel=0.004)
        # incised panel: the pale T glyph sits in a shallow recess
        b.dq("NM_Pec_%s_Glyph" % side, UC, "tplate", (sgn * 0.108, -0.1275, 1.556),
             (0.062, 0.056), (0.16 * sgn, -1, 0.05))
        b.dq("NM_Pec_%s_Cross" % side, UC, "cross", (sgn * 0.108, -0.1295, 1.482),
             (0.070, 0.056), (0.16 * sgn, -1, 0.05))
        b.dq("NM_Pec_%s_Micro" % side, UC, "micro_b", (sgn * 0.172, -0.104, 1.454),
             (0.038, 0.054), (0.6 * sgn, -1, 0.30))
        # panel line down the vest
        b.box("NM_VestLine_" + side, "NM_Ink", UC, (sgn * 0.056, -0.1245, 1.508),
              (0.005, 0.010, 0.230), rot=(R(-3), R(-9 * sgn), 0), bevel=0.0006)
        b.box("NM_VestLine2_" + side, "NM_Ink", UC, (sgn * 0.168, -0.109, 1.508),
              (0.005, 0.010, 0.230), rot=(R(-3), R(-9 * sgn), 0), bevel=0.0006)
        # clavicle rail forming the V at the neck
        b.box("NM_Clav_" + side, "NM_PlateD", UC, (sgn * 0.092, -0.070, 1.630),
              (0.180, 0.096, 0.034), rot=(R(-22), 0, R(-7 * sgn)), taper=(0.84, 1.0),
              bevel=0.004)
        b.dq("NM_Clav_%s_Mark" % side, UC, "micro_a", (sgn * 0.092, -0.1125, 1.618),
             (0.090, 0.022), (0, -1, 0.42))
        # side plates that break the silhouette
        b.box("NM_ChestSide_" + side, "NM_PlateD", UC, (sgn * 0.194, 0.020, 1.492),
              (0.058, 0.162, 0.176), rot=(0, R(11 * sgn), 0), taper=(0.82, 0.94), bevel=0.005)
        b.box("NM_ChestSideLip_" + side, "NM_Lime", UC, (sgn * 0.220, 0.014, 1.424),
              (0.042, 0.130, 0.032), rot=(0, R(11 * sgn), 0), bevel=0.003)
        b.dq("NM_ChestSide_%s_Vent" % side, UC, "vent", (sgn * 0.2255, 0.020, 1.504),
             (0.074, 0.094), (sgn, 0, 0))
        b.dq("NM_ChestSide_%s_Lens" % side, UC, "lens", (sgn * 0.216, -0.048, 1.552),
             (0.056, 0.056), (sgn, -0.6, 0))
    # keystone: raised centre plate with the UESC emblem
    b.box("NM_Keystone", "NM_PlateL", UC, (0.0, -0.116, 1.512), (0.104, 0.040, 0.240),
          rot=(R(-2), 0, 0), taper=(0.9, 0.96), bevel=0.006)
    b.box("NM_KeystoneFace", "NM_Plate", UC, (0.0, -0.138, 1.512), (0.092, 0.014, 0.206),
          rot=(R(-2), 0, 0), bevel=0.003)
    b.dq("NM_Keystone_Emblem", UC, "emblem", (0.0, -0.1465, 1.520), (0.082, 0.150),
         (0, -1, 0.04))
    b.dq("NM_Keystone_Micro", UC, "micro_a", (0.0, -0.1465, 1.418), (0.070, 0.036),
         (0, -1, 0.04))
    # collar shelf and neck well
    b.box("NM_Collar", "NM_PlateD", UC, (0.0, 0.006, 1.618), (0.198, 0.170, 0.062),
          rot=(R(-6), 0, 0), taper=(0.88, 0.9), bevel=0.005)
    b.box("NM_NeckWell", "NM_Ink", UC, (0.0, 0.012, 1.610), (0.132, 0.120, 0.052),
          taper=(0.9, 1.0), bevel=0.003)

    # ---- lower chest + waist bands, on the Chest bone ---------------------
    CH = "Chest"
    b.loft("NM_LowerChest", "NM_Plate", CH, [
        (1.240, 0.366, 0.206, 0.0, 0.002),
        (1.298, 0.388, 0.216, 0.0, 0.000),
        (1.358, 0.366, 0.208, 0.0, 0.002)], ch=0.26)
    b.dq("NM_Band_ESC", CH, "esc", (-0.104, -0.1105, 1.352), (0.146, 0.048), (0, -1, 0))
    b.dq("NM_Band_Chev", CH, "arrows", (0.118, -0.1105, 1.348), (0.092, 0.032), (0, -1, 0))
    b.box("NM_BandFinBase", "NM_Ink", CH, (0.0, -0.112, 1.336), (0.074, 0.016, 0.066),
          bevel=0.002)
    for i in range(5):
        b.box("NM_BandFin%d" % i, "NM_Ink", CH, (-0.030 + i * 0.015, -0.122, 1.336),
              (0.008, 0.012, 0.060), bevel=0.001)
    # R-| |-S band across the waist, split by the abdomen
    for sgn, side, rect in ((1, "L", "rs_r"), (-1, "R", "rs_l")):
        b.box("NM_RSBand_" + side, "NM_PlateL", CH, (sgn * 0.102, -0.100, 1.268),
              (0.166, 0.022, 0.074), rot=(0, 0, R(-1.5 * sgn)), bevel=0.003)
        b.dq("NM_RSBand_%s_Print" % side, CH, rect, (sgn * 0.102, -0.1135, 1.268),
             (0.156, 0.060), (0, -1, 0))
    b.box("NM_RSBrace", "NM_PlateD", CH, (0.0, -0.094, 1.268), (0.086, 0.042, 0.072),
          bevel=0.003)


def waist(b):
    SP = "Spine"
    # ribbed under-suit: stacked rings so the waist reads mechanical, not smooth
    for i in range(4):
        z = 1.124 + i * 0.026
        r = 0.112 + 0.003 * i
        b.cyl("NM_WaistRib%d" % i, "NM_MeshD", SP, r, 0.014,
              (0.0, 0.006, z), seg=22, bevel=0.002)
    b.loft("NM_Abdomen", "NM_Mesh", SP, [
        (1.054, 0.220, 0.172, 0.0, 0.0),
        (1.140, 0.232, 0.180, 0.0, 0.0),
        (1.230, 0.258, 0.192, 0.0, 0.0),
        (1.302, 0.272, 0.200, 0.0, 0.0)], ch=0.36)
    b.box("NM_AbCover", "NM_Plate", SP, (0.0, -0.062, 1.196), (0.170, 0.070, 0.108),
          taper=(0.9, 0.94), bevel=0.004)
    b.dq("NM_Ab_UESC", SP, "uesc", (0.052, -0.1125, 1.118), (0.104, 0.040), (0, -1, 0))
    b.box("NM_AbPlate", "NM_PlateL", SP, (0.052, -0.100, 1.118), (0.112, 0.026, 0.046),
          rot=(0, 0, R(-4)), bevel=0.003)
    b.dq("NM_Ab_Micro", SP, "micro_a", (-0.062, -0.1125, 1.132), (0.078, 0.062), (0, -1, 0))
    for sgn in (1, -1):
        b.box("NM_WaistSide_%d" % sgn, "NM_PlateD", SP, (sgn * 0.126, 0.004, 1.180),
              (0.028, 0.140, 0.132), taper=(1.0, 0.92), bevel=0.003)
        b.seg("NM_WaistCable_%d" % sgn, "NM_RedCable", SP,
              (sgn * 0.118, 0.070, 1.290), (sgn * 0.130, 0.056, 1.120), 0.0065, 0.0060, seg=1)
    b.box("NM_Port", "NM_Gold", SP, (0.126, 0.050, 1.222), (0.020, 0.026, 0.026),
          bevel=0.002)
    b.dq("NM_Port_Mark", SP, "port", (0.1395, 0.050, 1.222), (0.032, 0.028), (1, 0, 0))


def hips(b):
    HP = "Hips"
    b.loft("NM_Pelvis", "NM_Plate", HP, [
        (0.900, 0.248, 0.170, 0.0, 0.002),
        (0.952, 0.292, 0.190, 0.0, 0.000),
        (1.010, 0.304, 0.194, 0.0, 0.000),
        (1.058, 0.272, 0.180, 0.0, 0.002)], ch=0.26)
    b.box("NM_Belt", "NM_PlateD", HP, (0.0, 0.0, 1.056), (0.316, 0.212, 0.034),
          taper=(0.98, 0.98), bevel=0.004)
    b.box("NM_BeltPlate", "NM_PlateL", HP, (0.0, -0.100, 1.052), (0.088, 0.024, 0.030),
          bevel=0.003)
    b.dq("NM_Belt_Mark", HP, "ident", (0.0, -0.1135, 1.052), (0.076, 0.020), (0, -1, 0))
    # codpiece / D plate hanging from the belt
    b.box("NM_DPlate", "NM_Plate", HP, (0.0, -0.086, 1.104), (0.062, 0.028, 0.166),
          rot=(R(3), 0, 0), taper=(0.78, 0.9), bevel=0.0035)
    b.dq("NM_DPlate_Print", HP, "dplate", (0.0, -0.1015, 1.098), (0.050, 0.120), (0, -1, 0))
    # hip guards
    for sgn, side in ((1, "L"), (-1, "R")):
        b.box("NM_HipGuard_" + side, "NM_PlateD", HP, (sgn * 0.172, -0.020, 0.986),
              (0.062, 0.148, 0.140), rot=(0, R(15 * sgn), 0), taper=(0.86, 0.88), bevel=0.004)
        b.dq("NM_HipGuard_%s_Mark" % side, HP, "plus", (sgn * 0.194, -0.064, 0.996),
             (0.040, 0.036), (sgn, -0.7, 0))
        b.box("NM_HipPod_" + side, "NM_PlateL", HP, (sgn * 0.164, -0.088, 0.944),
              (0.048, 0.050, 0.070), rot=(0, 0, R(-8 * sgn)), taper=(0.9, 1.0), bevel=0.004)
        b.dq("NM_HipPod_%s_Mark" % side, HP, "micro_b", (sgn * 0.166, -0.114, 0.944),
             (0.036, 0.046), (0, -1, 0))
    # lower back: hazard patch on the seat plate
    b.box("NM_SeatPlate", "NM_PlateD", HP, (0.0, 0.092, 0.998), (0.196, 0.030, 0.132),
          taper=(0.94, 0.96), bevel=0.003)
    b.dq("NM_Seat_Hazard", HP, "hazard", (0.0, 0.1085, 0.992), (0.132, 0.086), (0, 1, 0))
    b.box("NM_Tail", "NM_Plate", HP, (0.0, 0.086, 1.062), (0.132, 0.034, 0.060),
          bevel=0.003)


# ------------------------------------------------------------------- arms ----
def arms(b):
    for sgn, side in ((1, "Left"), (-1, "Right")):
        UA, LA, HD, SH = side + "UpperArm", side + "LowerArm", side + "Hand", side + "Shoulder"
        # pauldron: two layered plates tilting out over the deltoid
        b.box("NM_Pauldron_" + side, "NM_SageD", SH, (sgn * 0.272, -0.014, 1.580),
              (0.238, 0.188, 0.086), rot=(0, R(34 * sgn), 0), taper=(0.80, 0.86),
              bevel=0.009)
        b.box("NM_PauldronTip_" + side, "NM_Lime", SH, (sgn * 0.360, -0.014, 1.512),
              (0.084, 0.168, 0.062), rot=(0, R(34 * sgn), 0), taper=(0.9, 0.94), bevel=0.005)
        b.box("NM_PauldronLip_" + side, "NM_PlateD", SH, (sgn * 0.268, -0.010, 1.518),
              (0.176, 0.164, 0.048), rot=(0, R(34 * sgn), 0), taper=(0.92, 0.94), bevel=0.005)
        b.box("NM_PauldronRidge_" + side, "NM_Sage", SH, (sgn * 0.250, -0.014, 1.622),
              (0.158, 0.174, 0.024), rot=(0, R(34 * sgn), 0), taper=(0.9, 0.94), bevel=0.003)
        b.box("NM_PauldronSkirt_" + side, "NM_SageD", SH, (sgn * 0.336, -0.012, 1.494),
              (0.066, 0.158, 0.086), rot=(0, R(34 * sgn), 0), taper=(0.86, 0.9), bevel=0.004)
        # blade down the outside of the upper arm, as on the sheet
        b.box("NM_UpArmBlade_" + side, "NM_PlateL", UA, (sgn * 0.312, -0.030, 1.500),
              (0.036, 0.052, 0.150), rot=(0, R(7 * sgn), 0), taper=(0.8, 0.9), bevel=0.003)
        b.dq("NM_Pauldron_%s_Print" % side, SH, "micro_b", (sgn * 0.300, -0.034, 1.628),
             (0.044, 0.058), (sgn * 0.86, -0.36, 0.36))
        # deltoid + upper arm
        b.seg("NM_Deltoid_" + side, "NM_PlateD", UA, (sgn * 0.206, 0.0, SH_Z),
              (sgn * 0.296, 0.0, SH_Z), 0.090, 0.080, ch=0.36)
        b.seg("NM_UpArm_" + side, "NM_MeshD", UA, (sgn * 0.276, 0.0, SH_Z),
              (sgn * 0.470, 0.0, SH_Z), 0.062, 0.056, ch=0.34)
        b.box("NM_UpArmPlate_" + side, "NM_PlateD", UA, (sgn * 0.352, -0.030, 1.556),
              (0.148, 0.086, 0.092), rot=(0, R(3 * sgn), 0), taper=(0.92, 0.92), bevel=0.004)
        b.box("NM_UpArmSleeve_" + side, "NM_Plate", UA, (sgn * 0.366, -0.014, 1.548),
              (0.176, 0.116, 0.126), rot=(0, R(2 * sgn), 0), taper=(0.86, 0.90), bevel=0.005)
        b.dq("NM_UpArmSleeve_%s_Type" % side, UA, "farc", (sgn * 0.366, -0.0755, 1.548),
             (0.120, 0.043), (0, -1, 0))
        b.dq("NM_UpArmSleeve_%s_Micro" % side, UA, "micro_a", (sgn * 0.332, -0.0735, 1.594),
             (0.062, 0.024), (0, -1, 0.2))
        b.dq("NM_UpArm_%s_Cross" % side, UA, "scross", (sgn * 0.352, -0.0745, 1.560),
             (0.046, 0.042), (0, -1, 0))
        b.dq("NM_UpArm_%s_N1" % side, UA, "n1" if False else "h1", (sgn * 0.430, -0.056, 1.538),
             (0.046, 0.036), (0, -1, 0))
        b.box("NM_UpArmBand_" + side, "NM_Lime", UA, (sgn * 0.300, 0.0, 1.520),
              (0.040, 0.128, 0.020), bevel=0.002)
        # elbow: dark ball with a metal cap
        b.ball("NM_Elbow_" + side, "NM_Ink", LA, 0.056, (sgn * 0.492, 0.0, SH_Z),
               scale=(1.0, 1.0, 0.96))
        b.cyl("NM_ElbowCap_" + side, "NM_Metal", LA, 0.034, 0.020, (sgn * 0.492, -0.002, SH_Z),
              rot=(0, R(90), 0), seg=16)
        b.seg("NM_ArmCable_" + side, "NM_RedCable", UA, (sgn * 0.300, 0.058, 1.560),
              (sgn * 0.468, 0.050, 1.512), 0.0070, 0.0062, seg=1)
        b.seg("NM_ArmCableB_" + side, "NM_RedCable", LA, (sgn * 0.516, 0.052, 1.502),
              (sgn * 0.700, 0.044, 1.512), 0.0058, 0.0052, seg=1)
        # forearm: core, gauntlet plate, prints
        b.seg("NM_Forearm_" + side, "NM_MeshD", LA, (sgn * 0.492, 0.0, SH_Z),
              (sgn * 0.744, 0.0, SH_Z), 0.058, 0.048, ch=0.34)
        b.box("NM_Gauntlet_" + side, "NM_Plate", LA, (sgn * 0.604, -0.018, 1.552),
              (0.190, 0.104, 0.102), rot=(0, R(-2 * sgn), 0), taper=(0.92, 0.94), bevel=0.004)
        b.dq("NM_Gauntlet_%s_UESC" % side, LA, "farc", (sgn * 0.604, -0.0725, 1.552),
             (0.110, 0.040), (0, -1, 0))
        b.dq("NM_Gauntlet_%s_Micro" % side, LA, "micro_a", (sgn * 0.552, -0.070, 1.588),
             (0.062, 0.024), (0, -1, 0.2))
        if side == "Left":
            _deck_dock(b, LA)
        else:
            _lamp_port(b, LA)
        b.cyl("NM_Wrist_" + side, "NM_Ink", LA, 0.044, 0.026, (sgn * 0.748, 0.0, SH_Z),
              rot=(0, R(90), 0), seg=16)
        _hand(b, sgn, side, HD)


def _deck_dock(b, LA):
    """Cyberdeck cradle on the outside of the left forearm, screen lit."""
    x = 0.640
    b.box("NM_DockSpine", "NM_Frame", LA, (x, 0.0, 1.594), (0.230, 0.146, 0.014),
          bevel=0.003)
    for sgn, tag in ((1, "b"), (-1, "f")):
        b.box("NM_DockRail_%s" % tag, "NM_PlateD", LA, (x, sgn * 0.078, 1.608),
              (0.222, 0.018, 0.026), bevel=0.003)
        b.box("NM_DockJaw_%s" % tag, "NM_GreyD", LA, (x, sgn * 0.078, 1.628),
              (0.196, 0.014, 0.024), taper=(0.94, 1.0), bevel=0.003)
        b.box("NM_DockClamp_%s" % tag, "NM_Lime", LA, (0.522, sgn * 0.066, 1.626),
              (0.026, 0.030, 0.016), rot=(0, 0, R(10 * sgn)), bevel=0.002)
    b.box("NM_DockStop", "NM_Frame", LA, (0.512, 0.0, 1.610), (0.016, 0.150, 0.044),
          bevel=0.003)
    # the module itself: pale slab with the lit screen on its outer face
    b.box("NM_DockModule", "NM_Grey", LA, (0.640, 0.0, 1.632), (0.164, 0.106, 0.038),
          taper=(0.97, 0.97), bevel=0.003)
    b.dq("NM_DockScreen", LA, "screen", (0.640, 0.0, 1.6525), (0.142, 0.078), (0, 0, 1))
    b.box("NM_DockModuleEdge", "NM_Frame", LA, (0.556, 0.0, 1.632), (0.014, 0.110, 0.042),
          bevel=0.002)
    b.box("NM_DockLED", "NM_GreenGlow", LA, (0.734, 0.0, 1.626), (0.026, 0.014, 0.008),
          bevel=0.0006)
    b.dq("NM_Dock_Mark", LA, "h1", (0.470, 0.0, 1.590), (0.030, 0.040), (0, -1, 0))


def _lamp_port(b, LA):
    """Right forearm: the small UESC lamp, and the tendril port other threads dock to."""
    b.box("NM_LampPlate", "NM_Grey", LA, (-0.612, -0.030, 1.560), (0.106, 0.058, 0.076),
          rot=(0, R(2), 0), taper=(0.94, 0.96), bevel=0.003)
    b.dq("NM_Lamp_Print", LA, "lamp", (-0.612, -0.0605, 1.560), (0.096, 0.066), (0, -1, 0))
    b.box("NM_LampGlow", "NM_GreenGlow", LA, (-0.612, -0.064, 1.622), (0.030, 0.010, 0.008),
          bevel=0.0008)
    # tendril port: brass socket with a collar, cap and two guide blades
    b.cyl("NM_PortCollar", "NM_Frame", LA, 0.030, 0.026, (-0.676, -0.048, 1.548),
          rot=(R(90), 0, 0), seg=18)
    b.cyl("NM_PortSocket", "NM_Gold", LA, 0.022, 0.018, (-0.676, -0.062, 1.548),
          rot=(R(90), 0, 0), seg=16)
    b.cyl("NM_PortHole", "NM_Ink", LA, 0.013, 0.014, (-0.676, -0.070, 1.548),
          rot=(R(90), 0, 0), seg=14)
    b.cyl("NM_PortRing", "NM_GreenGlow", LA, 0.0245, 0.004, (-0.676, -0.0685, 1.548),
          rot=(R(90), 0, 0), seg=18)
    for i, dy in enumerate((-0.024, 0.024)):
        b.box("NM_PortBlade%d" % i, "NM_PlateD", LA, (-0.676 + dy * 0.0, -0.040 + dy, 1.522),
              (0.036, 0.012, 0.048), bevel=0.002)
    b.dq("NM_Port_Label", LA, "port", (-0.676, -0.0335, 1.508), (0.048, 0.026), (0, -1, 0))


def _hand(b, sgn, side, HD):
    palm0 = Vector((sgn * 0.760, 0.0, SH_Z))
    palm1 = Vector((sgn * 0.852, 0.0, SH_Z))
    b.seg("NM_Palm_" + side, "NM_MeshD", HD, tuple(palm0), tuple(palm1), 0.054, 0.052,
          ch=0.55, seg=1)
    b.box("NM_HandBack_" + side, "NM_PlateD", HD, (sgn * 0.806, -0.004, 1.578),
          (0.112, 0.112, 0.028), taper=(0.94, 0.94), bevel=0.004)
    b.box("NM_Knuckle_" + side, "NM_PlateD", HD, (sgn * 0.842, -0.002, 1.584),
          (0.038, 0.100, 0.030), taper=(0.92, 0.92), bevel=0.004)
    for f in ("Index", "Middle", "Ring", "Little"):
        for i, (seg, hb, tb) in enumerate((("Proximal", f + "Proximal", f + "Intermediate"),
                                          ("Intermediate", f + "Intermediate", f + "Distal"),
                                          ("Distal", f + "Distal", None))):
            a = Vector(J[side + hb][1])
            c = Vector(J[side + tb][1]) if tb else a + Vector((sgn * 0.030, 0, -0.004))
            c = a + (c - a) * 0.86
            r = max(0.0116, 0.0182 - i * 0.0028)
            b.seg("NM_%s%s%s" % (side, f, seg), "NM_MeshD" if i else "NM_PlateD",
                  side + f + seg, tuple(a), tuple(c), r, r * 0.90, ch=0.55, seg=1,
                  bevel=0.0016)
    for i, (hb, tb) in enumerate((("ThumbMetacarpal", "ThumbProximal"),
                                 ("ThumbProximal", "ThumbDistal"),
                                 ("ThumbDistal", None))):
        a = Vector(J[side + hb][1]) + Vector((sgn * 0.012, -0.018, 0.0))
        c = Vector(J[side + tb][1]) if tb else a + Vector((sgn * 0.024, -0.014, -0.002))
        c = a + (c - a) * 0.88
        r = max(0.0108, 0.0188 - i * 0.0032)
        b.seg("NM_%sThumb%d" % (side, i), "NM_PlateD" if i == 0 else "NM_MeshD",
              side + hb, tuple(a), tuple(c), r, r * 0.90, ch=0.55, seg=1, bevel=0.0016)


# ------------------------------------------------------------------- legs ----
def legs(b):
    for sgn, side in ((1, "Left"), (-1, "Right")):
        UL, LL, FT, TO = side + "UpperLeg", side + "LowerLeg", side + "Foot", side + "Toes"
        # thigh: structural core + the big printed armour mass over it
        b.loft("NM_Thigh_" + side, "NM_MeshD", UL, [
            (0.566, 0.104, 0.116, sgn * 0.146, -0.002),
            (0.680, 0.110, 0.122, sgn * 0.144, -0.002),
            (0.800, 0.118, 0.132, sgn * 0.140, 0.000),
            (0.930, 0.140, 0.152, sgn * 0.136, 0.000),
            (1.000, 0.152, 0.164, sgn * 0.132, 0.002)], ch=0.34)
        b.loft("NM_ThighPlate_" + side, "NM_Plate", UL, [
            (0.686, 0.132, 0.140, sgn * 0.150, -0.014),
            (0.744, 0.156, 0.172, sgn * 0.149, -0.010),
            (0.824, 0.170, 0.186, sgn * 0.142, -0.005),
            (0.918, 0.174, 0.188, sgn * 0.136, 0.000),
            (0.998, 0.152, 0.168, sgn * 0.132, 0.002)], ch=0.30)
        # thigh prints
        b.dq("NM_Thigh_%s_Glyph" % side, UL, "tplate", (sgn * 0.108, -0.104, 0.884),
             (0.070, 0.076), (0, -1, 0.04))
        b.dq("NM_Thigh_%s_Arrows" % side, UL, "arrows", (sgn * 0.130, -0.080, 0.958),
             (0.062, 0.022), (0, -1, 0.30))
        b.dq("NM_Thigh_%s_Micro" % side, UL, "micro_b", (sgn * 0.186, -0.048, 0.926),
             (0.036, 0.058), (sgn, -0.6, 0))
        b.dq("NM_Thigh_%s_QR" % side, UL, "qr_plate", (sgn * 0.196, -0.020, 0.876),
             (0.052, 0.052), (sgn, -0.2, 0))
        if side == "Right":
            b.dq("NM_Thigh_R_AIO", UL, "aio", (-0.062, -0.108, 0.812), (0.020, 0.100),
                 (0, -1, 0.04))
            b.dq("NM_Thigh_R_BackHaz", UL, "hazard", (-0.150, 0.094, 0.900), (0.070, 0.062),
                 (0, 1, 0))
        else:
            b.dq("NM_Thigh_L_Back" "N6", UL, "n6", (0.144, 0.096, 0.896), (0.074, 0.030),
                 (0, 1, 0))
        b.box("NM_ThighSeam_%s" % side, "NM_Ink", UL, (sgn * 0.196, -0.070, 0.860),
              (0.006, 0.020, 0.290), rot=(0, R(2 * sgn), 0), bevel=0.0006)
        b.box("NM_ThighSeamB_%s" % side, "NM_Ink", UL, (sgn * 0.120, -0.096, 0.776),
              (0.130, 0.014, 0.006), bevel=0.0006)
        # knee: ball, cap with the N label
        b.ball("NM_KneeBall_" + side, "NM_Ink", LL, 0.048, (sgn * 0.146, 0.006, 0.576),
               scale=(1.0, 1.0, 0.94))
        b.box("NM_KneeCap_" + side, "NM_PlateL", LL, (sgn * 0.148, -0.056, 0.618),
              (0.104, 0.052, 0.124), rot=(R(-4), 0, 0), taper=(0.80, 0.88), bevel=0.005)
        b.dq("NM_Knee_%s_N" % side, LL, "n4" if side == "Left" else "n3",
             (sgn * 0.148, -0.0865, 0.622), (0.072, 0.058), (0, -1, 0))
        # calf + shin plate + the red cable channel at the back
        b.loft("NM_Calf_" + side, "NM_Plate", LL, [
            (0.236, 0.084, 0.096, sgn * 0.156, 0.002),
            (0.330, 0.096, 0.112, sgn * 0.152, 0.000),
            (0.430, 0.110, 0.132, sgn * 0.148, -0.004),
            (0.528, 0.116, 0.138, sgn * 0.146, 0.000),
            (0.578, 0.108, 0.126, sgn * 0.146, 0.002)], ch=0.30)
        b.box("NM_ShinPlate_" + side, "NM_PlateL", LL, (sgn * 0.150, -0.062, 0.400),
              (0.094, 0.036, 0.250), rot=(R(1), 0, 0), taper=(0.78, 0.92), bevel=0.004)
        b.dq("NM_Shin_%s_Glyph" % side, LL, "glyph3", (sgn * 0.150, -0.0815, 0.396),
             (0.062, 0.116), (0, -1, 0))
        b.box("NM_ShinSeam_%s" % side, "NM_Ink", LL, (sgn * 0.150, -0.080, 0.300),
              (0.096, 0.010, 0.006), bevel=0.0006)
        b.box("NM_CalfChannel_" + side, "NM_Ink", LL, (sgn * 0.150, 0.056, 0.404),
              (0.074, 0.040, 0.246), taper=(0.9, 0.94), bevel=0.003)
        for k in range(4):
            dx = (k - 1.5) * 0.016
            b.seg("NM_CalfCable_%s%d" % (side, k), "NM_RedCable", LL,
                  (sgn * 0.150 + dx, 0.070, 0.500), (sgn * 0.150 + dx * 0.9, 0.066, 0.318),
                  0.0060, 0.0058, seg=1)
            b.box("NM_CalfRib_%s%d" % (side, k), "NM_Frame", LL,
                  (sgn * 0.150 + dx, 0.076, 0.300), (0.012, 0.010, 0.052), bevel=0.001)
        b.box("NM_CalfFrame_" + side, "NM_PlateD", LL, (sgn * 0.150, 0.072, 0.290),
              (0.078, 0.014, 0.046), bevel=0.002)
        # ankle: thin piston with a pale stripe
        b.cyl("NM_Ankle_" + side, "NM_Ink", FT, 0.040, 0.058, (sgn * 0.156, 0.004, 0.214),
              rot=(0, R(90), 0), seg=18)
        b.box("NM_AnkleBar_" + side, "NM_PlateD", FT, (sgn * 0.156, -0.030, 0.216),
              (0.040, 0.022, 0.056), bevel=0.002)
        b.dq("NM_Ankle_%s_Mark" % side, FT, "micro_b", (sgn * 0.156, -0.0415, 0.216),
             (0.026, 0.044), (0, -1, 0))
        _boot(b, sgn, side, FT, TO)


def _boot(b, sgn, side, FT, TO):
    """Cream boot: dark shell over a thick pale sole, black crosses, lime toe tab."""
    b.box("NM_BootShaft_" + side, "NM_PlateD", FT, (sgn * 0.156, 0.000, 0.170),
          (0.132, 0.132, 0.116), taper=(0.94, 0.96), bevel=0.004)
    b.box("NM_BootShell_" + side, "NM_PlateD", FT, (sgn * 0.156, -0.034, 0.116),
          (0.152, 0.246, 0.100), rot=(R(-2), 0, 0), taper=(0.94, 0.90), bevel=0.005)
    b.box("NM_BootInstep_" + side, "NM_Plate", FT, (sgn * 0.156, -0.058, 0.156),
          (0.104, 0.086, 0.048), rot=(R(-12), 0, 0), taper=(0.94, 0.96), bevel=0.003)
    # thick pale sole slab, wraparound
    b.box("NM_Sole_" + side, "NM_Rubber", FT, (sgn * 0.156, -0.030, 0.044),
          (0.152, 0.262, 0.062), rot=(R(-1), 0, 0), taper=(0.96, 0.98), bevel=0.004)
    b.box("NM_SoleLip_" + side, "NM_GreyD", FT, (sgn * 0.156, -0.030, 0.009),
          (0.158, 0.268, 0.018), taper=(0.94, 0.96), bevel=0.002)
    b.box("NM_SoleEdge_" + side, "NM_GreyD", FT, (sgn * 0.156, -0.126, 0.030),
          (0.128, 0.026, 0.032), rot=(R(-6), 0, 0), bevel=0.002)
    # heel counter slab with the black cross
    b.box("NM_Heel_" + side, "NM_Grey", FT, (sgn * 0.156, 0.040, 0.086),
          (0.136, 0.098, 0.104), rot=(R(7), 0, 0), taper=(0.94, 0.96), bevel=0.004)
    b.dq("NM_Heel_%s_Checks" % side, FT, "checks", (sgn * 0.156, 0.0825, 0.116),
         (0.100, 0.030), (0, 0.6, 1))
    b.dq("NM_Heel_%s_Cross" % side, FT, "bootx", (sgn * 0.156, 0.0905, 0.086),
         (0.096, 0.084), (0, 1, 0))
    b.dq("NM_Heel_%s_CrossOut" % side, FT, "bootx", (sgn * 0.2245, 0.040, 0.086),
         (0.060, 0.086), (sgn, 0, 0))
    # toe: pale toe cap and the raised cross plates
    b.box("NM_ToeCap_" + side, "NM_GreyD", TO, (sgn * 0.156, -0.148, 0.046),
          (0.132, 0.070, 0.044), rot=(R(-4), 0, 0), taper=(0.94, 0.96), bevel=0.003)
    b.box("NM_ToeCrossV_" + side, "NM_Grey", TO, (sgn * 0.156, -0.164, 0.082),
          (0.020, 0.014, 0.044), bevel=0.0015)
    for i, (dx, dz) in enumerate(((-0.028, 0.0), (0.028, 0.0), (0.0, 0.026))):
        b.box("NM_ToeCross_%s%d" % (side, i), "NM_Grey", TO,
              (sgn * 0.156 + dx, -0.164, 0.082 + dz), (0.024, 0.013, 0.012), bevel=0.0015)
    b.box("NM_ToeTab_" + side, "NM_Lime", TO, (sgn * 0.156, -0.170, 0.030),
          (0.044, 0.012, 0.028), bevel=0.0015)
    b.dq("NM_Toe_%s_Mark" % side, TO, "checks", (sgn * 0.156, -0.182, 0.062),
         (0.058, 0.026), (0, -1, -0.1))


# ------------------------------------------------------------------ holster --
def holster(b):
    sgn = -1
    b.box("NM_HolsterPocket", "NM_PlateD", "Hips", (sgn * 0.178, 0.062, 0.918),
          (0.030, 0.148, 0.186), rot=(0, R(-5), R(3)), bevel=0.004)
    b.box("NM_HolsterTablet", "NM_Deck_Shell", "Hips", (sgn * 0.196, 0.062, 0.958),
          (0.014, 0.136, 0.048), rot=(0, R(-5), R(3)), bevel=0.003)
    b.box("NM_HolsterCradle", "NM_Frame", "Hips", (sgn * 0.196, 0.062, 0.856),
          (0.024, 0.140, 0.036), rot=(0, R(-5), 0), bevel=0.003)
    b.box("NM_HolsterCatch", "NM_Lime", "Hips", (sgn * 0.186, -0.008, 0.952),
          (0.020, 0.028, 0.026), bevel=0.002)
    b.dq("NM_HolsterMark", "Hips", "vent", (sgn * 0.2085, 0.062, 0.986), (0.028, 0.016),
         (-1, 0, 0))


# -------------------------------------------------------------------- build --
def build():
    b = Body()
    head(b)
    pack(b)
    chest(b)
    waist(b)
    hips(b)
    arms(b)
    legs(b)
    holster(b)
    import nm_dagger
    nm_dagger.add_sheath(b)
    return b.objs


if __name__ == "__main__":
    print("nm_body is a module; run build_neuromancer.py")
