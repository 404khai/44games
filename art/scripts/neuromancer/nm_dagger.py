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
    """Curved bellied blade: thick angular spine, ground fuller, hard clip point."""
    #        y      spine-x   belly-x   half-thick   fuller-x
    st = [(-0.030, -0.0060, 0.0080, 0.0060, -0.0020),
          (-0.070, -0.0090, 0.0230, 0.0062, -0.0035),
          (-0.110, -0.0135, 0.0345, 0.0060, -0.0060),
          (-0.150, -0.0150, 0.0400, 0.0056, -0.0068),
          (-0.185, -0.0142, 0.0380, 0.0048, -0.0060),
          (-0.212, -0.0110, 0.0300, 0.0038, -0.0040),
          (-0.228, -0.0040, 0.0180, 0.0022, -0.0010)]
    bm = bmesh.new()
    rings = []
    for y, xs, xb, t, xf in st:
        tf = t * 0.42
        rings.append([bm.verts.new(Vector((xs, y, t))),         # 0 spine top
                      bm.verts.new(Vector((xf, y, tf))),        # 1 fuller top
                      bm.verts.new(Vector((xb, y, 0.0012))),    # 2 cutting edge
                      bm.verts.new(Vector((xf, y, -tf))),       # 3 fuller bottom
                      bm.verts.new(Vector((xs, y, -t))),        # 4 spine bottom
                      bm.verts.new(Vector((xs - 0.0030, y, 0.0)))])   # 5 spine back
    n = 6
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    bm.faces.new(rings[0][::-1])
    tip = bm.verts.new(Vector((-0.008, -0.246, 0.0)))
    last = rings[-1]
    for i in range(n):
        bm.faces.new((last[i], last[(i + 1) % n], tip))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o.append(mk("Dag_Blade", bm, STEEL, "", 0.0006, 1))
    # lime faction inlay sunk in the fuller, inside the blade's own outline
    o.append(box("Dag_Fuller", INK, "", (-0.0062, -0.150, 0.0), (0.0075, 0.150, 0.0022),
                 bevel=0.0003))
    o.append(box("Dag_Inlay", LIME, "", (-0.0062, -0.150, 0.0), (0.0030, 0.132, 0.0026),
                 bevel=0.0003))
    return o


