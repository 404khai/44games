import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, ring, lathe, prism, bolt, text, stadium, stadium_ring, tube_path
import bpy
from mathutils import Vector, Matrix

L.G["_script"] = __file__
L.begin("Bomb")

RAD = lambda a, y, r: (r * math.cos(math.radians(a)), y, r * math.sin(math.radians(a)))
QUAT = lambda a: Vector((math.cos(math.radians(a)), 0, math.sin(math.radians(a)))).to_track_quat('Z', 'Y').to_euler()
TAN = lambda a: Vector((-math.sin(math.radians(a)), 0, math.cos(math.radians(a))))


def radial(name, a, y, r, size, mat, bev=0.0015):
    o = box(name, (0, 0, 0), size, mat, bev)
    o.rotation_euler = QUAT(a)
    o.location = RAD(a, y, r)
    return o


def fin(name, a, pts, thick, mat, bev=0.0012):
    o = prism(name, [(y, rr) for y, rr in pts], thick, mat, axis='X', bev=bev)
    o.rotation_euler = (0, math.radians(a), 0)
    return o


# ================================================== NOSE
nose_prof = [(-0.352, 0.022), (-0.347, 0.042), (-0.337, 0.060), (-0.319, 0.076),
             (-0.294, 0.088), (-0.262, 0.096), (-0.222, 0.100), (-0.150, 0.101)]
nose = lathe("Bomb_Nose", nose_prof, M("gunmetal"), segs=24, axis='Y', smooth=False)


def nose_r(y):
    for (y0, r0), (y1, r1) in zip(nose_prof, nose_prof[1:]):
        if y0 - 1e-6 <= y <= y1 + 1e-6:
            t = 0.0 if abs(y1 - y0) < 1e-9 else (y - y0) / (y1 - y0)
            return r0 + (r1 - r0) * t
    return nose_prof[0][1] if y < nose_prof[0][0] else nose_prof[-1][1]


def surf(a_center, off):
    def fn(u, v):
        y = -0.244 + u
        ang = a_center + math.degrees(v / max(0.02, nose_r(y)))
        return Vector(RAD(ang, y, nose_r(y) + off))
    return fn


def win_pod(i, a, L_, W_, mat, off, ring=False, ring_w=0.0):
    if ring:
        o = L.surface_ring("Bomb_Win%d" % i, L.ellipse_pts(L_ + ring_w, W_ + ring_w * 1.4, 48),
                           L.ellipse_pts(L_, W_, 48), surf(a, off), mat, rings=2)
    else:
        o = L.surface_disc("Bomb_Win%d" % i, L.ellipse_pts(L_, W_, 48), surf(a, off), mat, rings=4)
    return o


for i, a in enumerate((10, 95, 190, 275)):
    L_ = 0.140 if a in (10, 190) else 0.112
    W_ = 0.074 if a in (10, 190) else 0.056
    win_pod(i, a, L_, W_, M("gunmetal_lt"), 0.0045, ring=True, ring_w=0.013)
    win_pod(10 + i, a, L_, W_, M("blue_glow"), 0.0022)
    win_pod(20 + i, a, L_ * 0.76, W_ * 0.58, M("cyan_glow"), 0.0030)

# tip spike and collars
lathe("Bomb_Spike", [(-0.390, 0.005), (-0.380, 0.013), (-0.364, 0.019), (-0.352, 0.021)],
      M("amber"), segs=8, axis='Y', smooth=False)
lathe("Bomb_SpikeCollar", [(-0.355, 0.024), (-0.349, 0.026)], M("steel"), segs=16, axis='Y')
for i, y in enumerate((-0.318, -0.196)):
    rr = nose_r(y) + 0.0018
    ring("Bomb_NoseSeam%d" % i, (0, y, 0), rr, rr - 0.006, 0.005, M("graphite"), axis='Y', segs=24)
