"""The Neuromancer's kit: IBIT23 cyberdeck + companion tablet, built to
references/neuromancer-cyberdeck.jpeg and references/neuromancer-tablet.jpeg.

Both devices share one machined family face panel: a rugged black clamshell with
chunky rubber corner bumpers, the green FSOCIETY terminal, the amber 18:07 clock
module, the IBIT23 name bar with the green 22 C readout, an exposed PCB with
rainbow ribbon cables, a honeycomb gold mesh vent, two fold-out side flaps (an
orange QR pad and a cyan sysinfo screen), a ribbed grip handle, twin antennae,
hazard chevrons and a coiled cable over the spine.

The deck adds the keyboard half: amber-legend keycaps, a trackball, a green status
LCD, gold trace work and a port bay.

Moving parts are separate objects on their real hinges:
  Cyberdeck / Tablet          root empty at the bottom centre
  |- Base_* | Face_*          joined per material
  |- Hinge_Lid                local X: 0 = shut, -108 deg = open
  |- Hinge_FoldQR / Hinge_FoldSys   local Y: 0 = stowed, -100 deg = out
  |- Ant_*_1..3               telescoping segments
  |- Grip, Grip_L, Grip_R, Deploy, Holster    markers
"""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

import nm_lib as NM
from nm_lib import box, cyl, ball, loft, loft_pts, mk, R

SHELL, SHELL2, RUBBER = "NM_Deck_Shell", "NM_Deck_Side", "NM_Deck_Rubber"
FAMILY = "NM_Tablet_Print"      # one atlas for both devices
GOLD, METAL, INK = "NM_Gold", "NM_Metal", "NM_Ink"

DECK_W, DECK_D, BASE_T = 0.330, 0.255, 0.042
FACE_W, FACE_D, FACE_T = 0.330, 0.232, 0.024
TAB_W, TAB_D, TAB_T = 0.318, 0.232, 0.026
OPEN_ANGLE = -108.0
FOLD_TUCK = 176.0     # flaps fold flat onto the lid; open lies in the plane


def hard_reset():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def pq(name, rect, center, size, facing='up', off=0.0012, tilt=0.0):
    return NM.print_quad(name, "prop", rect, Vector(center), size, facing, tilt, off,
                         stem="nm_deck")


def empty(name, loc=(0, 0, 0), rot=(0, 0, 0), parent=None, size=0.02):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    e.empty_display_size = size
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    e.rotation_euler = rot
    if parent:
        e.parent = parent
        e.matrix_parent_inverse = Matrix.Identity(4)
    return e


def assemble(objs, prefix, parent, xform=None):
    """Merge prop parts per material, bake transforms, then parent to `parent`."""
    objs = [o for o in objs if o.name in bpy.data.objects]
    bpy.context.view_layer.update()
    # bake each part's own location/rotation into its mesh: the helper objects set
    # rotation_euler after creation and the evaluated merge drops it otherwise
    for o in objs:
        M = (Matrix.Translation(o.location) @ o.rotation_euler.to_matrix().to_4x4()
             @ Matrix.Diagonal(Vector(o.scale)).to_4x4())
        if M != Matrix.Identity(4):
            o.data.transform(M)
            o.location = (0.0, 0.0, 0.0)
            o.rotation_euler = (0.0, 0.0, 0.0)
            o.scale = (1.0, 1.0, 1.0)
    NM.L.bake_modifiers(objs)
    groups = {}
    for o in objs:
        key = o.data.materials[0].name if o.data.materials else "none"
        groups.setdefault(key, []).append(o)
    out = []
    for matname, lst in groups.items():
        lst = [o for o in lst if o.name in bpy.data.objects]
        if not lst:
            continue
        m = bpy.data.materials[matname] if matname != "none" else None
        out.append(NM.merge_parts(lst, "%s_%s" % (prefix, matname.replace("NM_", "")), m))
    if xform is not None:
        for o in out:
            o.matrix_world = xform @ o.matrix_world
            me = o.data
            me.transform(xform)
            o.matrix_world = Matrix.Identity(4)
    for o in out:
        o.parent = parent
        o.matrix_parent_inverse = Matrix.Identity(4)
    return out


