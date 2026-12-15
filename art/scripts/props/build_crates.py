import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, ring, prism, text, bolt
import bpy
from mathutils import Vector

L.G["_script"] = __file__


def sub_root(name, x=0.0, y=0.0, rot=0.0):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    L.G["col"].objects.link(e)
    e.location = (x, y, 0)
    e.rotation_euler = (0, 0, rot)
    L.G["root"] = e
    return e


def hardware(W, D, H, edge_mat, accent_mat, lid_mat, n_latch=2):
    """Corner castings, lid, base skid, latches and grip recesses shared by all crates."""
    t = 0.020                                   # casting size
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("EdgePost_%d_%d" % (sx, sy), (sx * (W / 2 - 0.004), sy * (D / 2 - 0.004), H / 2),
                (0.052, 0.052, H - 0.004), edge_mat, 0.006, segs=3)
            box("EdgeCap_%d_%d" % (sx, sy), (sx * (W / 2 - 0.004), sy * (D / 2 - 0.004), H - 0.004),
                (0.062, 0.062, 0.038), edge_mat, 0.005, segs=3)
    box("BaseSkid", (0, 0, 0.024), (W - 0.010, D - 0.010, 0.048), edge_mat, 0.005)
    for sx in (-1, 1):
        box("SkidFoot_%d" % sx, (sx * (W / 2 - 0.055), 0, 0.012), (0.090, D - 0.030, 0.024),
            edge_mat, 0.004)
    box("Lid", (0, 0, H + 0.012), (W - 0.014, D - 0.014, 0.032), lid_mat, 0.005, segs=3)
    box("LidLip", (0, 0, H - 0.004), (W - 0.004, D - 0.004, 0.014), lid_mat, 0.004)
    for i in range(n_latch):
        x = -W * 0.26 + i * (W * 0.52 / max(1, n_latch - 1))
        box("LatchBracket_%d" % i, (x, -D / 2 - 0.004, H - 0.020), (0.036, 0.014, 0.048),
            M("graphite"), 0.003)
        box("LatchBolt_%d" % i, (x, -D / 2 - 0.012, H - 0.010), (0.014, 0.010, 0.020),
            M("chrome"), 0.002)
        box("LatchHook_%d" % i, (x, -D / 2 - 0.008, H + 0.006), (0.020, 0.010, 0.016),
            M("steel"), 0.002)
    for sx in (-1, 1):
        box("Grip_%d" % sx, (sx * (W / 2 + 0.001), 0, H * 0.62), (0.006, D * 0.34, 0.026),
            M("graphite"), 0.002)
        box("GripBar_%d" % sx, (sx * (W / 2 + 0.004), 0, H * 0.62), (0.004, D * 0.30, 0.016),
            M("steel"), 0.001)
    for sx in (-1, 1):
        for k in range(3):
            bolt("HW_%d_%d" % (sx, k), (sx * (W / 2 - 0.006), -D / 8 + k * D / 8, H - 0.030),
                 (sx, 0, 0), 0.0042, 0.003, M("steel"))


def bands(W, D, H, z, mat, thick=0.026):
    for i, (c, s) in enumerate((((0, -D / 2, z), (W + 0.006, 0.010, thick)),
                                ((0, D / 2, z), (W + 0.006, 0.010, thick)),
                                ((-W / 2, 0, z), (0.010, D + 0.006, thick)),
                                ((W / 2, 0, z), (0.010, D + 0.006, thick)))):
        box("Band%d" % i, c, s, mat, 0.002)


# ---------------------------------------------------------------- variants
def crate_small():
    W, D, H = 0.60, 0.40, 0.36
    box("Body", (0, 0, H / 2), (W, D, H), M("lime"), 0.006, segs=3)
    hardware(W, D, H, M("graphite"), M("lime"), M("graphite"), n_latch=2)
    bands(W, D, H, H * 0.54, M("graphite"), 0.020)
    box("PanelF", (0, -D / 2 + 0.002, H * 0.32), (W * 0.62, 0.006, H * 0.30), M("lime"), 0.002)
    text("Txt_Ammo", "7.62 MK2", 0.052, (0, -D / 2 - 0.003, H * 0.33), '-Y', M("black"),
         depth=0.0004, space=1.05, bold=0.0004)
    text("Txt_Stencil", "UESC  AMMO", 0.022, (0, -D / 2 - 0.003, H * 0.19), '-Y', M("graphite"),
         depth=0.0004, space=1.15)
    for i in range(3):
        L.bar_rot("Chevron%d" % i, '-Y', (0, -D / 2 - 0.002, H * 0.70), -0.10 + i * 0.10, 0,
                  0.014, 0.10, math.radians(38), 0.0004, M("black"), bev=0.0)
    box("TopHandleRec", (0, 0, H + 0.030), (0.24, 0.060, 0.010), M("graphite"), 0.002)
    box("TopHandleBar", (0, 0, H + 0.034), (0.20, 0.026, 0.010), M("steel"), 0.002)
    box("Label", (W * 0.30, -D / 2 - 0.002, H * 0.80), (0.070, 0.004, 0.040), M("black"), 0.001)
    return W, D, H


