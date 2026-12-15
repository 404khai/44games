# Killshot's crouch set - every crouched state the shared animation state machine names.
#
# Until this pass his library carried only the idle, the forward creep and the four cardinals, and
# the shared tree named eight walk directions, a crouched combat set, the two pivots and the two
# transitions as well; the model stood the nearest authored clip in for the rest, so crouching to the
# left played the creep and going down played the crouch itself starting from a standing height. All
# of it is authored here from the shared standard, so his crouch is his own: the same
# `crouch_stance()` the other runners fold into, the same gait engine underfoot, and the rifle live in
# both hands in every one of these clips, because the hold is solved once in `ks_anim_bases` and the
# crouch only folds the body around it.
#
# Three rules, because a crouch is a pose and not a scaled idle:
#
#   * the pelvis drops `CROUCH_DROP x his personality drop` (0.575 m) and travels 55 mm back, the
#     spine folds 30 deg over it and the neck pitches back up so the sight line survives - the same
#     numbers Sentinel and the Neuromancer fold into, only his weight;
#   * the stance is staggered, one boot ahead and one behind, both weight-bearing, knees splayed so
#     the thighs clear the chest plate;
#   * the feet are solved, not posed: every key pins the sole target and lets `leg_ik` put the leg on
#     it, so no boot skates while the pelvis breathes or the body comes down.
#
# Built as part of `ks_11_build_animations.py`; nothing here is imported on its own.

CROUCH_LEAN = 30.0
CROUCH_KS_DROP = CROUCH_DROP * 1.15          # his personality drop, the one his gaits already use
CROUCH_STANCE = crouch_stance(drop=CROUCH_KS_DROP, lean=CROUCH_LEAN)
# The knees break outwards so the thighs clear the chest plate, but not far: at 0.30 the inside pass of
# a left creep folded the knee onto the floor (9 mm above it), because the pole points down and out
# right when the boot is closest to its own hip socket. 0.16 clears the plate and keeps the knee up.
CROUCH_KNEE_OUT = 0.16
# The hold in a crouch is the high-ready, not the low carry: the fold puts the chest 30 deg down, so a
# low carry's muzzle (-38 deg from the chest) ends up on the floor and drags through the stance. High
# ready keeps the barrel clear and reads as a crouched weapon. The armed set is the same hold with the
# chest brought over the gun, which is the braced look without breaking the two-hand solve.
CROUCH_CARRY = RIFLE_HIGH
CROUCH_COMBAT = RIFLE_HIGH
# the same hold with the chest over the gun, pre-applied for the clips that ride the gait engine (which
# layers its own torso on the stance and cannot take the braced flag)
CROUCH_COMBAT_ARMS = merge(CROUCH_COMBAT, {"Chest": [(X, 9)], "UpperChest": [(X, 4)],
                                           "Neck": [(X, -4)], "Head": [(X, -7)]})


def _ankle(side, x, y, pitch):
    """Ankle target that plants a sole at (x, y) pitched by `pitch`, in this rig's own boot."""
    return (x, y, ankle_height(pitch, KS_SOLE))


def _stance_feet():
    lx, ly, lp, _lyaw = CROUCH_STANCE["lfoot"]
    rx, ry, rp, _ryaw = CROUCH_STANCE["rfoot"]
    return {"L": _ankle("L", lx, ly, lp), "R": _ankle("R", rx, ry, rp)}, {"L": lp, "R": rp}


CROUCH_FEET, CROUCH_PITCH = _stance_feet()
STAND_FEET = {"L": _ankle("L", 0.127, 0.0, 0.0), "R": _ankle("R", -0.127, 0.0, 0.0)}
STAND_HIPS = (0.0, 0.0, -0.02)               # where the standing idle carries the pelvis

# The fold is the one the crouch creep's own gait produces at its contact frame, so the idle, the
# creep and the transitions all sit at one pelvis height and one spine angle and blend without a pop.
_crouch_gait, _crouch_track = ks_gait(base="Crouch", direction="F", crouch=True)
_crouch_fold = _crouch_track.sample(0.0)