# ------------------------------------------------------------ face panel ------
class Panel:
    """One device face, built in screen space: X right, Y up, Z out of the screen.

    The screen plane is z = 0 and the body hangs down to z = -t, so the same build
    serves the tablet (screen up) and the deck lid (the assembly is rolled 180 deg
    about X by `assemble(xform=...)`, which keeps the lettering readable)."""

    def __init__(self, w, d, t):
        self.w, self.d, self.t = w, d, t

    def face(self, name, rect, x, y, sizew, sizeh, off=0.0012):
        return pq(name, rect, (x, y, off), (sizew, sizeh), 'up')

    def inset(self, name, mat, x, y, sizew, sizeh, depth, bevel=0.0015):
        """Recessed block whose top face sits `depth` below the screen plane."""
        return box(name, mat, "prop", (x, y, -depth + 0.002), (sizew, sizeh, 0.006), bevel=bevel)


def face_group(o, w, d, t):
    P = Panel(w, d, t)

    def add(x):
        o.append(x)
    # shell + chunky rubber corner bumpers
    add(box("Face_Shell", SHELL, "prop", (0, 0, -t / 2), (w, d, t), taper=(0.99, 0.99),
            bevel=0.004))
    for sx in (-1, 1):
        for sy in (-1, 1):
            add(box("Face_Bumper_%d%d" % (sx, sy), RUBBER, "prop",
                    (sx * (w / 2 - 0.020), sy * (d / 2 - 0.020), -t / 2),
                    (0.050, 0.050, t + 0.005), bevel=0.007))
    # screen well + the terminal
    sx0, sx1 = -0.046, 0.146
    sy0, sy1 = -0.070, 0.082
    add(box("Face_ScreenWell", INK, "prop", ((sx0 + sx1) / 2, (sy0 + sy1) / 2, -0.003),
            (sx1 - sx0 + 0.012, sy1 - sy0 + 0.012, 0.010), bevel=0.002))
    add(P.face("Face_ScreenPrint", "main", (sx0 + sx1) / 2, (sy0 + sy1) / 2,
               sx1 - sx0, sy1 - sy0, 0.0045))
    # IBIT23 name bar + green 22 C readout, along the bottom (hinge side)
    add(box("Face_IbitBar", SHELL2, "prop", (0.030, -0.106, -0.001), (0.176, 0.036, 0.006),
            bevel=0.002))
    add(P.face("Face_IbitPrint", "ibit", 0.030, -0.106, 0.168, 0.030, 0.0035))
    add(box("Face_TempHouse", INK, "prop", (0.126, -0.098, -0.001), (0.064, 0.040, 0.006),
            bevel=0.002))
    add(P.face("Face_TempPrint", "temp", 0.126, -0.098, 0.058, 0.034, 0.0035))
    # amber clock module, top left
    add(box("Face_Clock", INK, "prop", (-0.100, 0.092, -0.001), (0.086, 0.036, 0.006),
            bevel=0.002))
    add(P.face("Face_ClockPrint", "clock", -0.100, 0.092, 0.080, 0.030, 0.0035))
    # exposed PCB with a chip, a gold connector and rainbow ribbon cables
    add(box("Face_PCB", "NM_Rib_Green", "prop", (-0.100, 0.040, -0.0012),
            (0.086, 0.052, 0.003), bevel=0.0015))
    add(box("Face_Chip", INK, "prop", (-0.114, 0.042, 0.0018), (0.030, 0.026, 0.004), bevel=0.001))
    add(box("Face_Conn", GOLD, "prop", (-0.070, 0.024, 0.0018), (0.022, 0.020, 0.004), bevel=0.001))
    for i in range(4):
        add(box("Face_Pin_%d" % i, GOLD, "prop", (-0.132 + i * 0.008, 0.020, 0.0012),
                (0.005, 0.030, 0.002), bevel=0.0004))
    for i, mat in enumerate(("NM_Rib_Cyan", "NM_Rib_Orange", "NM_Rib_Violet",
                             "NM_Rib_Red", "NM_Rib_White")):
        x = -0.086 + i * 0.009
        add(NM.ribbon("Face_Ribbon_%d" % i, mat, "prop",
                      [(x, 0.022, 0.002), (x + 0.002, -0.004, 0.002),
                       (x + 0.020, -0.026, 0.002), (x + 0.040, -0.032, 0.002)], 0.0055, 0.0016))
    add(box("Face_RibbonPlug", SHELL2, "prop", (-0.020, -0.036, 0.001), (0.070, 0.016, 0.008),
            bevel=0.0015))
    # honeycomb gold mesh vent, lower left
    add(box("Face_MeshFrame", SHELL2, "prop", (-0.104, -0.042, -0.001), (0.086, 0.076, 0.006),
            bevel=0.002))
    add(box("Face_MeshBack", GOLD, "prop", (-0.104, -0.042, 0.0012), (0.076, 0.066, 0.003),
            bevel=0.001))
    add(NM.hex_grille("Face_Mesh", GOLD, "prop", (-0.104, -0.042, 0.0034), 0.078, 0.068,
                      cell=0.0052, thick=0.0012, axis='Z'))
    # hazard chevrons along the top edge, red status LED, sigma strip
    add(box("Face_HazBar", INK, "prop", (0.020, 0.112, -0.0008), (0.240, 0.018, 0.005),
            bevel=0.001))
    add(P.face("Face_HazPrint", "haz", 0.020, 0.112, 0.232, 0.014, 0.0028))
    add(box("Face_LED", "NM_RedGlow", "prop", (0.152, 0.112, 0.001), (0.012, 0.008, 0.004),
            bevel=0.0008))
    add(box("Face_Sigma", SHELL2, "prop", (0.157, 0.040, 0.0008), (0.010, 0.052, 0.003),
            bevel=0.0008))
    add(P.face("Face_Stencil", "stencil", 0.024, -0.118, 0.150, 0.010, 0.0025))
    # ribbed grip handle on the right edge
    add(box("Face_HandleSeat", SHELL2, "prop", (w / 2 - 0.006, -0.004, -t / 2),
            (0.012, 0.158, t * 0.92), bevel=0.002))
    for i in range(9):
        add(box("Face_HandleRib_%d" % i, RUBBER, "prop",
                (w / 2 - 0.001, -0.004 + (i - 4) * 0.0155, -t / 2),
                (0.010, 0.011, t * 0.80), bevel=0.0015))
    return o


