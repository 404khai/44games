# Animation authoring library for Killshot. Poses are dicts of bone -> [(axis, degrees), ...] in rest
# space (same primitive as ks_pose.py); a clip is a list of (frame, pose, hips_offset) keys that we bake
# into an Action. 30 fps throughout.
import bpy, math
from mathutils import Vector, Quaternion, Matrix
FPS = 30
RIG = O["Killshot_Rig"]
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
BONES = [pb.name for pb in RIG.pose.bones]

def q_for(bone, rots):
    b = RIG.data.bones[bone]; inv = b.matrix_local.to_3x3().inverted(); q = Quaternion()
    for axis, deg in rots:
        q = Quaternion(inv @ Vector(axis), R(deg)) @ q
    return q

def apply(spec, hips=(0, 0, 0), locs=None):
    """Apply a pose spec directly (used for static staging and for key pressing)."""
    for pb in RIG.pose.bones:
        pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    for bone, rots in spec.items():
        # a bone may carry axis/degree pairs, or a quaternion solved by the grip IK (ks_anim_bases)
        try:
            RIG.pose.bones[bone].rotation_quaternion = rots if isinstance(rots, Quaternion) else q_for(bone, rots)
        except Exception as e:
            print("BAD SPEC", bone, type(rots), rots, e); raise
    if locs:
        for bone, off in locs.items():
            hb = RIG.data.bones[bone]
            RIG.pose.bones[bone].location = hb.matrix_local.to_3x3().inverted() @ Vector(off)
    hb = RIG.data.bones["Hips"]
    RIG.pose.bones["Hips"].location = hb.matrix_local.to_3x3().inverted() @ Vector(hips)
    bpy.context.view_layer.update()

def new_action(name):
    act = bpy.data.actions.get(name)
    if act: bpy.data.actions.remove(act)
    act = bpy.data.actions.new(name); act.use_fake_user = True
    if not RIG.animation_data: RIG.animation_data_create()
    RIG.animation_data.action = act
    return act

def key_all(frame):
    for pb in RIG.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame, group=pb.name)
        pb.keyframe_insert("location", frame=frame, group=pb.name)

def action_fcurves(act):
    """Blender 5 slotted actions keep curves in layer/strip channelbags."""
    try:
        if len(act.fcurves): return list(act.fcurves)
    except Exception:
        pass
    out = []
    for layer in getattr(act, "layers", []):
        for strip in layer.strips:
            for slot in act.slots:
                cb = strip.channelbag(slot) if hasattr(strip, "channelbag") else None
                if cb: out += list(cb.fcurves)
    return out
def polish(act, interp='BEZIER'):
    for fc in action_fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = interp
            kp.handle_left_type = kp.handle_right_type = 'AUTO_CLAMPED'

def clip(name, keys, loop=True, interp='BEZIER', extra_objects=None):
    """keys: [(frame, pose_spec, hips_offset|None)] -> Action named `name`."""
    act = new_action(name)
    for entry in keys:
        f = entry[0]; spec = entry[1]; hips = entry[2] if len(entry) > 2 and entry[2] else (0, 0, 0)
        locs = entry[3] if len(entry) > 3 else None
        apply(spec, hips, locs)
        key_all(int(f))
    polish(act, interp)
    act.use_frame_range = True
    act.frame_start = keys[0][0]; act.frame_end = keys[-1][0]
    act["loop"] = bool(loop)
    return act

# ---- pose vocabulary ------------------------------------------------------
def merge(*dicts):
    out = {}
    for d in dicts:
        for k, v in d.items():
            # a solved (quaternion) bone keeps its rotation; euler entries are copied as pairs
            out[k] = v.copy() if isinstance(v, Quaternion) else list(v)
    return out

def bump(spec, bone, axis, deg):
    """Layer one more rotation on a bone, whether it carries euler pairs or a solved quaternion."""
    cur = spec.get(bone)
    out = merge(spec)
    if isinstance(cur, Quaternion):
        inv = RIG.data.bones[bone].matrix_local.to_3x3().inverted()
        out[bone] = Quaternion(inv @ Vector(axis), R(deg)) @ cur
    else:
        out[bone] = (list(cur) if cur else []) + [(axis, deg)]
    return out

def fingers(side, curls, thumb=None, twist=0):
    """curls per finger (proximal, intermediate, distal); positive closes the hand."""
    s = 1 if side == "Left" else -1; d = {}
    for F, c in zip(("Index", "Middle", "Ring", "Little"), curls):
        for seg, a in zip(("Proximal", "Intermediate", "Distal"), c): d[side + F + seg] = [(Y, s*a)]
    if thumb:
        for seg, rots in zip(("ThumbMetacarpal", "ThumbProximal", "ThumbDistal"), thumb):
            d[side + seg] = [(ax, (val if ax == X else s*val)) for ax, val in rots]
    return d

OPEN = lambda s: fingers(s, [(8, 6, 4)]*4, [[(X, 0)], [(X, 0)], [(X, 0)]])
RELAXED = lambda s: fingers(s, [(24, 22, 20)]*4, [[(X, 10)], [(X, 12)], [(X, 8)]])
PISTOL_GRIP = lambda s: fingers(s, [(62, 74, 46), (70, 80, 50), (74, 82, 52), (78, 84, 54)],
                                [[(X, 18)], [(X, 26)], [(X, 22)]])
RIFLE_GRIP = lambda s: fingers(s, [(58, 70, 44), (66, 76, 48), (70, 78, 50), (74, 80, 52)],
                               [[(X, 16)], [(X, 24)], [(X, 20)]])
FIST = lambda s: fingers(s, [(80, 92, 60)]*4, [[(X, 20)], [(X, 30)], [(X, 26)]])
TRIGGER = lambda s: fingers(s, [(30, 46, 30)]*3 + [(34, 48, 32)], [[(X, 14)], [(X, 18)], [(X, 16)]])