def build_dagger():
    root = bpy.data.objects.new("Dagger", None)
    root.empty_display_type = 'PLAIN_AXES'
    root.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(root)
    o = []
    _blade(o)
    # ---- bolster: machined block, slotted wheel emblem on both faces -------
    o.append(box("Dag_Bolster", BLACK, "", (0.0, GUARD_Y + 0.006, 0.0),
                 (0.034, 0.030, 0.024), bevel=0.0018))
    o.append(box("Dag_BolsterFace", SAGE, "", (0.0, GUARD_Y + 0.006, 0.0),
                 (0.038, 0.020, 0.028), bevel=0.0015))
    for sgn in (1, -1):
        o.append(cyl("Dag_Wheel_%d" % sgn, BLACK, "", 0.0090, 0.003,
                     (sgn * 0.0200, GUARD_Y + 0.006, 0.0), rot=(0, R(90), 0), seg=20))
        for k in range(6):
            a = R(30 + 60 * k)
            o.append(box("Dag_WheelSlot_%d_%d" % (sgn, k), INK, "",
                         (sgn * 0.0212, GUARD_Y + 0.006 + math.cos(a) * 0.0054,
                          math.sin(a) * 0.0054), (0.0016, 0.0026, 0.0044),
                         rot=(a * 180 / math.pi, 0, 0), bevel=0.0003))
        o.append(cyl("Dag_WheelHub_%d" % sgn, GOLD, "", 0.0026, 0.005,
                     (sgn * 0.0210, GUARD_Y + 0.006, 0.0), rot=(0, R(90), 0), seg=12))
    # lime faction ring at the guard
    o.append(cyl("Dag_GuardRing", LIME, "", 0.0128, 0.0055, (0.0, GUARD_Y - 0.004, 0.0),
                 rot=(R(90), 0, 0), seg=18))
    # ---- trigger guard: an arc of segments under the hilt ------------------
    # a real bow guard: drops from the bolster, bows under the trigger, returns
    guard_pts = [(-0.014, GUARD_Y + 0.024), (-0.016, GUARD_Y + 0.052),
                 (-0.014, GUARD_Y + 0.076), (-0.010, GUARD_Y + 0.094)]
    for i in range(len(guard_pts) - 1):
        x0, y0 = guard_pts[i]
        x1, y1 = guard_pts[i + 1]
        mid = ((x0 + x1) / 2, (y0 + y1) / 2, -0.004)
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
        o.append(box("Dag_Guard_%d" % i, BLACK, "", mid,
                     (math.hypot(x1 - x0, y1 - y0) + 0.006, 0.007, 0.008),
                     rot=(0, 0, ang), bevel=0.0014))
    o.append(box("Dag_GuardBow", BLACK, "", (-0.012, GUARD_Y + 0.046, -0.004),
                 (0.007, 0.048, 0.009), bevel=0.0014))
    o.append(box("Dag_GuardFront", BLACK, "", (-0.016, GUARD_Y + 0.020, -0.002),
                 (0.008, 0.012, 0.010), bevel=0.0016))
    # trigger, proud of the bow and visible from the side
    o.append(box("Dag_Trigger", INK, "", (-0.006, GUARD_Y + 0.040, 0.002),
                 (0.007, 0.012, 0.012), rot=(R(22), 0, 0), bevel=0.0012))
    # ---- revolver-style grip: raked, ribbed front strap, machined block ----
    g = Matrix.Rotation(R(-18), 4, 'Y') @ Matrix.Translation(Vector((0.0, GUARD_Y + 0.034, -0.026)))
    grip_parts = []
    # raked grip body: narrow at the top, flared at the butt, strap ribs in front
    grip_parts.append(loft("Dag_Grip", BLACK, "", [
        (-0.036, 0.024, 0.028, 0.0, 0.0),
        (-0.006, 0.027, 0.032, 0.0, 0.0),
        (0.016, 0.029, 0.037, 0.0, 0.0),
        (0.038, 0.031, 0.040, 0.0, 0.0)], axis='Y', bevel=0.0018, ch=0.42))
    grip_parts.append(box("Dag_BackStrap", SAGE, "", (0.0, 0.016, 0.006),
                          (0.024, 0.008, 0.036), rot=(R(-6), 0, 0), bevel=0.0012))
    grip_parts.append(box("Dag_GripLime", LIME, "", (0.0, -0.016, 0.012),
                          (0.024, 0.008, 0.007), bevel=0.0010))
    for i in range(4):
        grip_parts.append(box("Dag_Rib_%d" % i, INK, "", (0.0, -0.017 + i * 0.002, -0.016 + i * 0.011),
                              (0.026, 0.007, 0.005), bevel=0.0006))
    grip_parts.append(cyl("Dag_Butt", BLACK, "", 0.015, 0.008, (0.0, 0.0, 0.031),
                          rot=(0, 0, 0), seg=18))
    grip_parts.append(cyl("Dag_Lanyard", GOLD, "", 0.0040, 0.004, (0.0, 0.0, 0.037),
                          rot=(0, 0, 0), seg=12))
    grip_parts.append(box("Dag_Hammer", BLACK, "", (0.0, 0.030, 0.016), (0.012, 0.014, 0.010),
                          rot=(R(14), 0, 0), bevel=0.0016))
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
    x = sgn * 0.204
    rot = (R(-7), 0, R(4 * sgn))
    b.box("NM_Sheath", "NM_Deck_Shell", "Hips", (x, 0.026, 0.878), (0.022, 0.050, 0.226),
          rot=rot, taper=(0.86, 0.92), bevel=0.004)
    b.box("NM_SheathThroat", "NM_Sage", "Hips", (x, 0.024, 0.982), (0.028, 0.056, 0.038),
          rot=rot, bevel=0.003)
    b.box("NM_SheathTip", "NM_Metal", "Hips", (x + sgn * 0.004, 0.030, 0.766),
          (0.018, 0.042, 0.034), rot=rot, bevel=0.003)
    b.box("NM_SheathLime", "NM_Lime", "Hips", (x - sgn * 0.014, 0.008, 0.936),
          (0.008, 0.028, 0.062), rot=rot, bevel=0.002)
    # strap runs up the hip pod and meets the belt
    for tag, (dx, dy, dz, sz) in (("A", (0.0, 0.010, 0.014, (0.030, 0.024, 0.012))),
                                  ("B", (-sgn * 0.012, 0.006, 0.086, (0.016, 0.018, 0.070)))):
        b.box("NM_SheathStrap" + tag, "NM_Rubber", "Hips", (x + dx, dy + 0.030, 0.960 + dz),
              sz, rot=rot, bevel=0.002)
    b.decal("NM_SheathMark", "Hips", "n3", (x - sgn * 0.016, 0.002, 0.918),
            (0.024, 0.014), 'left' if sgn > 0 else 'right')
