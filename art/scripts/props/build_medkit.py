import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, ring, lathe, prism, text, bolt
from mathutils import Vector

L.G["_script"] = __file__
L.begin("Medkit")

W, D, Hh = 0.170, 0.085, 0.115     # body W x D x H (metres); belt pouch, sits on the canister
Z0 = 0.042                          # shell bottom above world z=0 (canister occupies below)
MID = Z0 + Hh / 2
FY = -D / 2                         # front face y
BY = D / 2

# ---------------------------------------------------------------- shell
box("Med_Shell", (0, 0, MID), (W, D, Hh), M("black"), 0.0045, segs=3)
box("Med_ShellTop", (0, 0, Z0 + Hh - 0.004), (W - 0.006, D - 0.006, 0.009), M("graphite"), 0.003)
# lid seam band
for i, (c, s) in enumerate((((0, FY - 0.0005, Z0 + 0.050), (W - 0.002, 0.003, 0.0035)),
                            ((0, BY + 0.0005, Z0 + 0.050), (W - 0.002, 0.003, 0.0035)),
                            ((-W / 2 - 0.0005, 0, Z0 + 0.050), (0.003, D - 0.002, 0.0035)),
                            ((W / 2 + 0.0005, 0, Z0 + 0.050), (0.003, D - 0.002, 0.0035)))):
    box("Med_Seam%d" % i, c, s, M("graphite"), 0.0)
# ribbed top plate
for i in range(7):
    box("Med_Rib%d" % i, (-0.060 + i * 0.020, 0.0, Z0 + Hh + 0.004),
        (0.009, D - 0.020, 0.014), M("graphite"), 0.0020)
# side vent slots + bolts
for sx in (-1, 1):
    for i in range(3):
        box("Med_Vent%d_%d" % (sx, i), (sx * (W / 2 + 0.0008), -0.014 + i * 0.014, MID - 0.020),
            (0.002, 0.008, 0.030), M("graphite"), 0.0)
for i, (x, z) in enumerate(((-0.074, Z0 + 0.012), (0.074, Z0 + 0.012), (-0.074, Z0 + 0.100),
                            (0.074, Z0 + 0.100))):
    bolt("Med_Bolt%d" % i, (x, FY - 0.001, z), (0, -1, 0), 0.0034, 0.0025, M("steel"))

# ---------------------------------------------------------------- lime frame & handle
for sx in (-1, 1):
    x = sx * 0.031
    box("Med_StrapF%d" % sx, (x, FY - 0.0022, Z0 + 0.042), (0.026, 0.0045, 0.092), M("lime"), 0.0015)
    box("Med_StrapB%d" % sx, (x, BY + 0.0022, Z0 + 0.052), (0.026, 0.0045, 0.076), M("lime"), 0.0015)
    box("Med_StrapT%d" % sx, (x, 0, Z0 + Hh + 0.0075), (0.027, D + 0.005, 0.007), M("lime"), 0.0015)
    box("Med_Buckle%d" % sx, (x, FY - 0.0060, Z0 + 0.016), (0.028, 0.007, 0.014), M("chrome"), 0.0012)
    box("Med_StrapEnd%d" % sx, (x, FY - 0.004, Z0 - 0.004), (0.020, 0.006, 0.014), M("lime"), 0.0015)
# handle hoop
HH = Z0 + Hh + 0.052
for sx in (-1, 1):
    cyl("Med_HandleLeg%d" % sx, (sx * 0.046, 0.0, (Z0 + Hh + HH) / 2 + 0.008), 0.0062,
        HH - (Z0 + Hh) - 0.008, M("lime"), axis='Z', segs=16)
    cyl("Med_HandleGrom%d" % sx, (sx * 0.046, 0.0, Z0 + Hh + 0.011), 0.0095, 0.010, M("chrome"),
        axis='Z', segs=16)
box("Med_HandleBar", (0, 0, HH), (0.098, 0.030, 0.0075), M("lime"), 0.0022)
for sx in (-1, 1):
    box("Med_HandleBracket%d" % sx, (sx * 0.052, 0, HH), (0.016, 0.040, 0.013), M("steel"), 0.002)
    box("Med_HandleBolt%d" % sx, (sx * 0.052, 0, HH + 0.010), (0.010, 0.010, 0.006), M("chrome"), 0.001)

# ---------------------------------------------------------------- graphics
text("Med_Txt_UNSC", "UNSC", 0.0135, (-0.050, FY - 0.0012, Z0 + 0.024), '-Y', M("white"),
     depth=0.0012, space=1.12, bold=0.0002)
text("Med_Txt_MED", "FIELD MED", 0.0036, (-0.050, FY - 0.0012, Z0 + 0.012), '-Y', M("offwhite_dk"),
     depth=0.0008, space=1.1)
# orange round badge
cyl("Med_BadgeOrn", (0.049, FY - 0.0016, Z0 + 0.080), 0.0086, 0.0014, M("amber"), axis='Y', segs=24)
cyl("Med_BadgeOrnIn", (0.049, FY - 0.0022, Z0 + 0.080), 0.0064, 0.0010, M("orange"), axis='Y', segs=24)
text("Med_Txt_Badge", "BIOMED", 0.0022, (0.049, FY - 0.0030, Z0 + 0.080), '-Y', M("white"), depth=0.0006)
# hex icon badge
cyl("Med_BadgeHex", (0.049, FY - 0.0016, Z0 + 0.048), 0.0082, 0.0014, M("graphite"), axis='Y', segs=6)
for i in range(3):
    a = math.radians(90 + i * 120)
    box("Med_HexMark%d" % i, (0.049 + math.cos(a) * 0.0032, FY - 0.0024, Z0 + 0.048 + math.sin(a) * 0.0032),
        (0.0016, 0.0010, 0.0052), M("amber"), 0.0, rot=(0, a, 0))
