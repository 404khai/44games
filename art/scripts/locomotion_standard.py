"""One locomotion standard for every character in Sector 44.

Before this module each catalogue carried its own copy of the same three-line gait: a foot that slid
back on a linear ramp, a pelvis bobbed with `cos(4*pi*t)` whatever the gait, and a shoulder swing that
happened to be opposite the hips. That is the difference between "correct" and "excellent": the ramps
were self-consistent, so nothing skated, but the poses were not poses. A real step has a *contact*,
*a* heel that stays put while the ankle rolls over it, a passing pose the body is already rising
through, and a pelvis that leads the whole thing and pulls the shoulders the other way.

This module is the single source of that motion. It is pure maths on top of the numbers published in
docs/movement-tuning.md and the research saved in docs/animation-references/, and it is deliberately
independent of any rig: it hands back a *track* (foot targets, pelvis, spine, arm swing, weapon pump
in body space) which each catalogue maps onto its own body state.

The four mechanics it implements, in the order a step reads on screen:

1. **Contact and roll.** The foot is driven from its ground contact, not from its ankle. The contact
   corner (heel at a walk, ball at a sprint) is pinned at one point on the ground for the whole
   stance; the ankle is solved from the foot's pitch above it. That is why the boot does not skid as
   the heel comes down or the toe rolls off - the part touching the floor never moves.
2. **Passing and the pelvis path.** The pelvis is lowest at double support and highest over the
   stance leg in a walk, and *inverted* in a run, where it is lowest at mid-stance and highest in the
   float. The phase flip is the whole difference between walking and running on screen.
3. **Pelvis leads, thorax answers.** The pelvis rotates 7-11 deg with the forward leg, lists 9-11 deg
   and shifts laterally over the stance foot; the shoulder girdle counter-rotates the same amount, so
   the head and the weapon stay pointed down the line of travel.
4. **Weapon-aware arms.** A free arm swings against its leg and the elbow closes as speed rises; a
   two-handed weapon kills that swing and replaces it with a *pump* that lags the chest by a couple
   of frames, which is what reads as mass in Call of Duty's carry.

Units are metres, degrees, seconds; the cycle is in-place (the body does not translate, the feet
travel back under it at exactly the published speed, which is what keeps them planted).

    from locomotion_standard import GAITS, GaitSpec, Track
    g = GaitSpec(base="Walk", direction="L", speed=2.0, name="Sentinel_Walk_L")
    tr = Track(g)
    st = tr.sample(0.25)
    st.foot["L"].y, st.hips_yaw, st.arm_r
"""

import math
import os
import re

DEG = math.pi / 180.0
FPS = 30

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


# --- the speeds the game actually plays ---------------------------------------


def _tres_values(path, keys):
    """The scalar fields of a Godot `.tres`, by name. Pure text: no Godot, no parser."""
    out = {}
    with open(path) as f:
        for line in f:
            m = re.match(r"\s*(\w+)\s*=\s*(-?[\d.]+)\s*$", line)
            if m and m.group(1) in keys:
                out[m.group(1)] = float(m.group(2))
    return out


def _blend_points(path):
    """{gait name: position} from the first 1D speed blend space in an animation tree."""
    with open(path) as f:
        text = f.read()
    for block in re.findall(r"\[sub_resource type=\"AnimationNodeBlendSpace1D\".*?(?=\n\[)",
                            text, re.S):
        names = dict(re.findall(r"blend_point_(\d+)/name = &\"(\w+)\"", block))
        pos = dict(re.findall(r"blend_point_(\d+)/pos = (-?[\d.]+)", block))
        points = {names[i]: float(pos[i]) for i in names if i in pos}
        if "walk" in points and "run" in points:
            return points
    return {}


def game_speeds(definition, tree=None, crouch="walk"):
    """The speed each gait clip is played at, read from the shipped resources.

    A stride is only planted if it matches the speed the controller actually moves at, and that
    number is not a property of the animation: it lives in two shipped files. `walk_speed`,
    `run_speed`, `sprint_speed` and `crouch_speed` sit on the character or archetype `.tres`; the
    gait's own blend point sits in the animation tree, because the graph's speed parameter is the
    body's speed over its cap and a blend point at 0.525 is only 2.1 m/s once it is multiplied by
    that cap. Reading both means a catalogue cannot drift from the controller again - the WARDEN
    cast was authored at a jog speed 0.1 m/s off its own tree and skated 20-50 mm a step for it.

    `crouch="walk"` is for the archetypes whose crouched state is the AI's cover move, which the
    brain drives at walk speed.
    """
    definition = definition if os.path.isabs(definition) else os.path.join(ROOT, definition)
    fields = _tres_values(definition, {"walk_speed", "run_speed", "sprint_speed",
                                       "crouch_speed"})
    walk = fields.get("walk_speed", 2.0)
    run = fields.get("run_speed", 4.5)
    sprint = fields.get("sprint_speed")
    out = {"Walk": walk, "Run": run}
    if sprint:
        out["Sprint"] = sprint
    out["Jog"] = 0.5 * (walk + run)
    if tree:
        tree = tree if os.path.isabs(tree) else os.path.join(ROOT, tree)
        points = _blend_points(tree)
        if points:
            # the graph's parameter is speed over a cap; pick the cap whose walk point lands on the
            # published walk speed, which is the one the runner holds when that state dominates
            best = None
            for cap in (sprint, run):
                if not cap:
                    continue
                err = abs(points["walk"] * cap - walk)
                if best is None or err < best[0]:
                    best = (err, cap)
            cap = best[1]
            out["Walk"] = points["walk"] * cap
            out["Run"] = points["run"] * cap
            out["Jog"] = points["jog"] * cap if "jog" in points else 0.5 * (walk + run)
    if "crouch_speed" in fields:
        out["Crouch"] = fields["crouch_speed"]
    elif crouch == "walk":
        out["Crouch"] = out["Walk"]
    else:
        out["Crouch"] = float(crouch)
    return out


