# Stage 1: open the approved Kirchhoff robot and apply the round-4 geometry fixes in its display pose.
import bpy, bmesh, math
from mathutils import Vector, Matrix
bpy.ops.wm.open_mainfile(filepath="/Users/admin/Documents/robot/kirchhoff_robot.blend")
exec(compile(open(REPO + "/art/scripts/killshot/ks_lib.py").read(), "ks_lib.py", "exec"), globals())
O = bpy.data.objects; C = bpy.data.collections
TORSO = O["Torso_Pivot"]; HEAD = O["Head_Pivot"]

# ---------- chest: bulkier core, chunkier pecs, blue box wider than the red plates
cc = O["Chest_Core"]; cc.scale = (1.42, 1.52, 1.42); cc.location = (0, 0.03, 0.42)
rm("Midsection_Blue")
# the blue is the torso core: a tall waist block the red plates sit around, wider than them on both sides
box("Midsection_Blue", (0.44, 0.36, 0.26), (0, 0.01, 0.225), m="Blue", parent=TORSO, col=C["Torso"], bevel=0.012, taper=(0.98, 0.98))
O["Midsection_Frame"].scale = (1.45, 1.5, 1)
def frustum(name, size, front, parent):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x, y, z = v.co.x*size[0], v.co.y*size[1], v.co.z*size[2]
        if v.co.y < 0: x *= front; z *= front
        v.co = Vector((x, y, z))
    return mk(name, bm, "Red", C["Torso"], parent, bevel=0.006)
for s, sx in (("R", -1), ("L", 1)):
    pm = O[f"Pec_{s}_Mount"]; pm.scale = (1, 1, 1); pm.location = (0.155*sx, -0.20, 0.45); pm.rotation_euler = (R(-12), 0, R(20*sx))
    frustum(f"Chest_Pec_Plate_{s}", (0.235, 0.215, 0.215), 0.78, pm)
    cr = O[f"Chest_Cross_{s}"]; cr.location = (0, -0.112, 0); cr.scale = (1.5, 1, 1.5)
    for k in range(3): O[f"Rib_{s}_{k+1}"].location.x = 0.272*sx
    O[f"Rib_Spine_{s}"].location.x = 0.255*sx
    O[f"Trapezius_{s}_Mount"].location.x = 0.185*sx
    O[f"Trapezius_{s}_Mount"].location.z = 0.60
    tr = O[f"Trapezius_Plate_{s}"]; tr.scale.x = 1.15; tr.scale.y = 1.15
    O[f"Shoulder_{s}_Pivot"].location.x = 0.45*sx
st = O["Sternum_Mount"]; st.scale = (1.45, 1.3, 1.25); st.location = (0, -0.205, 0.335)
bp = O["Back_Pack"]; bp.scale = (1.2, 1.15, 1.15); bp.location.y = 0.20
rk = O["Back_Plate"]; rk.scale = (1.25, 1, 1.15); rk.location.y = 0.29

# ---------- head: integrated jaw guard and cheek plates conforming to the skull
for n in ("Chin_Guard", "Cheek_Plate_R", "Cheek_Plate_L", "Face_Mount"): rm(n)
O["Face_Mount.001"].name = "Face_Mount"
fm = O["Face_Mount"]; fm.location = (0, -0.098, 0.088); fm.scale = (1, 1, 0.85)
sk = O["Skull"]
def skull_shell(name, keep, cuts, thick, mat="Red"):
    dg = bpy.context.evaluated_depsgraph_get(); ev = sk.evaluated_get(dg); me = ev.to_mesh()
    bm = bmesh.new(); bm.from_mesh(me); ev.to_mesh_clear()
    bm.transform(sk.matrix_local)
    for co, no in cuts:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:]+bm.edges[:]+bm.faces[:], plane_co=co, plane_no=no)
    bm.normal_update()
    dead = [f for f in bm.faces if not keep(f.calc_center_median(), f.normal)]
    bmesh.ops.delete(bm, geom=dead, context='FACES')
    o = mk(name, bm, mat, C["Head"], HEAD, bevel=0.0025, seg=2, angle=30)
    so = o.modifiers.new("Solidify", "SOLIDIFY"); so.thickness = thick; so.offset = 1; so.use_even_offset = True
    o.modifiers.move(1, 0)
    return o
