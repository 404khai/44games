"""WARDEN enemy body builder: four archetypes from one parametric hard-surface kit.

Construction language (Killshot/Sentinel): a graphite frame carries the silhouette,
white armour shells are pushed *into* it so no air gaps show, joint cups are flared
on the child bone so every pivot stays closed, and printed decal panels / modelled
hazard strips / bolts / scored fractures carry the graphic layer.
"""
import math
from mathutils import Vector, Matrix
import bpy

R = math.radians

# ------------------------------------------------------------------ params ---
P = {
    'scout': dict(cw=0.140, cd=0.106, ww=0.098, wd=0.080, pw=0.104, th=0.044, td=0.047,
                  sh=0.038, sd=0.043, aw=0.047, fw=0.044, hw=0.079, hd=0.087, hz=1.930,
                  pwx=0.052, pwy=0.092, pwz=0.068, boot=0.050, collar=0.042, neck_r=0.040),
    'gunner': dict(cw=0.216, cd=0.152, ww=0.170, wd=0.126, pw=0.176, th=0.076, td=0.082,
                   sh=0.070, sd=0.076, aw=0.068, fw=0.064, hw=0.106, hd=0.108, hz=1.890,
                   pwx=0.090, pwy=0.166, pwz=0.132, boot=0.062, collar=0.066, neck_r=0.056),
    'marksman': dict(cw=0.152, cd=0.114, ww=0.108, wd=0.088, pw=0.110, th=0.048, td=0.051,
                     sh=0.041, sd=0.046, aw=0.049, fw=0.046, hw=0.075, hd=0.101, hz=1.895,
                     pwx=0.058, pwy=0.104, pwz=0.080, boot=0.052, collar=0.046, neck_r=0.041),
    'id_officer': dict(cw=0.176, cd=0.124, ww=0.124, wd=0.096, pw=0.134, th=0.055, td=0.059,
                       sh=0.049, sd=0.054, aw=0.050, fw=0.047, hw=0.087, hd=0.097, hz=1.935,
                       pwx=0.068, pwy=0.122, pwz=0.096, boot=0.056, collar=0.052, neck_r=0.045),
}
SCALE = {'scout': 0.97, 'gunner': 1.04, 'marksman': 1.02, 'id_officer': 1.06}


class K:
    """Kit: dimensions are given in template units and multiplied by S."""

    def __init__(self, arch, S, p):
        self.arch, self.S, self.p = arch, S, p
        self.objs = []

    def _v(self, c):
        return Vector(c) * self.S

    def loft(self, name, mat, bone, stations, axis='Z', **kw):
        st = []
        for s in stations:
            s = list(s) + [0, 0]
            st.append(tuple(x * self.S for x in s[:5]))
        o = loft(name, mat, bone, st, axis, **kw)
        self.objs.append(o)
        return o

    def box(self, name, mat, bone, center, size, rot=(0, 0, 0), **kw):
        o = box(name, mat, bone, self._v(center), tuple(x * self.S for x in size), rot, **kw)
        self.objs.append(o)
        return o

    def cyl(self, name, mat, bone, r, h, center, rot=(0, 0, 0), **kw):
        o = cyl(name, mat, bone, r * self.S, h * self.S, self._v(center), rot, **kw)
        self.objs.append(o)
        return o

    def ball(self, name, mat, bone, r, center, scale=(1, 1, 1), seg=14):
        o = ball(name, mat, bone, r * self.S, self._v(center), scale, seg)
        self.objs.append(o)
        return o

    def bolt(self, name, bone, center, r=0.005, h=0.006, rot=(0, 0, 0)):
        o = bolt(name, "EN_Metal", bone, self._v(center), r * self.S, h * self.S, rot)
        self.objs.append(o)
        return o

    def decal(self, name, bone, rect, center, size, facing='front', tilt=0.0):
        o = decal(name, self.arch, bone, rect, self._v(center),
                  (size[0] * self.S, size[1] * self.S), facing, tilt, 0.0022 * self.S)
        self.objs.append(o)
        return o

    def hazard(self, name, bone, center, length, height, facing='front', n=5):
        nx = {'front': Vector((0, -1, 0)), 'back': Vector((0, 1, 0)),
              'left': Vector((1, 0, 0)), 'right': Vector((-1, 0, 0))}[facing]
        uax = {'front': Vector((1, 0, 0)), 'back': Vector((-1, 0, 0)),
               'left': Vector((0, 1, 0)), 'right': Vector((0, -1, 0))}[facing]
        c = self._v(center)
        seg = length / n
        for i in range(n):
            mat = "EN_Hazard" if i % 2 == 0 else "EN_Ink"
            p = (c + uax * (-length * self.S / 2 + seg * self.S * (i + 0.5))) / self.S
            self.box("%s_%d" % (name, i), mat, bone,
                     tuple(p + nx * 0.002), (seg * 0.99, 0.004, height), (0, 0, 0),
                     bevel=0.0, seg=1)

    def crack(self, name, bone, pts, w=0.0045, facing='front', depth=0.002):
        nx = {'front': Vector((0, -1, 0)), 'left': Vector((1, 0, 0)),
              'right': Vector((-1, 0, 0)), 'back': Vector((0, 1, 0))}[facing]
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            a, b = Vector(a), Vector(b)
            mid = (a + b) / 2
            d = b - a
            ang = math.degrees(math.atan2(d.z, d.x))
            self.box("%s_%d" % (name, i), "EN_Ink", bone,
                     tuple(mid + nx * depth), (d.length, 0.003, w), (0, -ang, 0),
                     bevel=0.0, seg=1)

    def seg(self, name, mat, bone, p0, p1, r0, r1=None, bevel=0.002, ch=0.30, seg=1):
        """Chamfered segment between two joint points (end radii)."""
        a, b = Vector(p0), Vector(p1)
        r1 = r0 if r1 is None else r1
        ax = (b - a).normalized()
        up = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((0, 1, 0))
        u = up.cross(ax).normalized()
        v = ax.cross(u).normalized()
        L = (b - a).length
        secs = []
        for t, rr in ((0.0, r0), (L, r1)):
            c = a + ax * t
            secs.append((tuple(c * self.S), 2 * rr * self.S, 2 * rr * self.S, u, v))
        o = loft_pts(name, mat, bone, secs, bevel=bevel * self.S, ch=ch, seg=seg)
        self.objs.append(o)
        return o

    def cup(self, name, mat, bone, joint, toward, r_big, r_small, length, bevel=0.002):
        """Flared socket centred on a joint, opening toward `toward` — seals a pivot."""
        a = Vector(joint)
        ax = (Vector(toward) - a).normalized()
        up = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((0, 1, 0))
        u = up.cross(ax).normalized()
        v = ax.cross(u).normalized()
        secs = []
        for t, rr in ((0.0, r_big), (length * 0.55, r_big * 0.94), (length, r_small)):
            c = a + ax * t
            secs.append((tuple(c * self.S), 2 * rr * self.S, 2 * rr * self.S, u, v))
        o = loft_pts(name, mat, bone, secs, bevel=bevel * self.S, ch=0.3, seg=seg_d(1))
        self.objs.append(o)
        return o

    def loft_along(self, name, mat, bone, p0, p1, r, bevel=0.002):
        return self.seg(name, mat, bone, p0, p1, r * 1.04, r * 0.86, bevel)