def measure_rig(rig, hips="Hips", side="L"):
    """The numbers a gait is budgeted from, measured off a live armature.

    Typed copies of these drift: the catalogues carried a leg 1 % short of the rig's own and a boot
    offset that was really the hip socket's, so the lateral reach was costed against the wrong
    distance. Anything that builds clips has the armature in hand, so it measures the rig it is
    about to animate instead of trusting a constant.

    `hip` is the socket the leg swings from - the upper-leg bone's head, not the pelvis bone's own
    origin, which sits `hips` taller and collapses the stride budget to nothing on a rig with long
    thighs (Killshot's run came out 8 frames instead of 19).

    Returns `dict(hip, ankle, leg, hip_x, boot_x)` in the armature's own metres.
    """
    pre = "Left" if side == "L" else "Right"
    bones = rig.data.bones
    upper = bones[pre + "UpperLeg"]
    lower = bones[pre + "LowerLeg"]
    foot = bones[pre + "Foot"]
    return dict(hip=upper.head_local.z,
                ankle=foot.head_local.z,
                leg=upper.length + lower.length,
                hip_x=abs(upper.head_local.x),
                boot_x=abs(foot.head_local.x))


def rig_spec(scale=1.0, boot=0.23, **rig):
    """A rig's own numbers, converted into the units a catalogue authors poses in.

    The catalogues build every pose for the standard body and `state_to_body` scales the result
    onto the archetype's rig, which is why a cycle's stride is authored at `speed / scale`. The
    reach budget, the hip socket and the boot have to be divided by that same scale: a 0.97 body
    budgeted with a 1.0 body's stride takes one frame too many for the step it is asked to take,
    plants late and skates - the reason the whole WARDEN cast failed by 3-6 % of its own stride
    while every one of its clips was internally consistent.

    Pass the numbers as the rig exports them (metres, `leg` = thigh + shin, `hip` = the Hips bone's
    rest height, `ankle` = the Foot bone's rest height, i.e. the sole stack, `hip_x`/`side_x` = the
    hip socket's and the boot's lateral offsets) and this returns what `GaitSpec` wants.
    """
    out = {k: v / scale for k, v in rig.items()}
    out["sole_depth"] = (rig.get("ankle", boot)) / scale
    return out


# Sole corners in foot space (y, z) - shared by all three runners and the WARDENs, because the boot
# is the same construction on every rig. +y points behind the ankle, -y toward the toe; the sole sits
# 0.23 m below the ankle.
SOLE = ((0.075, -0.23), (-0.075, -0.23), (-0.19, -0.23), (0.06, -0.20))
SOLE_HEEL = (0.075, -0.23)
SOLE_BALL = (-0.19, -0.23)
ANKLE_REST = 0.23

def sole_for(depth):
    """The same boot at `depth` metres under the ankle.

    The corners are the shared construction, so the fore-aft positions and the band widths hold; only
    the stack under the ankle changes. A rig whose boot is not 0.23 m deep passes its own number to
    `GaitSpec(sole_depth=...)` and the roll, the pinning and the ankle heights all follow: with the
    shared constant a short boot is planted correctly only flat, and every roll frame skates by
    `(0.23 - depth) * sin(pitch)`."""
    # every corner sits on the same sole plane: the shared set's one shallow corner (0.06, -0.20) is a
    # modelling nicety that the validator does not carry, and on a short boot it makes the solve land
    # 5 mm under the floor at small contact pitches
    return tuple((y, -depth) for (y, _z) in SOLE)

DIRECTIONS = {"F": 0.0, "B": 180.0, "L": 90.0, "R": -90.0,
              "FL": 45.0, "FR": -45.0, "BL": 135.0, "BR": -135.0}

def dir_vector(angle_deg):
    """Unit movement direction in body space. 0 = forward (-Y), 90 = to the model's left (+X)."""
    a = angle_deg * DEG
    return (math.sin(a), -math.cos(a))

def dir_factor(angle_deg):
    """The controller's speed share for this direction (`ThirdPersonCharacter._ground_target`).

    A pure strafe runs at 0.82 of the cap, a backpedal at 0.68, a forward diagonal at full speed
    (the check is `along < -0.4` then `abs(along) < 0.7`, and a 45 deg diagonal has along = 0.707).
    The stride has to follow it or the feet skid by exactly the difference."""
    along = math.cos(angle_deg * DEG)
    if along < -0.4:
        return 0.68
    if abs(along) < 0.7:
        return 0.82
    return 1.0

def lerp(a, b, t):
    return a + (b - a) * t