ZJ = 0.012
skull_shell("Jaw_Guard", lambda c, n: c.z < ZJ and c.y < 0.055 and n.z < 0.5, [((0, 0, ZJ), (0, 0, 1)), ((0, 0.055, 0), (0, 1, 0))], 0.016)
for s, sx in (("R", -1), ("L", 1)):
    skull_shell(f"Cheek_Plate_{s}", lambda c, n, sx=sx: c.z > ZJ+0.012 and c.z < 0.105 and -0.085 < c.y < 0.035 and n.x*sx > 0.55,
                [((0, 0, ZJ+0.012), (0, 0, 1)), ((0, 0, 0.105), (0, 0, 1)), ((0, -0.085, 0), (0, 1, 0)), ((0, 0.035, 0), (0, 1, 0))], 0.012)

# ---------- upper arms: one lofted, chamfered limb with deltoid and bicep mass instead of stacked blocks
for s, sx in (("R", -1), ("L", 1)):
    for n in [f"Upper_Arm_{s}", f"Upper_Arm_Seam_{s}_1", f"Upper_Arm_Seam_{s}_2"]: rm(n)
    sh = O[f"Shoulder_{s}_Pivot"]
    st_ = [(-0.045, 0.112, 0.122), (-0.085, 0.146, 0.152), (-0.15, 0.164, 0.164), (-0.225, 0.16, 0.162), (-0.30, 0.135, 0.142), (-0.355, 0.118, 0.126)]
    mk(f"Upper_Arm_{s}", bm_loft(st_, chamfer=0.42), "DarkGray", C["Arms"], sh, bevel=0.012, seg=3, angle=30)
    mk(f"Upper_Arm_Band_{s}", bm_loft([(-0.252, 0.158, 0.162), (-0.232, 0.162, 0.166)], chamfer=0.42), "Charcoal", C["Arms"], sh, bevel=0.003, angle=30)

# ---------- big pauldron: steeper angle; wider arch so it clears the shoulder ball when it lifts
pm_ = O["Pauldron_R_Mount"]; w, h, d, rc = 0.31, 0.37, 0.41, 0.2
pts = [(-w/2, -h/2), (w/2-rc, -h/2)]
for i in range(1, 12):
    t = R(180-90*i/12); pts.append((w/2+rc*math.cos(t), -h/2+rc*math.sin(t)))
pts += [(w/2, -h/2+rc), (w/2, h/2), (-w/2, h/2)]
prism("Pauldron_R", pts, d, 'Y', m="Red", parent=pm_, col=C["Arms"], bevel=0.006)
pr = O["Pauldron_R_Mount"]; pr.rotation_euler = (0, R(28), 0); pr.location = (-0.135, 0, -0.04)
# ---------- range-of-motion prep: ball joints centred on pivots, clearances between rigid parts
for s, sx in (("R", -1), ("L", 1)):
    # hips: legs further apart, tassets start below the belt (no cap), narrower codpiece
    O[f"Hip_{s}_Pivot"].location.x = 0.17*sx
    rm(f"Thigh_Tasset_Top_{s}")
    tm = O[f"Tasset_{s}_Mount"]; tm.location = (0.035*sx, -0.025, -0.03)
    w = 0.27 if s == "L" else 0.25
    box(f"Thigh_Tasset_{s}", (w, 0.19, 0.465), (0, 0, -0.3), m="Red", parent=tm, col=C["Legs"], bevel=0.006, taper=(0.92, 0.95))
    O[f"Thigh_Pouch_{s}"].location.x = sx*(w/2+0.03)
    O[f"Thigh_Pouch_Strap_{s}"].location.x = sx*(w/2+0.03)
    # shoulders: no axle into the ribs; ribs pulled in to clear the shoulder ball
    rm(f"Shoulder_Axle_{s}")
    for k in range(3): O[f"Rib_{s}_{k+1}"].location.x = 0.30*sx
    O[f"Rib_Spine_{s}"].location.x = 0.285*sx
    # wrists: ball instead of a cylinder
    rm(f"Wrist_Joint_{s}")
    sphere(f"Wrist_Joint_{s}", 0.042, (0, 0, 0), "Charcoal", O[f"Wrist_{s}_Pivot"], C["Arms"])
    # fingers: 4 mm gaps so neighbours never touch while curling
    for i, y in enumerate((-0.036, -0.012, 0.012, 0.036)):
        O[f"Finger_{s}_{i+1}_Base"].location.y = y
        for j in (1, 2, 3): O[f"Finger_{s}_{i+1}_Seg{j}"].scale.y = 0.62
    # ankles: ball centred on the pivot, cuff moves onto the shin as a gaiter above the joint
    kn = O[f"Knee_{s}_Pivot"]
    O[f"Ankle_Joint_{s}"].location = (0, 0, 0)
    for n in (f"Ankle_Cuff_{s}", f"Ankle_Cross_{s}"):
        o = O[n]; mw = o.matrix_world.copy(); o.parent = kn; o.matrix_world = mw
        o.location.z += 0.073
    # feet: shorter heel (stays inside the rear plate's sweep radius), gap between sole and toe
    sole = O[f"Foot_Sole_{s}"]; sole.scale.y = 0.235/0.26; sole.location.y = 0.0125
    heel = O[f"Foot_Heel_{s}"]; heel.scale.y = 0.6; heel.location.y = 0.118
    # rear shin plate: a wedge that runs down behind the calf and ends in a band concentric with the
    # ankle axis (radius 0.26..0.31 m from the axle) so the heel and sole never reach it
    az = O[f"Ankle_{s}_Pivot"].location.z
    ro, ri = 0.318, 0.264
    outer = [(0.30*math.cos(R(a)), az + 0.30*math.sin(R(a))) for a in (34, 20, 6, -8, -22, -36, -50)]
    inner = [(0.264*math.cos(R(a)), az + 0.264*math.sin(R(a))) for a in (-50, -36, -22, -8, 6, 20, 34)]
    prism(f"Calf_Plate_{s}", outer + inner, 0.15, axis='X', m="LightGray", parent=kn, col=C["Legs"], bevel=0.005)
    prism(f"Calf_Wedge_{s}", [(0.085, -0.16), (0.15, -0.16), (0.30, -0.44), (0.24, -0.46), (0.14, -0.32)],
          0.13, axis='X', m="LightGray", parent=kn, col=C["Legs"], bevel=0.004)
