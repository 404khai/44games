"""Data/log fragment: the collectible pick-up. Distinct silhouette (hex data shard),
bright emissive seam so it reads at gameplay distance, chrome bezel for desirability."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
from lib_props import M, box, cyl, ring, prism, text, bolt
import bpy
from mathutils import Vector

L.G["_script"] = __file__
L.begin("LogFragment")

R = 0.070            # hex circumradius of the plates
DISP = 0.115         # display hover height for renders only


def hexpts(r, z=0.0):
    return [(r * math.cos(math.radians(60 * i + 30)), r * math.sin(math.radians(60 * i + 30)))
            for i in range(6)]


def hexprism(name, r, t, mat, zc, bev=0.0012):
    return prism(name, hexpts(r), t, mat, axis='Z', origin=(0, 0, zc), bev=bev)


def hexring(name, ro, ri, t, mat, zc):
    return L.ring_poly(name, hexpts(ro), hexpts(ri), mat, axis='Z') if False else \
        L.surface_ring(name, hexpts(ro), hexpts(ri), lambda u, v: Vector((u, v, zc)), mat, rings=1)


hexprism("Log_PlateB", R * 0.96, 0.008, M("graphite"), -0.0115, 0.0016)
hexprism("Log_PlateT", R * 0.96, 0.008, M("graphite"), 0.0115, 0.0016)
hexprism("Log_Core", R * 0.985, 0.011, M("cyan_glow"), 0.0, 0.0012)
hexprism("Log_CoreRing", R * 0.90, 0.0165, M("chrome"), 0.0, 0.0016)
hexring("Log_BezelT", R * 0.96, R * 0.86, 0.0016, M("chrome"), 0.0158)
hexring("Log_BezelB", R * 0.96, R * 0.86, 0.0016, M("chrome"), -0.0158)
# face detail: etched ring, radial traces, centre boss, stencil
hexring("Log_Etch", R * 0.66, R * 0.60, 0.0012, M("cyan_glow"), 0.0166)
for i in range(3):
    a = math.radians(90 + i * 120)
    box("Log_Trace%d" % i, (math.cos(a) * R * 0.40, math.sin(a) * R * 0.40, 0.0167),
        (R * 0.30, 0.0028, 0.0008), M("cyan_glow"), 0.0, rot=(0, 0, a))
cyl("Log_Boss", (0, 0, 0.0172), 0.0115, 0.0022, M("chrome"), axis='Z', segs=24)
cyl("Log_BossGlow", (0, 0, 0.0184), 0.0062, 0.0016, M("cyan_glow"), axis='Z', segs=24)
text("Log_Txt", "LOG/44", 0.0068, (0, R * 0.80, 0.0166), '+Z', M("white"), depth=0.0005)
for i in range(3):
    a = math.radians(30 + i * 120)
    o = box("Log_Clamp%d" % i, (0, 0, 0), (0.014, 0.010, 0.038), M("chrome"), 0.0022)
    o.location = (math.cos(a) * R * 0.95, math.sin(a) * R * 0.95, 0)
    o.rotation_euler = (0, 0, a)
    box("Log_ClampFoot%d" % i, (math.cos(a) * R * 0.80, math.sin(a) * R * 0.80, 0.0166),
        (0.012, 0.026, 0.0018), M("chrome"), 0.0006)
    box("Log_ClampFootB%d" % i, (math.cos(a) * R * 0.80, math.sin(a) * R * 0.80, -0.0166),
        (0.012, 0.026, 0.0018), M("chrome"), 0.0006)

L.marker("PickupPoint", (0, 0, 0))
L.stats()

L.setup_render(samples=64, floor_z=0.0, bg=(0.42, 0.45, 0.50), exposure=-0.05)
L.G["root"].location = (0, 0, DISP)
L.lights(center=(0, 0, DISP), scale=0.24)
fig = L.scale_figure(loc=(0.36, 0.20, 0.0))
L.camera()
L.shot("collectible_3q.png", (0.17, -0.21, DISP + 0.13), (0, 0, DISP - 0.004), lens=58,
       res=(1300, 1150))
L.shot("collectible_side.png", (0.9, 0, DISP), (0, 0, DISP), ortho=0.20, res=(1200, 900), hide=fig)
L.shot("collectible_top.png", (0, 0.001, DISP + 0.9), (0, 0, DISP), ortho=0.20, res=(1100, 1100),
       hide=fig)
L.shot("collectible_closeup.png", (0.085, -0.105, DISP + 0.062), (0, 0, DISP), lens=90,
       res=(1250, 1050), hide=fig)
L.G["root"].location = (0, 0, 0)
L.save_blend("art/blender/props/collectible.blend")
L.export_glb("game/assets/props/collectible/collectible.glb")
print("COLLECTIBLE DONE")