def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else hi if x > hi else x

def smooth(t):
    t = clamp(t)
    return t * t * (3.0 - 2.0 * t)

def ease_out(t, p=2.0):
    return 1.0 - (1.0 - clamp(t)) ** p

def bell(t, w=0.5):
    """0 at t=0 and t=1, 1 at t=w, smooth either side."""
    if t <= 0.0 or t >= 1.0:
        return 0.0
    if t < w:
        return smooth(t / w)
    return smooth((1.0 - t) / (1.0 - w))

def hermite(u, p0, p1, m0, m1):
    u2 = u * u
    u3 = u2 * u
    return ((2 * u3 - 3 * u2 + 1) * p0 + (u3 - 2 * u2 + u) * m0
            + (-2 * u3 + 3 * u2) * p1 + (u3 - u2) * m1)


# --- the sole ------------------------------------------------------------------


def rotate_corner(y, z, pitch):
    """A sole corner in body space for a foot pitched by `pitch` (positive = toe down)."""
    p = pitch * DEG
    return (y * math.cos(p) - z * math.sin(p), y * math.sin(p) + z * math.cos(p))

def ankle_above(corner, pitch):
    """Ankle offset (dy, dz) that puts `corner` on the ground for a foot pitched by `pitch`."""
    dy, dz = rotate_corner(corner[0], corner[1], pitch)
    return (-dy, -dz)

def ankle_height(pitch, sole=SOLE):
    """Ankle height that keeps the lowest sole corner on z = 0 (the rigs' own helper)."""
    best = 0.0
    for y, z in sole:
        _, dz = rotate_corner(y, z, pitch)
        best = max(best, -dz)
    return best


# --- gait profiles -------------------------------------------------------------

# The reference numbers these come from are in docs/animation-references/locomotion-breakdown.md:
# duty factor 0.62 / 0.46 / 0.36 / 0.27 (walk through sprint, i.e. 19% double support down to no
# double support at all), ground contact 413 / 214 / 168 / 100 ms at the published speeds, pelvis
# rotation 7-11 deg, pelvic list 9-11 deg, shoulder counter-rotation 7-11 deg opposite.
GAITS = {
    "Walk": dict(
        duty=0.60, frames=20, reach=0.42, lift=0.075, contact_pitch=-14.0, toe_pitch=44.0,
        swing_pitch=-9.0, clear_pitch=-12.0, bob=0.021, bob_at="contact", drop=0.075, sway=0.021,
        list=8.0, pelvis_yaw=8.0, counter=0.85, lean=3.0, arm=0.11, elbow=0.0, shoulder=6.0,
        arm_lag=0.0, roll_thigh=0.55),
    "Jog": dict(
        duty=0.45, frames=18, reach=0.42, lift=0.115, contact_pitch=-7.0, toe_pitch=48.0,
        swing_pitch=-4.0, clear_pitch=-8.0, bob=0.030, bob_at="mid", drop=0.085, sway=0.015,
        list=7.0, pelvis_yaw=9.0, counter=0.85, lean=6.5, arm=0.17, elbow=0.09, shoulder=10.0,
        arm_lag=0.008, roll_thigh=0.75),
    "Run": dict(
        duty=0.35, frames=14, reach=0.41, lift=0.175, contact_pitch=-2.0, toe_pitch=50.0,
        swing_pitch=4.0, clear_pitch=2.0, bob=0.042, bob_at="mid", drop=0.105, sway=0.011,
        list=6.0, pelvis_yaw=10.0, counter=0.85, lean=10.0, arm=0.24, elbow=0.18, shoulder=14.0,
        arm_lag=0.012, roll_thigh=0.95),
    "Sprint": dict(
        duty=0.26, frames=11, reach=0.39, lift=0.235, contact_pitch=3.0, toe_pitch=54.0,
        swing_pitch=8.0, clear_pitch=6.0, bob=0.045, bob_at="mid", drop=0.115, sway=0.008,
        list=5.0, pelvis_yaw=11.0, counter=0.85, lean=16.0, arm=0.30, elbow=0.26, shoulder=18.0,
        arm_lag=0.014, roll_thigh=1.0),
    "Crouch": dict(
        duty=0.66, frames=22, reach=0.30, lift=0.050, contact_pitch=0.0, toe_pitch=22.0,
        swing_pitch=-3.0, clear_pitch=-5.0, bob=0.009, bob_at="contact", drop=0.070, sway=0.017,
        list=6.0, pelvis_yaw=6.0, counter=0.80, lean=4.0, arm=0.05, elbow=0.0, shoulder=4.0,
        arm_lag=0.0, roll_thigh=0.45),
}

# Personality: how a body turns the shared gait into its own. These multiply or offset the shared
# profile, so two characters on the same walk still read differently (Cos 0.9 / stride 1.08 is a
# long quiet stride; cadence 1.12 / stride 0.93 is a shorter, heavier, quicker step).
# How far the pelvis drops in a crouch. A tactical crouch puts the hip at about 0.62 of its
# standing height (0.34 m on a 0.96 m hip), which is what a real crouch-walk looks like; anything
# lower becomes a squat-waddle. Each catalogue publishes the head height this produces so the
# capsule in the character definition can be held to it.
# How far the pelvis drops from its standing height in a crouch. The first pass used 0.250 m, which
# put the Head bone at 1.32-1.39 m - a crown near 1.6 m on a 1.88 m runner, i.e. barely a hunch, and
# ~0.45 m taller than the crouch capsule each character ships with. A tactical crouch-creep drops the
# pelvis by half a metre: hips 0.46 m off the floor, thighs near horizontal, chest over the knees.
CROUCH_DROP = 0.500