def crate_std():
    W, D, H = 0.90, 0.70, 0.80
    box("Body", (0, 0, H / 2), (W, D, H), M("cobalt"), 0.007, segs=3)
    hardware(W, D, H, M("orange"), M("orange"), M("white"), n_latch=2)
    bands(W, D, H, H * 0.32, M("orange"), 0.036)
    box("PanelF", (0, -D / 2 + 0.002, H * 0.74), (W * 0.70, 0.006, H * 0.26), M("cobalt_dk"), 0.002)
    text("Txt_22", "22", 0.260, (-W * 0.20, -D / 2 - 0.004, H * 0.52), '-Y', M("white"),
         depth=0.002, space=1.0, bold=0.0006)
    text("Txt_UESC", "UESC", 0.058, (W * 0.24, -D / 2 - 0.003, H * 0.74), '-Y', M("white"),
         depth=0.0004, space=1.1, bold=0.0003)
    text("Txt_Cargo", "CARGO / 4", 0.030, (W * 0.24, -D / 2 - 0.003, H * 0.66), '-Y', M("offwhite_dk"),
         depth=0.0004, space=1.1)
    # UESC cross mark
    cxx, czz = W * 0.26, H * 0.52
    box("CrossH", (cxx, -D / 2 - 0.004, czz), (0.080, 0.004, 0.022), M("white"), 0.0)
    box("CrossV", (cxx, -D / 2 - 0.004, czz), (0.022, 0.004, 0.080), M("white"), 0.0)
    box("TagPlate", (-W * 0.34, -D / 2 - 0.0015, H * 0.14), (0.18, 0.0022, 0.080), M("white"), 0.0006)
    text("Txt_Tag", "SECTOR 7", 0.028, (-W * 0.34, -D / 2 - 0.005, H * 0.14), '-Y', M("black"),
         depth=0.0004, space=1.1, bold=0.0002)
    return W, D, H


def crate_tall():
    W, D, H = 1.20, 0.80, 1.60
    box("Body", (0, 0, H / 2), (W, D, H), M("warmwhite"), 0.008, segs=3)
    hardware(W, D, H, M("graphite"), M("orange"), M("graphite"), n_latch=2)
    bands(W, D, H, H * 0.68, M("orange"), 0.120)
    bands(W, D, H, H * 0.16, M("graphite"), 0.040)
    box("PanelF", (0, -D / 2 + 0.003, H * 0.40), (W * 0.66, 0.008, H * 0.34), M("offwhite_dk"), 0.002)
    text("Txt_07", "07", 0.520, (-W * 0.18, -D / 2 - 0.004, H * 0.38), '-Y', M("graphite"),
         depth=0.002, space=1.0, bold=0.0010)
    text("Txt_Sup", "SUPPLY", 0.070, (W * 0.20, -D / 2 - 0.003, H * 0.44), '-Y', M("graphite"),
         depth=0.0004, space=1.12, bold=0.0004)
    text("Txt_Bay", "BAY 3 / 1.6T", 0.034, (W * 0.20, -D / 2 - 0.003, H * 0.36), '-Y', M("offwhite_dk"),
         depth=0.0004, space=1.1)
    text("Txt_Num", "07", 0.150, (0, -D / 2 - 0.004, H * 0.68), '-Y', M("black"),
         depth=0.0004, space=1.0, bold=0.0005)
    for i in range(4):
        box("Vent%d" % i, (W * 0.32, -D / 2 - 0.002, H * 0.16 + i * 0.036), (0.16, 0.004, 0.012),
            M("graphite"), 0.0)
    # forklift slots
    box("ForkSlotL", (-W * 0.22, 0, 0.060), (0.16, D + 0.014, 0.070), M("graphite"), 0.004)
    box("ForkSlotR", (W * 0.22, 0, 0.060), (0.16, D + 0.014, 0.070), M("graphite"), 0.004)
    return W, D, H