# hazard tab on the right edge
for i in range(3):
    L.bar_rot("Med_Haz%d" % i, '-Y', (0.0, FY - 0.001, Z0 + 0.092), 0.062 + i * 0.006, 0.0,
              0.0035, 0.010, math.radians(40), 0.0006, M("hazard_y"), bev=0.0)

# ---------------------------------------------------------------- chrome vial on -X side
VX = -W / 2 - 0.012
box("Med_VialBracket", (VX + 0.006, -0.006, Z0 + 0.068), (0.020, 0.028, 0.020), M("graphite"), 0.002)
cyl("Med_Vial", (VX, -0.006, Z0 + 0.070), 0.0118, 0.072, M("chrome"), axis='Z', segs=20)
for zz in (Z0 + 0.040, Z0 + 0.100):
    ring("Med_VialRing%d" % int(zz * 1000), (VX, -0.006, zz), 0.0138, 0.0110, 0.006, M("graphite"),
         axis='Z', segs=20)
for i in range(6):
    a = i * 60 + 30
    cyl("Med_VialStrut%d" % i, (VX + math.cos(math.radians(a)) * 0.0135,
                                -0.006 + math.sin(math.radians(a)) * 0.0135, Z0 + 0.070),
        0.0016, 0.056, M("graphite"), axis='Z', segs=6)
cyl("Med_VialCap", (VX, -0.006, Z0 + 0.112), 0.0105, 0.014, M("chrome"), axis='Z', segs=20)
cyl("Med_VialKnurl", (VX, -0.006, Z0 + 0.121), 0.0088, 0.006, M("steel"), axis='Z', segs=14)
cyl("Med_VialTip", (VX, -0.006, Z0 + 0.032), 0.0060, 0.008, M("steel"), axis='Z', segs=12)

# ---------------------------------------------------------------- teal gas canister underneath
CY, CZ = -0.010, 0.021
cyl("Med_Can", (0.0, CY, CZ), 0.0205, 0.150, M("teal"), axis='X', segs=28)
for sx in (-1, 1):
    cyl("Med_CanEnd%d" % sx, (sx * 0.079, CY, CZ), 0.0215, 0.016, M("chrome"), axis='X', segs=28)
    ring("Med_CanBand%d" % sx, (sx * 0.038, CY, CZ), 0.0218, 0.0195, 0.009, M("chrome"), axis='X', segs=28)
    box("Med_CanClamp%d" % sx, (sx * 0.022, CY + 0.010, Z0 - 0.012), (0.016, 0.036, 0.028),
        M("black"), 0.0025)
box("Med_CanLoop", (0.0, CY - 0.019, CZ + 0.001), (0.046, 0.010, 0.011), M("rubber"), 0.0022)
for sx in (-1, 1):
    box("Med_CanLoopPost%d" % sx, (sx * 0.019, CY - 0.014, CZ + 0.008), (0.008, 0.014, 0.016),
        M("rubber"), 0.0015)
cyl("Med_CanValve", (0.062, CY, CZ + 0.012), 0.0075, 0.030, M("steel"), axis='Z', segs=14)
cyl("Med_CanGauge", (-0.052, CY - 0.012, CZ + 0.010), 0.0085, 0.007, M("graphite"), axis='Y', segs=14)

# ---------------------------------------------------------------- belt clip
box("Med_BeltPlate", (0, BY + 0.005, MID - 0.005), (0.090, 0.010, 0.070), M("graphite"), 0.0025)
box("Med_BeltHook", (0, BY + 0.014, MID + 0.036), (0.070, 0.020, 0.012), M("black"), 0.0025,
    rot=(math.radians(-16), 0, 0))
box("Med_BeltTab", (0, BY + 0.011, MID + 0.048), (0.030, 0.008, 0.016), M("lime"), 0.002)

L.marker("Hold", (0, 0, HH), 0.03)
L.stats()

L.setup_render(samples=48, floor_z=0.0, bg=(0.42, 0.44, 0.48), exposure=-0.05)
L.lights(center=(0, 0, 0.09), scale=0.30)
fig = L.scale_figure(loc=(0.26, 0.10, 0.0))
L.camera()
L.shot("medkit_3q.png", (0.40, -0.48, 0.31), (0, 0, 0.092), lens=58, res=(1350, 1150))
L.shot("medkit_front.png", (0, -0.60, 0.085), (0, 0, 0.085), ortho=0.30, res=(1200, 1000), hide=fig)
L.shot("medkit_side.png", (0.60, 0, 0.085), (0, 0, 0.085), ortho=0.30, res=(1100, 1100), hide=fig)
L.shot("medkit_top.png", (0, 0.0, 0.60), (0, 0, 0.085), ortho=0.30, res=(1200, 800), hide=fig)
L.sbs(os.path.join(L._root_dir(), "references/medic-kit-on-belt.jpeg"),
      os.path.join(L.RENDERS, "medkit_3q.png"), "medkit_ref_sbs.png")
L.save_blend("art/blender/props/medkit.blend")
L.export_glb("game/assets/props/medkit/medkit.glb")
print("MEDKIT DONE")