PERSONALITY = {
    # Sentinel: armoured, long-strided and quiet. He uses the whole reach of his leg, drops onto
    # the foot with a deep absorber bob, and swings a heavy free arm.
    "Sentinel": dict(stride=1.0, drop=1.05, bob=1.10, lean=1.0, arm=1.0, list=1.0,
                     pelvis_yaw=1.0, lift=1.0),
    # Killshot: heavier still. Shorter, wider, more planted steps, a bigger drop per stride, more
    # pelvic list (the hips grind) and less arm swing because the rifle has his hands.
    "Killshot": dict(stride=0.93, drop=1.15, bob=1.25, lean=1.05, arm=0.85, list=1.12,
                     pelvis_yaw=0.92, lift=0.92),
    # The Neuromancer: light, quick and forward-leaning. A short step at a fast cadence, little
    # vertical travel, and a lean that puts his weight ahead of his hips.
    "Neuromancer": dict(stride=1.0, drop=0.90, bob=0.72, lean=1.35, arm=0.80, list=0.85,
                        pelvis_yaw=0.95, lift=1.0, contact_pitch=6.0),
    # The heavy WARDEN body: ponderous, wide, gun-carried (no free arm swing).
    "Warden": dict(stride=0.97, drop=1.05, bob=1.15, lean=1.0, arm=0.0, list=1.05,
                   pelvis_yaw=1.0, lift=1.0),
    "Scout": dict(stride=0.98, drop=0.95, bob=0.95, lean=1.1, arm=0.0, list=0.95,
                  pelvis_yaw=1.05, lift=1.05),
    "Gunner": dict(stride=0.93, drop=1.2, bob=1.3, lean=0.95, arm=0.0, list=1.15,
                   pelvis_yaw=0.9, lift=0.9),
    "Marksman": dict(stride=1.0, drop=1.0, bob=0.9, lean=1.0, arm=0.0, list=0.95,
                     pelvis_yaw=0.95, lift=1.0),
    "Officer": dict(stride=1.0, drop=0.95, bob=1.0, lean=0.9, arm=0.0, list=1.0,
                    pelvis_yaw=1.0, lift=1.0),
}