# --------------------------------------------------------------- deck --------
def build_deck(state="open"):
    open_ang = {"closed": 0.0, "open": OPEN_ANGLE, "deploy": OPEN_ANGLE - 6}[state]
    fold_ang = {"closed": FOLD_TUCK, "open": 0.0, "deploy": 0.0}[state]
    extend = {"closed": 0.0, "open": 0.6, "deploy": 1.0}[state]

    root = empty("Cyberdeck", (0, 0, 0), size=0.06)
    hinge = empty("Hinge_Lid", (0.0, DECK_D / 2 - 0.010, BASE_T), (R(open_ang), 0, 0), root)
    fold_qr = empty("Hinge_FoldQR", (-FACE_W / 2 + 0.004, 0.062, 0.0), (0, 0, R(fold_ang)),
                    hinge)
    fold_sys = empty("Hinge_FoldSys", (-FACE_W / 2 + 0.004, -0.024, 0.0), (0, 0, R(fold_ang)),
                     hinge)

    base = assemble(_deck_base(root), "Deck_Base", root)
    roll = Matrix.Translation(Vector((0, -FACE_D / 2, 0))) @ Matrix.Rotation(math.pi, 4, 'X')
    face = assemble(face_group([], FACE_W, FACE_D, FACE_T), "Deck_Face", hinge, xform=roll)
    flaps = _flaps(fold_qr, fold_sys, roll=True)
    ants = _antennae(hinge, extend)
    marks = [empty("Grip", (0.0, -0.020, BASE_T + 0.004), parent=root),
             empty("Grip_L", (-DECK_W / 2 + 0.014, 0.0, BASE_T * 0.5), parent=root),
             empty("Grip_R", (DECK_W / 2 - 0.014, 0.0, BASE_T * 0.5), parent=root),
             empty("Deploy", (0.0, 0.0, 0.0), parent=root)]
    return [root, hinge, fold_qr, fold_sys] + ants + marks, base + face + flaps