for a, y in ((38, -0.190), (-42, -0.190), (146, -0.190), (214, -0.190)):
    ring("Bomb_NosePlate%d" % int(a + 220), (0, 0, 0), 0.030, 0.0, 0.007, M("gunmetal_lt"),
         axis='Z', segs=6)
    o = bpy.data.objects["Bomb_NosePlate%d" % int(a + 220)]
    o.matrix_world = (Matrix.Translation(Vector(RAD(a, y, 0.0955))) @
                      Vector((math.cos(math.radians(a)), 0, math.sin(math.radians(a)))).to_track_quat('Z', 'Y').to_matrix().to_4x4())
for i in range(10):
    a = 18 + i * 36
    bolt("Bomb_NoseBolt%d" % i, RAD(a, -0.168, 0.0995),
         (math.cos(math.radians(a)), 0, math.sin(math.radians(a))), 0.0048, 0.005, M("steel"))

# ================================================== CANISTER COLLAR
cyl("Bomb_Core", (0, -0.097, 0), 0.062, 0.116, M("graphite"), axis='Y', segs=32)
for i in range(8):
    a = i * 45.0
    p = RAD(a, -0.098, 0.0725)
    cyl("Bomb_Can%d" % i, p, 0.0212, 0.132, M("blue_cell"), axis='Y', segs=18)
    ring("Bomb_CanEndF%d" % i, (p[0], -0.142, p[2]), 0.0222, 0.0175, 0.014, M("steel"), axis='Y', segs=18)
    cyl("Bomb_CanCap%d" % i, (p[0], -0.016, p[2]), 0.0222, 0.040, M("magenta_dk"), axis='Y', segs=18)
    ring("Bomb_CanCapR%d" % i, (p[0], 0.004, p[2]), 0.0235, 0.0195, 0.009, M("steel"), axis='Y', segs=18)
    cyl("Bomb_CanTip%d" % i, (p[0], -0.024, p[2]), 0.0188, 0.014, M("magenta"), axis='Y', segs=16)
ring("Bomb_CageA", (0, -0.162, 0), 0.1045, 0.086, 0.030, M("graphite"), axis='Y', segs=40)
ring("Bomb_CageB", (0, -0.042, 0), 0.1055, 0.086, 0.032, M("graphite"), axis='Y', segs=40)
ring("Bomb_CageBand", (0, -0.042, 0), 0.1085, 0.101, 0.011, M("cobalt_dk"), axis='Y', segs=40)
ring("Bomb_CageBand2", (0, -0.162, 0), 0.1075, 0.101, 0.011, M("cobalt_dk"), axis='Y', segs=40)
for i in range(4):
    a = 22.5 + i * 90
    radial("Bomb_CageBar%d" % i, a, -0.150, 0.100, (0.030, 0.030, 0.014), M("graphite"), 0.0015)
    fin("Bomb_Claw%d" % i, a,
        [(-0.044, 0.086), (-0.044, 0.104), (-0.150, 0.104), (-0.176, 0.112),
         (-0.222, 0.100), (-0.188, 0.086), (-0.150, 0.082)], 0.019, M("amber"))
    fin("Bomb_ClawIn%d" % i, a,
        [(-0.052, 0.070), (-0.052, 0.082), (-0.146, 0.084), (-0.146, 0.072)], 0.026, M("amber"))
    fin("Bomb_Blade%d" % i, a,
        [(-0.210, 0.096), (-0.152, 0.100), (-0.130, 0.148), (-0.182, 0.152)],
        0.011, M("amber"))
# cable wrap: two wraps clamping the collar to the body + one feed line
for i, y in enumerate((-0.036, -0.016)):
    ring("Bomb_CableWrap%d" % i, (0, y, 0), 0.1085, 0.1020, 0.011, M("rubber"), axis='Y', segs=40)
cpts = [Vector(RAD(198 + t * 7, 0.020 + t * 0.150, 0.1035 + math.sin(t * 3.14) * 0.0035))
        for t in [i / 12.0 for i in range(13)]]
tube_path("Bomb_CableRun", cpts, 0.0050, M("rubber"), segs=8)