class GaitSpec:
    """One gait cycle for one character in one direction, matched to a published speed."""

    def __init__(self, base="Walk", direction="F", speed=None, frames=None, duty=None,
                 side_x=0.132, personality=None, scale=None, crouch=False, stride=None,
                 crouch_drop=None, leg=0.73, hip=0.96, ankle=0.23, hip_x=0.132, name="",
                 sole_depth=None, yaw=None):
        self.name = name
        self.scale = scale
        # the boot this character stands on: his own stack under the ankle, not the shared one
        self.sole = sole_for(sole_depth) if sole_depth is not None else SOLE
        self.heel = self.sole[0]
        self.ball = self.sole[2]
        self.heel_to_ball = self.heel[0] - self.ball[0]
        self.depth = -self.ball[1]
        self.base = base
        self.p = dict(GAITS[base])
        if scale:
            for k, v in scale.items():
                if k in self.p:
                    self.p[k] = self.p[k] * v if k not in ("bob_at",) else v
        self.pers = dict(PERSONALITY.get(personality or "Sentinel", {}))
        if "contact_pitch" in self.pers:
            self.p["contact_pitch"] = self.pers["contact_pitch"]
        self.dir = DIRECTIONS[direction]
        self.d_dx, self.d_dy = dir_vector(self.dir)
        self.factor = dir_factor(self.dir)
        self.crouch = crouch or base == "Crouch"
        self.crouch_drop = (crouch_drop if crouch_drop is not None
                            else CROUCH_DROP * self.pers.get("drop", 1.0)) if self.crouch else 0.0
        # A flat-footed plant for anything that is not mostly a forward stride. A strafe or a
        # backpedal does not heel-strike: the boot goes down flat, the ankle stays over the same
        # sole point for the whole stance, and the contact point therefore travels exactly along
        # the line of travel at the body's speed. Rolling a boot sideways pins the contact point
        # along the boot's own fore-aft axis instead, which is 90 degrees away from the travel and
        # shows up as 100-870 mm of slide per step - the defect the last two passes papered over.
        if self.dir != 0.0:
            self.p["contact_pitch"] = 0.0
            self.p["toe_pitch"] = 0.0
        self.speed = speed if speed is not None else 2.0
        self.side_x = side_x
        p = self.p
        duty_v = duty if duty is not None else p["duty"]
        self.duty = duty_v
        # Cycle length: the reach budget first (a foot cannot pass the hip further than the leg
        # allows), then the character's cadence personality, then the caller's override. Everything
        # below is derived so the cycle always matches the speed it is played at.
        self.leg = leg
        self.hip = hip
        self.ankle_rest = ankle
        self.hip_x = hip_x
        self.lift = p["lift"] * self.pers.get("lift", 1.0)
        self.bob = p["bob"] * self.pers.get("bob", 1.0)
        self.drop = p["drop"] * self.pers.get("drop", 1.0)
        self.sway = p["sway"]
        self.list = p["list"] * self.pers.get("list", 1.0)
        # The pelvis turns because the striding leg carries the socket fore-and-aft; there is
        # nothing to drive that turn in a strafe, where the legs travel sideways, so the rotation
        # has to fall away with the forward share of the movement or it just swings the planted
        # boot fore-and-aft under a body that is not moving that way.
        self.pelvis_yaw = (p["pelvis_yaw"] * self.pers.get("pelvis_yaw", 1.0)
                           * abs(math.cos(self.dir * DEG)))
        self.lean = p["lean"] * self.pers.get("lean", 1.0)
        self.arm = p["arm"] * self.pers.get("arm", 1.0)
        self.counter = p["counter"]
        self.bob_at = p["bob_at"]
        self.double_support = max(0.0, 2.0 * self.duty - 1.0)

        # The boot's yaw. It is a property of the body's stance - the WARDENs stand with their toes
        # 6-13 deg out, Sentinel 4 - and it has to be the *same* number the plant is solved with: a
        # foot placed 9 deg off the axis its stance was pinned on swings its contact corner out of
        # the line of travel as the ankle rolls, which reads as 15-35 mm of slide a step on a boot
        # that never actually moved.
        self.yaw = (yaw if yaw is not None else 4.0 + self.dir * 0.06)
        # How much of the boot's own fore-aft axis lies along the line of travel, signed. A backpedal
        # rolls its boot the "wrong" way, so the roll *costs* the ankle reach instead of adding it,
        # and the two feet of a strafe disagree - the budget takes the worse of the two.
        self.ps = {}
        for side in ("L", "R"):
            yw = self.yaw * (1.0 if side == "L" else -1.0) * DEG
            self.ps[side] = math.sin(yw) * self.d_dx - math.cos(yw) * self.d_dy
        self.proj = min(self.ps.values())
        self.roll_proj = self.roll_span() * self.proj
        if frames is None:
            # rounded *down*, so the cycle never asks for a step past the leg's reach, and down to
            # an even count: the two feet are half a cycle apart, so an odd cycle hands one foot
            # one more frame of ground contact than the other and the body reads as limping
            # (the gunner's crouch strafe measured 433 ms on one boot against 333 ms on the other)
            frames = int(max(6, FPS * self.stride_budget()
                             / max(1e-3, self.speed * self.factor * duty_v)))
            frames = max(6, frames - (frames % 2))
        self.frames = frames
        self.T = frames / FPS
        self.stride = (stride if stride is not None
                       else self.speed * self.factor * duty_v * self.T)
        # the roll only lengthens the stance when the movement runs along the boot's own fore-aft
        # axis; a pure strafe rolls sideways and gains nothing
        self.half_stride = 0.5 * (self.stride - self.roll_proj)

    def hips_z_base(self):
        """The pelvis height the bob rides on, i.e. `hips_z` with the bob's own phase term removed."""
        bob_drop = (0.0 if self.crouch else self.drop)
        return (-bob_drop - self.crouch_drop
                - self.bob * math.cos(2.0 * math.pi * 2.0 * (0.0 - self.bob_low_phase())) * -1.0)

    def hips_z_at_contact(self):
        """The pelvis height the contact frame actually has.

        `state()` puts the pelvis `drop + crouch_drop` under its standing height on frame 0 and
        rides the bob on top of that, so the contact height is that figure whatever phase the bob's
        low point sits at. Measuring the reach against the bob's own value instead was up to 23 mm
        short: it read the hip as lower than the frame places it, handed the stride reach the leg
        does not own, and the ankle target then sat outside `leg*0.985` at every contact.
        """
        return -(0.0 if self.crouch else self.drop) - self.crouch_drop

    def roll_span(self):
        """How much longer the stance travel is than the ankle's own travel, because the foot rolls
        from heel to ball."""
        strike = self.heel if self.p["contact_pitch"] <= -5.0 else self.ball
        o0 = (self.heel_to_ball if strike is self.heel else 0.0) + ankle_above(
            strike, self.p["contact_pitch"])[0]
        o1 = ankle_above(self.ball, self.p["toe_pitch"])[0]
        return o0 - o1

    def stride_budget(self):
        """The stance travel the cycle is built around: the ankle's reachable half travel, plus
        what the roll adds at either end along the line of travel."""
        return 0.5 * self.max_step() * 2.0 + self.roll_proj

    def reach_forward(self):
        """The furthest forward of its socket the ankle can go at the contact instant, metres."""
        reach = self.leg * 0.985
        ankle = self.ankle_rest + (ankle_height(self.p["contact_pitch"], self.sole) - self.depth)
        hip_h = self.hip + self.hips_z_at_contact()
        vertical = max(0.05, hip_h - ankle)
        lateral = abs(self.side_x * (1.15 if self.crouch else 1.0) - self.hip_x) + 0.01
        socket = self.hip_x * math.sin(abs(self.p["pelvis_yaw"]) * DEG)
        inside = reach * reach - vertical * vertical - lateral * lateral - socket * socket
        return math.sqrt(inside) if inside > 0.0 else 0.05

    def max_step(self):
        """The longest step this leg can take without the boot leaving the floor.

        The ankle has to sit inside the leg's reach sphere at the contact instant: the pelvis is
        `drop + bob` lower than it stands, the boot's own lateral offset eats into the same sphere,
        and past the limit the IK clamps, the knee locks dead straight and the boot floats
        centimetres above the ground. The first pass of this pass shipped exactly that defect, which
        is why the cadence is derived here instead of picked by eye: the step is the largest the
        body can actually plant, and the frame count follows from the published speed.
        """
        reach = self.leg * 0.985                     # the IK clamps a shade inside the leg
        ankle = self.ankle_rest + (ankle_height(self.p["contact_pitch"], self.sole) - self.depth)
        hip_h = self.hip + self.hips_z_at_contact()
        vertical = max(0.05, hip_h - ankle)
        # the foot tracks under its own hip joint, so the only lateral cost is the small gap
        # between the socket and where the boot sits
        lateral = abs(self.side_x * (1.15 if self.crouch else 1.0) - self.hip_x) + 0.01
        # the pelvis rotation moves each hip socket ~hip_x*sin(yaw) fore-and-aft, so at the contact
        # instant one leg has that much less of its reach to spend
        socket = self.hip_x * math.sin(abs(self.p["pelvis_yaw"]) * DEG)
        inside = reach * reach - vertical * vertical - lateral * lateral - socket * socket
        forward = math.sqrt(inside) if inside > 0.0 else 0.05
        # `reach` in the profile is the comfort ceiling for the half-stride: a walk can use most of
        # the leg, a crouch shuffle cannot, because the knee has to stay behind the toes
        step = 2.0 * forward * 0.98 * self.pers.get("stride", 1.0)
        return max(0.18, min(step, 2.0 * self.p["reach"]))

    # -- derived timing -------------------------------------------------------

    @property
    def stance_time(self):
        return self.duty * self.T

    @property
    def contact_time(self):
        """Ground contact of one foot, seconds - the number the audio and dust effects key off."""
        return self.stance_time

    @property
    def cadence_hz(self):
        return 1.0 / self.T

    @property
    def implied_speed(self):
        """What speed this cycle actually implies - must equal `speed` or the feet skid."""
        return self.stride / (self.duty * self.T)

    def bob_low_phase(self):
        return 0.0 if self.bob_at == "contact" else 0.5 * self.duty

    def contacts(self):
        """[(frame, side)] of every heel strike in the cycle, for footstep events."""
        out = []
        for side, off in (("L", 0.0), ("R", 0.5)):
            f = int(round((off % 1.0) * self.frames)) % self.frames
            out.append((f, side))
        return sorted(out)


