"""Rifle and pistol magazine pickups (CAPY-44).

Two detached magazines built from the same flat-colour language as the weapons they feed:
the QDC longarm's 30-round curved box and the BLANK SLATE's 12-round straight box. Both are
carried as world pickups, so each one is modelled true to scale with a baseplate, a witness
slot run and one painted band that reads from twenty metres.

    blender -b --factory-startup -P art/scripts/props/build_magazines.py

Writes game/assets/props/<name>/<name>.glb and art/blender/props/<name>.blend, plus review
stills in renders/CAPY-44/.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, prism, text
from mathutils import Vector

L.G["_script"] = __file__
L.CODE = "CAPY-44"
L.RENDERS = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-44")
os.makedirs(L.RENDERS, exist_ok=True)


def _band(name, pts, thick, mat, origin, bev=0.0008):
    """A plate in the side plane (X thickness), offset onto the +X face."""
    p = prism(name, pts, thick, mat, axis='X', origin=origin, bev=bev)
    return p


# ---------------------------------------------------------------- QDC rifle magazine
def rifle_magazine():
    L.begin("RifleMag")
    W = 0.026          # across the well
    H = 0.205          # floorplate to feed lips
    # banana profile in the Y-Z plane: the front edge sweeps forward as it drops
    front = [(-0.033, H), (-0.036, 0.170), (-0.041, 0.130), (-0.047, 0.090),
             (-0.053, 0.050), (-0.057, 0.020)]
    rear = [(0.034, H), (0.036, 0.170), (0.037, 0.130), (0.037, 0.090),
            (0.035, 0.050), (0.032, 0.020)]
    outline = front + rear[::-1]
    body = prism("Mag_Body", outline, W, M("black"), axis='X', origin=(0, 0, 0), bev=0.0022)

    # floorplate: wider than the body, graphite, with a lip the hand catches
    box("Mag_Floor", (0, -0.012, 0.011), (W + 0.005, 0.092, 0.026), M("graphite"), 0.0025)
    box("Mag_FloorLip", (0, -0.056, 0.023), (0.018, 0.012, 0.010), M("gunmetal_lt"), 0.0015)

    # feed lips and the top round: the one bright metal note on the prop
    box("Mag_Lips", (0, 0.001, H + 0.003), (W - 0.004, 0.062, 0.008), M("steel"), 0.0012)
    cyl("Mag_Round", (0.0, -0.014, H + 0.006), 0.0052, 0.020, M("gold"), axis='X', segs=16)

    # witness slot run down the rear spine
    for i in range(4):
        z = 0.062 + i * 0.030
        box("Mag_Witness%d" % i, (W * 0.5 - 0.0004, 0.030 - i * 0.0012, z),
            (0.0014, 0.006, 0.010), M("graphite"), 0.0004)

    # painted band low on the body: ordnance orange, the signal colour of pickups
    band = [(-0.050, 0.052), (-0.028, 0.058), (0.030, 0.058), (0.030, 0.040),
            (-0.028, 0.040), (-0.052, 0.035)]
    _band("Mag_Band", band, 0.0010, M("orange"), (W * 0.5 + 0.0002, 0, 0))
    # white QDC panel at the middle, the same white the rifle carries on its flank
    panel = [(-0.040, 0.150), (0.004, 0.150), (0.008, 0.150), (0.008, 0.108),
             (0.004, 0.108), (-0.043, 0.108)]
    _band("Mag_Panel", panel, 0.0009, M("white"), (W * 0.5 + 0.0002, 0, 0))
    text("Mag_Txt_QDC", "QDC", 0.0165, (W * 0.5 + 0.0009, -0.019, 0.131), '+X', M("black"),
         depth=0.0004, space=0.98, bold=0.0004)
    text("Mag_Txt_30", "30", 0.0180, (W * 0.5 + 0.0009, -0.0185, 0.086), '+X', M("offwhite_dk"),
         depth=0.0004, bold=0.0005)
    # microtext on the mirror face so the far side is not blank
    text("Mag_Txt_Spec", "TNSN", 0.0055, (-W * 0.5 - 0.0009, -0.010, 0.036), '-X', M("offwhite_dk"),
         depth=0.0003)
    text("Mag_Txt_Rnd", "30", 0.0110, (-W * 0.5 - 0.0009, 0.012, 0.130), '-X', M("offwhite_dk"),
         depth=0.0003, bold=0.0004)

    L.marker("PickupPoint", (0, -0.010, H + 0.02), 0.03)
    L.stats()
    L.setup_render(samples=40, floor_z=0.0, bg=(0.33, 0.35, 0.39), exposure=-0.1)
    L.lights(center=(0, -0.008, 0.10), scale=0.35)
    L.camera()
    L.shot("rifle_mag_3q.png", (0.52, -0.62, 0.40), (0.0, -0.012, 0.10), lens=85, res=(1300, 1300))
    L.shot("rifle_mag_side.png", (0.60, -0.012, 0.10), (0.0, -0.012, 0.10), ortho=0.28, res=(1100, 1400))
    L.shot("rifle_mag_front.png", (0.0, -0.60, 0.10), (0.0, -0.012, 0.10), ortho=0.24, res=(900, 1400))
    L.shot("rifle_mag_closeup.png", (0.26, -0.30, 0.20), (0.004, -0.018, 0.140), lens=85, res=(1300, 1150))
    L.save_blend("art/blender/props/rifle_mag.blend")
    L.export_glb("game/assets/props/rifle_mag/rifle_mag.glb")
    print("RIFLE MAG DONE")


# ---------------------------------------------------------------- BLANK SLATE pistol magazine
def pistol_magazine():
    L.begin("PistolMag")
    W = 0.023
    H = 0.118
    outline = [(-0.020, H), (0.018, H), (0.019, 0.020), (-0.008, 0.020)]
    prism("PMag_Body", outline, W, M("offwhite_dk"), axis='X', origin=(0, 0, 0), bev=0.0018)
    # black grip-band down the back, matching the pistol's stripe panel
    box("PMag_Stripe", (0, 0.014, 0.062), (W + 0.0008, 0.016, 0.074), M("black"), 0.0018)
    box("PMag_Floor", (0, 0.004, 0.011), (W + 0.005, 0.036, 0.014), M("graphite"), 0.0022)
    box("PMag_Lips", (0, 0.001, H + 0.002), (W - 0.003, 0.030, 0.006), M("steel"), 0.0010)
    cyl("PMag_Round", (-0.002, 0.0, H + 0.005), 0.0044, 0.014, M("gold"), axis='X', segs=14)
    for i in range(4):
        box("PMag_Witness%d" % i, (-W * 0.5 - 0.0004, 0.010, 0.040 + i * 0.018),
            (0.0014, 0.004, 0.007), M("graphite"), 0.0005)
    # lime spine band: the pistol's trigger-guard insert colour, carried onto its magazine
    box("PMag_Lime", (0, -0.006, 0.034), (W + 0.0010, 0.012, 0.010), M("lime"), 0.0008)
    text("PMag_Txt_12", "12", 0.0130, (W * 0.5 + 0.0010, -0.008, 0.086), '+X', M("black"),
         depth=0.0004, bold=0.0004)
    text("PMag_Txt_Slate", "V11", 0.0060, (-W * 0.5 - 0.0008, -0.006, 0.055), '-X', M("black"),
         depth=0.0003)

    L.marker("PickupPoint", (0, 0.0, H + 0.02), 0.03)
    L.stats()
    L.setup_render(samples=40, floor_z=0.0, bg=(0.33, 0.35, 0.39), exposure=-0.1)
    L.lights(center=(0, 0.0, 0.06), scale=0.22)
    L.camera()
    L.shot("pistol_mag_3q.png", (0.30, -0.36, 0.24), (0.0, 0.0, 0.062), lens=85, res=(1200, 1200))
    L.shot("pistol_mag_side.png", (0.40, 0.0, 0.062), (0.0, 0.0, 0.062), ortho=0.17, res=(1000, 1300))
    L.shot("pistol_mag_closeup.png", (0.14, -0.17, 0.13), (0.004, -0.004, 0.078), lens=85,
           res=(1200, 1050))
    L.save_blend("art/blender/props/pistol_mag.blend")
    L.export_glb("game/assets/props/pistol_mag/pistol_mag.glb")
    print("PISTOL MAG DONE")


rifle_magazine()
pistol_magazine()