def _deck_base(root):
    o = []
    w, d, t = DECK_W, DECK_D, BASE_T
    o.append(box("Base_Body", SHELL, "prop", (0, 0, t / 2), (w, d, t), taper=(0.99, 0.99),
                 bevel=0.005))
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(box("Base_Bumper_%d%d" % (sx, sy), RUBBER, "prop",
                         (sx * (w / 2 - 0.018), sy * (d / 2 - 0.016), t / 2),
                         (0.046, 0.044, t + 0.004), bevel=0.006))
        o.append(box("Base_Side_%d" % sx, SHELL2, "prop",
                     (sx * (w / 2 - 0.003), 0, t / 2), (0.010, d - 0.070, t - 0.006),
                     bevel=0.002))
    # hinge barrel across the back
    o.append(loft("Base_HingeBarrel", METAL, "prop", [
        (-(w - 0.070) / 2, 0.018, 0.018, d / 2 - 0.010, t + 0.001),
        (-(w - 0.070) / 2 + 0.008, 0.024, 0.024, d / 2 - 0.010, t + 0.001),
        ((w - 0.070) / 2 - 0.008, 0.024, 0.024, d / 2 - 0.010, t + 0.001),
        ((w - 0.070) / 2, 0.018, 0.018, d / 2 - 0.010, t + 0.001)], axis='X', bevel=0.002,
        seg=2))
    o.append(box("Base_HingeSeat", SHELL2, "prop", (0, d / 2 - 0.014, t - 0.004),
                 (w - 0.060, 0.026, 0.012), bevel=0.003))
    # keyboard well + amber key legends
    kw, kd = 0.252, 0.108
    kx, ky = -0.014, 0.016
    o.append(box("Base_KeyWell", INK, "prop", (kx, ky, t + 0.001), (kw + 0.012, kd + 0.012, 0.008),
                 bevel=0.002))
    o.append(pq("Base_Keys", "keys", (kx, ky, t + 0.0055), (kw, kd)))
    o.append(box("Base_KeyLip", SHELL2, "prop", (kx, ky + kd / 2 + 0.010, t + 0.002),
                 (kw + 0.016, 0.012, 0.006), bevel=0.0015))
    # green status LCD above the keys
    o.append(box("Base_LCD", INK, "prop", (-0.020, 0.100, t + 0.001), (0.210, 0.018, 0.006),
                 bevel=0.0015))
    o.append(pq("Base_LCDPrint", "lcd", (-0.020, 0.100, t + 0.0045), (0.204, 0.014)))
    # trackball + two buttons at the right of the keys
    tx, ty = 0.124, 0.006
    o.append(cyl("Base_BallWell", SHELL2, "prop", 0.030, 0.010, (tx, ty, t + 0.002), seg=20))
    o.append(cyl("Base_BallRing", RUBBER, "prop", 0.026, 0.006, (tx, ty, t + 0.004), seg=20))
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=0.019)
    b = mk("Base_Trackball", bm, SHELL2, "prop", 0.0)
    b.location = (tx, ty, t + 0.006)
    o.append(b)
    for i, (dx, dy) in enumerate(((-0.024, 0.036), (0.024, 0.036))):
        o.append(box("Base_Btn_%d" % i, INK, "prop", (tx + dx, ty + dy, t + 0.003),
                     (0.036, 0.026, 0.008), bevel=0.002))
    # gold trace work + hazard chevrons on the front right
    o.append(box("Base_GoldSeat", INK, "prop", (0.090, -0.104, t + 0.001), (0.150, 0.036, 0.005),
                 bevel=0.0015))
    o.append(pq("Base_Gold", "gold", (0.090, -0.104, t + 0.0045), (0.144, 0.030)))
    o.append(pq("Base_HazFront", "haz", (0.146, -0.122, t + 0.0015), (0.048, 0.012), 'front'))
    o.append(box("Base_HazBar", INK, "prop", (0.146, -0.120, t + 0.001), (0.054, 0.016, 0.005),
                 bevel=0.001))
    # red / green buttons and a stamp at the front left
    o.append(box("Base_BtnSeat", SHELL2, "prop", (-0.128, -0.108, t + 0.001), (0.062, 0.024, 0.006),
                 bevel=0.002))
    o.append(cyl("Base_BtnRed", "NM_Rib_Red", "prop", 0.009, 0.008, (-0.142, -0.108, t + 0.005),
                 seg=14))
    o.append(cyl("Base_BtnGrn", "NM_Rib_Green", "prop", 0.009, 0.008, (-0.118, -0.108, t + 0.005),
                 seg=14))
    o.append(pq("Base_Stamp", "stencil", (-0.128, -0.128, t + 0.0015), (0.060, 0.008), 'front'))
    # left edge port bay + rubber strap
    o.append(box("Base_PortBay", METAL, "prop", (-w / 2 + 0.002, -0.040, t / 2),
                 (0.008, 0.070, 0.020), bevel=0.002))
    for i in range(3):
        o.append(box("Base_Port_%d" % i, INK, "prop", (-w / 2 - 0.002, -0.058 + i * 0.018, t / 2),
                     (0.006, 0.010, 0.010), bevel=0.0008))
    o.append(NM.ribbed_bar("Base_Strap", RUBBER, "prop", (-w / 2 - 0.006, 0.070, t / 2),
                           0.008, 0.040, ribs=4, rot=(0, 0, 0)))
    # underside: feet and a mesh vent
    o.append(box("Base_MeshSeat", SHELL2, "prop", (0.030, 0.040, -0.001), (0.120, 0.070, 0.004),
                 bevel=0.002))
    gm = NM.hex_grille("Base_Mesh", GOLD, "prop", (0.030, 0.040, -0.0035), 0.108, 0.058,
                       cell=0.0110, thick=0.0032, axis='Z')
    gm.rotation_euler = (R(180), 0, 0)
    o.append(gm)
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(cyl("Base_Foot_%d%d" % (sx, sy), RUBBER, "prop", 0.011, 0.006,
                         (sx * (w / 2 - 0.030), sy * (d / 2 - 0.030), -0.002), seg=14))
    return o


