# Test poses (left side given, mirrored where symmetric). Rotations are (rest-space axis, degrees).
def _sym(left, extra=None):
    d = dict(left); d.update(mirror(left))
    if extra: d.update(extra)
    return d
RELAX = lambda side: fingers(side, [(22, 20, 20), (25, 22, 22), (28, 25, 25), (31, 28, 28)])
POSES = {}
POSES["reference"] = _sym({"LeftUpperLeg": [(Y, -6)], "LeftFoot": [(Y, 6), (Z, 8)], "LeftUpperArm": [(Y, 74)],
                           "LeftLowerArm": [(Z, -10)], **RELAX("Left")}, {"Head": [(Z, 34)]})
POSES["deep_squat"] = _sym({"LeftUpperLeg": [(X, -100), (Z, 18)], "LeftLowerLeg": [(X, 128)], "LeftFoot": [(X, -28), (Z, 4)],
                            "LeftUpperArm": [(Y, 10), (Z, -70)], "LeftLowerArm": [(Z, -20)], **RELAX("Left")},
                           {"Spine": [(X, 12)], "Chest": [(X, 4)], "UpperChest": [(X, 0)], "Neck": [(X, -12)], "Head": [(X, -14)]})
POSES["arms_overhead"] = _sym({"LeftShoulder": [(Y, -8)], "LeftUpperArm": [(X, -90), (Y, -15), (Z, -10)], "LeftLowerArm": [(Z, -80)],
                               "LeftHand": [(Y, -10)], **fingers("Left", [(5, 5, 5)]*4)},
                              {"Head": [(X, -8)]})
def ground():
    """Move the hips vertically so the lowest foot part touches z = 0."""
    for _ in range(2):
        bpy.context.view_layer.update(); dg = bpy.context.evaluated_depsgraph_get()
        z = 1e9
        for o in body_parts():
            if o["bone"].endswith(("Foot", "Toes")):
                ev = o.evaluated_get(dg); me = ev.to_mesh()
                z = min(z, min((o.matrix_world @ v.co).z for v in me.vertices)); ev.to_mesh_clear()
        pb = RIG.pose.bones["Hips"]; hb = RIG.data.bones["Hips"]
        pb.location = pb.location + hb.matrix_local.to_3x3().inverted() @ Vector((0, 0, -z))
    bpy.context.view_layer.update()
def apply_pose(name, hips=(0, 0, 0)):
    set_pose(POSES[name], hips); ground()
