# Posing helpers: rotations are given as (axis in rest/world space, degrees), applied in order,
# each bone relative to its parent, so a chain bends rigidly regardless of what its parents do.
from mathutils import Quaternion
RIG = O["Killshot_Rig"]
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
def reset_pose():
    for pb in RIG.pose.bones:
        pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    bpy.context.view_layer.update()
def set_pose(spec, hips=(0, 0, 0)):
    reset_pose()
    for bone, rots in spec.items():
        b = RIG.data.bones[bone]; inv = b.matrix_local.to_3x3().inverted(); q = Quaternion()
        for axis, deg in rots:
            q = Quaternion(inv @ Vector(axis), R(deg)) @ q
        RIG.pose.bones[bone].rotation_quaternion = q
    hb = RIG.data.bones["Hips"]
    RIG.pose.bones["Hips"].location = hb.matrix_local.to_3x3().inverted() @ Vector(hips)
    bpy.context.view_layer.update()
def mirror(spec_l):
    """Left-side spec -> right side: X axis kept, Y and Z rotations flipped."""
    out = {}
    for b, rots in spec_l.items():
        nb = b.replace("Left", "Right")
        out[nb] = [((ax[0], ax[1], ax[2]), d if ax == X else -d) for ax, d in rots]
    return out
def fingers(side, curls, thumb=None):
    """curls: per finger (prox, inter, dist) degrees; positive = close the hand (palm-down T-pose frame)."""
    s = 1 if side == "Left" else -1; d = {}
    for F, c in zip(("Index", "Middle", "Ring", "Little"), curls):
        for seg, a in zip(("Proximal", "Intermediate", "Distal"), c): d[side+F+seg] = [(Y, s*a)]
    if thumb:
        for seg, rots in zip(("ThumbMetacarpal", "ThumbProximal", "ThumbDistal"), thumb):
            d[side+seg] = [(ax, (d_ if ax == X else s*d_)) for ax, d_ in rots]
    return d