def _flaps(hinge_qr, hinge_sys, roll=False):
    """Two fold-out side flaps: an orange QR pad and the cyan sysinfo screen."""
    out = []
    # QR flap
    o = []
    fw, fd, ft = 0.070, 0.076, 0.009
    o.append(box("QR_Body", SHELL, "prop", (-fw / 2, 0, -ft / 2), (fw, fd, ft), bevel=0.0025))
    o.append(box("QR_Well", INK, "prop", (-fw / 2, 0, -0.001), (fw - 0.010, fd - 0.010, 0.005),
                 bevel=0.0015))
    o.append(pq("QR_Print", "qr", (-fw / 2, 0, 0.0022), (fw - 0.016, fd - 0.016), 'up'))
    o.append(cyl("QR_Hinge", METAL, "prop", 0.0035, fd - 0.008, (0, 0, -ft / 2),
                 rot=(R(90), 0, 0), seg=10))
    out += assemble(o, "Deck_QR", hinge_qr, xform=_flap_xform(roll))
    # sysinfo flap
    o = []
    fw2, fd2, ft2 = 0.104, 0.082, 0.009
    o.append(box("SYS_Body", SHELL, "prop", (-fw2 / 2, 0, -ft2 / 2), (fw2, fd2, ft2),
                 bevel=0.0025))
    o.append(box("SYS_Bumper_L", RUBBER, "prop", (-fw2 + 0.008, 0, -ft2 / 2),
                 (0.016, fd2, ft2 + 0.003), bevel=0.004))
    o.append(box("SYS_Well", INK, "prop", (-fw2 / 2, 0, -0.001),
                 (fw2 - 0.012, fd2 - 0.012, 0.005), bevel=0.0015))
    o.append(pq("SYS_Print", "fold", (-fw2 / 2, 0.002, 0.0022), (fw2 - 0.020, fd2 - 0.018), 'up'))
    o.append(cyl("SYS_Cyan", "NM_Rib_Cyan", "prop", 0.0035, fd2 - 0.030,
                 (-fw2 / 2, -fd2 / 2 + 0.014, 0.0018), rot=(R(90), 0, 0), seg=10))
    o.append(cyl("SYS_Hinge", METAL, "prop", 0.0035, fd2 - 0.008, (0, 0, -ft2 / 2),
                 rot=(R(90), 0, 0), seg=10))
    o.append(cyl("SYS_Dot", "NM_Rib_Red", "prop", 0.004, 0.005,
                 (-fw2 + 0.016, -fd2 / 2 + 0.010, 0.0016), seg=10))
    out += assemble(o, "Deck_SYS", hinge_sys, xform=_flap_xform(roll))
    return out


def _flap_xform(roll):
    return Matrix.Rotation(math.pi, 4, 'X') if roll else None


def _antennae(hinge, extend):
    """Twin telescoping whips rooted on the lid's top edge, raked back."""
    out = []
    for sgn, side in ((-1, "A"), (1, "B")):
        origin = Vector((sgn * 0.124, -FACE_D / 2 - 0.006, -0.004))
        d = Vector((sgn * 0.16, -1.0, 0.0)).normalized()
        out.append(box("Ant_%s_Seat" % side, SHELL2, "prop", tuple(origin),
                       (0.014, 0.014, 0.012), bevel=0.0015))
        pos = origin.copy()
        radii = (0.0022, 0.0017, 0.0013)
        lens = (0.040, 0.036, 0.032)
        for i in range(3):
            seg = cyl("Ant_%s_%d" % (side, i + 1), METAL, "prop", radii[i], lens[i],
                      tuple(pos + d * (lens[i] / 2)), seg=10, bevel=0.0004)
            seg.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
            out.append(seg)
            pos = pos + d * (lens[i] * (0.40 + 0.60 * extend))
        out.append(ball("Ant_%s_Tip" % side, "NM_RedGlow", "prop", 0.0026,
                        tuple(pos + d * 0.004), seg=10))
    return assemble(out, "Deck_Ant", hinge)