def crouch_body(arms, breath=0.0, scan=0.0, fold=1.0, yaw=0.0, head_lead=0.0, hips=None,
                braced=False):
    """The crouch stance with a weapon held in it, plus whatever the clip layers on top.

    `fold` scales the whole fold (0 = standing, 1 = the crouch), which is what the two transitions
    ride between the standing carry and the crouch; `breath` and `scan` are unit idle layers; `yaw`
    twins the pelvis and the chest for the pivots and `head_lead` lets the head arrive first."""
    smp = _crouch_fold
    spec = merge(arms)
    layers = {
        "Hips": [(Z, smp.hips_yaw * 0.5 + yaw * 0.45), (Y, 1.2 * scan),
                 (X, CROUCH_STANCE["hips_pitch"] * fold)],
        "Spine": [(X, smp.spine_pitch * 0.5 * fold + 2.0 * breath),
                  (Z, smp.spine_yaw * 0.55 + yaw * 0.25), (Y, CROUCH_STANCE["spine_roll"] * fold)],
        "Chest": [(X, smp.chest_pitch * fold), (Z, smp.chest_yaw + yaw * 0.2)],
        "UpperChest": [(Z, smp.spine_yaw * 0.45), (X, smp.chest_pitch * 0.5 * fold)],
        "Neck": [(X, smp.neck_pitch * fold), (Z, smp.neck_yaw)],
        # the fold tips the chest ~32 deg; the neck answers most of it and the head answers the rest,
        # which lands the gaze about 5 deg below the horizon - Sentinel's and the Neuromancer's
        # crouches both sit there, and a head aimed at the floor is what makes a crouch read hunched
        "Head": [(X, smp.head_pitch * fold - 10.0 * fold),
                 (Z, smp.head_yaw + 7.0 * scan + yaw * 0.3 + head_lead)],
    }
    if braced:
        # chest over the gun: the muzzle comes off the high-ready and onto the line, the head stays up
        layers["Chest"] = layers["Chest"] + [(X, 9.0 * fold)]
        layers["UpperChest"] = layers["UpperChest"] + [(X, 4.0 * fold)]
        layers["Neck"] = layers["Neck"] + [(X, -4.0 * fold)]
        layers["Head"] = layers["Head"] + [(X, -7.0 * fold)]
    for bone, rots in layers.items():
        cur = spec.get(bone)
        spec = merge(spec, {bone: (cur + rots) if isinstance(cur, list) else rots})
    if hips is None:
        hips = (CROUCH_STANCE["hips_x"], CROUCH_STANCE["hips_y"], CROUCH_STANCE["hips_z"])
    offset = (hips[0] + 0.008 * scan, hips[1], hips[2] + 0.006 * breath)
    return spec, offset


def plant(feet=None, knee_out=CROUCH_KNEE_OUT, pitches=None):
    """Solve both legs onto their targets. The pelvis and spine are posed first, so the IK sees the
    real hip for this frame."""
    feet = feet or CROUCH_FEET
    pitches = pitches or CROUCH_PITCH
    for side in ("L", "R"):
        leg_ik(RIG, side, feet[side], pitches[side], 0.0, knee_out)


# ---------------------------------------------------------------- idle
#
# The crouch idle used to be the creep's contact frame held still for two seconds. It breathes now,
# shifts its weight over the leading boot and scans the head - the three things a crouched body does
# while it waits, and the reason a held clip reads as a pause rather than as a pose.

def crouch_idle(name, arms, braced=False):
    act = new_action(name)
    frames = 60
    for frame in (1, 8, 16, 23, 30, 38, 45, 53, 60):
        t = (frame - 1) / float(frames)
        spec, offset = crouch_body(arms, breath=math.sin(TAU * 2.0 * t), scan=math.sin(TAU * t),
                                   braced=braced)
        apply(spec, offset)
        plant()
        key_all(frame)
    polish(act, 'BEZIER')
    act.use_frame_range = True
    act.frame_start = 1
    act.frame_end = frames
    act["loop"] = True
    return act


crouch_idle("KS_Loco_Crouch_Idle", CROUCH_CARRY)
crouch_idle("KS_Loco_Crouch_Combat_Idle", CROUCH_COMBAT, braced=True)
print("  KS_Loco_Crouch_Idle / _Combat_Idle: 60 frames, the shared crouch stance breathing")

# ---------------------------------------------------------------- the creep, eight ways
#
# The forward creep carries no direction suffix (it is his canonical one) and the rest take theirs.
# Every time the same gait engine, the same speed and the same pelvis drop the idle sits at, so no
# creep direction sits lower or higher than another.
_act, _g = bake_loco("KS_Loco_Crouch_Walk", CROUCH_CARRY, base="Crouch", direction="F",
                     knee_out=CROUCH_KNEE_OUT)
print("  KS_Loco_Crouch_Walk: %d frames, %.2f m/s" % (_g.frames, _g.speed))
for _dname in ("F", "B", "L", "R"):
    _act, _g = bake_loco("KS_Loco_Crouch_Strafe_%s" % _dname, CROUCH_CARRY, base="Crouch",
                         direction=_dname, knee_out=CROUCH_KNEE_OUT)
    print("  KS_Loco_Crouch_Strafe_%s: %d frames, %.2f m/s" % (_dname, _g.frames, _g.speed))
for _dname, _deg in DIRS:
    if _dname in ("F", "B", "L", "R"):
        continue
    _act, _g = bake_loco("KS_Loco_Crouch_Strafe_%s" % _dname, CROUCH_CARRY, base="Crouch",
                         direction=_dname, knee_out=CROUCH_KNEE_OUT)
    print("  KS_Loco_Crouch_Strafe_%s: %d frames, %.2f m/s" % (_dname, _g.frames, _g.speed))

