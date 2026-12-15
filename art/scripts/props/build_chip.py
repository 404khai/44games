import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, lathe, prism, text
from mathutils import Vector

L.G["_script"] = __file__
L.begin("Chip")

W, Hh, T = 0.068, 0.048, 0.005      # ID chip: 68 x 48 x 5 mm, SD-card form
# plan outline (u = X right, v = Y up), notched SD silhouette, origin at centre
out = [
    (-W / 2 + 0.006, -Hh / 2), (W / 2 - 0.004, -Hh / 2), (W / 2, -Hh / 2 + 0.005),
    (W / 2, 0.004), (W / 2 - 0.0035, 0.010), (W / 2, 0.016), (W / 2, Hh / 2 - 0.004),
    (W / 2 - 0.005, Hh / 2), (-W / 2 + 0.009, Hh / 2), (-W / 2 + 0.002, Hh / 2 - 0.008),
    (-W / 2, Hh / 2 - 0.013), (-W / 2, -Hh / 2 + 0.007), (-W / 2 + 0.002, -Hh / 2 + 0.002),
]
base = prism("Chip_Body", out, T, M("black"), axis='Z', origin=(0, 0, T / 2), bev=0.0011)
# rear shell detail: thin etched inset + centre boss
prism("Chip_BackPlate", [(-0.021, -0.014), (0.021, -0.014), (0.021, 0.013), (-0.021, 0.013)],
      0.0009, M("graphite"), axis='Z', origin=(0, 0, 0.0004), bev=0.0004)
cyl("Chip_BackDot", (0.0, -0.020, 0.0012), 0.0032, 0.0014, M("cyan_glow"), axis='Z', segs=16)

TOP = T  # top surface z

# --- magenta label field (inset into a black raised frame)
lab = ((-0.029, -0.017), (0.029, -0.017), (0.029, 0.0185), (-0.029, 0.0185))
prism("Chip_Label", lab, 0.0011, M("magenta"), axis='Z', origin=(0, 0, TOP - 0.0004), bev=0.0004)
for i in range(14):
    u = -0.0260 + i * 0.0040
    L.bar_rot("Chip_Stripe%d" % i, '+Z', (0, 0, TOP + 0.0002), u, 0.0006,
              0.0012, 0.050, math.radians(60), 0.0002, M("pink_lt"), bev=0.0)
# white chamfer band along the top edge of the label
prism("Chip_Band", [(-0.0300, 0.0172), (0.0300, 0.0172), (0.0300, 0.0192), (-0.0300, 0.0192)],
      0.0004, M("white"), axis='Z', origin=(0, 0, TOP + 0.0002), bev=0.0)
text("Chip_Txt_CAPTAIN", "CAPTAIN", 0.0078, (-0.0045, 0.0080, TOP + 0.0005), '+Z', M("white"),
     depth=0.0003, space=0.94, bold=0.00055, rot_z=math.radians(14))
# cross badge: white-outlined box with a white plus over the pink
prism("Chip_CrossFrame", [(0.0148, 0.0040), (0.0258, 0.0040), (0.0258, 0.0146), (0.0148, 0.0146)],
      0.0005, M("white"), axis='Z', origin=(0, 0, TOP + 0.0002), bev=0.0)
prism("Chip_CrossIn", [(0.0158, 0.0050), (0.0248, 0.0050), (0.0248, 0.0136), (0.0158, 0.0136)],
      0.0015, M("magenta"), axis='Z', origin=(0, 0, TOP + 0.0003), bev=0.0003)
box("Chip_PlusH", (0.0203, 0.0093, TOP + 0.0016), (0.0062, 0.0019, 0.0009), M("white"), 0.0)
box("Chip_PlusV", (0.0203, 0.0093, TOP + 0.0016), (0.0019, 0.0062, 0.0009), M("white"), 0.0)
# EXP band across the lower third
prism("Chip_ExpBand", [(-0.032, -0.0192), (0.032, -0.0192), (0.032, -0.0062), (-0.032, -0.0062)],
      0.0009, M("graphite"), axis='Z', origin=(0, 0, TOP + 0.0001), bev=0.0)
text("Chip_Txt_EXP", "EXP", 0.0108, (-0.0095, -0.0128, TOP + 0.0010), '+Z', M("white"),
     depth=0.0003, space=0.96, bold=0.00060, rot_z=math.radians(6))
text("Chip_Txt_0742", "0742", 0.0022, (0.0240, -0.0124, TOP + 0.0008), '+Z',
     M("offwhite_dk"), depth=0.0002)
# gold contacts in a recessed slot at the bottom edge
prism("Chip_ContactSlot", [(-0.0245, -0.0265), (0.0245, -0.0265), (0.0245, -0.0202), (-0.0245, -0.0202)],
      0.0010, M("graphite"), axis='Z', origin=(0, 0, TOP - 0.0016), bev=0.0004)
for i in range(6):
    x = -0.0205 + i * 0.0082
    box("Chip_Pin%d" % i, (x, -0.0234, TOP - 0.0006), (0.0052, 0.0046, 0.0012), M("gold"), 0.0003)
# side notch details / screws
for sx in (-1, 1):
    box("Chip_Screw%d" % sx, (sx * 0.0285, -0.004, TOP + 0.0002), (0.0028, 0.0028, 0.0012),
        M("steel"), 0.0004)
# emissive edge strip so it reads at gameplay distance
box("Chip_GlowEdge", (0, -0.0203, TOP + 0.0001), (0.050, 0.0014, 0.0007), M("magenta"), 0.0)

L.marker("PickupPoint", (0, 0, T + 0.02), 0.02)
L.stats()

L.setup_render(samples=48, floor_z=0.0, bg=(0.34, 0.36, 0.40), exposure=0.0)
L.lights(center=(0, 0, 0.01), scale=0.22)
L.camera()
L.shot("chip_3q.png", (0.085, -0.098, 0.070), (0, 0.002, 0.003), lens=65, res=(1300, 1050))
L.shot("chip_top.png", (0, 0, 0.30), (0, 0, 0), ortho=0.092, res=(1400, 1000))
L.shot("chip_side.png", (0.30, 0, 0.004), (0, 0, 0.0025), ortho=0.098, res=(1400, 760))
L.shot("chip_closeup.png", (0.030, -0.036, 0.024), (0, 0.0, 0.004), lens=78, res=(1250, 1050))
L.sbs(os.path.join(L._root_dir(), "references/chip.jpeg"),
      os.path.join(L.RENDERS, "chip_top.png"), "chip_ref_sbs.png")
L.save_blend("art/blender/props/chip.blend")
L.export_glb("game/assets/props/chip/chip.glb")
print("CHIP DONE")