# ================================================== BODY
body_prof = [(-0.045, 0.1005), (0.010, 0.1018), (0.150, 0.1018), (0.214, 0.1005)]
lathe("Bomb_Body", body_prof, M("orange_dk"), segs=48, axis='Y')
lathe("Bomb_BodyFront", [(-0.045, 0.1026), (0.020, 0.1026)], M("orange"), segs=48, axis='Y')
for i, y in enumerate((0.000, 0.132, 0.202)):
    ring("Bomb_Seam%d" % i, (0, y, 0), 0.1046, 0.0965, 0.0055, M("graphite"), axis='Y', segs=48)
ring("Bomb_Strap", (0, 0.082, 0), 0.1052, 0.0995, 0.016, M("steel"), axis='Y', segs=48)
radial("Bomb_StrapBuckle", 0, 0.082, 0.1035, (0.028, 0.022, 0.014), M("chrome"), 0.0015)
for i, (a, y, s) in enumerate(((152, 0.040, (0.05, 0.030)), (174, 0.096, (0.038, 0.024)),
                               (206, 0.152, (0.052, 0.026)), (130, 0.164, (0.030, 0.040)),
                               (298, 0.056, (0.040, 0.050)), (332, 0.140, (0.030, 0.030)))):
    radial("Bomb_Wear%d" % i, a, y, 0.1018, (s[0], s[1], 0.004), M("rust"), 0.0008)
# LCD + keypad
radial("Bomb_LCDPlate", 4, 0.106, 0.0952, (0.100, 0.088, 0.012), M("gunmetal_lt"), 0.002)
radial("Bomb_LCDBezel", 4, 0.128, 0.1006, (0.074, 0.040, 0.006), M("graphite"), 0.001)
radial("Bomb_LCDScreen", 4, 0.128, 0.1022, (0.062, 0.030, 0.004), M("green_lcd"), 0.0006)
for r_ in range(2):
    for c_ in range(3):
        o = box("Bomb_Key%d_%d" % (r_, c_), (0, 0, 0), (0.014, 0.0095, 0.007), M("graphite"), 0.0015)
        o.rotation_euler = QUAT(4)
        o.location = Vector(RAD(4, 0.100 - r_ * 0.0130, 0.1012)) + TAN(4) * ((c_ - 1.0) * 0.0150)
for i in range(2):
    radial("Bomb_Clip%d" % i, 4, 0.058 + i * 0.096, 0.1018, (0.016, 0.010, 0.016), M("steel"), 0.001)
text("Bomb_StencilA", "MK-IV", 0.015, RAD(206, 0.052, 0.1024), '+Y', M("graphite"), depth=0.0012)
text("Bomb_StencilB", "220 / DEMO", 0.011, RAD(206, 0.080, 0.1024), '+Y', M("graphite"), depth=0.0012)
for i in range(5):
    L.bar_rot("Bomb_Haz%d" % i, '+X', RAD(250, 0, 0.1018), (i - 2) * 0.030, 0.0,
              0.016, 0.052, math.radians(38), 0.0012, M("hazard_y"), bev=0.0)
for i in range(6):
    a = 8 + i * 45
    bolt("Bomb_BodyBolt%d" % i, RAD(a, 0.202, 0.1008),
         (math.cos(math.radians(a)), 0, math.sin(math.radians(a))), 0.0046, 0.005, M("steel"))

# ================================================== TAIL
tail_prof = [(0.210, 0.1005), (0.238, 0.1015), (0.300, 0.0965), (0.334, 0.080),
             (0.350, 0.054), (0.356, 0.028)]