O["Codpiece"].scale.x = 0.8
rm("Midsection_Frame")
for s in "RL": O[f"Knee_Axle_{s}"].location.y = 0
# spine: rods between two ball joints
for i in range(3):
    r_ = O[f"Spine_Rod_{i+1}"]; r_.scale.z = 0.115/0.17; r_.location.z = 0.0025
O["Spine_Core"].scale.z = 0.115/0.16; O["Spine_Core"].location.z = 0.0025
sphere("Spine_Joint_Lower", 0.045, (0, 0, -0.08), "Charcoal", TORSO, C["Torso"])
sphere("Spine_Joint_Upper", 0.04, (0, 0, 0.075), "Charcoal", TORSO, C["Torso"])
# neck: two stacked ball joints; the head pivot drops to the underside of the skull
NECK = O["Neck_Pivot"]; HP = O["Head_Pivot"]
for n in ["Neck"] + [f"Neck_Cable_{i}" for i in range(3)]: rm(n)
bpy.context.view_layer.update()
kids = [(c, c.matrix_world.copy()) for c in HP.children]
HP.location = (0, -0.012, 0.072)
bpy.context.view_layer.update()
for c, mw in kids: c.matrix_world = mw
sphere("Neck_Joint_Lower", 0.05, (0, 0, 0), "Charcoal", NECK, C["Head"])
sphere("Neck_Joint_Upper", 0.058, O["Head_Pivot"].location[:], "Charcoal", NECK, C["Head"])
bpy.context.view_layer.update()
# ---------- fingers and thumb knuckles: ball joints with segments set back by their half-width so
# neighbouring segments can fold 90+ degrees without their corners meeting
KR = 0.0082
for s, sx in (("R", -1), ("L", 1)):
    for i in range(1, 5):
        base = O[f"Finger_{s}_{i}_Base"]; base.location.z = -0.105
        piv = [base, O[f"Finger_{s}_{i}_Knuckle2"], O[f"Finger_{s}_{i}_Knuckle3"]]
        for j in (1, 2, 3):
            seg = O[f"Finger_{s}_{i}_Seg{j}"]; L = seg.dimensions.z
            span = (-piv[j].location.z) if j < 3 else L
            start = KR*0.85; end = span - (KR*0.85 if j < 3 else 0)
            seg.scale.z = 1; seg.data.transform(Matrix.Scale((end-start)/seg.dimensions.z, 4, (0, 0, 1)))
            seg.location.z = -(start+end)/2
            pass

# shoulder plates sit further out now that the ribcage is bigger
for s, sx in (("R", -1), ("L", 1)):
    m = O[f"Pauldron_{s}_Mount"]; m.location.x += 0.02*sx; m.location.z += 0.02