def crate_cover():
    W, D, H = 1.60, 0.85, 0.55
    box("Body", (0, 0, H / 2), (W, D, H), M("orange"), 0.007, segs=3)
    hardware(W, D, H, M("steel"), M("orange"), M("graphite"), n_latch=2)
    box("Deck", (0, 0, H + 0.028), (W - 0.020, D - 0.020, 0.030), M("graphite"), 0.005)
    for i in range(11):
        box("DeckRib%d" % i, (-W * 0.40 + i * W * 0.08, 0, H + 0.046), (0.030, D - 0.070, 0.012),
            M("gunmetal"), 0.002)
    box("HazBand", (0, -D / 2 - 0.0008, H * 0.34), (W - 0.030, 0.003, 0.170), M("black"), 0.001)
    for i in range(11):
        L.bar_rot("Haz%d" % i, '-Y', (0, -D / 2 - 0.003, H * 0.34), -0.66 + i * 0.132, 0,
                  0.042, 0.170, math.radians(42), 0.0004, M("hazard_y"), bev=0.0)
    text("Txt_Hazard", "COVER", 0.090, (0, -D / 2 - 0.003, H * 0.74), '-Y', M("black"),
         depth=0.0004, space=1.14, bold=0.0005)
    text("Txt_NoStep", "NO STEP", 0.042, (0, D / 2 + 0.003, H * 0.30), '+Y', M("graphite"),
         depth=0.0004, space=1.1)
    for sx in (-1, 1):
        box("Rail_%d" % sx, (sx * (W / 2 - 0.020), 0, H + 0.052), (0.024, D - 0.030, 0.016),
            M("steel"), 0.003)
    return W, D, H


BUILDERS = [
    ("crate_small", crate_small, 0.46, (0.62, -0.55, 0.44)),
    ("crate_std", crate_std, 0.60, (1.25, -1.05, 0.90)),
    ("crate_tall", crate_tall, 0.86, (1.90, -1.65, 1.45)),
    ("crate_cover", crate_cover, 0.72, (1.55, -1.30, 0.62)),
]

for name, fn, sc, cam in BUILDERS:
    L.begin(name)
    W, D, H = fn()
    L.marker("PickupPoint", (0, 0, H + 0.10), 0.06)
    L.stats()
    L.setup_render(samples=48, floor_z=0.0)
    L.lights(center=(0, 0, H * 0.5), scale=max(0.6, H * 0.95))
    fig = L.scale_figure(loc=(W * 1.05, D * 0.75, 0.0))
    L.camera()
    d = max(W, D, H) * 2.2
    L.shot("%s_3q.png" % name, (d * 0.80, -d * 1.00, d * 0.66), (0, 0, H * 0.46), lens=58,
           res=(1250, 1100))
    L.shot("%s_front.png" % name, (0, -3.0, H * 0.5), (0, 0, H * 0.5), ortho=max(W, H) * 1.35,
           res=(1000, 1200), hide=fig)
    L.shot("%s_top.png" % name, (0, 0, 3.0), (0, 0, H * 0.5), ortho=max(W, D) * 1.40,
           res=(1200, 900), hide=fig)
    L.save_blend("art/blender/props/%s.blend" % name)
    L.export_glb("game/assets/props/%s/%s.glb" % (name, name))
    print(name, "DONE")

# ---------------------------------------------------------------- lineup
L.begin("CrateLineup")
sub_root("LineupRoot")
offs = [(-2.30, 0.0), (-1.15, 0.30), (0.55, 0.0), (2.35, 0.35)]
rots = [0.0, 0.10, -0.06, 0.06]
for (name, fn, _, _), (ox, oy), rr in zip(BUILDERS, offs, rots):
    e = sub_root(name + "_Root", ox, oy, rr)
    fn()
L.G["root"] = bpy.data.objects.get("LineupRoot")
L.setup_render(samples=48, floor_z=0.0)
L.lights(center=(0, 0, 0.8), scale=2.6)
L.scale_figure(loc=(3.30, 0.55, 0.0))
L.camera()
L.shot("crates_lineup.png", (0.9, -9.4, 3.6), (0.0, 0.15, 0.80), lens=50, res=(1800, 1000))
print("CRATES DONE")
