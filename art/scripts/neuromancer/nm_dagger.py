"""NEUROMANCER dagger: the close-combat blade, modelled to
references/neuromancer-dagger.png in his own kit's finish language.

Curved wide-bellied blade with a hard angular spine and a machined fuller, a
mechanical hilt with a revolver-style grip, a trigger and trigger guard, a slotted
wheel emblem on the bolster and a machined grip block. Finish follows the deck and
armour: machined black polymer, bare steel, sage plates and the runner's lime
faction accents.

Weapon space matches the cast's weapon contract: origin at the grip, blade pointing
-Y (forward), +Z up, so it seats in a BoneAttachment3D on the hand exactly like a
gun does. Markers: Grip (hilt centre), Tip (blade point, for trails) and Sheath
(the point that docks in the hip scabbard).
"""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

import nm_lib as NM
from nm_lib import box, cyl, ball, loft, loft_pts, mk, R

STEEL, BLACK, SAGE = "NM_BladeSteel", "NM_Deck_Shell", "NM_Sage"
LIME, INK, GOLD = "NM_Lime", "NM_Ink", "NM_Gold"
RUBBER = "NM_Rubber"

BLADE_LEN = 0.225
GUARD_Y = -0.048
SHEATH_BONE = "Hips"


def _blade(o):
    """Curved bellied blade: lens cross-section, hard spine, angular clip point."""
    #        y       spine-x   belly-x   half-thickness
    st = [(-0.050, 0.0000, 0.0035, 0.0036),
          (-0.080, -0.0060, 0.0150, 0.0038),
          (-0.115, -0.0105, 0.0245, 0.0038),
          (-0.150, -0.0125, 0.0300, 0.0034),
          (-0.180, -0.0122, 0.0290, 0.0028),
          (-0.205, -0.0100, 0.0242, 0.0022),
          (-0.222, -0.0040, 0.0170, 0.0014)]
    bm = bmesh.new()
    rings = []
    for y, xs, xb, t in st:
        rings.append([bm.verts.new(Vector((xs, y, t))),
                      bm.verts.new(Vector((xb, y, 0.0008))),
                      bm.verts.new(Vector((xs, y, -t))),
                      bm.verts.new(Vector((xs - 0.0026, y, 0.0)))])
    for a, b in zip(rings, rings[1:]):
        bm.faces.new((a[0], b[0], b[1], a[1]))     # top grind
        bm.faces.new((a[1], b[1], b[2], a[2]))     # cutting edge / underside
        bm.faces.new((a[2], b[2], b[3], a[3]))     # spine underside
        bm.faces.new((a[3], b[3], b[0], a[0]))     # spine top
    bm.faces.new(rings[0][::-1])
    tip = bm.verts.new(Vector((-0.006, -0.238, 0.0)))
    last = rings[-1]
    for i in range(4):
        bm.faces.new((last[i], last[(i + 1) % 4], tip))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o.append(mk("Dag_Blade", bm, STEEL, "", 0.0006, 1))
    # fuller groove along the blade's flat, and the lime faction inlay
    for i, (y0, y1) in enumerate(((-0.070, -0.196),)):
        o.append(box("Dag_Fuller", INK, "", (0.004, (y0 + y1) / 2, 0.0),
                     (0.010, abs(y1 - y0), 0.0006), bevel=0.0002))
    o.append(box("Dag_Inlay", LIME, "", (-0.0068, -0.150, 0.0030), (0.0032, 0.140, 0.0006),
                 bevel=0.0002))
    return o


