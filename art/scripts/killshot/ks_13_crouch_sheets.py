"""Pose sheets for the crouch set: every crouched clip, three views, one frame each.

  KS_REPO=<repo> KS_RENDERS=<dir> blender -b art/blender/killshot.blend \
      --python art/scripts/killshot/ks_13_crouch_sheets.py

The review ask for the crouch pass was a sheet that lets a reader (and a reviewer who has not opened
Blender) judge three things at once: that the crouch folds the way the shared standard folds, that the
rifle is held in both hands in every crouched state, and that the boot is on the floor in each of
them. So every clip in the set is shot from the same three-quarter camera, the transitions are shot
from the side where the pelvis lead and the foot stagger read, and the creep gets a five-frame strip
so the contact and the roll are visible rather than asserted.

Cycles on the CPU at low samples, denoised, single frames only - there is no GPU on the build machine.
"""
import bpy, os, math
import numpy as np
from mathutils import Vector, Matrix

G = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))))
os.environ.setdefault("KS_REPO", G)
def ex(p):
    exec(compile(open(os.path.join(G, p)).read(), p, "exec"), globals())
ex("art/scripts/killshot/ks_lib.py")
ex("art/scripts/killshot/ks_pose.py")
exec(compile(open(os.path.join(G, "art/scripts/killshot/ks_check.py")).read(), "ks_check.py", "exec"), globals())
ex("art/scripts/killshot/ks_poses.py")
ex("art/scripts/killshot/ks_04_weapons.py")

OUT = os.path.join(RENDERS, "crouch")
FRAMES = os.path.join(WORK, "crouch")
os.makedirs(OUT, exist_ok=True)
os.makedirs(FRAMES, exist_ok=True)

sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(os.environ.get("KS_SAMPLES", "14"))
sc.cycles.use_denoising = True
sc.view_settings.view_transform = 'AgX'
sc.view_settings.look = 'None'
sc.render.fps = 30

## The set, in the order a reader should meet it: the stance, the creep, the armed crouch, the
## pivots, then the two ways in and out.
CLIPS = [
    ("idle", "KS_Loco_Crouch_Idle", 16),
    ("walk", "KS_Loco_Crouch_Walk", 6),
    ("walk", "KS_Loco_Crouch_Strafe_F", 6),
    ("walk", "KS_Loco_Crouch_Strafe_B", 6),
    ("walk", "KS_Loco_Crouch_Strafe_L", 6),
    ("walk", "KS_Loco_Crouch_Strafe_R", 6),
    ("walk", "KS_Loco_Crouch_Strafe_FL", 6),
    ("walk", "KS_Loco_Crouch_Strafe_FR", 6),
    ("walk", "KS_Loco_Crouch_Strafe_BL", 6),
    ("walk", "KS_Loco_Crouch_Strafe_BR", 6),
    ("combat", "KS_Loco_Crouch_Combat_Idle", 16),
    ("combat", "KS_Loco_Crouch_Combat_F", 6),
    ("combat", "KS_Loco_Crouch_Combat_B", 6),
    ("combat", "KS_Loco_Crouch_Combat_L", 6),
    ("combat", "KS_Loco_Crouch_Combat_R", 6),
    ("turn", "KS_Loco_Crouch_Turn_L", 13),
    ("turn", "KS_Loco_Crouch_Turn_R", 13),
    ("transition", "KS_Loco_Stand_To_Crouch", 18),
    ("transition", "KS_Loco_Crouch_To_Stand", 11),
]

## Three fixed views, so any two frames on the sheet are comparable without re-reading the camera.
# The high-ready hold puts the barrel above the helmet, so the framing is the whole figure plus the gun:
# a sheet that crops the weapon cannot show whether it is carried correctly.
VIEWS = {
    "front": ((0.0, -3.9, 1.10), (0.0, 0.0, 0.82)),
    "side": ((3.9, 0.0, 1.10), (0.0, 0.0, 0.82)),
    "three_quarter": ((2.45, -3.05, 1.35), (0.0, 0.0, 0.84)),
}


def pose_frame(clip, frame):
    """Put the rig on a clip's frame with the rifle seated in the hand socket, as the game does."""
    act = bpy.data.actions[clip]
    if not RIG.animation_data:
        RIG.animation_data_create()
    RIG.animation_data.action = act
    try:
        if act.slots:
            RIG.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    sc.frame_set(int(frame))
    bpy.context.view_layer.update()
    hide_weapon(PISTOL, True)
    hide_weapon(RIFLE, False)
    place_weapon(C["Rifle"], "Grip", O["RightHand_Grip"].matrix_world)
    bpy.context.view_layer.update()