def seg_d(n):
    return n



def build(arch):
    p = P[arch]
    S = SCALE[arch]
    k = K(arch, S, p)
    cw, cd, ww, wd, pw = p['cw'], p['cd'], p['ww'], p['wd'], p['pw']
    th, td, sh, sd, aw, fw = p['th'], p['td'], p['sh'], p['sd'], p['aw'], p['fw']
    hw, hd, hz = p['hw'], p['hd'], p['hz']

    # =================================================================== pelvis
    k.loft("Pelvis_Mass", "EN_Frame", "Hips",
           [(0.884, 2 * pw * 0.94, 2 * wd * 0.94), (0.948, 2 * pw * 1.02, 2 * wd * 1.04),
            (1.032, 2 * pw * 0.96, 2 * wd * 0.98)], bevel=0.005)
    k.loft("Belt", "EN_Frame", "Hips",
           [(1.008, 2 * pw * 1.10, 2 * wd * 1.12), (1.064, 2 * pw * 1.10, 2 * wd * 1.12)],
           bevel=0.004)
    k.decal("Belt_Panel", "Hips", "belt", (0, -wd * 1.12 - 0.001, 1.036), (0.112, 0.049))
    k.box("Belt_Buckle", "EN_Plate_Orange", "Hips", (0, -wd * 1.14, 1.010),
          (0.044, 0.022, 0.024), bevel=0.003)
    k.loft("Pelvis_Skirt", "EN_Plate_Slate", "Hips",
           [(0.900, 2 * pw * 1.06, 2 * wd * 1.06), (0.972, 2 * pw * 1.10, 2 * wd * 1.10)],
           bevel=0.005, ch=0.30)
    k.hazard("Pelvis_Haz", "Hips", (0, -wd * 1.12, 0.893), 0.068, 0.011, 'front', 5)
    for sgn, side in ((1, 'L'), (-1, 'R')):
        k.bolt("Bolt_Pelvis_%s" % side, "Hips", (sgn * pw * 0.66, -wd * 1.11, 0.964))

    # ================================================================= abdomen
    k.loft("Cuirass", "EN_Plate_Slate", "Chest",
           [(1.048, 2 * ww * 1.10, 2 * wd * 1.14), (1.140, 2 * ww * 1.14, 2 * wd * 1.18),
            (1.240, 2 * cw * 1.00, 2 * cd * 1.02), (1.330, 2 * cw * 1.12, 2 * cd * 1.10),
            (1.430, 2 * cw * 1.10, 2 * cd * 1.06), (1.505, 2 * cw * 0.96, 2 * cd * 0.96)],
           bevel=0.006, ch=0.30)
    # rib bands seated into the shell (dark, proud 4 mm)
    for i, (z0, z1) in enumerate(((1.096, 1.140), (1.168, 1.212))):
        w0 = 2 * ww * 1.14
        k.loft("Ab_Band_%d" % i, "EN_Frame", "Spine",
               [(z0, w0, 2 * wd * 1.20), (z1, w0, 2 * wd * 1.20)], bevel=0.004)
    k.box("Chest_Print", "EN_Plate_White", "Chest", (0, -cd * 1.02, 1.352),
          (2 * cw * 0.86, cd * 0.26, 0.180), bevel=0.004, taper=(0.96, 1.0))
    k.decal("Chest_Panel", "Chest", "chest", (0, -cd * 1.02 - cd * 0.13 - 0.002, 1.352),
            (0.190, 0.149))
    k.box("Chest_Print_B", "EN_Plate_White", "Chest", (0, cd * 1.00, 1.350),
          (2 * cw * 0.84, cd * 0.24, 0.176), bevel=0.004, taper=(0.96, 1.0))
    k.decal("Back_Panel", "Chest", "back", (0, cd * 1.00 + cd * 0.12 + 0.002, 1.350),
            (0.186, 0.146), 'back')
    k.hazard("Cuirass_Haz", "Chest", (-cw * 0.90, -cd * 1.10, 1.286), 0.078, 0.016, 'front', 5)
    for sgn, side in ((1, 'L'), (-1, 'R')):
        k.box("Torso_Band_%s" % side, "EN_Plate_Orange", "Chest",
              (sgn * cw * 0.94, -cd * 0.30, 1.398), (cw * 0.22, cd * 1.26, 0.062), bevel=0.004)
    for sgn, side in ((1, 'L'), (-1, 'R')):
        k.bolt("Bolt_Chest_%s" % side, "Chest", (sgn * cw * 0.92, -cd * 0.74, 1.428))
        k.bolt("Bolt_ChestB_%s" % side, "Chest", (sgn * cw * 0.92, -cd * 0.74, 1.286))
    # torn plate: dark hole, exposed internal structure, scorched rim, jagged shards
    k.box("Tear_Hole", "EN_Frame", "Chest", (-cw * 0.70, -cd * 1.06, 1.360),
          (0.086, 0.030, 0.074), (0, 0, 14), bevel=0.002)
    k.box("Tear_Inner", "EN_Gunmetal", "Chest", (-cw * 0.70, -cd * 1.02, 1.360),
          (0.062, 0.026, 0.050), (0, 0, 14), bevel=0.001)
    k.box("Tear_Rib_A", "EN_Metal", "Chest", (-cw * 0.70, -cd * 1.045, 1.372),
          (0.058, 0.012, 0.010), (0, 0, 24), bevel=0.001)
    k.box("Tear_Rib_B", "EN_Metal", "Chest", (-cw * 0.70, -cd * 1.045, 1.348),
          (0.052, 0.012, 0.009), (0, 0, -18), bevel=0.001)
    for i, (dx, dz, ang, ln) in enumerate(((-0.050, 0.030, 26, 0.044), (0.048, 0.036, -22, 0.038),
                                          (0.052, -0.030, 12, 0.034), (-0.046, -0.034, -34, 0.030))):
        k.box("Tear_Shard_%d" % i, "EN_Plate_Slate", "Chest",
              (-cw * 0.70 + dx, -cd * 1.055, 1.360 + dz), (ln, 0.014, 0.016), (0, 0, ang),
              bevel=0.001)
    k.box("Tear_Scorch", "EN_Scorch", "Chest", (-cw * 0.70, -cd * 1.045, 1.414),
          (0.100, 0.010, 0.030), (0, 0, 14), bevel=0.001)
    k.box("Tear_Scorch_B", "EN_Scorch", "Chest", (-cw * 0.70, -cd * 1.045, 1.306),
          (0.092, 0.010, 0.024), (0, 0, 14), bevel=0.001)
    k.crack("Crack_Chest", "Chest",
            [(-cw * 0.86, -cd * 1.11, 1.414), (-cw * 0.62, -cd * 1.12, 1.380),
             (-cw * 0.74, -cd * 1.12, 1.340), (-cw * 0.56, -cd * 1.11, 1.304)],
            w=0.009, facing='front', depth=0.004)

    # collar / trapezius yoke: carries the shoulders up to the neck
    k.loft("Gorget", "EN_Plate_Slate", "UpperChest",
           [(1.448, 2 * cw * 0.94, 2 * cd * 0.90), (1.536, 2 * cw * 0.78, 2 * cd * 0.76),
            (1.612, 2 * cw * 0.56, 2 * cd * 0.62), (1.660, 2 * cw * 0.44, 2 * cd * 0.50)],
           bevel=0.006, ch=0.34)
    for sgn, side in ((1, 'L'), (-1, 'R')):
        k.seg("Yoke_%s" % side, "EN_Plate_Slate", "UpperChest",
              (sgn * 0.115, 0.002, 1.512), (sgn * 0.232, 0.002, 1.542),
              cd * 0.62, cd * 0.52, bevel=0.004, ch=0.34)
    k.box("Gorget_Orange", "EN_Plate_Orange", "UpperChest", (0, -cd * 0.74, 1.470),
          (2 * cw * 0.52, 0.030, 0.026), bevel=0.003)
    k.hazard("Gorget_Haz", "UpperChest", (cw * 0.56, -cd * 0.70, 1.474), 0.058, 0.013,
             'front', 4)

    # backpack mass
    if arch == 'gunner':
        k.box("Hopper", "EN_Plate_Slate", "Chest", (0, cd * 1.42, 1.360),
              (0.236, 0.150, 0.240), bevel=0.008, taper=(0.90, 0.94))
        k.box("Hopper_Band", "EN_Plate_Orange", "Chest", (0, cd * 1.80, 1.300),
              (0.240, 0.014, 0.034), bevel=0.003)
        k.hazard("Hopper_Haz", "Chest", (0, cd * 1.80, 1.238), 0.170, 0.020, 'back', 7)
        for sgn in (1, -1):
            k.cyl("Hopper_Pipe_%d" % sgn, "EN_Gunmetal", "Chest", 0.015, 0.090,
                  (sgn * 0.060, cd * 1.86, 1.398), (90, 0, 0))
    elif arch == 'scout':
        k.box("Pack", "EN_Plate_Slate", "Chest", (0, cd * 1.44, 1.352),
              (0.150, 0.082, 0.210), bevel=0.006, taper=(0.88, 0.90))
        k.box("Pack_Fin", "EN_Plate_Orange", "Chest", (0, cd * 1.84, 1.400),
              (0.018, 0.050, 0.130), bevel=0.002)
    elif arch == 'marksman':
        k.box("Pack", "EN_Plate_Slate", "Chest", (0, cd * 1.50, 1.348),
              (0.170, 0.090, 0.220), bevel=0.006, taper=(0.86, 0.92))
        k.cyl("Pack_Mast", "EN_Gunmetal", "Chest", 0.007, 0.250,
              (-hw * 0.66, cd * 1.94, 1.470))
        k.box("Pack_Mast_Fin", "EN_Plate_Orange", "Chest",
              (-hw * 0.66, cd * 1.94, 1.592), (0.012, 0.028, 0.040), bevel=0.002)
    else:
        k.box("Pack", "EN_Plate_Slate", "Chest", (0, cd * 1.52, 1.352),
              (0.180, 0.092, 0.226), bevel=0.006, taper=(0.88, 0.92))
        k.box("Pack_Band", "EN_Plate_Magenta", "Chest", (0, cd * 1.96, 1.298),
              (0.184, 0.012, 0.030), bevel=0.002)

    # ==================================================================== neck
    k.cyl("Neck_Core", "EN_Frame", "Neck", p['neck_r'], 0.130, (0, 0, 1.628))
    k.loft("Neck_Ring", "EN_Plate_Slate", "Neck",
           [(1.596, p['collar'] * 2.2, p['collar'] * 2.1),
            (1.626, p['collar'] * 1.9, p['collar'] * 1.8)], bevel=0.004)

    # ==================================================================== head
    k.loft("Helmet", "EN_Plate_Slate", "Head",
           [(1.646, 2 * hw * 0.98, 2 * hd * 0.98), (1.688, 2 * hw * 1.04, 2 * hd * 1.03),
            (hz - 0.048, 2 * hw * 1.00, 2 * hd * 0.98), (hz, 2 * hw * 0.68, 2 * hd * 0.64)],
           bevel=0.006, ch=0.26)
    k.box("Face_Plate", "EN_Frame", "Head", (0, -hd * 0.84, 1.740),
          (2 * hw * 0.78, 0.036, 0.108), bevel=0.004)
    k.box("Jaw", "EN_Frame", "Head", (0, -hd * 0.54, 1.672),
          (2 * hw * 0.86, 0.090, 0.048), bevel=0.004, taper=(0.86, 0.92))
    for i, z in enumerate((1.714, 1.742, 1.770)):
        k.box("Face_Slat_%d" % i, "EN_Plate_Orange" if i == 1 else "EN_Gunmetal", "Head",
              (0, -hd * 0.84 - 0.020, z), (2 * hw * 0.56, 0.010, 0.013), bevel=0.0012, seg=1)
    for sgn in (1, -1):
        k.box("Face_Gate_%d" % sgn, "EN_Plate_Orange", "Head",
              (sgn * hw * 0.34, -hd * 0.84 - 0.019, 1.742), (0.012, 0.008, 0.080),
              bevel=0.001, seg=1)
    k.decal("Helmet_Decal_L", "Head", "helmet", (hw * 1.02, 0.008, 1.796),
            (0.088, 0.033), 'left')
    k.decal("Helmet_Decal_R", "Head", "helmet", (-hw * 1.02, 0.008, 1.796),
            (0.088, 0.033), 'right')
    k.box("Occiput", "EN_Plate_Slate", "Head", (0, hd * 0.82, 1.712),
          (2 * hw * 0.90, 0.038, 0.096), bevel=0.005)

    if arch == 'scout':
        for sgn in (1, -1):
            k.box("Fin_%d" % sgn, "EN_Plate_Slate", "Head",
                  (sgn * hw * 0.54, hd * 0.36, hz - 0.036), (0.014, 0.128, 0.046),
                  (-24, 0, sgn * 7), bevel=0.002)
        k.box("Crown_Ridge", "EN_Plate_Orange", "Head", (0, -hd * 0.16, hz - 0.020),
              (0.018, 2 * hd * 0.82, 0.022), bevel=0.002)
    elif arch == 'gunner':
        k.box("Brow", "EN_Plate_Slate", "Head", (0, -hd * 0.78, 1.794),
              (2 * hw * 0.98, 0.062, 0.044), bevel=0.005, taper=(0.92, 1.0))
        for sgn in (1, -1):
            k.cyl("Rebreather_%d" % sgn, "EN_Gunmetal", "Head", 0.018, 0.058,
                  (sgn * hw * 0.80, -hd * 0.60, 1.700), (0, 90, 0))
        k.box("Crown_Plate", "EN_Plate_Slate", "Head", (0, 0, hz - 0.020),
              (2 * hw * 0.76, 2 * hd * 0.62, 0.026), bevel=0.004)
        k.bolt("Bolt_Crown_L", "Head", (hw * 0.52, -hd * 0.26, hz - 0.002))
        k.bolt("Bolt_Crown_R", "Head", (-hw * 0.52, -hd * 0.26, hz - 0.002))
    elif arch == 'marksman':
        k.box("Cowl", "EN_Plate_White", "Head", (0, -hd * 0.48, 1.818),
              (2 * hw * 1.06, 0.230, 0.044), (-7, 0, 0), bevel=0.004)
        k.box("Cowl_Ridge", "EN_Plate_Orange", "Head", (0, -hd * 0.96, 1.826),
              (0.016, 0.026, 0.030), (-7, 0, 0), bevel=0.002)
        k.box("Back_Spar", "EN_Gunmetal", "Chest", (0, cd * 1.10, 1.560),
              (0.036, 0.030, 0.230), (12, 0, 0), bevel=0.003)
        k.box("Back_Spar_Fin", "EN_Plate_Slate", "Chest", (0, cd * 1.24, 1.660),
              (0.020, 0.110, 0.070), (12, 0, 0), bevel=0.003)
        k.cyl("Rangefinder", "EN_Gunmetal", "Head", 0.015, 0.066,
              (hw * 1.06, -hd * 0.24, 1.760), (0, 90, 0))
        k.cyl("Rangefinder_Lens", "EN_Metal", "Head", 0.010, 0.008,
              (hw * 1.06 + 0.034, -hd * 0.24, 1.760), (0, 90, 0))
        k.box("Crown_Spine", "EN_Plate_Orange", "Head", (0, hd * 0.14, hz - 0.012),
              (0.014, 2 * hd * 0.76, 0.016), bevel=0.002)
    else:
        k.box("Crest", "EN_Plate_White", "Head", (0, 0.006, hz - 0.012),
              (0.020, 2 * hd * 1.02, 0.092), bevel=0.004, taper=(1.0, 0.66))
        k.box("Crest_Band", "EN_Plate_Magenta", "Head", (0, 0.006, hz + 0.034),
              (0.024, 2 * hd * 0.98, 0.014), bevel=0.002)
        for sgn in (1, -1):
            k.box("Cheek_%d" % sgn, "EN_Plate_Slate", "Head",
                  (sgn * hw * 0.94, -hd * 0.40, 1.698), (0.020, 0.096, 0.064),
                  (0, 0, sgn * -6), bevel=0.003)

    # ==================================================================== arms
    for side, sgn in (('L', 1), ('R', -1)):
        B = 'Left' if sgn > 0 else 'Right'
        shj = Vector((sgn * 0.212, 0, 1.545))
        elj = Vector((sgn * 0.490, 0, 1.545))
        wrj = Vector((sgn * 0.760, 0, 1.545))
        k.ball("Shoulder_Ball_%s" % side, "EN_Frame", B + 'UpperArm', aw * 1.16, tuple(shj))
        k.seg("UpperArm_%s" % side, "EN_Frame", B + 'UpperArm',
              (sgn * 0.204, 0, 1.545), (sgn * 0.504, 0, 1.545), aw * 1.02, aw * 0.90)
        sa = max(aw * 1.46, 0.068)
        k.loft("UpperArm_Sleeve_%s" % side, "EN_Plate_Slate", B + 'UpperArm',
               [(sgn * 0.238, 2 * sa * 0.98, 2 * sa * 1.02, 0, 1.545),
                (sgn * 0.330, 2 * sa * 1.00, 2 * sa * 1.04, 0, 1.545),
                (sgn * 0.462, 2 * sa * 0.90, 2 * sa * 0.94, 0, 1.545)], axis='X', bevel=0.004, ch=0.34)
        k.loft("UpperArm_Band_%s" % side, "EN_Plate_Orange", B + 'UpperArm',
               [(sgn * 0.232, 2 * aw * 1.50, 2 * aw * 1.56, 0, 1.545),
                (sgn * 0.258, 2 * aw * 1.50, 2 * aw * 1.56, 0, 1.545)], axis='X', bevel=0.002, ch=0.34)
        # pauldron: mounted shell above the arm axis, rigid on its own bone
        pz0 = 1.545 + aw * 1.42 + 0.006
        pcz = pz0 + p['pwz'] * 0.5
        px = 0.212 + p['pwx'] * 0.10
        k.box("Pauldron_%s" % side, "EN_Plate_White", B + 'Pauldron',
              (sgn * px, 0, pcz), (p['pwx'], p['pwy'], p['pwz']), (0, 0, 0),
              bevel=0.006, taper=(1.0, 0.82))
        k.box("Pauldron_Lip_%s" % side, "EN_Plate_Orange", B + 'Pauldron',
              (sgn * px, 0, pz0 + 0.010), (p['pwx'] * 1.02, p['pwy'] * 0.99, 0.014),
              bevel=0.002)
        if side == 'L':
            k.decal("Pauldron_Decal_%s" % side, B + 'Pauldron', "shoulder",
                    (sgn * (px + p['pwx'] * 0.48), 0, pcz - p['pwz'] * 0.06),
                    (p['pwy'] * 0.66, p['pwy'] * 0.50), 'left')
        else:
            # right cap is blown off: exposed yoke frame, torn edge and scorch
            k.box("Pauldron_Ruin_%s" % side, "EN_Frame", B + 'Pauldron',
                  (sgn * (px + p['pwx'] * 0.16), 0, pcz - p['pwz'] * 0.18),
                  (p['pwx'] * 0.86, p['pwy'] * 0.80, p['pwz'] * 0.42), bevel=0.003)
            k.box("Pauldron_Ruin_Strut_%s" % side, "EN_Metal", B + 'Pauldron',
                  (sgn * (px + p['pwx'] * 0.20), 0, pcz + p['pwz'] * 0.06),
                  (p['pwx'] * 0.40, p['pwy'] * 0.26, p['pwz'] * 0.34), bevel=0.002)
            k.box("Pauldron_Ruin_Scorch_%s" % side, "EN_Scorch", B + 'Pauldron',
                  (sgn * (px + p['pwx'] * 0.10), 0, pcz + p['pwz'] * 0.30),
                  (p['pwx'] * 0.70, p['pwy'] * 0.30, 0.020), (0, sgn * 16, 0), bevel=0.001)
            k.decal("Pauldron_Decal_%s" % side, B + 'Pauldron', "shoulderR",
                    (sgn * (px + p['pwx'] * 0.44), 0, pcz - p['pwz'] * 0.06),
                    (p['pwy'] * 0.34, p['pwy'] * 0.26), 'right')
        # elbow + forearm (cup swallows the upper arm end)
        k.ball("Elbow_Ball_%s" % side, "EN_Frame", B + 'LowerArm', aw * 0.98, tuple(elj))
        k.cup("Forearm_Cup_%s" % side, "EN_Frame", B + 'LowerArm', elj,
              (sgn * 0.60, 0, 1.545), aw * 1.08, fw * 0.98, 0.058)
        k.seg("Forearm_%s" % side, "EN_Frame", B + 'LowerArm',
              (sgn * 0.514, 0, 1.545), (sgn * 0.744, 0, 1.545), fw * 1.04, fw * 0.86)
        sf = max(fw * 1.44, 0.062)
        k.loft("Forearm_Sleeve_%s" % side, "EN_Plate_Slate", B + 'LowerArm',
               [(sgn * 0.552, 2 * sf * 0.99, 2 * sf * 1.03, 0, 1.545),
                (sgn * 0.640, 2 * sf * 1.00, 2 * sf * 1.05, 0, 1.545),
                (sgn * 0.706, 2 * sf * 0.90, 2 * sf * 0.94, 0, 1.545)], axis='X', bevel=0.004, ch=0.34)
        k.loft("Wrist_Cuff_%s" % side, "EN_Plate_Orange", B + 'LowerArm',
               [(sgn * 0.706, 2 * fw * 1.34, 2 * fw * 1.40, 0, 1.545),
                (sgn * 0.730, 2 * fw * 1.34, 2 * fw * 1.40, 0, 1.545)], axis='X', bevel=0.002, ch=0.34)
        k.ball("Wrist_Ball_%s" % side, "EN_Frame", B + 'Hand', fw * 0.94, tuple(wrj))
        k.box("Palm_%s" % side, "EN_Frame", B + 'Hand', (sgn * 0.808, 0, 1.545),
              (0.104, 0.094, 0.048), bevel=0.004)
        k.box("Hand_Shell_%s" % side, "EN_Plate_Slate", B + 'Hand',
              (sgn * 0.810, 0, 1.545 + 0.024), (0.100, 0.088, 0.020), bevel=0.004)
        fing(k, B, side, sgn)

    # ==================================================================== legs
    for side, sgn in (('L', 1), ('R', -1)):
        B = 'Left' if sgn > 0 else 'Right'
        hpj = Vector((sgn * 0.132, 0, 0.960))
        knj = Vector((sgn * 0.146, 0, 0.576))
        anj = Vector((sgn * 0.156, 0.008, 0.230))
        k.ball("Hip_Ball_%s" % side, "EN_Frame", B + 'UpperLeg', th * 1.14, tuple(hpj))
        k.seg("Thigh_%s" % side, "EN_Frame", B + 'UpperLeg',
              (sgn * 0.132, 0, 0.986), (sgn * 0.146, 0, 0.592), th * 1.04, th * 0.74)
        k.loft("Thigh_Sleeve_%s" % side, "EN_Plate_Slate", B + 'UpperLeg',
               [(0.646, 2 * th * 1.30, 2 * td * 1.34, sgn * 0.147, 0.002),
                (0.730, 2 * th * 1.40, 2 * td * 1.44, sgn * 0.146, 0.002),
                (0.820, 2 * th * 1.44, 2 * td * 1.48, sgn * 0.146, 0.002),
                (0.916, 2 * th * 1.38, 2 * td * 1.42, sgn * 0.140, 0.002)],
               bevel=0.005, ch=0.34)
        k.decal("Thigh_Decal_%s" % side, B + 'UpperLeg', "thigh",
                (sgn * 0.146, -td * 1.46 - 0.002, 0.812), (0.082, 0.082))
        k.crack("Crack_Thigh_%s" % side, B + 'UpperLeg',
                [(sgn * 0.146 - 0.024, -td * 1.47, 0.902), (sgn * 0.146 + 0.012, -td * 1.47, 0.872),
                 (sgn * 0.146 - 0.004, -td * 1.47, 0.840)], w=0.008, facing='front', depth=0.004)
        k.box("Chip_Thigh_%s" % side, "EN_Gunmetal", B + 'UpperLeg',
              (sgn * (0.146 + th * 1.20), -td * 0.90, 0.740), (0.030, 0.026, 0.034),
              (0, 0, sgn * 18), bevel=0.001)
        k.box("Chip_Shin_%s" % side, "EN_Gunmetal", B + 'LowerLeg',
              (sgn * (0.152 + sh * 1.20), -sd * 0.60, 0.330), (0.026, 0.022, 0.030),
              (0, 0, sgn * -14), bevel=0.001)
        k.ball("Knee_Ball_%s" % side, "EN_Frame", B + 'LowerLeg', th * 0.92, tuple(knj))
        k.cup("Knee_Cup_%s" % side, "EN_Frame", B + 'LowerLeg', knj,
              (sgn * 0.150, 0, 0.48), sh * 1.34, sh * 1.02, 0.070)
        k.seg("Shin_%s" % side, "EN_Frame", B + 'LowerLeg',
              (sgn * 0.148, 0, 0.600), (sgn * 0.156, 0.004, 0.246), sh * 1.06, sh * 0.72)
        k.box("Knee_Cap_%s" % side, "EN_Plate_Slate", B + 'LowerLeg',
              (sgn * 0.148, -sd * 0.86, 0.586), (2 * sh * 1.20, sd * 1.24, 0.076), bevel=0.006)
        k.loft("Shin_Sleeve_%s" % side, "EN_Plate_Slate", B + 'LowerLeg',
               [(0.262, 2 * sh * 1.30, 2 * sd * 1.34, sgn * 0.156, 0.002),
                (0.360, 2 * sh * 1.42, 2 * sd * 1.46, sgn * 0.153, 0.004),
                (0.470, 2 * sh * 1.44, 2 * sd * 1.48, sgn * 0.151, 0.003),
                (0.578, 2 * sh * 1.30, 2 * sd * 1.34, sgn * 0.149, 0.002)],
               bevel=0.005, ch=0.34)
        k.hazard("Shin_Haz_%s" % side, B + 'LowerLeg',
                 (sgn * 0.152, -sd * 1.50, 0.322), 0.058, 0.013, 'front', 4)
        k.box("Calf_Shell_%s" % side, "EN_Plate_Slate", B + 'LowerLeg',
              (sgn * 0.152, sd * 0.74, 0.430), (2 * sh * 1.20, sd * 0.92, 0.170), bevel=0.005)
        k.ball("Ankle_Ball_%s" % side, "EN_Frame", B + 'Foot', sh * 1.00, tuple(anj))
        k.loft("Boot_%s" % side, "EN_Plate_Slate", B + 'Foot',
               [(0.024, 0.120, 0.268, sgn * 0.156, -0.028),
                (0.124, 0.118, 0.252, sgn * 0.156, -0.024),
                (0.212, 0.102, 0.172, sgn * 0.156, -0.002)], bevel=0.005, ch=0.30)
        k.box("Boot_Cuff_%s" % side, "EN_Plate_Orange", B + 'Foot',
              (sgn * 0.156, 0.000, 0.208), (0.112, 0.160, 0.018), bevel=0.003)
        k.box("Sole_%s" % side, "EN_Rubber", B + 'Foot',
              (sgn * 0.156, -0.044, 0.016), (0.124, 0.274, 0.030), bevel=0.003)
        k.box("Toe_%s" % side, "EN_Plate_Slate", B + 'Toes',
              (sgn * 0.156, -0.166, 0.048), (0.108, 0.090, 0.064), bevel=0.005,
              taper=(0.92, 1.0))

    # ========================================================= archetype extras
    if arch == 'scout':
        # bandolier strap and light knee guards: light, fast, no heavy pack
        k.box("Bandolier", "EN_Plate_Orange", "Chest", (cw * 0.62, -cd * 0.86, 1.318),
              (0.040, 0.030, 0.230), (0, 16, 0), bevel=0.003)
        for sgn, side in ((1, 'L'), (-1, 'R')):
            k.box("KneeGuard_%s" % side, "EN_Plate_Orange", "LowerLeg" if False else ('LeftLowerLeg' if sgn > 0 else 'RightLowerLeg'),
                  (sgn * 0.148, -sd * 0.92, 0.572), (2 * sh * 1.10, sd * 1.16, 0.030), bevel=0.003)
            k.box("Antenna_%s" % side, "EN_Gunmetal", 'LeftUpperArm' if sgn > 0 else 'RightUpperArm',
                  (sgn * 0.256, 0.0, 1.545 + p['pwz'] + aw * 1.42 + 0.058),
                  (0.008, 0.008, 0.088), bevel=0.001, seg=1)
    elif arch == 'gunner':
        # three spare magazines across the belly plate and a hazard chevron on the pauldrons
        for i, sgn in enumerate((-1, 0, 1)):
            k.box("BellyMag_%d" % i, "EN_Gunmetal", "Chest", (sgn * 0.070, -cd * 1.10, 1.268),
                  (0.058, 0.040, 0.086), bevel=0.003)
        for sgn, side in ((1, 'L'), (-1, 'R')):
            k.hazard("Pauldron_Chev_%s" % side, 'LeftPauldron' if sgn > 0 else 'RightPauldron',
                     (sgn * (0.212 + p['pwx'] * 0.62), -p['pwy'] * 0.34,
                      1.545 + aw * 1.42 + p['pwz'] * 0.55),
                     0.090, 0.030, 'left' if sgn > 0 else 'right', 4)
    elif arch == 'marksman':
        # long chest plates and a forward-projecting cowl brow shadow
        for sgn, side in ((1, 'L'), (-1, 'R')):
            k.box("BracerPlate_%s" % side, "EN_Plate_Slate", 'LeftLowerArm' if sgn > 0 else 'RightLowerArm',
                  (sgn * 0.620, -fw * 0.94, 1.545), (0.130, fw * 0.60, 2 * fw * 1.10), bevel=0.003)
        k.box("Chest_Slat", "EN_Plate_Orange", "Chest", (0, -cd * 1.14, 1.300),
              (2 * cw * 0.52, 0.020, 0.014), bevel=0.002)

    # ============================================================ officer kit --
    if arch == 'id_officer':
        k.box("Tabard_Rear", "EN_Plate_Slate", "Hips", (0, wd * 1.38, 0.826),
              (0.152, 0.026, 0.324), (10, 0, 0), bevel=0.004)
        k.box("Tabard_Band", "EN_Plate_Magenta", "Hips", (0, wd * 1.62, 0.690),
              (0.154, 0.012, 0.028), (10, 0, 0), bevel=0.002)
        k.box("Mantle", "EN_Plate_White", "UpperChest", (0, 0.012, 1.578),
              (0.474, 0.212, 0.046), bevel=0.006, taper=(0.92, 0.94))
        k.box("Mantle_Edge", "EN_Plate_Magenta", "UpperChest", (0, 0.012, 1.552),
              (0.478, 0.216, 0.014), bevel=0.003)
        for sgn in (1, -1):
            k.box("Mantle_Wing_%d" % sgn, "EN_Plate_White", "UpperChest",
                  (sgn * 0.246, 0.012, 1.566), (0.058, 0.196, 0.040), (0, 0, sgn * 8),
                  bevel=0.004)
        k.box("Marker_Post", "EN_Gunmetal", "UpperChest", (0.166, -0.020, 1.628),
              (0.026, 0.036, 0.150), bevel=0.003)
        k.box("Marker_Pylon", "EN_Plate_Magenta", "UpperChest", (0.166, -0.020, 1.726),
              (0.026, 0.086, 0.108), bevel=0.004)
        k.box("Marker_Rim", "EN_Clearance", "UpperChest", (0.166, -0.020, 1.782),
              (0.030, 0.090, 0.012), bevel=0.002)
        k.decal("Marker_Panel", "UpperChest", "clearance", (0.166, -0.064, 1.726),
                (0.078, 0.078))
        k.box("Marker_Bar", "EN_Clearance", "UpperChest", (0.166, -0.064, 1.790),
              (0.034, 0.012, 0.014), bevel=0.002)
        k.box("Chip_Bay", "EN_Frame", "Chest", (0, -wd * 1.10 - 0.020, 1.196),
              (0.118, 0.036, 0.082), bevel=0.004)
        chip(k, "Chip_Chest", "Chest", (0, -wd * 1.10 - 0.046, 1.196), 0.0)
        k.box("Bay_Lip", "EN_Plate_Magenta", "Chest", (0, -wd * 1.10 - 0.052, 1.240),
              (0.122, 0.012, 0.010), bevel=0.002)
        chip(k, "Chip_Belt", "Hips", (0.074, -wd * 1.16, 1.046), -62)

    return k.objs