# ---------- glove: a real hollow palm (C-section cup) the fingers curl onto, plus a thumb pad
for s, sx in (("R", -1), ("L", 1)):
    hp = O[f"Hand_{s}_Pivot"]
    rm(f"Hand_Palm_{s}")
    cup = [(0.030, -0.003), (0.030, -0.087), (-0.030, -0.087), (-0.030, -0.066),
           (0.012, -0.066), (0.012, -0.026), (-0.030, -0.026), (-0.030, -0.003)]
    prism(f"Hand_Palm_{s}", cup, 0.095, 'Y', m="Glove", parent=hp, col=C["Arms"], bevel=0.005)
    box(f"Hand_Thumb_Pad_{s}", (0.034, 0.026, 0.05), (0.0, -0.056, -0.045), m="Glove", parent=hp, col=C["Arms"], bevel=0.008)
    box(f"Hand_Heel_{s}", (0.05, 0.07, 0.03), (0.0, 0.0, -0.002), m="Glove", parent=hp, col=C["Arms"], bevel=0.008)
# ---------- fuller tassets and chunkier boots
for s, sx in (("R", -1), ("L", 1)):
    t = O[f"Thigh_Tasset_{s}"]; t.scale = (t.scale.x*1.16, t.scale.y*1.16, t.scale.z*1.06)
    for n in (f"Foot_Sole_{s}", f"Foot_Toe_{s}", f"Foot_Instep_{s}", f"Foot_Heel_{s}"):
        o = O[n]; o.scale = (o.scale.x*1.14, o.scale.y*1.14, o.scale.z*1.12)
O["Neck_Joint_Lower"].scale = (0.86,)*3
bpy.context.view_layer.update()
# ---------- hips and knees for deep flexion:
# hip pivots drop below the belt; the knee hinge sits at the back face of the thigh, so folding the
# shin swings its top down and back instead of into the thigh.
def move_pivot(p, delta):
    bpy.context.view_layer.update()
    kids = [(c, c.matrix_world.copy()) for c in p.children]
    p.location = (p.location[0]+delta[0], p.location[1]+delta[1], p.location[2]+delta[2])
    bpy.context.view_layer.update()
    for c, mw in kids: c.matrix_world = mw
    bpy.context.view_layer.update()
for s, sx in (("R", -1), ("L", 1)):
    hp = O[f"Hip_{s}_Pivot"]
    move_pivot(hp, (0, 0, -0.08))
    O[f"Hip_Joint_{s}"].location = (0, 0, 0)
    tc = O[f"Thigh_Core_{s}"]; z0 = tc.location.z + tc.dimensions.z/2; top = -0.04
    tc.scale.z *= (tc.dimensions.z - (z0-top))/tc.dimensions.z; tc.location.z -= (z0-top)/2
    ts = O[f"Thigh_Tasset_{s}"]; tm = O[f"Tasset_{s}_Mount"]
    t0 = tm.location.z + ts.location.z + ts.dimensions.z/2; top = -0.05
    ts.scale.z *= (ts.dimensions.z - (t0-top))/ts.dimensions.z; ts.location.z -= (t0-top)/2
    kp = O[f"Knee_{s}_Pivot"]
    move_pivot(kp, (0, 0.095, 0))
    O[f"Knee_Joint_{s}"].location = (0, 0, 0); O[f"Knee_Axle_{s}"].location = (0, 0, 0)
for s in "RL":
    ep = O[f"Elbow_{s}_Pivot"]; move_pivot(ep, (0, -0.06, 0))
    O[f"Elbow_Joint_{s}"].location = (0, 0, 0); O[f"Elbow_Axle_{s}"].location = (0, 0, 0)
b = O["Belt"]; b.scale.y = 0.175/0.27; b.location.y = 0.0575; b.location.z = -0.01
for s in "RL":
    O[f"Hip_Disc_{s}"].location.z = 0.0
    O[f"Hip_Plate_{s}_Mount"].location.z += 0.015

pc = O["Pelvis_Core"]; pc.scale = (0.75, 1, 0.7); pc.location.z = 0.03
for s in "RL": rm(f"Hip_Disc_Outer_{s}")
bpy.context.view_layer.update()
for s in "RL": O[f"Shoulder_Joint_{s}"].scale = (0.82,)*3
bpy.context.view_layer.update()
print("refine ok")