def shot(clip, frame, view, tag):
    loc, target = VIEWS[view]
    c = cam("CQ_Cam", loc, target, 48, C["Environment"])
    pose_frame(clip, frame)
    path = "%s/%s_%s.png" % (FRAMES, tag, view)
    snap(path, c, 420, 560)
    return path


def grid(paths, out, cols, h=560):
    """Left-to-right, wrapping into rows - the whole set on one sheet."""
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p, check_existing=False)
        w0, h0 = im.size
        im.scale(max(1, int(w0 * h / h0)), h)
        imgs.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, im.size[0], 4))
        bpy.data.images.remove(im)
    rows = []
    widest = max(a.shape[1] for a in imgs)
    for i in range(0, len(imgs), cols):
        row = imgs[i:i + cols]
        pad = [np.ones((h, 10, 4), np.float32)] * (cols - len(row))
        cells = []
        for a in row + pad:
            if a.shape[1] < widest:
                a = np.concatenate([a, np.ones((h, widest - a.shape[1], 4), np.float32)], axis=1)
            cells += [a, np.ones((h, 10, 4), np.float32)]
        rows.append(np.concatenate(cells[:-1], axis=1))
    bands = []
    for r in rows:
        bands += [r, np.ones((10, r.shape[1], 4), np.float32)]
    # Blender's image pixels are bottom-up, so the bands go in reversed or the sheet reads backwards
    # (the last row of clips lands at the top) - which is how the first version of this sheet shipped
    c = np.concatenate(bands[:-1][::-1], axis=0)
    img = bpy.data.images.new("sheet", c.shape[1], c.shape[0], alpha=True)
    img.pixels = c.ravel()
    img.filepath_raw = out
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)
    return out


sheets = []
for group, clip, frame in CLIPS:
    tag = "%s-%s" % (group, clip.lower())
    sheets.append(shot(clip, frame, "three_quarter", tag))

grid(sheets, "%s/crouch_set.png" % OUT, 5)
print("sheet crouch_set")

## The stance, the two transitions and the creep's step, from the side, where the fold and the pelvis
## lead are measurable by eye.
side = [shot("KS_Loco_Crouch_Idle", 16, "side", "idle"),
        shot("KS_Loco_Stand_To_Crouch", 1, "side", "down01"),
        shot("KS_Loco_Stand_To_Crouch", 10, "side", "down10"),
        shot("KS_Loco_Stand_To_Crouch", 18, "side", "down18")]
compare(side, "%s/crouch_stand_to_crouch.png" % OUT, 560)
side = [shot("KS_Loco_Crouch_To_Stand", 1, "side", "up01"),
        shot("KS_Loco_Crouch_To_Stand", 8, "side", "up08"),
        shot("KS_Loco_Crouch_To_Stand", 16, "side", "up16"),
        shot("KS_Loco_Crouch_To_Stand", 22, "side", "up22")]
compare(side, "%s/crouch_crouch_to_stand.png" % OUT, 560)
print("sheet transitions")

## The creep, five beats from the side: contact, mid-stance, passing, toe-off.
# one tag per beat, or every shot overwrites the same file and the "strip" is one frame five times
walk = [shot("KS_Loco_Crouch_Walk", f, "side", "creep%02d" % f) for f in (1, 5, 9, 13, 17)]
compare(walk, "%s/crouch_creep_cycle.png" % OUT, 560)
## The same beats from the front, for the stagger and the knee splay.
front = [shot("KS_Loco_Crouch_Walk", f, "front", "creepf%02d" % f) for f in (1, 5, 9, 13, 17)]
compare(front, "%s/crouch_creep_front.png" % OUT, 560)
print("sheet creep")

## The armed crouch against the carry, three-quarter: the weapon is up on the sights, not lowered.
armed = [shot("KS_Loco_Crouch_Idle", 16, "three_quarter", "carry"),
         shot("KS_Loco_Crouch_Combat_Idle", 16, "three_quarter", "armed")]
compare(armed, "%s/crouch_carry_vs_armed.png" % OUT, 700)
print("sheet armed")

## Standing beside crouched, same camera: the drop the standard asks for, without a tape measure.
pair = [shot("KS_Loco_Idle", 1, "three_quarter", "stand"),
        shot("KS_Loco_Crouch_Idle", 16, "three_quarter", "crouched")]
compare(pair, "%s/crouch_stand_vs_crouch.png" % OUT, 700)
print("sheet stand-vs-crouch")
print("CROUCH SHEETS DONE", OUT)