def crouch_stance(drop=CROUCH_DROP, lean=26.0, side_x=0.165, lead=0.175, trail=0.135):
    """The static crouch every catalogue starts from: hips down and back, chest over the knees,
    feet staggered one ahead of the other with the weight on the balls, head up to keep the sight
    line. Returns the shared quantities; a catalogue adds its own hands and kit."""
    return dict(
        hips_x=0.0, hips_y=0.055, hips_z=-drop, hips_pitch=8.0, hips_roll=0.0, hips_yaw=0.0,
        spine_pitch=lean * 0.62, spine_roll=0.0, spine_yaw=0.0,
        chest_pitch=lean * 0.30, chest_roll=0.0, chest_yaw=0.0,
        neck_pitch=-lean * 0.74, neck_yaw=0.0,
        head_pitch=-lean * 0.28, head_yaw=0.0,
        lfoot=(side_x, -lead, -2.0, 10.0), rfoot=(-side_x * 0.94, trail, 12.0, -12.0),
        shoulder_l=1.0, shoulder_r=-1.0)


class Foot:
    """One foot for one frame: ankle position in body space plus the pose that produced it."""

    __slots__ = ("x", "y", "z", "pitch", "yaw", "toe", "planted", "phase", "contact_y")

    def __init__(self, x, y, z, pitch, yaw, toe, planted, phase, contact_y):
        self.x, self.y, self.z = x, y, z
        self.pitch, self.yaw, self.toe = pitch, yaw, toe
        self.planted = planted
        self.phase = phase
        self.contact_y = contact_y

    def __repr__(self):
        return "Foot(%.3f, %.3f, %.3f, p=%.1f%s)" % (self.x, self.y, self.z, self.pitch,
                                                     "" if self.planted else " swing")


class Sample:
    """Every quantity a gait contributes to a body state, in body space."""

    __slots__ = ("foot", "hips_x", "hips_y", "hips_z", "hips_pitch", "hips_roll", "hips_yaw",
                 "spine_pitch", "spine_roll", "spine_yaw", "chest_pitch", "chest_roll",
                 "chest_yaw", "neck_pitch", "neck_yaw", "head_pitch", "head_yaw",
                 "shoulder_l", "shoulder_r", "arm_l", "arm_r", "elbow_l", "elbow_r",
                 "weapon_dy", "weapon_dz", "weapon_pitch", "contact_l", "contact_r",
                 "step_index", "forward")

    def __init__(self):
        self.foot = {}
        self.forward = 1.0