def chip(k, name, bone, center, tilt=0.0):
    """ID cartridge from references/chip.jpeg: graphite frame, pink CAPTAIN label, gold contacts."""
    c = Vector(center)
    k.box(name + "_Frame", "EN_Frame", bone, tuple(c), (0.094, 0.014, 0.094),
          (tilt, 0, 0), bevel=0.003)
    d = decal(name + "_Label", k.arch, bone, "chip",
              tuple((c + Vector((0, -0.0075, 0))) * k.S),
              (0.084 * k.S, 0.084 * k.S), 'front', tilt, 0.0008 * k.S)
    k.objs.append(d)
    k.box(name + "_Gold", "EN_Gold", bone,
          tuple(c + Vector((0, -0.006, -0.040))), (0.074, 0.010, 0.014), (tilt, 0, 0),
          bevel=0.001, seg=1)


def fing(k, B, side, sgn):
    """Fingers rigid-built on the SkeletonProfileHumanoid finger bones."""
    for f in ('Index', 'Middle', 'Ring', 'Little'):
        chain = ['%s%sProximal' % (B, f), '%s%sIntermediate' % (B, f), '%s%sDistal' % (B, f)]
        for i, bn in enumerate(chain):
            h = J(bn)
            t = J(chain[i + 1]) if i < 2 else h + (J(chain[2]) - J(chain[1]))
            r = (0.0138, 0.0124, 0.0110)[i]
            k.loft_along(bn + "_" + side, "EN_Frame", bn, h, t, r)
            if i < 2:
                k.ball("Knuckle_%s_%s_%d" % (side, f, i), "EN_Plate_Slate", chain[i + 1],
                       r * 1.02, tuple(t), seg=10)
    thumb = ['%sThumbMetacarpal' % B, '%sThumbProximal' % B, '%sThumbDistal' % B]
    for i, bn in enumerate(thumb):
        h = J(bn)
        t = J(thumb[i + 1]) if i < 2 else h + (J(thumb[2]) - J(thumb[1]))
        r = (0.0132, 0.0118, 0.0104)[i]
        k.loft_along(bn + "_" + side, "EN_Frame", bn, h, t, r)
        if i < 2:
            k.ball("KnuckleThumb_%s_%d" % (side, i), "EN_Plate_Slate", thumb[i + 1],
                   r * 1.02, tuple(t), seg=10)