lathe("Bomb_Tail", tail_prof, M("gunmetal"), segs=14, axis='Y', smooth=False)
ring("Bomb_TailBand", (0, 0.220, 0), 0.1045, 0.094, 0.020, M("cobalt_dk"), axis='Y', segs=40)
ring("Bomb_TailBand2", (0, 0.296, 0), 0.1010, 0.094, 0.010, M("cobalt"), axis='Y', segs=40)
lathe("Bomb_TailCap", [(0.352, 0.042), (0.360, 0.030)], M("steel"), segs=24, axis='Y')
cyl("Bomb_Exhaust", (0, 0.363, 0), 0.026, 0.010, M("graphite"), axis='Y', segs=12, smooth=False)
bigfin = [(0.198, 0.088), (0.346, 0.094), (0.354, 0.146), (0.314, 0.168), (0.246, 0.162), (0.208, 0.130)]
for i in range(4):
    a = i * 90.0
    fin("Bomb_FinBig%d" % i, a, bigfin, 0.014, M("amber"))
    fin("Bomb_FinBigEdge%d" % i, a,
        [(0.346, 0.096), (0.354, 0.146), (0.340, 0.148), (0.332, 0.097)], 0.0155, M("orange_dk"))
    fin("Bomb_FinSmall%d" % i, a + 45.0,
        [(0.230, 0.100), (0.328, 0.100), (0.334, 0.124), (0.290, 0.136), (0.250, 0.128)],
        0.009, M("gunmetal_lt"))
for i in range(3):
    yy = 0.250 + i * 0.032
    ring("Bomb_TailSeam%d" % i, (0, yy, 0), 0.1018 - i * 0.004, 0.096, 0.004,
         M("graphite"), axis='Y', segs=14)
for i in range(8):
    a = i * 45 + 22
    bolt("Bomb_TailBolt%d" % i, RAD(a, 0.252, 0.1012),
         (math.cos(math.radians(a)), 0, math.sin(math.radians(a))), 0.0044, 0.005, M("steel"))

# ================================================== HANDLE
for sx in (-1, 1):
    box("Bomb_HandlePost%d" % sx, (sx * 0.058, 0.062, 0.114), (0.016, 0.030, 0.038), M("gunmetal"), 0.002)
    box("Bomb_HandleFoot%d" % sx, (sx * 0.058, 0.062, 0.098), (0.040, 0.046, 0.012), M("gunmetal_lt"), 0.002)
cyl("Bomb_HandleBar", (0, 0.062, 0.136), 0.0112, 0.124, M("rubber"), axis='X', segs=20)
for sx in (-1, 1):
    cyl("Bomb_HandleCollar%d" % sx, (sx * 0.055, 0.062, 0.136), 0.0138, 0.013, M("chrome"),
        axis='X', segs=20)

L.marker("Hold", (0, 0.062, 0.136), 0.032)
L.marker("Grip_A", (-0.052, 0.062, 0.136), 0.026)
L.marker("Grip_B", (0.052, 0.062, 0.136), 0.026)
L.stats()

# ================================================== RENDER
L.setup_render(samples=64, floor_z=-0.170, bg=(0.56, 0.59, 0.64), exposure=-0.25)
L.lights(scale=0.62)
fig = L.scale_figure(loc=(-0.34, 0.62, -0.170))
L.camera()
L.shot("bomb_3q.png", (1.05, -0.95, 0.66), (0, 0.01, -0.01), lens=58, res=(1400, 1050))
L.shot("bomb_side.png", (1.7, 0.12, 0.0), (0, 0.12, 0), ortho=1.30, res=(1500, 900))
L.shot("bomb_top.png", (0, 0.0, 1.7), (0, 0, 0), ortho=0.80, res=(1500, 760), hide=fig)
L.shot("bomb_nose.png", (0.46, -0.66, 0.30), (0, -0.24, 0.0), lens=80, res=(1200, 1000), hide=fig)
L.shot("bomb_tail.png", (-0.52, 0.58, 0.30), (0, 0.24, 0.0), lens=80, res=(1200, 1000), hide=fig)
L.sbs(os.path.join(L._root_dir(), "references/bomb.jpeg"),
      os.path.join(L.RENDERS, "bomb_3q.png"), "bomb_ref_sbs.png")
L.save_blend("art/blender/props/bomb.blend")
L.export_glb("game/assets/props/bomb/bomb.glb")
print("BOMB DONE")