class Track:
    """Samples a GaitSpec over its cycle."""

    def __init__(self, spec):
        self.g = spec
        self._offsets = self._stance_offsets()

    # -- feet ---------------------------------------------------------------

    def foot_phase(self, t, side):
        return (t + (0.5 if side == "R" else 0.0)) % 1.0

    def _stance_offsets(self):
        """How far the ankle sits behind the ball on each grounding corner, at the two ends of the
        stance. The foot rolls, so between the heel at contact and the ball at toe-off the ankle
        shifts ~27 cm relative to the contact point; that shift is what makes the stance travel
        longer than the ankle's own travel and it has to be accounted for or the boot floats."""
        g = self.g
        strike = g.heel if g.p["contact_pitch"] <= -5.0 else g.ball
        o0 = (g.heel_to_ball if strike is g.heel else 0.0) + ankle_above(
            strike, g.p["contact_pitch"])[0]
        o1 = ankle_above(g.ball, g.p["toe_pitch"])[0]
        return strike, o0, o1

    def pelvis_offset(self, t):
        """Where the pelvis sits, fore-and-aft and side-to-side, in body space.

        A walk shifts the weight *laterally* over the stance foot - that is the whole of the sway,
        and it peaks a quarter cycle after the contact. It does not oscillate fore-and-aft: the
        centre of mass glides along the line of travel at one steady speed, which is why the chest
        can be read as travelling smoothly while the feet stop dead. The earlier pass also swung the
        pelvis along the travel direction, which the feet could not compensate for in the FK chain
        and which showed up as 20-35 mm of slide per step even in a straight walk.
        """
        g = self.g
        shift_at = 0.5 * g.duty
        return (g.sway * math.cos(2.0 * math.pi * (t - shift_at)), g.d_dy * 0.02)

    def stance(self, u, side):
        """Where the foot target sits at stance progress `u` in [0, 1].

        One closed form used by both halves of the cycle: the stance reads it directly, and the
        swing interpolates between its two ends, so the boot can never jump on the toe-off frame.
        The earlier pass placed the stance from the stride and the swing from the leg's reach, which
        disagree by 78 mm at a walk and 630 mm at a crouch - a full-step teleport on every stride.
        """
        g = self.g
        strike = self._offsets[0]
        half_c = 0.5 * g.stride
        d0 = self._offsets[1]
        yaw = g.yaw * (1.0 if side == "L" else -1.0)
        fwd = (math.sin(yaw * DEG), -math.cos(yaw * DEG))
        ps = fwd[0] * g.d_dx + fwd[1] * g.d_dy      # the boot's own axis against the travel
        flat = ankle_above(g.ball, 0.0)[0]
        # The pivot ramp travels exactly the stance travel `stride` (that is what makes the contact
        # point move at the speed the body does); the shift centres the ankle inside the leg's
        # reach at both ends of the stance.
        shift = g.reach_forward() - half_c - ps * (flat - d0)
        r = half_c * (1.0 - 2.0 * u) + shift
        p = g.p["contact_pitch"]
        ds = 1.0 - g.double_support if g.double_support else 1.0
        if u < 0.14 * ds:
            pitch = lerp(p, 0.0, smooth(u / (0.14 * ds)))
            corner = strike
        elif u < 0.62:
            pitch = 0.0
            corner = g.ball
        else:
            pitch = lerp(0.0, g.p["toe_pitch"], smooth((u - 0.62) / 0.38) ** 1.25)
            corner = g.ball
        dy, dz = ankle_above(corner, pitch)
        # The whole sole has to clear the floor, not just the corner the roll pivots about: a
        # shallow contact (a run strikes at -2 deg, where the heel hangs 9 mm under the ball) leaves
        # the boot 9 mm in the ground for a frame if only the pivot corner is kept on it.
        dz = max(dz, ankle_height(pitch, g.sole))
        back = (g.heel_to_ball if corner is g.heel else 0.0)
        # A foot that stands with its toes turned out is rolled about an axis that is not the line
        # of travel, so the part of the boot that is touching the floor swings across that line as
        # the ankle pitches - 7 mm a step on the WARDENs' 13 deg stance, on a boot that never
        # moved. The roll is compensated here against the *same* corner's contact pose, so each
        # phase of the roll starts exactly where it did and only the drift inside it is taken out.
        # (The toe-off is not compensated: the weight is already leaving that corner.)
        ax = g.d_dx * r + fwd[0] * (flat - back - dy)
        ay = g.d_dy * r + fwd[1] * (flat - back - dy)
        return ax, ay, dz, pitch, corner, u

    def foot(self, t, side):
        g = self.g
        phi = self.foot_phase(t, side)
        base_x = g.side_x * (1.0 if side == "L" else -1.0) * (1.15 if g.crouch else 1.0)
        yaw = g.yaw * (1.0 if side == "L" else -1.0)
        if phi < g.duty:
            ax, ay, dz, pitch, corner, u = self.stance(phi / g.duty, side)
            return Foot(base_x + ax, ay, dz, pitch, yaw, max(0.0, (pitch - 20.0) * 0.55), True,
                        u, g.d_dx * ax + g.d_dy * ay)
        # swing: a Hermite from the toe-off placement to the placement the next stance starts on,
        # so the ends meet exactly. Its tangents are still the fixed pair, which leaves the arrival
        # velocity short of the ground's and shows as one frame of extra acceleration, not as a pop.
        a1 = self.stance(1.0, side)
        a0 = self.stance(0.0, side)
        u = (phi - g.duty) / (1.0 - g.duty)
        h = hermite(u, 0.0, 1.0, -0.42, -0.40)
        ax = a1[0] + (a0[0] - a1[0]) * h
        ay = a1[1] + (a0[1] - a1[1]) * h
        # the toe peels off the floor as the swing starts (a steeper ramp near u=0), otherwise the
        # foot is still touching the ground while it is already travelling forward - the classic
        # toe-drag that reads as a skid at 30 fps
        lift = g.lift * math.sin(math.pi * min(1.0, u * 1.06)) ** 0.72
        if u < 0.22:
            pitch = lerp(g.p["toe_pitch"], g.p["swing_pitch"], smooth(u / 0.22))
        elif u < 0.62:
            pitch = lerp(g.p["swing_pitch"], g.p["clear_pitch"], smooth((u - 0.22) / 0.40))
        else:
            pitch = lerp(g.p["clear_pitch"], g.p["contact_pitch"], smooth((u - 0.62) / 0.38))
        return Foot(base_x + ax, ay, ankle_height(pitch, g.sole) + lift, pitch, yaw, 0.0, False,
                    1.0 + u,
                    g.d_dx * ax + g.d_dy * ay)

    # -- everything else ------------------------------------------------------

    def sample(self, t):
        g = self.g
        st = Sample()
        st.foot["L"] = self.foot(t, "L")
        st.foot["R"] = self.foot(t, "R")
        st.forward = 1.0 if abs(g.dir) < 90.0 else (-1.0 if abs(g.dir) > 90.0 else 0.0)

        w = 2.0 * math.pi * t
        c = math.cos(w)
        s2 = math.sin(w)
        # pelvic lateral shift: the body passes over the stance foot, peaking at that foot's
        # mid-stance. Left mid-stance is a quarter cycle after the left contact.
        px, py = self.pelvis_offset(t)
        st.hips_x = px
        st.hips_y = py
        st.hips_z = g.hips_z_base() + g.bob * math.cos(
            2.0 * math.pi * 2.0 * (t - g.bob_low_phase())) * -1.0
        st.hips_pitch = g.lean * 0.22 + (2.0 if g.crouch else 0.0)
        # pelvic list: the hip on the swing side drops. Left swing starts at the left toe-off.
        st.hips_roll = g.list * math.cos(2.0 * math.pi * (t - 0.5 * g.duty - 0.25))
        # pelvic rotation leads: the pelvis turns with the forward leg, peaking at its contact
        st.hips_yaw = -g.pelvis_yaw * c + (g.dir * 0.02 if abs(g.dir) < 100.0 else 0.0)
        # the thorax answers the pelvis, a frame or two late, so the head and weapon stay on line
        lag = 0.012
        cc = math.cos(2.0 * math.pi * (t - lag))
        st.spine_yaw = g.pelvis_yaw * g.counter * 0.62 * cc + (g.dir * 0.05 if abs(g.dir) < 100.0 else 0.0)
        st.chest_yaw = g.pelvis_yaw * g.counter * 0.33 * cc
        st.spine_pitch = g.lean * 0.66 + (16.0 if g.crouch else 0.0)
        st.chest_pitch = g.lean * 0.22 + (4.0 if g.crouch else 0.0)
        st.spine_roll = -g.list * 0.32 * math.cos(2.0 * math.pi * (t - 0.5 * g.duty - 0.25))
        st.chest_roll = -g.list * 0.16 * math.cos(2.0 * math.pi * (t - 0.5 * g.duty - 0.25))
        st.neck_pitch = -g.lean * 0.58 - (16.0 if g.crouch else 0.0)
        st.neck_yaw = -st.spine_yaw * 0.35
        st.head_pitch = -g.lean * 0.22 + (2.0 if g.crouch else 0.0)
        # the head holds its line: it cancels whatever the pelvis and thorax did
        st.head_yaw = -(st.hips_yaw + st.spine_yaw + st.chest_yaw) * 0.72 + g.dir * 0.18

        ac = math.cos(2.0 * math.pi * (t - g.p["arm_lag"]))
        st.arm_l = ac * g.arm
        st.arm_r = -ac * g.arm
        if g.dir:
            st.arm_l *= 1.0 - 0.45 * abs(math.sin(g.dir * DEG))
            st.arm_r *= 1.0 - 0.45 * abs(math.sin(g.dir * DEG))
        st.elbow_l = g.p["elbow"]
        st.elbow_r = g.p["elbow"]
        st.shoulder_l = g.p["shoulder"] * 0.42 * ac
        st.shoulder_r = -g.p["shoulder"] * 0.42 * ac
        # the weapon pump: the gun lags the chest by two frames, so it rises after the body does
        wp = math.cos(2.0 * math.pi * (t - g.bob_low_phase() - 0.05))
        st.weapon_dy = -g.arm * 0.10 * ac
        st.weapon_dz = g.bob * 0.55 * wp + (0.004 if g.base in ("Run", "Sprint") else 0.0)
        st.weapon_pitch = -g.lean * 0.10 + 1.2 * wp
        return st
