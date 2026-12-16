"""Render the sight picture a weapon actually presents from the eye point the game seats on.

The game's sight camera sits on the weapon's own optical line — `Sight_Rear` to `Sight_Front`, `relief`
behind the rear element — and looks down that line at the aim field of view. This script puts a camera
in exactly that place in Blender and renders it, so the picture can be judged against
`references/ads-sight-reference.png` without a game engine in the middle: what the centre pixel is
looking at is a modelling question and this is the model.

  blender -b --python art/scripts/weapons/wp_sight_shots.py -- \
      asset=rifle relief=0.115 out=renders/CAPY-61 [fov=52,70] [close=aperture] [samples=32] \
      [view=aim] [tag=]

  asset     rifle | pistol: which .blend to open
  relief    metres behind the rear element the eye sits
  fov       comma list of vertical fields of view to render at
  close     `aperture` adds a macro of the optic's glass and its reticle
  view      `aim` (on the sight line) or `side` (a 3/4 beauty angle of the same shot)
  tag       suffix on the file names, so a before/after pair can share a directory
"""
import bpy, os, sys, math
from mathutils import Matrix, Vector

REPO = os.path.realpath(os.environ.get("KS_REPO", os.getcwd()))
args = dict(a.split("=", 1) if "=" in a else (a, "1") for a in sys.argv[sys.argv.index("--") + 1:]) \
    if "--" in sys.argv else {}

ASSET = args.get("asset", "rifle")
RELIEF = float(args.get("relief", "0.115"))
OUT = os.path.join(REPO, args.get("out", "renders/sight-shots"))
FOVS = [float(x) for x in args.get("fov", "52,70").split(",")]
SAMPLES = int(args.get("samples", "32"))
TAG = args.get("tag", "")
VIEW = args.get("view", "aim")

bpy.ops.wm.open_mainfile(filepath="%s/art/blender/%s.blend" % (REPO, ASSET))
os.makedirs(OUT, exist_ok=True)

rear = bpy.data.objects["Sight_Rear"].matrix_world.translation.copy()
front = bpy.data.objects["Sight_Front"].matrix_world.translation.copy()
axis = (rear - front).normalized()   # Blender: the muzzle is -Y, so the eye looks along -axis... see below
eye_axis = (front - rear).normalized()
eye = rear - eye_axis * RELIEF
print("SHOT %s rear=%s front=%s radius=%.4f axis=%s eye=%s" % (
    ASSET, tuple(round(v, 4) for v in rear), tuple(round(v, 4) for v in front),
    (front - rear).length, tuple(round(v, 3) for v in eye_axis), tuple(round(v, 4) for v in eye)))

# --- stage: the neutral grey a product shot of the optic is judged on ------------------------------
world = bpy.data.worlds.new("Studio")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.39, 0.44, 1.0)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.1
scene = bpy.context.scene
scene.world = world


def light(name, kind, energy, at, rot, size=1.0):
    data = bpy.data.lights.new(name, kind)
    data.energy = energy
    if kind == 'AREA':
        data.size = size
    ob = bpy.data.objects.new(name, data)
    ob.location = at
    ob.rotation_euler = tuple(math.radians(a) for a in rot)
    scene.collection.objects.link(ob)
    return ob


light("Key", 'AREA', 160.0, tuple(eye + Vector((0.9, 0.5, 0.9))), (52, 0, 138), 1.2)
light("Fill", 'AREA', 60.0, tuple(eye + Vector((-1.1, 0.2, 0.35))), (78, 0, -104), 1.4)
light("Rim", 'AREA', 90.0, tuple(eye + Vector((0.1, -1.3, 1.1))), (-56, 0, 6), 1.0)


def camera(name, at, direction, up, fov_deg):
    at = Vector(at)
    data = bpy.data.cameras.new(name)
    data.sensor_fit = 'VERTICAL'
    data.sensor_height = 24.0
    data.angle_y = math.radians(fov_deg)
    data.clip_start = 0.004
    data.clip_end = 200.0
    ob = bpy.data.objects.new(name, data)
    ob.location = at
    forward = direction.normalized()
    right = forward.cross(up).normalized()
    true_up = right.cross(forward).normalized()
    # Blender cameras look down their local -Z with +Y up.
    ob.matrix_world = Matrix((
        (right.x, true_up.x, -forward.x, at.x),
        (right.y, true_up.y, -forward.y, at.y),
        (right.z, true_up.z, -forward.z, at.z),
        (0.0, 0.0, 0.0, 1.0),
    ))
    scene.collection.objects.link(ob)
    return ob


scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
scene.view_settings.view_transform = 'AgX'

up = Vector((0.0, 0.0, 1.0))
for fov in FOVS:
    if VIEW == "side":
        cam = camera("Cam_side_%d" % int(fov), tuple(eye + Vector((0.55, 0.42, 0.22))),
                     (rear + front) * 0.5 - (eye + Vector((0.55, 0.42, 0.22))), up, fov)
    else:
        cam = camera("Cam_%d" % int(fov), tuple(eye), eye_axis, up, fov)
    scene.camera = cam
    name = "%s_%s_fov%d%s.png" % (ASSET, VIEW, int(fov), ("_" + TAG) if TAG else "")
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)
    print("wrote", scene.render.filepath)

if args.get("close") == "aperture" and VIEW == "aim":
    # A macro on the optic's glass: the reticle as the eye reads it, 40 mm off the panel.
    centre = rear + eye_axis * 0.0
    near = rear - eye_axis * 0.040
    cam = camera("Cam_close", tuple(near), eye_axis, up, 26.0)
    scene.camera = cam
    scene.render.filepath = os.path.join(OUT, "%s_aperture%s.png" % (ASSET, ("_" + TAG) if TAG else ""))
    bpy.ops.render.render(write_still=True)
    print("wrote", scene.render.filepath)
print("SIGHT SHOTS DONE", OUT)