# The armed crouch: the weapon up and braced on the sights over the same creep. The hold is a solved
# stance, so it stays in both hands and rides the chest through the step.
for _dname in ("F", "B", "L", "R"):
    _act, _g = bake_loco("KS_Loco_Crouch_Combat_%s" % _dname, CROUCH_COMBAT_ARMS, base="Crouch",
                         direction=_dname, knee_out=CROUCH_KNEE_OUT)
    print("  KS_Loco_Crouch_Combat_%s: %d frames, %.2f m/s" % (_dname, _g.frames, _g.speed))

# ---------------------------------------------------------------- crouched pivots
#
# The boot on the turning side rolls onto its ball and stays there while the pelvis turns over it; the
# other boot peels, carries round and settles. The head leads the whole thing by a quarter cycle,
# which is what stops a crouched turn reading as the body sliding inside its own legs.

def crouch_turn(name, sign):
    act = new_action(name)
    frames = 26
    for frame in range(1, frames + 1):
        t = (frame - 1) / float(frames - 1)
        # the twist peaks mid-clip and unwinds to nothing by the end, the way Sentinel's and the
        # Neuromancer's crouched turns do: the controller applies the real yaw, so a clip that kept
        # its own would turn him twice and then snap back on the way out
        window = math.sin(math.pi * t) ** 0.85
        yaw = 26.0 * sign * window
        lead = 30.0 * sign * math.sin(math.pi * min(1.0, t * 1.25))
        lift = 0.020 * math.sin(math.pi * min(1.0, max(0.0, (t - 0.15) / 0.70)))
        pivot, drag = ("L", "R") if sign > 0 else ("R", "L")
        feet = dict(CROUCH_FEET)
        feet[pivot] = CROUCH_FEET[pivot]          # the ball of this boot is the pivot: it stays down
        dx, dy, dz = CROUCH_FEET[drag]
        feet[drag] = (dx, dy + 0.02 * window, dz + lift)
        hips = (CROUCH_STANCE["hips_x"] + 0.02 * sign * math.sin(math.pi * t),
                CROUCH_STANCE["hips_y"],
                CROUCH_STANCE["hips_z"] - 0.04 * math.sin(math.pi * t))
        spec, offset = crouch_body(CROUCH_COMBAT, yaw=yaw, head_lead=lead, hips=hips, braced=True)
        apply(spec, offset)
        plant(feet)
        key_all(frame)
    polish(act, 'BEZIER')
    act.use_frame_range = True
    act.frame_start = 1
    act.frame_end = frames
    act["loop"] = False
    return act


crouch_turn("KS_Loco_Crouch_Turn_L", 1.0)
crouch_turn("KS_Loco_Crouch_Turn_R", -1.0)
print("  KS_Loco_Crouch_Turn_L / _R: 26 frames, pivot on the ball, head leading")

# ---------------------------------------------------------------- down and up
#
# The pelvis leads and the boots follow: the body is most of the way down before the boots have
# finished re-staggering, and coming up it rises before the stance narrows. The last key of the way
# down is exactly the crouch idle's first frame - same fold, same hips, same feet - so the graph can
# hand over to the idle without a seam, and the way up starts from that same frame.

def crouch_transition(name, frames, rising=False):
    act = new_action(name)
    for frame in range(1, frames + 1):
        t = (frame - 1) / float(frames - 1)
        pelvis = smooth(min(1.0, t * 1.15))
        boots = smooth(min(1.0, max(0.0, (t - 0.18) / 0.82)))
        depth = 1.0 - pelvis if rising else pelvis
        stride = 1.0 - boots if rising else boots
        hips = (STAND_HIPS[0] + (CROUCH_STANCE["hips_x"] - STAND_HIPS[0]) * depth,
                STAND_HIPS[1] + (CROUCH_STANCE["hips_y"] - STAND_HIPS[1]) * depth,
                STAND_HIPS[2] + (CROUCH_STANCE["hips_z"] - STAND_HIPS[2]) * depth)
        # the boot is re-staggered *and* re-pitched on the way down: its ankle height has to follow the
        # pitch it is at this frame, not the flat one it started from, or the toe digs through the floor
        feet, pitches = {}, {}
        for side in ("L", "R"):
            a, b = (STAND_FEET[side], CROUCH_FEET[side]) if not rising else (CROUCH_FEET[side],
                                                                            STAND_FEET[side])
            k = stride if not rising else 1.0 - stride
            pitches[side] = lerp(0.0, CROUCH_PITCH[side], k)
            feet[side] = (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k,
                          ankle_height(pitches[side], KS_SOLE))
        spec, offset = crouch_body(CROUCH_CARRY, fold=depth, hips=hips)
        apply(spec, offset)
        plant(feet, pitches=pitches)
        key_all(frame)
    polish(act, 'BEZIER')
    act.use_frame_range = True
    act.frame_start = 1
    act.frame_end = frames
    act["loop"] = False
    return act


crouch_transition("KS_Loco_Stand_To_Crouch", 18)
crouch_transition("KS_Loco_Crouch_To_Stand", 22, rising=True)
print("  KS_Loco_Stand_To_Crouch / Crouch_To_Stand: the pelvis leads, the boots follow")