def build_dagger():
    root = bpy.data.objects.new("Dagger", None)
    root.empty_display_type = 'PLAIN_AXES'
    root.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(root)
    o = []
    _blade(o)
    # ---- bolster: machined block, slotted wheel emblem on both faces -------
    o.append(box("Dag_Bolster", BLACK, "", (0.0, GUARD_Y + 0.008, 0.0),
                 (0.030, 0.026, 0.020), bevel=0.0022))
    o.append(box("Dag_BolsterFace", SAGE, "", (0.0, GUARD_Y + 0.008, 0.0),
                 (0.034, 0.018, 0.024), bevel=0.0018))
    for sgn in (1, -1):
        o.append(cyl("Dag_Wheel_%d" % sgn, BLACK, "", 0.0105, 0.004,
                     (sgn * 0.0175, GUARD_Y + 0.006, 0.0), rot=(0, R(90), 0), seg=16))
        for k in range(6):
            a = R(60 * k)
            o.append(box("Dag_WheelSlot_%d_%d" % (sgn, k), INK, "",
                         (sgn * 0.0198, GUARD_Y + 0.006 + math.cos(a) * 0.0062,
                          math.sin(a) * 0.0062), (0.0022, 0.0032, 0.0032),
                         rot=(a * 180 / math.pi, 0, 0), bevel=0.0004))
        o.append(cyl("Dag_WheelHub_%d" % sgn, GOLD, "", 0.0034, 0.006,
                     (sgn * 0.0192, GUARD_Y + 0.006, 0.0), rot=(0, R(90), 0), seg=12))
    # lime faction ring at the guard
    o.append(cyl("Dag_GuardRing", LIME, "", 0.0128, 0.0055, (0.0, GUARD_Y - 0.004, 0.0),
                 rot=(R(90), 0, 0), seg=18))
    # ---- trigger guard: an arc of segments under the hilt ------------------
    guard_pts = [(-0.008, GUARD_Y + 0.004), (-0.004, GUARD_Y + 0.020),
                 (0.004, GUARD_Y + 0.034), (0.012, GUARD_Y + 0.044)]
    for i in range(len(guard_pts) - 1):
        x0, y0 = guard_pts[i]
        x1, y1 = guard_pts[i + 1]
        mid = ((x0 + x1) / 2, (y0 + y1) / 2, -0.014)
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
        o.append(box("Dag_Guard_%d" % i, BLACK, "", mid,
                     (math.hypot(x1 - x0, y1 - y0) + 0.005, 0.008, 0.007),
                     rot=(0, 0, ang), bevel=0.0016))
    o.append(box("Dag_GuardFront", BLACK, "", (-0.010, GUARD_Y + 0.006, -0.012),
                 (0.010, 0.010, 0.010), bevel=0.002))
    # trigger
    o.append(box("Dag_Trigger", INK, "", (-0.004, GUARD_Y + 0.016, -0.009),
                 (0.006, 0.014, 0.009), rot=(R(18), 0, 0), bevel=0.0014))
    # ---- revolver-style grip: raked, ribbed front strap, machined block ----
    g = Matrix.Rotation(R(-16), 4, 'Y') @ Matrix.Translation(Vector((0.0, GUARD_Y + 0.030, -0.030)))
    grip_parts = []
    grip_parts.append(box("Dag_Grip", BLACK, "", (0.0, 0.0, 0.0), (0.030, 0.076, 0.040),
                          bevel=0.005))
    grip_parts.append(box("Dag_GripBlock", SAGE, "", (0.0, 0.004, 0.016),
                          (0.032, 0.052, 0.010), bevel=0.002))
    grip_parts.append(box("Dag_GripLime", LIME, "", (0.0, -0.026, 0.014),
                          (0.026, 0.010, 0.008), bevel=0.0015))
    for i in range(4):
        grip_parts.append(box("Dag_Rib_%d" % i, INK, "", (0.0, -0.032 + i * 0.020, -0.019),
                              (0.030, 0.006, 0.006), bevel=0.0008))
    grip_parts.append(cyl("Dag_Butt", BLACK, "", 0.016, 0.010, (0.0, 0.040, -0.004),
                          rot=(R(90), 0, 0), seg=18))
    grip_parts.append(cyl("Dag_Lanyard", GOLD, "", 0.0045, 0.004, (0.0, 0.048, -0.004),
                          rot=(R(90), 0, 0), seg=12))
    grip_parts.append(box("Dag_Hammer", BLACK, "", (0.0, 0.030, 0.014), (0.014, 0.016, 0.012),
                          rot=(R(14), 0, 0), bevel=0.002))
    for p in grip_parts:
        p.matrix_world = g @ p.matrix_world
        o.append(p)
    parts = nm_dev_assemble(o, "Dagger", root)
    marks = [NM.marker("Grip", (0.0, GUARD_Y + 0.030, -0.026), 0.02, root),
             NM.marker("Tip", (-0.006, -0.238, 0.0), 0.02, root),
             NM.marker("Sheath", (0.0, 0.0, 0.0), 0.02, root)]
    return [root] + marks, parts


def nm_dev_assemble(objs, prefix, parent, xform=None):
    import nm_devices as ND
    return ND.assemble(objs, prefix, parent, xform)


# ------------------------------------------------------------------ sheath ---
def add_sheath(b, sgn=-1):
    """Hip scabbard for the dagger (Hips bone), angled down the outer left thigh."""
    x = sgn * 0.176
    rot = (R(-12), 0, R(16 * sgn))
    b.box("NM_Sheath", "NM_Deck_Shell", "Hips", (x, 0.030, 0.856), (0.020, 0.052, 0.220),
          rot=rot, taper=(0.86, 0.92), bevel=0.004)
    b.box("NM_SheathThroat", "NM_Sage", "Hips", (x - sgn * 0.002, 0.028, 0.958),
          (0.026, 0.058, 0.040), rot=rot, bevel=0.003)
    b.box("NM_SheathTip", "NM_Metal", "Hips", (x + sgn * 0.006, 0.036, 0.744),
          (0.016, 0.044, 0.036), rot=rot, bevel=0.003)
    b.box("NM_SheathLime", "NM_Lime", "Hips", (x - sgn * 0.012, 0.010, 0.916),
          (0.008, 0.030, 0.070), rot=rot, bevel=0.002)
    b.box("NM_SheathStrap", "NM_Rubber", "Hips", (x, 0.058, 0.902), (0.026, 0.012, 0.024),
          rot=rot, bevel=0.002)
    b.decal("NM_SheathMark", "Hips", "n3", (x - sgn * 0.014, 0.006, 0.968),
            (0.022, 0.012), 'left' if sgn > 0 else 'right')