# -------------------------------------------------------------- tablet --------
def build_tablet(state="open"):
    root = empty("Tablet", (0, 0, 0), size=0.05)
    fold_ang = 0.0 if state != "closed" else FOLD_TUCK
    hinge_qr = empty("Hinge_FoldQR", (-TAB_W / 2 + 0.004, 0.062, 0.0), (0, 0, R(fold_ang)), root)
    hinge_sys = empty("Hinge_FoldSys", (-TAB_W / 2 + 0.004, -0.024, 0.0), (0, 0, R(fold_ang)),
                      root)
    body = assemble(face_group([], TAB_W, TAB_D, TAB_T), "Tab_Body", root)
    o = []
    # thick ribbed spine along the lower edge, with the coiled cable and gold trim
    o.append(box("Spine_Block", SHELL2, "prop", (0.0, -TAB_D / 2 + 0.014, -TAB_T / 2),
                 (TAB_W - 0.050, 0.044, TAB_T + 0.012), bevel=0.005))
    for i in range(12):
        o.append(box("Spine_Rib_%d" % i, METAL, "prop",
                     (-(TAB_W - 0.090) / 2 + i * (TAB_W - 0.090) / 11,
                      -TAB_D / 2 + 0.014, -TAB_T - 0.004),
                     (0.014, 0.016, 0.010), bevel=0.0015))
    o.append(box("Spine_GoldSeat", INK, "prop", (0.060, -TAB_D / 2 + 0.040, 0.001),
                 (0.150, 0.020, 0.005), bevel=0.0015))
    o.append(pq("Spine_Gold", "gold", (0.060, -TAB_D / 2 + 0.040, 0.0038), (0.144, 0.016)))
    o.append(pq("Spine_Haz", "haz", (0.140, -TAB_D / 2 - 0.0012, -TAB_T * 0.5), (0.040, 0.010),
                'front'))
    for tag, mat, dr, wr, turns in (("Spine_Coil", "NM_Rib_Cyan", 0.0105, 0.0020, 9.0),
                                    ("Spine_Coil2", "NM_Rib_Amber", 0.0122, 0.0016, 9.0)):
        coil = NM.helix_cable(tag, mat, "prop", (0, 0, 0), dr, wr, turns, 0.092, layers=1,
                              seg=16)
        # bake the axis into the mesh: a spool of cable lying along the spine
        coil.data.transform(Matrix.Rotation(R(90), 4, 'Y'))
        coil.location = (-0.040, -TAB_D / 2 + 0.014, 0.006)
        coil.rotation_euler = (0, 0, 0)
        o.append(coil)
    for sgn, side in ((-1, "A"), (1, "B")):
        origin = Vector((TAB_W / 2 - 0.020 - (1 if sgn > 0 else 0) * 0.0, TAB_D / 2 - 0.010,
                         TAB_T * 0.5))
        origin.x = TAB_W / 2 - 0.016 - (0.012 if sgn < 0 else 0.0)
        d = Vector((0.0, 0.10, 1.0)).normalized()
        o.append(box("Tab_AntSeat_%s" % side, SHELL2, "prop", tuple(origin),
                     (0.010, 0.010, 0.008), bevel=0.0012))
        seg = cyl("Tab_Ant_%s" % side, METAL, "prop", 0.0016, 0.088,
                  tuple(origin + d * 0.046), seg=10, bevel=0.0003)
        seg.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
        o.append(seg)
    o.append(box("Tab_DockRail", SHELL2, "prop", (0.0, 0.040, -TAB_T - 0.002),
                 (TAB_W * 0.5, 0.012, 0.005), bevel=0.0015))
    body += assemble(o, "Tab_Extra", root)
    flaps = _flaps(hinge_qr, hinge_sys)
    marks = [empty("Grip", (0.0, -TAB_D / 2 + 0.020, TAB_T / 2), parent=root),
             empty("Holster", (0.0, 0.0, 0.0), parent=root)]
    return [root, hinge_qr, hinge_sys] + marks, body + flaps
