"""The Neuromancer animation catalogue: every clip, its timing and its body keys.

Same shape as `sentinel_anim_catalogue.py` — the catalogue is the single source of truth, a Blender
build turns it into Actions and an animation `.glb`, and a Godot build turns that into an
`AnimationLibrary` plus the `AnimationTree` state machine. The cloak, cyber sifht, deck and tablet
all exist in `game/scripts/hacking/`, so the clips below are the poses those systems actually enter.

He has no gun, so his hands live on his kit: the deck cradle on the left forearm, the hip scabbard
for the dagger, the tablet in the off hand. His gait is lighter and quieter than Killshot's —
shorter strides, toe-first contacts, a low bob and less arm swing — and his weight sits forward,
over the toes rather than over the heels.

Distances are metres, angles degrees, armature space (+Z up, facing -Y, left +X).

Naming: `Neuromancer_<Group>_<Name>[_<Variant>][_<Direction>]`, see docs/animation-pipeline.md.
"""

import math

import numpy as np

import locomotion_standard as L

from neuromancer_anim_rig import (
    DEG,
    FPS,
    Body,
    Foot,
    Hand,
    clamp,
    dagger_hand,
    sheath_hand,
    tablet_hand,
    ease,
    ease_out,
    lerp,
    norm,
    smooth,
    vlerp,
)

# --- ground contact -----------------------------------------------------------
# Sole corners relative to the ankle (the ankle sits 0.23 m up in the rest pose, the boot drops
# 2 cm below it). Same skeleton and boot family as Sentinel, so the same table works.
SOLE = np.array([[0.075, -0.23], [-0.075, -0.23], [-0.19, -0.23], [0.06, -0.20]])


def ankle_height(pitch, footprint_y=0.0):
    """Ankle height that keeps the lowest sole corner on z = 0 for a foot pitched by `pitch`."""
    p = pitch * DEG
    best = 0.0
    for y, z in SOLE:
        zz = y * math.sin(p) + z * math.cos(p)
        best = max(best, -zz)
    return best


# --- pose states --------------------------------------------------------------


def S(**kw):
    """A full body state; unset fields fall back to the neutral stand."""
    st = {
        "hips_x": 0.0,
        "hips_y": 0.0,
        "hips_z": 0.0,
        "hips_pitch": 0.0,
        "hips_roll": 0.0,
        "hips_yaw": 0.0,
        "spine_pitch": 0.0,
        "spine_roll": 0.0,
        "spine_yaw": 0.0,
        "chest_pitch": 0.0,
        "chest_roll": 0.0,
        "chest_yaw": 0.0,
        "neck_pitch": 0.0,
        "neck_yaw": 0.0,
        "neck_roll": 0.0,
        "head_pitch": 0.0,
        "head_yaw": 0.0,
        "head_roll": 0.0,
        "shoulder_l": 0.0,
        "shoulder_r": 0.0,
        # feet: x, y, z(ankle height), pitch, yaw, toe
        "flx": 0.132, "fly": 0.0, "flz": 0.23, "flp": 0.0, "flyaw": 4.0, "flt": 0.0,
        "frx": -0.132, "fry": 0.0, "frz": 0.23, "frp": 0.0, "fryaw": 4.0, "frt": 0.0,
        # hands: position, finger dir, palm normal, grip, thumb
        "hlx": 0.245, "hly": 0.01, "hlz": 0.98,
        "hlfx": 0.1, "hlfy": 0.25, "hlfz": -1.0,
        "hlpx": -1.0, "hlpy": 0.0, "hlpz": 0.0,
        "hlg": 0.3, "hlt": 0.3,
        "hrx": -0.245, "hry": 0.01, "hrz": 0.98,
        "hrfx": -0.1, "hrfy": 0.25, "hrfz": -1.0,
        "hrpx": 1.0, "hrpy": 0.0, "hrpz": 0.0,
        "hrg": 0.3, "hrt": 0.3,
        # devices: deck dock -> station, grip engagement, tapping hand; tablet holster -> hand
        "deck_pos": 0.0, "deck_hl": 0.0, "deck_hr": 0.0, "deck_tap": 0.0,
        "deck_tap_dx": 0.0, "deck_tap_dy": 0.0,
        "tab_blend": 0.0,
        "shimmer": 0.0,
    }
    st.update(kw)
    return st


def mix(a, b, t):
    out = {}
    for k in a:
        out[k] = a[k] + (b[k] - a[k]) * t
    return out


EASES = {
    "linear": lambda t: t,
    "smooth": smooth,
    "in": lambda t: ease(t, 2.2),
    "out": lambda t: ease_out(t, 2.2),
    "snap": lambda t: ease_out(t, 3.4),
    "hold": lambda t: 0.0,
}


def eval_keys(keys, t):
    """keys: [(t0, state, ease_into_this_key), ...] sorted by t."""
    if t <= keys[0][0]:
        return keys[0][1]
    for i in range(1, len(keys)):
        t1, s1 = keys[i][0], keys[i][1]
        if t <= t1:
            t0, s0 = keys[i - 1][0], keys[i - 1][1]
            f = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
            return mix(s0, s1, EASES[keys[i][2]](f))
    return keys[-1][1]


def state_to_body(st):
    b = Body()
    b.hips_off = np.array([st["hips_x"], st["hips_y"], st["hips_z"]])
    b.hips = [st["hips_pitch"], st["hips_roll"], st["hips_yaw"]]
    b.spine = [st["spine_pitch"], st["spine_roll"], st["spine_yaw"]]
    b.chest_extra = [st["chest_pitch"], st["chest_roll"], st["chest_yaw"]]
    b.neck = [st["neck_pitch"], st["neck_roll"], st["neck_yaw"]]
    b.head = [st["head_pitch"], st["head_roll"], st["head_yaw"]]
    b.shoulders = [st["shoulder_l"], st["shoulder_r"]]
    for side, pre in (("L", "fl"), ("R", "fr")):
        f = Foot(side)
        f.pos = np.array([st[pre + "x"], st[pre + "y"], st[pre + "z"]])
        f.pitch = st[pre + "p"]
        f.yaw = st[pre + "yaw"]
        f.toe = st[pre + "t"]
        b.foot[side] = f
    for side, pre in (("L", "hl"), ("R", "hr")):
        h = Hand(side, (st[pre + "x"], st[pre + "y"], st[pre + "z"]))
        h.fingers = np.array([st[pre + "fx"], st[pre + "fy"], st[pre + "fz"]])
        h.palm = np.array([st[pre + "px"], st[pre + "py"], st[pre + "pz"]])
        h.grip = st[pre + "g"]
        h.thumb = st[pre + "t"]
        b.hand[side] = h
    b.deck_pos = st["deck_pos"]
    b.deck_hl = st["deck_hl"]
    b.deck_hr = st["deck_hr"]
    b.deck_tap = st["deck_tap"]
    b.deck_tap_dx = st["deck_tap_dx"]
    b.deck_tap_dy = st["deck_tap_dy"]
    b.tablet_blend = st["tab_blend"]
    b.shimmer = st["shimmer"]
    return b


def set_feet(st, side, x, y, pitch=0.0, lift=0.0, yaw=None, toe=0.0):
    pre = "fl" if side == "L" else "fr"
    st[pre + "x"] = x
    st[pre + "y"] = y
    st[pre + "z"] = ankle_height(pitch) + lift
    st[pre + "p"] = pitch
    if yaw is not None:
        st[pre + "yaw"] = yaw
    st[pre + "t"] = toe


def hold_foot(st, src, side, lift=0.0, yaw=0.0):
    """Keep one foot exactly where `src` has it, optionally lifted and turned about its own ankle.

    A turn in place pivots on a planted foot: a foot that changes its yaw or its pitch while it is
    carrying weight drags its sole across the floor, which is 640 mm of slide on a crouched turn."""
    pre = "fl" if side == "L" else "fr"
    for k in ("x", "y", "z", "p", "yaw", "t"):
        st[pre + k] = src[pre + k]
    st[pre + "z"] = src[pre + "z"] + lift
    st[pre + "yaw"] = src[pre + "yaw"] + yaw
    return st


def set_hand(st, side, pos, fingers, palm, grip=0.3, thumb=0.3):
    pre = "hl" if side == "L" else "hr"
    st[pre + "x"], st[pre + "y"], st[pre + "z"] = pos
    st[pre + "fx"], st[pre + "fy"], st[pre + "fz"] = fingers
    st[pre + "px"], st[pre + "py"], st[pre + "pz"] = palm
    st[pre + "g"] = grip
    st[pre + "t"] = thumb


def with_(st, **kw):
    out = dict(st)
    out.update(kw)
    return out


def dir_vector(angle_deg):
    """0 = forward (-Y), 90 = left (+X)."""
    a = angle_deg * DEG
    return np.array([math.sin(a), -math.cos(a), 0.0])


class Clip:
    """One animation. `fn(t)` returns a body state; `keys` is the alternative declarative form."""

    def __init__(self, name, frames, loop=False, tag="", fn=None, keys=None, events=()):
        self.name = name
        self.frames = frames
        self.loop = loop
        self.tag = tag
        self.fn = fn
        self.keys = keys
        self.events = list(events)

    def state(self, t):
        if self.fn is not None:
            return self.fn(t)
        return eval_keys(self.keys, t)

    def frame_events(self):
        return list(self.events)


def keys_clip(name, frames, keys, loop=False, tag="", events=()):
    keys = [(t, s, e) for (t, s, e, *rest) in
            [(k[0], k[1], k[2] if len(k) > 2 else "smooth") for k in keys]]
    return Clip(name, frames, loop=loop, tag=tag, keys=keys, events=events)


# --- shared poses -------------------------------------------------------------


def stand():
    """Weight forward, deck holstered on the left forearm, right hand loose by the hip."""
    st = S(hips_z=-0.024, hips_pitch=2.5, hips_y=0.004, spine_pitch=3.4, hips_yaw=3.0,
           spine_yaw=-2.0, chest_yaw=-1.5, neck_pitch=-2.5, head_pitch=1.0)
    set_feet(st, "L", 0.140, -0.038, yaw=9.0)
    set_feet(st, "R", -0.142, 0.030, yaw=-8.0)
    set_hand(st, "L", (0.254, -0.080, 1.052), (0.30, -0.58, -1.0), (-1.0, 0.0, 0.18),
             grip=0.34, thumb=0.3)
    set_hand(st, "R", (-0.262, 0.008, 1.006), (-0.16, 0.22, -1.0), (1.0, 0.0, 0.12),
             grip=0.28, thumb=0.25)
    return st


def deck_stance():
    """Deck at the chest station, left hand steady on its bar, right hand on the keys."""
    st = S(hips_z=-0.070, hips_pitch=5.0, spine_pitch=9.0, chest_pitch=2.0, neck_pitch=-9.0,
           head_pitch=-6.0, hips_yaw=2.0, shoulder_l=3.0, shoulder_r=-2.0,
           deck_pos=1.0, deck_hl=1.0, deck_hr=1.0, deck_tap=1.0)
    set_feet(st, "L", 0.150, -0.030, yaw=10.0)
    set_feet(st, "R", -0.150, 0.045, yaw=-9.0)
    return st


def sight_stance():
    """Scanning stance: left hand on the deck dock, right hand open and ready to cast."""
    st = S(hips_z=-0.062, hips_pitch=3.0, hips_yaw=-8.0, spine_pitch=7.0, spine_yaw=7.0,
           chest_yaw=5.0, neck_pitch=-8.0, head_pitch=-2.0, shoulder_r=-6.0)
    set_feet(st, "L", 0.165, -0.085, yaw=17.0)
    set_feet(st, "R", -0.150, 0.075, yaw=-13.0)
    set_hand(st, "L", (0.145, -0.215, 1.185), (0.55, -0.55, -0.62), (-1.0, 0.0, 0.25),
             grip=0.75, thumb=0.5)
    set_hand(st, "R", (-0.215, -0.235, 1.245), (-0.30, -0.85, -0.30), (1.0, 0.1, 0.2),
             grip=0.12, thumb=0.15)
    return st


def cloak_stance():
    """A low, quiet gait base: knees bent, arms tucked, head level."""
    st = S(hips_z=-0.150, hips_pitch=8.0, spine_pitch=17.0, chest_pitch=3.0, neck_pitch=-15.0,
           head_pitch=-4.0, hips_yaw=4.0, spine_yaw=-3.0)
    set_feet(st, "L", 0.148, -0.055, yaw=7.0)
    set_feet(st, "R", -0.148, 0.050, yaw=-6.0)
    set_hand(st, "L", (0.215, -0.170, 0.985), (0.45, -0.60, -0.65), (-1.0, 0.0, 0.15),
             grip=0.5, thumb=0.4)
    set_hand(st, "R", (-0.222, -0.140, 0.945), (-0.45, -0.55, -0.70), (1.0, 0.0, 0.15),
             grip=0.5, thumb=0.4)
    return st


def dagger_guard():
    """Blade drawn: right hand at the hip, tip forward and low, left hand open for balance."""
    st = S(hips_z=-0.048, hips_pitch=4.0, hips_yaw=-11.0, spine_pitch=8.0, spine_yaw=10.0,
           chest_yaw=6.0, neck_pitch=-7.0, head_pitch=-1.0, shoulder_r=-4.0)
    set_feet(st, "L", 0.168, -0.090, yaw=19.0)
    set_feet(st, "R", -0.150, 0.060, yaw=-14.0)
    set_hand(st, "L", (0.170, -0.245, 1.230), (0.60, -0.78, -0.20), (-1.0, 0.05, 0.25),
             grip=0.30, thumb=0.3)
    dagger_hand(st, (-0.170, -0.300, 1.075), (-0.30, -1.0, -0.10), (0.0, 0.37, -0.93))
    return st


def crouch_base():
    st = S(hips_z=-0.330, hips_pitch=8.0, spine_pitch=22.0, chest_pitch=4.0, neck_pitch=-18.0,
           head_pitch=-6.0)
    set_feet(st, "L", 0.176, 0.020, yaw=10.0)
    set_feet(st, "R", -0.176, -0.020, yaw=-10.0)
    set_hand(st, "L", (0.238, -0.190, 0.795), (0.25, -0.72, -0.85), (-1.0, 0.0, 0.12),
             grip=0.42, thumb=0.32)
    set_hand(st, "R", (-0.238, -0.215, 0.775), (-0.25, -0.70, -0.90), (1.0, 0.0, 0.12),
             grip=0.42, thumb=0.32)
    return st


# --- locomotion ---------------------------------------------------------------
#
# The shared locomotion standard, dressed in his body. Measured off his own rest skeleton
# (neuromancer.glb: Hips, LeftUpperLeg, LeftFoot), so the cadence of every cycle is derived from
# what his leg can actually reach at the speed the controller plays it at.
# his caps come off `game/characters/neuromancer.tres` and his gait shares off the blend points in
# his animation tree, the same reads the controller does - not a second copy to drift from
SPEEDS = L.game_speeds("game/characters/neuromancer.tres",
                       "game/scenes/characters/neuromancer_animation_tree.tres")
RIG = dict(hip=0.960, ankle=0.230, leg=0.730, hip_x=0.132)
BOOT_X = 0.156

DIRECTIONS = L.DIRECTIONS


class Locomotion:
    """His gait: toe-first contacts, hands on his kit, weight already going forward."""

    def __init__(self, style="Walk", direction="F", crouch=False, hands="kit", frames=None,
                 speed=None, duty=None):
        self.style = style
        self.crouch = crouch
        self.hands = hands
        self.dir = DIRECTIONS[direction]
        self.d = np.array([*L.dir_vector(self.dir), 0.0])
        self.g = L.GaitSpec(
            base="Crouch" if crouch else style, direction=direction,
            speed=speed if speed is not None else SPEEDS["Crouch" if crouch else style],
            frames=frames, duty=duty, side_x=BOOT_X, personality="Neuromancer",
            name="Neuromancer_%s_%s" % (style, direction), **RIG)
        self.track = L.Track(self.g)
        self.frames = self.g.frames
        self.p = dict(L.GAITS[self.g.base])
        self.p.update(frames=self.g.frames, speed=self.g.speed, duty=self.g.duty,
                      lift=self.g.lift, arm=self.g.arm, bob=self.g.bob, lean=self.g.lean,
                      stride=self.g.stride)
        self.s = self.g.stride
        self.crouch_drop = self.g.crouch_drop

    def cycle_time(self):
        return self.g.T

    def contacts(self):
        return self.g.contacts()

    def state(self, t):
        g = self.g
        smp = self.track.sample(t)
        st = S(
            hips_x=smp.hips_x, hips_y=smp.hips_y, hips_z=smp.hips_z,
            hips_pitch=smp.hips_pitch, hips_roll=smp.hips_roll, hips_yaw=smp.hips_yaw,
            spine_pitch=smp.spine_pitch, spine_roll=smp.spine_roll, spine_yaw=smp.spine_yaw,
            chest_pitch=smp.chest_pitch, chest_roll=smp.chest_roll, chest_yaw=smp.chest_yaw,
            neck_pitch=smp.neck_pitch, neck_yaw=smp.neck_yaw,
            head_pitch=smp.head_pitch, head_yaw=smp.head_yaw,
            shoulder_l=smp.shoulder_l, shoulder_r=smp.shoulder_r,
        )
        for side in ("L", "R"):
            f = smp.foot[side]
            set_feet(st, side, f.x, f.y, pitch=f.pitch, lift=f.z - ankle_height(f.pitch),
                     yaw=f.yaw, toe=f.toe)
        arm = g.arm
        elbow = g.p["elbow"]
        for side, swing in (("L", smp.arm_l), ("R", smp.arm_r)):
            wrist = np.array([
                (0.238 if side == "L" else -0.240) + self.d[0] * 0.04,
                swing + 0.02 - 0.03,
                0.995 + elbow - 0.03,
            ])
            fingers = np.array([0.15 if side == "L" else -0.15, 0.35 + swing * 0.2, -1.0])
            palm = np.array([-1.0 if side == "L" else 1.0, 0.0, 0.1])
            if self.hands == "tablet" and side == "L":
                # the slab is carried in the off hand, close in, screen tilted up to him
                wrist = np.array([0.150, -0.230, 1.145 + 0.010 * math.cos(4.0 * math.pi * t)])
                fingers = np.array([0.55, -0.62, -0.55])
                palm = np.array([-0.55, 0.55, 0.62])
                set_hand(st, "L", wrist, fingers, palm, grip=0.62, thumb=0.4)
                st["shoulder_l"] = 2.0 + 1.2 * math.cos(2.0 * math.pi * t)
                continue
            if self.hands == "dagger" and side == "R":
                # the blade is live: low guard, tip forward, swinging only a little
                dagger_hand(st, (-0.235, -0.230 + swing * 0.35, 1.020 + 0.012 * math.cos(
                    4.0 * math.pi * t)), (-0.22, -1.0, -0.12 + swing * 0.10), (0.0, 0.36, -0.93))
                st["shoulder_r"] = -1.2 * math.cos(2.0 * math.pi * t)
                continue
            if self.crouch:
                wrist[2] -= 0.26
                wrist[1] -= 0.08
            if self.hands == "kit" and side == "L":
                # left hand rides near the forearm cradle, so the deck stays part of his silhouette
                wrist[0] -= 0.020
                wrist[1] -= 0.045
                wrist[2] += 0.030
            set_hand(st, side, wrist, fingers, palm,
                     grip=0.30 + 0.22 * max(0.0, swing / max(1e-3, arm) * 0.11), thumb=0.26)
        return st


# --- locomotion clips ---------------------------------------------------------


def locomotion_clips():
    out = []
    for style in ("Walk", "Jog", "Run", "Sprint"):
        for d in ("F", "B", "L", "R", "FL", "FR", "BL", "BR"):
            loc = Locomotion(style, d)
            frames = loc.p["frames"]
            events = [(0, "footstep"), (frames // 2, "footstep")] if d in ("F", "B") else []
            out.append(Clip("Neuromancer_%s_%s" % (style, d), frames, loop=True,
                            tag="locomotion", fn=loc.state, events=events))
    base = stand()

    def idle(t):
        """Idle with the deck holstered, plus the screen check: forearm up, right hand tap."""
        st = dict(base)
        w = math.sin(2.0 * math.pi * t)
        breathe = math.sin(2.0 * math.pi * t * 2.0)
        w_slow = math.sin(2.0 * math.pi * t + 1.7)
        st["hips_x"] += 0.014 * w
        st["hips_z"] += -0.003 + 0.005 * breathe
        st["hips_roll"] += -1.2 * w
        st["spine_roll"] += 0.8 * w
        st["spine_pitch"] += 1.0 * breathe
        st["head_yaw"] += 4.5 * w_slow
        st["head_pitch"] += 0.7 * breathe
        st["hlx"] += 0.010 * w
        st["hly"] += 0.008 * w_slow
        st["hlz"] += 0.005 * breathe
        st["hrx"] += 0.008 * w
        st["hrz"] += 0.004 * breathe
        st["flz"] = ankle_height(0.0) - min(0.0, 0.005 * w)
        st["frz"] = ankle_height(0.0) - min(0.0, -0.005 * w)
        # screen check: he brings the docked deck up and taps it with the right index finger
        g = _window(t, 0.34, 0.70)
        if g > 0.0:
            check = with_(dict(st), hips_yaw=6.0, spine_yaw=-4.0, chest_yaw=-5.0,
                          neck_pitch=-13.0, head_pitch=-11.0, head_yaw=-9.0, spine_pitch=5.0)
            set_feet(check, "L", 0.140, -0.038, yaw=9.0)
            set_feet(check, "R", -0.142, 0.030, yaw=-8.0)
            set_hand(check, "L", (0.150, -0.250, 1.185), (0.62, -0.70, -0.30),
                     (-1.0, 0.0, 0.25), grip=0.42, thumb=0.3)
            tap = math.sin(2.0 * math.pi * clamp((g - 0.25) / 0.5) * 3.0)
            set_hand(check, "R", (0.005, -0.300 + 0.004 * tap, 1.245 - 0.012 * abs(tap)),
                     (0.25, -0.72, -0.62), (0.15, 0.80, 0.55),
                     grip=0.12 + 0.5 * max(0.0, tap), thumb=0.3)
            st = mix(st, check, g)
        return st

    out.append(Clip("Neuromancer_Idle", 132, loop=True, tag="locomotion", fn=idle,
                    events=[(0, "settle")]))
    return out


def _window(t, lo, hi):
    """A 0 -> 1 -> 0 envelope across the [lo, hi] slice of a loop, smooth at both ends."""
    if t <= lo or t >= hi:
        return 0.0
    u = (t - lo) / (hi - lo)
    return smooth(min(u * 4.0, 1.0)) * smooth(min((1.0 - u) * 4.0, 1.0))


def crouch_pose(armed=False, drop=None, lean=28.0):
    """His crouch: hips back and down, chest over the knees, head up, hands on the kit.

    Same construction as Sentinel's (a real fold, not a scaled idle) but lighter and further
    forward - his spine bias already tips him over his toes, so the fold is 2 deg shallower and the
    weight starts 4 mm ahead of where the armoured runner puts it."""
    cs = L.crouch_stance(drop=drop if drop is not None else L.CROUCH_DROP * 0.90, lean=lean,
                         side_x=0.150, lead=0.165, trail=0.125)
    cs["hips_y"] += 0.012
    st = S(hips_x=cs["hips_x"], hips_y=cs["hips_y"], hips_z=cs["hips_z"],
           hips_pitch=cs["hips_pitch"] + 2.0, hips_roll=cs["hips_roll"],
           hips_yaw=cs["hips_yaw"] + 2.0,
           spine_pitch=cs["spine_pitch"], spine_roll=cs["spine_roll"], spine_yaw=cs["spine_yaw"],
           chest_pitch=cs["chest_pitch"], chest_roll=cs["chest_roll"],
           chest_yaw=cs["chest_yaw"],
           neck_pitch=cs["neck_pitch"], neck_yaw=cs["neck_yaw"],
           head_pitch=cs["head_pitch"], head_yaw=cs["head_yaw"],
           shoulder_l=cs["shoulder_l"], shoulder_r=cs["shoulder_r"])
    lx, ly, lp, lyaw = cs["lfoot"]
    rx, ry, rp, ryaw = cs["rfoot"]
    set_feet(st, "L", lx, ly, pitch=lp, yaw=lyaw)
    set_feet(st, "R", rx, ry, pitch=rp, yaw=ryaw)
    if armed:
        dagger_hand(st, (-0.215, -0.255, 0.760), (-0.18, -1.0, -0.30), (0.0, 0.32, -0.95))
        set_hand(st, "L", (0.190, -0.395, 0.735), (0.55, -0.75, -0.35), (-0.9, 0.25, 0.3),
                 grip=0.55, thumb=0.4)
    else:
        # left forearm on the deck cradle, right hand down between the knees
        set_hand(st, "L", (0.165, -0.300, 0.755), (0.55, -0.72, -0.42), (-1.0, 0.0, 0.28),
                 grip=0.48, thumb=0.34)
        set_hand(st, "R", (-0.215, -0.245, 0.720), (-0.28, -0.72, -0.63), (1.0, 0.0, 0.12),
                 grip=0.42, thumb=0.32)
    return st


def crouch_clips():
    out = []
    base = crouch_pose()

    def idle(t):
        st = dict(base)
        breathe = math.sin(2.0 * math.pi * t)
        scan = math.sin(2.0 * math.pi * (t * 0.5 + 0.1))
        st["hips_z"] += 0.006 * breathe
        st["spine_pitch"] += 1.0 * breathe
        st["head_yaw"] += 6.0 * scan
        st["chest_yaw"] += 1.2 * scan
        st["hlx"] += 0.005 * breathe
        st["hlz"] += 0.004 * breathe
        st["hrx"] += 0.004 * breathe
        return st

    out.append(Clip("Neuromancer_Crouch_Idle", 96, loop=True, tag="locomotion", fn=idle))
    for d in ("F", "B", "L", "R", "FL", "FR", "BL", "BR"):
        loc = Locomotion("Crouch", d, crouch=True)

        def fn(t, loc=loc, base=base):
            st = loc.state(t)
            for k in ("hlx", "hly", "hlz", "hlfx", "hlfy", "hlfz", "hlpx", "hlpy", "hlpz",
                      "hlg", "hlt", "hrx", "hry", "hrz", "hrfx", "hrfy", "hrfz", "hrpx",
                      "hrpy", "hrpz", "hrg", "hrt"):
                st[k] = base[k]
            return st

        out.append(Clip("Neuromancer_Crouch_%s" % d, loc.frames, loop=True, tag="locomotion",
                        fn=fn, events=[(f, "footstep") for f, _ in loc.contacts()]))

    # crouched with the dagger live: the guard is up, the blade tracks the sight line
    combat = crouch_pose(armed=True)

    def combat_idle(t):
        st = dict(combat)
        breathe = math.sin(2.0 * math.pi * t * 2.0)
        drift = math.sin(2.0 * math.pi * (t + 0.12))
        st["hips_z"] += 0.005 * breathe
        st["spine_pitch"] += 0.8 * breathe
        st["head_yaw"] += 2.5 * drift
        st["hrz"] += 0.005 * breathe
        return st

    out.append(Clip("Neuromancer_Crouch_Dagger_Idle", 84, loop=True, tag="combat",
                    fn=combat_idle))
    for d in ("F", "B", "L", "R"):
        loc = Locomotion("Crouch", d, crouch=True, hands="dagger")

        def fn(t, loc=loc, combat=combat):
            st = loc.state(t)
            for k in ("hrx", "hry", "hrz", "hrfx", "hrfy", "hrfz", "hrpx", "hrpy", "hrpz",
                      "hrg", "hrt", "hlx", "hly", "hlz", "hlfx", "hlfy", "hlfz", "hlpx",
                      "hlpy", "hlpz", "hlg", "hlt"):
                st[k] = combat[k]
            return st

        out.append(Clip("Neuromancer_Crouch_Dagger_%s" % d, loc.frames, loop=True, tag="combat",
                        fn=fn))

    # crouched turns: the pivot foot is bolted to the floor and the other one steps round it
    for side, sign in (("L", 1.0), ("R", -1.0)):
        pivot = "L" if side == "L" else "R"
        other = "R" if side == "L" else "L"
        k0 = crouch_pose(armed=True)
        k1 = with_(k0, hips_yaw=-11.0 * sign, spine_yaw=9.0 * sign, head_yaw=22.0 * sign,
                   hips_z=k0["hips_z"] - 0.018)
        k2 = with_(k0, hips_yaw=-24.0 * sign, spine_yaw=15.0 * sign, head_yaw=32.0 * sign,
                   hips_z=k0["hips_z"] - 0.032, hips_x=0.018 * sign)
        hold_foot(k2, k0, other, lift=0.045, yaw=+18.0 * sign)
        k3 = with_(k0, hips_yaw=-4.0 * sign, head_yaw=7.0 * sign)
        for k in (k1, k2, k3):
            hold_foot(k, k0, pivot)
        out.append(keys_clip("Neuromancer_Crouch_Turn_%s" % side, 24,
                             [(0.0, k0), (0.26, k1, "smooth"), (0.55, k2, "in"),
                              (0.80, k3, "out"), (1.0, k0, "smooth")], tag="locomotion"))

    # down and up
    stand = globals()["stand"]()
    drop_k = with_(base, hips_z=-0.16, hips_y=0.045, spine_pitch=14.0, neck_pitch=-12.0)
    set_feet(drop_k, "L", 0.145, -0.075, pitch=-2.0, yaw=8.0)
    set_feet(drop_k, "R", -0.142, 0.06, pitch=6.0, yaw=-9.0)
    out.append(keys_clip("Neuromancer_Stand_To_Crouch", 16,
                         [(0.0, stand), (0.42, drop_k, "in"), (0.75, base, "snap"),
                          (1.0, base, "smooth")], tag="locomotion"))
    rise = with_(base, hips_z=-0.15, spine_pitch=15.0, hips_pitch=6.0)
    set_feet(rise, "L", 0.142, -0.06, pitch=-4.0, yaw=7.0)
    set_feet(rise, "R", -0.142, 0.045, pitch=8.0, yaw=-8.0)
    out.append(keys_clip("Neuromancer_Crouch_To_Stand", 20,
                         [(0.0, base), (0.30, rise, "out"),
                          (0.72, with_(stand, hips_z=-0.05, spine_pitch=6.0), "smooth"),
                          (1.0, stand, "smooth")], tag="locomotion"))
    return out


def turn_clips():
    out = []
    for side, sign in (("L", 1.0), ("R", -1.0)):
        pivot = "L" if side == "L" else "R"
        other = "R" if side == "L" else "L"
        k0 = stand()
        k1 = with_(k0, hips_yaw=-13.0 * sign, spine_yaw=7.0 * sign, head_yaw=24.0 * sign,
                   hips_z=-0.055, spine_pitch=5.0)
        k2 = with_(k0, hips_yaw=-32.0 * sign, spine_yaw=13.0 * sign, head_yaw=37.0 * sign,
                   hips_z=-0.092, spine_pitch=9.0, head_pitch=3.0)
        # the pivot boot stays bolted; the other lifts out of its own stance and lands back in it,
        # so the turn is a shuffle over a planted foot rather than both boots dragging round it
        set_feet(k2, other, k0["frx" if other == "R" else "flx"],
                 k0["fry" if other == "R" else "fly"],
                 pitch=k0["frp" if other == "R" else "flp"], lift=0.055,
                 yaw=k0["fryaw" if other == "R" else "flyaw"] + 24.0 * sign)
        k3 = with_(k0, hips_yaw=-5.0 * sign, head_yaw=5.0 * sign)
        for k in (k1, k2, k3):
            hold_foot(k, k0, pivot)
        out.append(keys_clip("Neuromancer_Turn_%s" % side, 26,
                             [(0.0, k0), (0.30, k1, "smooth"), (0.55, k2, "in"),
                              (0.78, k3, "out"), (1.0, k0, "smooth")],
                             tag="locomotion"))
    return out


def start_stop_clips():
    out = []
    st0 = stand()
    lean = with_(st0, hips_z=-0.048, hips_y=0.045, spine_pitch=13.0, hips_pitch=7.0,
                 neck_pitch=-7.0)
    set_feet(lean, "L", 0.140, -0.055, pitch=-7.0, yaw=7.0)
    set_feet(lean, "R", -0.140, 0.115, pitch=24.0, lift=0.045, yaw=-7.0)
    push = with_(st0, hips_z=-0.092, hips_y=0.022, hips_pitch=9.0, spine_pitch=19.0,
                 neck_pitch=-13.0, hips_yaw=-4.0)
    set_feet(push, "L", 0.140, -0.255, pitch=-11.0, yaw=7.0)
    set_feet(push, "R", -0.140, 0.290, pitch=32.0, lift=0.055, yaw=-7.0)
    # the last key is Walk_F frame 0, so the graph hands back to the loop without a pop
    stride = Locomotion("Walk", "F").state(0.0)
    out.append(keys_clip("Neuromancer_Start", 16,
                         [(0.0, st0), (0.35, lean, "in"), (0.6, push, "snap"),
                          (1.0, stride, "out")], tag="locomotion"))

    skid = with_(st0, hips_z=-0.145, hips_pitch=-5.0, spine_pitch=-3.0, spine_roll=5.0,
                 neck_pitch=7.0, head_pitch=5.0)
    set_feet(skid, "L", 0.200, -0.205, pitch=-17.0, yaw=14.0)
    set_feet(skid, "R", -0.190, 0.095, pitch=9.0, yaw=-12.0)
    set_hand(skid, "L", (0.420, 0.095, 1.190), (0.62, 0.40, 0.10), (-1.0, 0.0, 0.1), grip=0.18)
    set_hand(skid, "R", (-0.430, -0.070, 1.150), (-0.70, -0.30, 0.10), (1.0, 0.0, 0.1),
             grip=0.18)
    upright = with_(st0, hips_z=-0.036, spine_pitch=4.0)
    out.append(keys_clip("Neuromancer_Stop", 24,
                         [(0.0, stride), (0.30, skid, "out"), (0.62, upright, "smooth"),
                          (1.0, st0, "smooth")], tag="locomotion",
                         events=[(6, "footstep")]))
    skid2 = with_(skid, hips_z=-0.235, hips_pitch=-11.0, spine_roll=-9.0, head_yaw=11.0)
    set_feet(skid2, "L", 0.255, -0.320, pitch=-21.0, yaw=20.0)
    set_feet(skid2, "R", -0.255, 0.055, pitch=5.0, yaw=-20.0)
    set_hand(skid2, "L", (0.500, -0.045, 1.030), (0.62, -0.28, -0.38), (-1.0, 0.0, 0.1),
             grip=0.14)
    set_hand(skid2, "R", (-0.485, 0.055, 1.000), (-0.70, 0.20, -0.38), (1.0, 0.0, 0.1),
             grip=0.14)
    out.append(keys_clip("Neuromancer_Stop_Hard", 28,
                         [(0.0, stride), (0.24, skid2, "out"), (0.55, skid, "smooth"),
                          (0.8, upright, "smooth"), (1.0, st0, "smooth")], tag="locomotion",
                         events=[(7, "footstep")]))
    return out


# --- traversal ----------------------------------------------------------------


def traversal_clips():
    out = []
    st0 = stand()

    # jump takeoff: coil, then a long extension with the arms driving up
    coil = with_(st0, hips_z=-0.195, hips_pitch=12.0, spine_pitch=25.0, neck_pitch=-16.0)
    set_feet(coil, "L", 0.140, -0.030, pitch=-4.0, yaw=7.0)
    set_feet(coil, "R", -0.140, 0.030, pitch=-4.0, yaw=-7.0)
    set_hand(coil, "L", (0.250, 0.220, 0.885), (0.12, 0.70, -0.70), (-1.0, 0.0, 0.1), grip=0.32)
    set_hand(coil, "R", (-0.250, 0.240, 0.870), (-0.12, 0.70, -0.70), (1.0, 0.0, 0.1),
             grip=0.32)
    launch = with_(st0, hips_z=0.062, hips_pitch=4.0, spine_pitch=5.0, neck_pitch=-5.0,
                   head_pitch=-7.0)
    set_feet(launch, "L", 0.135, -0.050, pitch=26.0, yaw=6.0)
    set_feet(launch, "R", -0.135, 0.050, pitch=26.0, yaw=-6.0)
    set_hand(launch, "L", (0.215, -0.290, 1.415), (0.22, -0.50, -0.80), (-1.0, 0.0, 0.2),
             grip=0.26)
    set_hand(launch, "R", (-0.215, -0.290, 1.415), (-0.22, -0.50, -0.80), (1.0, 0.0, 0.2),
             grip=0.26)
    rise = with_(st0, hips_z=0.155, hips_pitch=6.0, spine_pitch=9.0, neck_pitch=-7.0,
                 head_pitch=-8.0)
    set_feet(rise, "L", 0.148, -0.190, pitch=34.0, lift=0.150, yaw=6.0)
    set_feet(rise, "R", -0.138, 0.150, pitch=42.0, lift=0.095, yaw=-6.0)
    set_hand(rise, "L", (0.300, -0.135, 1.480), (0.42, -0.20, -0.80), (-1.0, 0.0, 0.3),
             grip=0.22)
    set_hand(rise, "R", (-0.300, -0.095, 1.460), (-0.42, -0.20, -0.80), (1.0, 0.0, 0.3),
             grip=0.22)
    out.append(keys_clip("Neuromancer_Jump_Start", 14,
                         [(0.0, st0), (0.30, coil, "in"), (0.58, launch, "snap"),
                          (1.0, rise, "out")], tag="traversal"))

    # airborne loop: legs trail, hands stay near the chest so he reads as composed in the air
    air = with_(st0, hips_z=0.095, hips_pitch=-3.0, spine_pitch=7.0, neck_pitch=-5.0,
                head_pitch=-4.0)
    set_feet(air, "L", 0.158, -0.215, pitch=28.0, lift=0.185, yaw=8.0)
    set_feet(air, "R", -0.148, 0.200, pitch=36.0, lift=0.150, yaw=-8.0)
    set_hand(air, "L", (0.315, -0.135, 1.330), (0.42, -0.30, -0.80), (-1.0, 0.0, 0.3),
             grip=0.30)
    set_hand(air, "R", (-0.300, -0.175, 1.300), (-0.48, -0.35, -0.75), (1.0, 0.0, 0.3),
             grip=0.30)

    def air_fn(t, air=air):
        st = dict(air)
        w = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.010 * w
        st["hlz"] += 0.016 * w
        st["hrz"] -= 0.016 * w
        st["hlx"] += 0.010 * w
        st["hrx"] -= 0.010 * w
        st["spine_pitch"] += 1.3 * w
        st["head_yaw"] += 2.0 * w
        return st

    out.append(Clip("Neuromancer_Airborne", 28, loop=True, tag="traversal", fn=air_fn))

    # landings
    reach = with_(air, hips_z=0.050)
    set_feet(reach, "L", 0.142, -0.060, pitch=-5.0, lift=0.020, yaw=6.0)
    set_feet(reach, "R", -0.142, 0.048, pitch=-5.0, lift=0.018, yaw=-6.0)
    soft = with_(st0, hips_z=-0.150, hips_pitch=10.0, spine_pitch=21.0, neck_pitch=-12.0)
    set_feet(soft, "L", 0.152, -0.080, pitch=0.0, yaw=8.0)
    set_feet(soft, "R", -0.152, 0.060, pitch=0.0, yaw=-8.0)
    set_hand(soft, "L", (0.330, -0.175, 1.135), (0.52, -0.42, -0.68), (-1.0, 0.0, 0.2),
             grip=0.28)
    set_hand(soft, "R", (-0.330, -0.175, 1.115), (-0.52, -0.42, -0.68), (1.0, 0.0, 0.2),
             grip=0.28)
    out.append(keys_clip("Neuromancer_Land_Soft", 18,
                         [(0.0, reach), (0.22, with_(soft, hips_z=-0.048), "out"),
                          (0.45, soft, "smooth"), (0.75, with_(st0, hips_z=-0.055), "smooth"),
                          (1.0, st0, "smooth")], tag="traversal", events=[(4, "footstep")]))

    hard = with_(st0, hips_z=-0.420, hips_pitch=18.0, spine_pitch=40.0, chest_pitch=6.0,
                 neck_pitch=-18.0, head_pitch=-9.0, hips_yaw=-6.0)
    set_feet(hard, "L", 0.188, -0.175, pitch=3.0, yaw=13.0)
    set_feet(hard, "R", -0.188, 0.100, pitch=14.0, yaw=-15.0)
    set_hand(hard, "L", (0.295, -0.270, 0.795), (0.42, -0.60, -0.68), (-1.0, 0.0, 0.2),
             grip=0.16)
    set_hand(hard, "R", (-0.315, -0.330, 0.810), (-0.42, -0.70, -0.52), (1.0, 0.0, 0.3),
             grip=0.12)
    out.append(keys_clip("Neuromancer_Land_Hard", 30,
                         [(0.0, with_(reach, hips_z=0.105)),
                          (0.14, with_(hard, hips_z=-0.095), "out"), (0.32, hard, "out"),
                          (0.55, with_(hard, hips_z=-0.290, spine_pitch=29.0), "smooth"),
                          (0.80, with_(st0, hips_z=-0.095, spine_pitch=11.0), "smooth"),
                          (1.0, st0, "smooth")], tag="traversal", events=[(4, "footstep")]))

    # vault over a waist-high obstacle: one hand plants, legs tuck through
    run_in = with_(st0, hips_z=-0.055, hips_pitch=8.0, spine_pitch=13.0, neck_pitch=-8.0)
    set_feet(run_in, "L", 0.140, -0.170, pitch=6.0, yaw=5.0)
    set_feet(run_in, "R", -0.140, 0.210, pitch=19.0, lift=0.110, yaw=-5.0)
    plant = with_(st0, hips_z=-0.115, hips_pitch=25.0, spine_pitch=29.0, chest_pitch=7.0,
                  hips_yaw=-9.0, neck_pitch=-23.0)
    set_feet(plant, "L", 0.160, -0.095, pitch=-5.0, yaw=6.0)
    set_feet(plant, "R", -0.160, 0.250, pitch=25.0, lift=0.150, yaw=-6.0)
    set_hand(plant, "L", (0.165, -0.445, 0.930), (0.22, -0.80, -0.40), (-1.0, 0.0, 0.4),
             grip=0.10)
    set_hand(plant, "R", (-0.290, -0.095, 1.165), (-0.42, -0.40, -0.60), (1.0, 0.0, 0.2),
             grip=0.22)
    over = with_(plant, hips_z=0.265, hips_pitch=46.0, spine_pitch=42.0, chest_pitch=6.0,
                 hips_yaw=-28.0, hips_roll=15.0, neck_pitch=-28.0, head_yaw=17.0)
    set_feet(over, "L", 0.330, -0.020, pitch=9.0, lift=0.400, yaw=28.0)
    set_feet(over, "R", -0.120, 0.290, pitch=26.0, lift=0.340, yaw=-18.0)
    set_hand(over, "L", (0.290, -0.400, 0.980), (0.30, -0.72, -0.60), (-1.0, 0.0, 0.3),
             grip=0.16)
    set_hand(over, "R", (-0.180, -0.320, 1.020), (-0.30, -0.70, -0.62), (1.0, 0.0, 0.3),
             grip=0.30)
    down = with_(st0, hips_z=-0.185, hips_pitch=18.0, spine_pitch=26.0, neck_pitch=-16.0)
    set_feet(down, "L", 0.150, -0.155, pitch=-4.0, yaw=8.0)
    set_feet(down, "R", -0.150, 0.130, pitch=6.0, yaw=-8.0)
    out.append(keys_clip("Neuromancer_Vault", 26,
                         [(0.0, run_in), (0.28, plant, "in"), (0.48, over, "out"),
                          (0.70, down, "in"), (0.86, with_(st0, hips_z=-0.075), "smooth"),
                          (1.0, st0, "smooth")], tag="traversal",
                         events=[(5, "footstep"), (9, "plant"), (19, "footstep")]))

    # mantle a 1.6 m ledge: both hands take the lip, one knee comes up, press out on top
    reach_up = with_(st0, hips_z=-0.290, hips_pitch=14.0, spine_pitch=22.0, neck_pitch=-14.0)
    set_feet(reach_up, "L", 0.150, -0.120, pitch=-6.0, yaw=8.0)
    set_feet(reach_up, "R", -0.150, 0.080, pitch=16.0, lift=0.030, yaw=-8.0)
    set_hand(reach_up, "L", (0.215, -0.430, 1.630), (0.20, -0.85, -0.45), (-1.0, 0.0, 0.35),
             grip=0.22)
    set_hand(reach_up, "R", (-0.215, -0.430, 1.630), (-0.20, -0.85, -0.45), (1.0, 0.0, 0.35),
             grip=0.22)
    hang = with_(reach_up, hips_z=-0.360, spine_pitch=16.0, neck_pitch=-10.0, hips_y=0.045)
    set_feet(hang, "L", 0.150, -0.050, pitch=22.0, lift=0.060, yaw=8.0)
    set_feet(hang, "R", -0.150, 0.040, pitch=14.0, lift=0.040, yaw=-8.0)
    knee = with_(hang, hips_z=-0.060, hips_pitch=34.0, spine_pitch=34.0, chest_pitch=8.0,
                 neck_pitch=-22.0, hips_yaw=-8.0)
    set_feet(knee, "L", 0.150, -0.330, pitch=-10.0, lift=0.360, yaw=10.0)
    set_feet(knee, "R", -0.150, 0.090, pitch=20.0, lift=0.020, yaw=-8.0)
    set_hand(knee, "L", (0.230, -0.400, 1.430), (0.25, -0.80, -0.55), (-1.0, 0.0, 0.3),
             grip=0.30)
    set_hand(knee, "R", (-0.230, -0.400, 1.430), (-0.25, -0.80, -0.55), (1.0, 0.0, 0.3),
             grip=0.30)
    up = with_(st0, hips_z=-0.140, hips_pitch=20.0, spine_pitch=24.0, neck_pitch=-16.0)
    set_feet(up, "L", 0.150, -0.230, pitch=-4.0, lift=0.140, yaw=8.0)
    set_feet(up, "R", -0.150, 0.020, pitch=12.0, lift=0.060, yaw=-8.0)
    out.append(keys_clip("Neuromancer_Mantle", 40,
                         [(0.0, st0), (0.22, reach_up, "in"), (0.40, hang, "out"),
                          (0.62, knee, "in"), (0.82, up, "out"), (1.0, st0, "smooth")],
                         tag="traversal", events=[(9, "plant"), (16, "footstep")]))

    # ledge hang idle: weight on both hands, legs long
    hang_l = with_(st0, hips_z=-0.150, hips_pitch=-6.0, spine_pitch=-2.0, neck_pitch=6.0,
                   head_pitch=4.0)
    set_feet(hang_l, "L", 0.135, -0.045, pitch=16.0, lift=0.030, yaw=6.0)
    set_feet(hang_l, "R", -0.135, 0.040, pitch=12.0, lift=0.020, yaw=-6.0)
    set_hand(hang_l, "L", (0.190, -0.395, 1.705), (0.16, -0.75, -0.62), (-1.0, 0.0, 0.3),
             grip=0.85)
    set_hand(hang_l, "R", (-0.190, -0.395, 1.705), (-0.16, -0.75, -0.62), (1.0, 0.0, 0.3),
             grip=0.85)

    def hang_fn(t, base=hang_l):
        st = dict(base)
        w = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.010 * w
        st["hips_x"] += 0.008 * w
        st["spine_pitch"] += 1.6 * w
        st["head_yaw"] += 7.0 * math.sin(2.0 * math.pi * (t * 0.5 + 0.2))
        st["hlz"] += 0.004 * w
        st["hrz"] += 0.004 * w
        return st

    out.append(Clip("Neuromancer_Ledge_Hang_Idle", 72, loop=True, tag="traversal",
                    fn=hang_fn))

    # climb up: pull, knee to the lip, press to standing
    pull = with_(hang_l, hips_z=-0.060, hips_pitch=14.0, spine_pitch=18.0, neck_pitch=-12.0)
    set_hand(pull, "L", (0.175, -0.350, 1.500), (0.18, -0.80, -0.55), (-1.0, 0.0, 0.3),
             grip=0.85)
    set_hand(pull, "R", (-0.175, -0.350, 1.500), (-0.18, -0.80, -0.55), (1.0, 0.0, 0.3),
             grip=0.85)
    set_feet(pull, "L", 0.150, -0.260, pitch=-6.0, lift=0.240, yaw=8.0)
    set_feet(pull, "R", -0.150, 0.060, pitch=18.0, lift=0.080, yaw=-8.0)
    press = with_(st0, hips_z=-0.060, hips_pitch=24.0, spine_pitch=26.0, neck_pitch=-18.0)
    set_feet(press, "L", 0.150, -0.290, pitch=-8.0, lift=0.120, yaw=8.0)
    set_feet(press, "R", -0.150, 0.140, pitch=8.0, yaw=-8.0)
    set_hand(press, "L", (0.230, -0.330, 1.190), (0.30, -0.72, -0.62), (-1.0, 0.0, 0.3),
             grip=0.25)
    set_hand(press, "R", (-0.230, -0.330, 1.190), (-0.30, -0.72, -0.62), (1.0, 0.0, 0.3),
             grip=0.25)
    out.append(keys_clip("Neuromancer_Climb_Up", 30,
                         [(0.0, hang_l), (0.28, pull, "in"), (0.62, press, "out"),
                          (1.0, st0, "smooth")], tag="traversal",
                         events=[(10, "footstep")]))

    # sprint slide: lead leg out, trailing knee down, hand skimming the floor
    slide_lo = with_(st0, hips_z=-0.520, hips_pitch=-16.0, spine_pitch=-8.0, spine_roll=9.0,
                     neck_pitch=12.0, head_pitch=8.0, hips_yaw=16.0)
    set_feet(slide_lo, "L", 0.205, -0.390, pitch=14.0, yaw=22.0)
    set_feet(slide_lo, "R", -0.120, 0.070, pitch=42.0, lift=0.010, yaw=-10.0)
    set_hand(slide_lo, "L", (0.330, -0.240, 0.320), (0.45, -0.55, -0.55), (-0.7, 0.0, 0.7),
             grip=0.2)
    set_hand(slide_lo, "R", (-0.330, 0.150, 0.760), (-0.45, 0.30, -0.70), (1.0, 0.0, 0.2),
             grip=0.35)

    def slide_fn(t, base=slide_lo):
        st = dict(base)
        w = math.sin(2.0 * math.pi * t)
        st["hips_x"] += 0.012 * w
        st["spine_roll"] += 1.6 * w
        st["head_yaw"] += 2.5 * w
        st["hlz"] += 0.010 * abs(w)
        return st

    out.append(Clip("Neuromancer_Sprint_Slide", 36, loop=True, tag="traversal", fn=slide_fn,
                    events=[(0, "footstep")]))

    # freefall: the drop opening. Spread, then the dive when the fall speed picks up.
    spread = with_(st0, hips_z=0.030, hips_pitch=-8.0, spine_pitch=-4.0, neck_pitch=6.0,
                   head_pitch=4.0)
    set_feet(spread, "L", 0.235, -0.115, pitch=18.0, lift=0.080, yaw=16.0)
    set_feet(spread, "R", -0.235, 0.115, pitch=18.0, lift=0.080, yaw=-16.0)
    set_hand(spread, "L", (0.455, -0.075, 1.365), (0.72, -0.20, -0.42), (-0.6, 0.0, 0.8),
             grip=0.15)
    set_hand(spread, "R", (-0.455, -0.075, 1.365), (-0.72, -0.20, -0.42), (0.6, 0.0, 0.8),
             grip=0.15)

    def spread_fn(t, base=spread):
        st = dict(base)
        w = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.014 * w
        st["hlz"] += 0.030 * w
        st["hrz"] -= 0.030 * w
        st["spine_pitch"] += 2.4 * w
        st["head_pitch"] += 1.5 * w
        st["hlx"] += 0.018 * w
        st["hrx"] -= 0.018 * w
        return st

    out.append(Clip("Neuromancer_Freefall_Spread", 40, loop=True, tag="traversal",
                    fn=spread_fn))

    dive = with_(st0, hips_z=0.045, hips_pitch=6.0, spine_pitch=6.0, neck_pitch=-16.0,
                 head_pitch=-10.0)
    set_feet(dive, "L", 0.150, 0.075, pitch=16.0, lift=0.060, yaw=5.0)
    set_feet(dive, "R", -0.150, 0.075, pitch=16.0, lift=0.060, yaw=-5.0)
    set_hand(dive, "L", (0.195, -0.330, 1.030), (0.05, -0.30, -1.0), (-1.0, 0.0, 0.15),
             grip=0.6)
    set_hand(dive, "R", (-0.195, -0.330, 1.030), (-0.05, -0.30, -1.0), (1.0, 0.0, 0.15),
             grip=0.6)

    def dive_fn(t, base=dive):
        st = dict(base)
        w = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.010 * w
        st["spine_pitch"] += 1.6 * w
        st["hlz"] += 0.014 * w
        st["hrz"] += 0.014 * w
        st["head_yaw"] += 2.0 * w
        return st

    out.append(Clip("Neuromancer_Freefall_Dive", 32, loop=True, tag="traversal", fn=dive_fn))

    # thruster burst: a short airborne flare — knees tuck, jets light, arms brace
    flare = with_(st0, hips_z=0.020, hips_pitch=14.0, spine_pitch=12.0, neck_pitch=-14.0,
                  head_pitch=-8.0)
    set_feet(flare, "L", 0.175, -0.075, pitch=34.0, lift=0.150, yaw=10.0)
    set_feet(flare, "R", -0.175, 0.055, pitch=30.0, lift=0.130, yaw=-10.0)
    set_hand(flare, "L", (0.315, -0.245, 1.185), (0.45, -0.55, -0.70), (-1.0, 0.0, 0.3),
             grip=0.6)
    set_hand(flare, "R", (-0.315, -0.245, 1.185), (-0.45, -0.55, -0.70), (1.0, 0.0, 0.3),
             grip=0.6)
    out.append(keys_clip("Neuromancer_Thruster_Burst", 22,
                         [(0.0, with_(air, hips_z=0.010)),
                          (0.30, flare, "snap"),
                          (0.62, with_(flare, hips_z=0.045, hips_pitch=10.0), "out"),
                          (1.0, with_(air, hips_z=0.030), "smooth")], tag="traversal",
                         events=[(7, "thruster")]))
    return out


# --- devices: the cyberdeck and the tablet ------------------------------------


def _release_pose():
    """The pose the deck deploy starts from: left forearm presented, right hand on the clamp."""
    st = stand()
    st = with_(st, hips_yaw=5.0, spine_yaw=-5.0, chest_yaw=-4.0, neck_pitch=-12.0,
               head_pitch=-12.0, head_yaw=-8.0, spine_pitch=5.0)
    set_hand(st, "L", (0.165, -0.245, 1.215), (0.60, -0.68, -0.30), (-1.0, 0.0, 0.25),
             grip=0.36, thumb=0.3)
    set_hand(st, "R", (0.075, -0.245, 1.230), (0.10, -0.75, -0.65), (0.2, 0.75, 0.6),
             grip=0.15, thumb=0.3)
    return st


def deck_clips():
    out = []
    decked = deck_stance()
    release = _release_pose()

    # deploy: the clamp lets go, the deck flies to the station, both hands take their bars
    deploying = with_(decked, deck_pos=0.55, deck_hl=0.75, deck_hr=0.7, deck_tap=0.4,
                      spine_pitch=7.0, neck_pitch=-7.0, head_pitch=-9.0)
    out.append(keys_clip("Neuromancer_Deck_Deploy", 26,
                         [(0.0, release), (0.30, with_(release, deck_pos=0.12, deck_hl=0.25,
                                                       deck_hr=0.30), "in"),
                          (0.58, deploying, "out"), (0.82, decked, "smooth"),
                          (1.0, decked, "smooth")], tag="devices",
                         events=[(2, "deck_release"), (9, "deck_station")]))

    # working: left hand holds its bar, right hand taps and drifts, head scans the screen
    def work(t):
        st = dict(decked)
        slow = math.sin(2.0 * math.pi * t)
        breath = math.sin(2.0 * math.pi * t * 2.0)
        tap_phase = (t * 3.0) % 1.0
        tap = math.sin(math.pi * clamp(tap_phase * 1.6)) if tap_phase < 0.62 else 0.0
        st["hips_z"] += 0.004 * breath
        st["spine_pitch"] += 1.1 * breath
        st["spine_roll"] += 1.4 * slow
        st["head_yaw"] += -6.0 * slow
        st["head_pitch"] += -1.6 * breath + 1.2 * slow
        st["neck_yaw"] += -3.0 * slow
        st["deck_tap"] = 0.65 + 0.35 * clamp(tap)
        st["deck_tap_dx"] = -0.030 + 0.062 * ((t * 2.0) % 1.0)
        st["deck_tap_dy"] = 0.004 * math.sin(2.0 * math.pi * t * 3.0)
        st["shoulder_r"] += -1.5 * tap
        st["flz"] = ankle_height(0.0) + 0.0008 * breath
        return st

    out.append(Clip("Neuromancer_Deck_Work", 90, loop=True, tag="devices", fn=work,
                    events=[(0, "deck_work")]))

    # a hack is traced: shoulders spike, head snaps up off the screen, then back to work
    flinch = with_(decked, hips_z=-0.115, hips_y=-0.045, spine_pitch=-4.0, chest_pitch=-6.0,
                   neck_pitch=6.0, head_pitch=12.0, head_yaw=9.0, shoulder_l=9.0,
                   shoulder_r=-9.0, deck_tap=0.15, deck_tap_dx=0.02, deck_tap_dy=-0.02)
    flinch2 = with_(flinch, hips_z=-0.085, head_pitch=5.0, head_yaw=4.0, shoulder_l=6.0,
                    shoulder_r=-6.0, deck_tap=0.55)
    out.append(keys_clip("Neuromancer_Deck_Flinch", 24,
                         [(0.0, decked), (0.16, flinch, "snap"), (0.42, flinch, "smooth"),
                          (0.66, flinch2, "out"), (1.0, decked, "smooth")], tag="devices",
                         events=[(3, "trace")]))

    # stow: hands off, the deck snaps back into the forearm cradle, the clamp seats
    out.append(keys_clip("Neuromancer_Deck_Stow", 24,
                         [(0.0, decked), (0.26, with_(release, deck_pos=0.72, deck_hl=0.55,
                                                     deck_hr=0.45), "in"),
                          (0.62, with_(release, deck_pos=0.10, deck_hl=0.08, deck_hr=0.10),
                           "out"), (1.0, stand(), "smooth")], tag="devices",
                         events=[(11, "deck_dock")]))
    return out


def tablet_clips():
    out = []
    held = S(hips_z=-0.038, hips_pitch=4.0, hips_yaw=-5.0, spine_pitch=7.0, spine_yaw=5.0,
             chest_yaw=3.0, neck_pitch=-12.0, head_pitch=-9.0, head_yaw=5.0, tab_blend=1.0)
    set_feet(held, "L", 0.148, -0.040, yaw=10.0)
    set_feet(held, "R", -0.150, 0.040, yaw=-9.0)
    tablet_hand(held, (0.088, -0.262, 1.155), (0.30, 0.52, 0.80), (0.92, -0.24, -0.30))
    set_hand(held, "R", (-0.185, -0.255, 1.170), (-0.35, -0.72, -0.55), (0.85, 0.35, 0.35),
             grip=0.2, thumb=0.25)

    # draw: left hand crosses to the right hip holster and brings the slab up
    reach = with_(stand(), hips_yaw=-9.0, spine_yaw=8.0, chest_yaw=6.0, neck_pitch=-4.0,
                  head_yaw=-13.0, spine_pitch=9.0)
    set_hand(reach, "L", (-0.135, 0.075, 0.995), (-0.35, 0.20, -1.0), (-0.8, 0.3, 0.2),
             grip=0.75, thumb=0.45)
    out.append(keys_clip("Neuromancer_Tablet_Open", 22,
                         [(0.0, stand()), (0.42, reach, "in"),
                          (0.78, with_(held, tab_blend=0.85), "out"), (1.0, held, "smooth")],
                         tag="devices", events=[(11, "tablet_hand")]))

    def tab_idle(t):
        st = dict(held)
        slow = math.sin(2.0 * math.pi * t)
        breath = math.sin(2.0 * math.pi * t * 2.0)
        st["hips_z"] += 0.004 * breath
        st["spine_pitch"] += 0.9 * breath
        st["hips_x"] += 0.010 * slow
        st["head_yaw"] += 4.0 * slow
        st["head_pitch"] += 1.2 * breath
        st["hlz"] += 0.006 * slow
        st["hrz"] += 0.004 * breath
        st["hrx"] += 0.008 * slow
        return st

    out.append(Clip("Neuromancer_Tablet_Idle", 108, loop=True, tag="devices", fn=tab_idle))

    # The tablet set is his walk and his run with the slab up, so it is the standard's walk and run
    # at the speeds the graph plays them (its blend points are the walk and run points of the main
    # set). Authored by hand it was 25 % slow, which is a 200 mm skate on every step.
    for style, gait in (("Walk", "Walk"), ("Run", "Run")):
        loc = Locomotion(gait, "F", hands="tablet")

        def fn(t, loc=loc, held=held):
            st = loc.state(t)
            # the tablet hand holds its pose; the head keeps checking the slab
            for k in ("hlx", "hly", "hlz", "hlfx", "hlfy", "hlfz", "hlpx", "hlpy", "hlpz",
                      "hlg", "hlt"):
                st[k] = held[k]
            st["hlz"] += 0.008 * math.sin(2.0 * math.pi * t * 2.0)
            st["tab_blend"] = 1.0
            st["neck_pitch"] -= 5.0
            st["head_pitch"] -= 4.0
            st["head_yaw"] += 3.0 * math.sin(2.0 * math.pi * t)
            return st

        out.append(Clip("Neuromancer_Tablet_%s" % style, loc.frames, loop=True, tag="devices",
                        fn=fn))

    out.append(keys_clip("Neuromancer_Tablet_Close", 20,
                         [(0.0, held), (0.34, with_(reach, tab_blend=0.7), "in"),
                          (0.74, with_(stand(), tab_blend=0.15), "out"),
                          (1.0, stand(), "smooth")], tag="devices",
                         events=[(10, "tablet_hip")]))
    return out


# --- cyber sight --------------------------------------------------------------


def sight_clips():
    out = []
    stance = sight_stance()
    opened = with_(stand(), hips_yaw=-4.0, spine_yaw=4.0, neck_pitch=-6.0, head_pitch=-1.0)
    set_hand(opened, "L", (0.205, -0.185, 1.100), (0.50, -0.55, -0.68), (-1.0, 0.0, 0.2),
             grip=0.45, thumb=0.35)
    set_hand(opened, "R", (-0.205, -0.230, 1.330), (-0.55, -0.60, 0.58), (0.85, 0.15, 0.5),
             grip=0.1, thumb=0.2)
    out.append(keys_clip("Neuromancer_Sight_Activate", 18,
                         [(0.0, stand()), (0.55, opened, "out"), (1.0, stance, "smooth")],
                         tag="hacks", events=[(9, "sight_on")]))

    def scan(t):
        st = dict(stance)
        sweep = math.sin(2.0 * math.pi * t)
        micro = math.sin(2.0 * math.pi * t * 2.6 + 0.7)
        st["head_yaw"] += 26.0 * sweep
        st["head_pitch"] += 3.0 * micro - 1.5 * sweep
        st["neck_yaw"] += 9.0 * sweep
        st["neck_pitch"] += 1.2 * micro
        st["chest_yaw"] += 4.0 * sweep
        st["hips_yaw"] += 2.0 * sweep
        st["spine_pitch"] += 0.9 * micro
        st["hips_z"] += 0.004 * micro
        st["hlz"] += 0.010 * sweep
        st["hrx"] += 0.014 * sweep
        st["hrz"] += 0.006 * math.sin(2.0 * math.pi * t * 1.7)
        return st

    out.append(Clip("Neuromancer_Sight_Scan", 96, loop=True, tag="hacks", fn=scan))

    # cast: the short-circuit charge — weight back, hand cocked, then the discharge recoil
    charge = with_(stance, hips_z=-0.105, hips_y=-0.055, hips_pitch=-4.0, spine_pitch=2.0,
                   chest_pitch=-4.0, neck_pitch=2.0, head_pitch=2.0, head_yaw=-4.0,
                   shoulder_r=-12.0)
    set_feet(charge, "L", 0.175, -0.040, yaw=19.0)
    set_feet(charge, "R", -0.170, 0.090, pitch=4.0, yaw=-14.0)
    set_hand(charge, "L", (0.165, -0.235, 1.245), (0.62, -0.42, -0.66), (-1.0, 0.0, 0.2),
             grip=0.55, thumb=0.4)
    set_hand(charge, "R", (-0.190, -0.055, 1.360), (0.20, 0.90, 0.38), (0.35, 0.25, 0.90),
             grip=0.1, thumb=0.2)
    out.append(keys_clip("Neuromancer_Sight_Cast", 26,
                         [(0.0, stance), (0.42, charge, "in"), (0.72, charge, "smooth"),
                          (1.0, with_(charge, hips_y=-0.065, shoulder_r=-14.0), "out")],
                         tag="hacks", events=[(20, "charge")]))
    throw = with_(charge, hips_y=0.070, hips_z=-0.135, hips_pitch=8.0, spine_pitch=16.0,
                  chest_pitch=6.0, neck_pitch=-8.0, head_pitch=-6.0, shoulder_r=6.0,
                  head_yaw=6.0)
    set_feet(throw, "L", 0.175, -0.125, pitch=-4.0, yaw=20.0)
    set_feet(throw, "R", -0.175, 0.115, yaw=-16.0)
    set_hand(throw, "R", (-0.255, -0.470, 1.235), (-0.25, -0.92, -0.30), (1.0, 0.0, 0.15),
             grip=0.05, thumb=0.1)
    set_hand(throw, "L", (0.175, -0.190, 1.310), (0.55, -0.45, -0.70), (-1.0, 0.0, 0.2),
             grip=0.6, thumb=0.4)
    recoil = with_(throw, hips_y=0.135, hips_z=-0.180, hips_pitch=-6.0, spine_pitch=-10.0,
                   chest_pitch=-8.0, neck_pitch=10.0, head_pitch=10.0, head_yaw=-4.0,
                   shoulder_r=-14.0)
    set_feet(recoil, "L", 0.195, -0.175, pitch=-12.0, yaw=24.0)
    set_feet(recoil, "R", -0.185, 0.145, pitch=6.0, yaw=-18.0)
    set_hand(recoil, "R", (-0.330, -0.300, 1.300), (-0.60, -0.55, 0.55), (0.95, 0.0, 0.3),
             grip=0.1, thumb=0.2)
    out.append(keys_clip("Neuromancer_Sight_Release", 24,
                         [(0.0, charge), (0.16, throw, "snap"), (0.34, recoil, "out"),
                          (0.60, recoil, "smooth"), (1.0, stance, "smooth")], tag="hacks",
                         events=[(4, "discharge")]))
    out.append(keys_clip("Neuromancer_Sight_Lower", 16,
                         [(0.0, stance), (0.5, opened, "smooth"), (1.0, stand(), "smooth")],
                         tag="hacks", events=[(8, "sight_off")]))
    return out


# --- cloak --------------------------------------------------------------------


def cloak_clips():
    out = []
    base = cloak_stance()
    armed = with_(stand(), hips_yaw=6.0, spine_yaw=-5.0, chest_yaw=-4.0)

    # activation: he drops low, folds in, and the shell closes over him
    crouch_in = with_(base, hips_z=-0.275, hips_pitch=14.0, spine_pitch=30.0, chest_pitch=6.0,
                      neck_pitch=-24.0, head_pitch=-10.0)
    set_feet(crouch_in, "L", 0.168, -0.030, yaw=9.0)
    set_feet(crouch_in, "R", -0.168, 0.045, yaw=-8.0)
    set_hand(crouch_in, "L", (0.170, -0.230, 0.910), (0.55, -0.55, -0.62), (-1.0, 0.0, 0.2),
             grip=0.7, thumb=0.5)
    set_hand(crouch_in, "R", (-0.175, -0.205, 0.885), (-0.55, -0.55, -0.62), (1.0, 0.0, 0.2),
             grip=0.7, thumb=0.5)
    settle = with_(base, shimmer=1.0)
    out.append(keys_clip("Neuromancer_Cloak_Activate", 24,
                         [(0.0, armed), (0.34, crouch_in, "in"), (0.72, settle, "out"),
                          (1.0, base, "smooth")], tag="hacks",
                         events=[(14, "shimmer"), (19, "cloak_on")]))

    # cloaked gait: lower, shorter, silent — the feet barely leave the floor
    def cloaked(t):
        loc = _cloak_loco
        st = loc.state(t)
        st["hips_z"] -= 0.045
        st["spine_pitch"] += 5.0
        st["neck_pitch"] -= 3.0
        st["head_yaw"] += 0.0
        st["shimmer"] = 1.0
        st["hlg"] = 0.55
        st["hrg"] = 0.55
        st["flz"] = max(st["flz"], ankle_height(st["flp"]))
        st["frz"] = max(st["frz"], ankle_height(st["frp"]))
        return st

    out.append(Clip("Neuromancer_Cloak_Move", 32, loop=True, tag="hacks", fn=cloaked))

    # break-out: the shell collapses outward and he snaps upright
    flare = with_(base, hips_z=-0.055, hips_y=-0.030, hips_pitch=-10.0, spine_pitch=-12.0,
                  chest_pitch=-8.0, neck_pitch=12.0, head_pitch=10.0, head_yaw=-8.0,
                  spine_roll=7.0, shoulder_l=10.0, shoulder_r=-12.0)
    set_feet(flare, "L", 0.185, -0.100, yaw=16.0)
    set_feet(flare, "R", -0.175, 0.085, pitch=6.0, yaw=-14.0)
    set_hand(flare, "L", (0.420, -0.115, 1.245), (0.62, -0.30, 0.25), (-0.85, 0.0, 0.5),
             grip=0.15, thumb=0.2)
    set_hand(flare, "R", (-0.430, -0.055, 1.290), (-0.62, -0.25, 0.30), (0.85, 0.0, 0.5),
             grip=0.15, thumb=0.2)
    out.append(keys_clip("Neuromancer_Cloak_Break", 22,
                         [(0.0, base), (0.22, flare, "snap"), (0.48, flare, "smooth"),
                          (0.74, with_(stand(), hips_z=-0.070), "out"),
                          (1.0, stand(), "smooth")], tag="hacks",
                         events=[(2, "collapse")]))

    # caught: stunned, down on one knee, hands out, then back up
    stun = with_(base, hips_z=-0.400, hips_pitch=20.0, spine_pitch=34.0, chest_pitch=6.0,
                 neck_pitch=-26.0, head_pitch=-12.0, head_yaw=6.0, hips_yaw=-7.0)
    set_feet(stun, "L", 0.165, -0.185, pitch=-4.0, yaw=12.0)
    set_feet(stun, "R", -0.155, 0.115, pitch=34.0, lift=0.010, yaw=-10.0)
    set_hand(stun, "L", (0.240, -0.290, 0.480), (0.35, -0.75, -0.55), (-1.0, 0.0, 0.2),
             grip=0.25, thumb=0.3)
    set_hand(stun, "R", (-0.250, -0.240, 0.520), (-0.35, -0.70, -0.60), (1.0, 0.0, 0.2),
             grip=0.25, thumb=0.3)
    stun2 = with_(stun, hips_z=-0.355, spine_pitch=30.0, head_pitch=-6.0, head_yaw=-4.0)
    out.append(keys_clip("Neuromancer_Cloak_Stun", 38,
                         [(0.0, flare), (0.24, stun, "in"), (0.52, stun2, "smooth"),
                          (0.74, stun, "smooth"),
                          (1.0, with_(base, hips_z=-0.210), "out")], tag="hacks",
                         events=[(6, "impact")]))
    return out


_cloak_loco = Locomotion("Walk", "F", hands="kit")
_cloak_loco.p["frames"] = 32
_cloak_loco.p["speed"] = 1.35
_cloak_loco.p["duty"] = 0.70
_cloak_loco.p["lift"] = 0.028
_cloak_loco.p["bob"] = 0.010
_cloak_loco.p["lean"] = 6.0
_cloak_loco.p["arm"] = 0.045
_cloak_loco.s = 1.35 * 0.70 * (32 / FPS)


# --- dagger -------------------------------------------------------------------


def dagger_clips():
    out = []
    guard = dagger_guard()

    # draw: right hand crosses to the hip scabbard, pulls, rolls into the guard
    to_hip = with_(stand(), hips_yaw=-13.0, spine_yaw=11.0, chest_yaw=7.0, neck_pitch=-6.0,
                   head_yaw=-10.0, spine_pitch=10.0)
    sheath_hand(to_hip)
    pull = with_(to_hip, hips_yaw=-6.0, spine_yaw=4.0, spine_pitch=7.0, head_yaw=-4.0)
    dagger_hand(pull, (-0.245, -0.120, 1.010), (-0.35, -0.65, 0.68), (0.0, 0.68, 0.73))
    out.append(keys_clip("Neuromancer_Dagger_Draw", 20,
                         [(0.0, stand()), (0.30, to_hip, "in"), (0.58, pull, "snap"),
                          (1.0, guard, "out")], tag="combat",
                         events=[(7, "dagger_hand")]))

    def d_idle(t):
        st = dict(guard)
        w = math.sin(2.0 * math.pi * t)
        breath = math.sin(2.0 * math.pi * t * 2.0)
        st["hips_z"] += 0.005 * breath
        st["spine_pitch"] += 1.0 * breath
        st["hips_x"] += 0.012 * w
        st["head_yaw"] += 5.0 * w
        dagger_hand(st, (-0.170 + 0.010 * w, -0.300, 1.075 + 0.012 * breath),
                    (-0.30, -1.0, -0.10 + 0.05 * w), (0.0, 0.37, -0.93))
        return st

    out.append(Clip("Neuromancer_Dagger_Idle", 96, loop=True, tag="combat", fn=d_idle))

    # The dagger set is the same walk and jog with the blade live, so it goes through the standard
    # like they do: one cycle per direction, at the speed the game plays that direction at. It used
    # to be authored once forward and copied onto the three strafes, which is a full forward stride
    # in a 0.82-of-speed strafe - 130-260 mm of skate a step.
    for style in ("Walk", "Jog"):
        for d in ("F", "B", "L", "R"):
            ld = Locomotion(style, d, hands="dagger")

            def fn(t, ld=ld):
                st = ld.state(t)
                st["hips_yaw"] += -4.0
                st["spine_yaw"] += 3.0
                return st

            out.append(Clip("Neuromancer_Dagger_%s_%s" % (style, d), ld.frames, loop=True,
                            tag="combat", fn=fn))

    # slash: a tight horizontal cut off the hip, blade leading
    wind = with_(guard, hips_yaw=-24.0, spine_yaw=22.0, chest_yaw=14.0, spine_pitch=5.0,
                 head_yaw=-6.0, shoulder_r=-10.0)
    set_feet(wind, "L", 0.170, -0.080, yaw=22.0)
    set_feet(wind, "R", -0.155, 0.075, yaw=-18.0)
    dagger_hand(wind, (-0.345, -0.155, 1.115), (-0.85, -0.45, 0.28), (0.0, 0.45, 0.9))
    set_hand(wind, "L", (0.135, -0.310, 1.245), (0.70, -0.55, -0.30), (-1.0, 0.0, 0.2),
             grip=0.35, thumb=0.35)
    cut = with_(guard, hips_yaw=16.0, spine_yaw=-18.0, chest_yaw=-12.0, hips_pitch=6.0,
                spine_pitch=12.0, head_yaw=8.0, shoulder_r=8.0)
    set_feet(cut, "L", 0.150, -0.100, yaw=16.0)
    set_feet(cut, "R", -0.175, 0.055, yaw=-12.0)
    dagger_hand(cut, (0.135, -0.395, 1.170), (0.86, -0.42, -0.28), (0.0, 0.55, -0.83))
    set_hand(cut, "L", (0.265, -0.130, 1.190), (0.60, -0.20, -0.75), (-1.0, 0.0, 0.2),
             grip=0.4, thumb=0.4)
    follow = with_(cut, hips_yaw=26.0, spine_yaw=-26.0, chest_yaw=-16.0, head_yaw=14.0)
    dagger_hand(follow, (0.235, -0.290, 1.085), (0.55, -0.55, -0.63), (0.0, 0.63, -0.78))
    out.append(keys_clip("Neuromancer_Dagger_Slash", 18,
                         [(0.0, guard), (0.26, wind, "out"), (0.52, cut, "snap"),
                          (0.74, follow, "out"), (1.0, guard, "smooth")], tag="combat",
                         events=[(9, "hit")]))

    # backhand: same arc, reversed — the return stroke
    bh_wind = with_(cut, hips_yaw=22.0, spine_yaw=-22.0, chest_yaw=-14.0)
    dagger_hand(bh_wind, (0.240, -0.330, 1.150), (0.80, -0.40, -0.45), (0.0, 0.62, -0.78))
    bh_cut = with_(guard, hips_yaw=-26.0, spine_yaw=24.0, chest_yaw=16.0, spine_pitch=11.0,
                   head_yaw=-8.0, hips_pitch=5.0)
    set_feet(bh_cut, "L", 0.150, -0.075, yaw=20.0)
    set_feet(bh_cut, "R", -0.180, 0.070, yaw=-16.0)
    dagger_hand(bh_cut, (-0.385, -0.290, 1.135), (-0.90, -0.30, 0.30), (0.0, 0.40, 0.92))
    set_hand(bh_cut, "L", (0.225, -0.180, 1.185), (0.55, -0.35, -0.76), (-1.0, 0.0, 0.2),
             grip=0.4, thumb=0.4)
    out.append(keys_clip("Neuromancer_Dagger_Backhand", 16,
                         [(0.0, guard), (0.22, bh_wind, "out"), (0.5, bh_cut, "snap"),
                          (0.76, with_(bh_cut, hips_yaw=-30.0), "out"),
                          (1.0, guard, "smooth")], tag="combat", events=[(8, "hit")]))

    # stab: close the distance, drive the blade forward low to high
    coil = with_(guard, hips_y=-0.045, hips_z=-0.090, spine_pitch=16.0, chest_pitch=4.0,
                 neck_pitch=-12.0, hips_yaw=-16.0, spine_yaw=16.0, shoulder_r=-8.0)
    dagger_hand(coil, (-0.245, -0.115, 1.155), (-0.30, -0.75, 0.60), (0.0, 0.60, 0.80))
    set_feet(coil, "L", 0.175, -0.145, yaw=22.0)
    set_feet(coil, "R", -0.150, 0.115, pitch=12.0, yaw=-16.0)
    thrust = with_(coil, hips_y=0.115, hips_z=-0.120, hips_pitch=10.0, spine_pitch=22.0,
                   chest_pitch=2.0, neck_pitch=-16.0, hips_yaw=8.0, spine_yaw=-8.0,
                   shoulder_r=4.0)
    set_feet(thrust, "L", 0.155, -0.310, pitch=-6.0, yaw=14.0)
    set_feet(thrust, "R", -0.170, 0.165, pitch=22.0, lift=0.030, yaw=-12.0)
    dagger_hand(thrust, (-0.135, -0.500, 1.135), (-0.12, -0.98, -0.12), (0.0, 0.12, -0.99))
    set_hand(thrust, "L", (0.285, -0.075, 1.145), (0.55, 0.15, -0.82), (-1.0, 0.0, 0.1),
             grip=0.35, thumb=0.35)
    out.append(keys_clip("Neuromancer_Dagger_Stab", 18,
                         [(0.0, guard), (0.24, coil, "out"), (0.48, thrust, "snap"),
                          (0.70, thrust, "smooth"), (1.0, guard, "smooth")], tag="combat",
                         events=[(9, "hit")]))

    # block: blade up across the chest, body bladed, weight back
    blk = with_(guard, hips_yaw=-18.0, spine_yaw=16.0, chest_yaw=10.0, hips_z=-0.115,
                spine_pitch=10.0, neck_pitch=-6.0, head_pitch=-2.0)
    set_feet(blk, "L", 0.185, -0.105, yaw=24.0)
    set_feet(blk, "R", -0.165, 0.105, pitch=6.0, yaw=-18.0)
    dagger_hand(blk, (-0.145, -0.330, 1.290), (0.18, -0.42, 0.89), (0.0, 0.90, 0.42))
    set_hand(blk, "L", (0.115, -0.330, 1.170), (0.30, -0.55, 0.78), (-1.0, 0.0, 0.25),
             grip=0.3, thumb=0.35)

    def blk_fn(t, base=blk):
        st = dict(base)
        w = math.sin(2.0 * math.pi * t)
        breath = math.sin(2.0 * math.pi * t * 2.0)
        st["hips_z"] += 0.004 * breath
        st["spine_pitch"] += 0.9 * breath
        st["head_yaw"] += 2.0 * w
        st["hrz"] = base["hrz"] + 0.010 * breath
        return st

    out.append(Clip("Neuromancer_Dagger_Block", 64, loop=True, tag="combat", fn=blk_fn))
    hitb = with_(blk, hips_y=0.075, hips_z=-0.165, spine_pitch=16.0, chest_pitch=6.0,
                 neck_pitch=-10.0, head_pitch=-4.0, head_yaw=-8.0, shoulder_r=-10.0)
    set_feet(hitb, "L", 0.195, -0.075, yaw=26.0)
    set_feet(hitb, "R", -0.165, 0.135, pitch=10.0, yaw=-20.0)
    dagger_hand(hitb, (-0.180, -0.245, 1.245), (0.22, -0.30, 0.93), (0.0, 0.94, 0.30))
    out.append(keys_clip("Neuromancer_Dagger_Block_Impact", 14,
                         [(0.0, blk), (0.22, hitb, "snap"), (0.55, hitb, "smooth"),
                          (1.0, blk, "smooth")], tag="combat", events=[(3, "block")]))

    # backstab: the takedown that pairs with the cloak — creep in, take the throat, blade in
    creep = with_(cloak_stance(), hips_z=-0.185, spine_pitch=22.0, neck_pitch=-18.0,
                   hips_yaw=-6.0)
    set_feet(creep, "L", 0.150, -0.135, pitch=-2.0, yaw=10.0)
    set_feet(creep, "R", -0.150, 0.115, pitch=8.0, yaw=-8.0)
    set_hand(creep, "L", (0.115, -0.365, 1.235), (0.30, -0.90, -0.30), (0.6, 0.3, 0.6),
             grip=0.15, thumb=0.35)
    dagger_hand(creep, (-0.215, -0.235, 1.115), (-0.25, -0.90, 0.35), (0.0, 0.35, 0.94))
    grab = with_(creep, hips_z=-0.150, hips_y=0.055, spine_pitch=26.0, chest_pitch=6.0,
                 head_yaw=-10.0, hips_yaw=-10.0)
    set_hand(grab, "L", (0.075, -0.425, 1.455), (0.25, -0.55, 0.62), (0.75, 0.25, 0.25),
             grip=0.55, thumb=0.45)
    dagger_hand(grab, (-0.235, -0.395, 1.180), (-0.30, -0.85, -0.42), (0.0, -0.40, -0.92))
    strike = with_(grab, hips_y=0.085, hips_z=-0.195, spine_pitch=30.0, chest_pitch=4.0,
                   neck_pitch=-22.0, head_pitch=-8.0)
    set_hand(strike, "L", (0.090, -0.405, 1.345), (0.35, -0.45, 0.10), (0.85, 0.25, 0.45),
             grip=0.7, thumb=0.55)
    dagger_hand(strike, (-0.145, -0.455, 1.055), (-0.15, -0.85, -0.50), (0.0, -0.50, -0.87))
    lower = with_(strike, hips_z=-0.330, hips_y=0.150, spine_pitch=40.0, neck_pitch=-26.0,
                  head_pitch=-12.0)
    set_feet(lower, "L", 0.165, -0.065, pitch=6.0, yaw=12.0)
    set_feet(lower, "R", -0.160, 0.145, pitch=30.0, lift=0.010, yaw=-10.0)
    set_hand(lower, "L", (0.155, -0.335, 0.845), (0.40, -0.55, -0.55), (0.85, 0.20, 0.30),
             grip=0.6, thumb=0.5)
    dagger_hand(lower, (-0.195, -0.315, 0.885), (-0.30, -0.70, -0.65), (0.0, -0.65, -0.76))
    out.append(keys_clip("Neuromancer_Dagger_Backstab", 48,
                         [(0.0, cloak_stance()), (0.20, creep, "smooth"),
                          (0.38, grab, "out"), (0.52, strike, "snap"),
                          (0.70, lower, "out"), (0.86, lower, "smooth"),
                          (1.0, guard, "smooth")], tag="combat",
                         events=[(24, "hit"), (32, "impact"), (34, "takedown")]))

    # stow to the hip scabbard
    hip_in = with_(to_hip, hips_yaw=-15.0, spine_yaw=12.0, spine_pitch=12.0, head_yaw=-11.0,
                   hips_z=-0.055)
    sheath_hand(hip_in)
    out.append(keys_clip("Neuromancer_Dagger_Stow_Hip", 20,
                         [(0.0, guard), (0.30, with_(hip_in, hips_yaw=-18.0, spine_yaw=14.0),
                                          "out"), (0.62, hip_in, "smooth"),
                          (1.0, stand(), "smooth")], tag="combat",
                         events=[(13, "dagger_hip")]))
    # stow to the forearm cradle: the blade seats in the spare slot beside the deck clamp
    fore = with_(stand(), hips_yaw=6.0, spine_yaw=-5.0, chest_yaw=-4.0, neck_pitch=-10.0,
                 head_pitch=-8.0, head_yaw=-6.0, spine_pitch=5.0)
    set_hand(fore, "L", (0.165, -0.245, 1.215), (0.60, -0.68, -0.30), (-1.0, 0.0, 0.25),
             grip=0.36, thumb=0.3)
    # the blade lies flat along the inner left forearm, hilt at the wrist beside the deck clamp
    dagger_hand(fore, (0.215, -0.212, 1.236), (-0.72, -0.63, -0.30), (0.30, -0.10, 0.95))
    out.append(keys_clip("Neuromancer_Dagger_Stow_Forearm", 22,
                         [(0.0, guard), (0.38, with_(fore, hips_yaw=2.0), "out"),
                          (0.70, fore, "smooth"), (1.0, stand(), "smooth")], tag="combat",
                         events=[(15, "dagger_forearm")]))
    return out


# --- the tendril lash ---------------------------------------------------------


def tendril_clips():
    """The right-forearm wire launcher: the outreach that opens the port, the live hold while the
    wires are out, the recoil when they reel in, and the stowed idle the arm settles into.

    The port itself is modelled geometry on the arm (`art/scripts/neuromancer/nm_tendrils.py`): the
    open happens on the device, so what the clips own is the arm that presents it — wrist turned so
    the muzzle points where he is looking, elbow level, weight on the back foot."""
    out = []
    stowed = with_(stand(), hips_yaw=4.0, spine_yaw=-3.0, shoulder_r=2.0)
    set_hand(stowed, "R", (-0.286, -0.052, 1.058), (0.10, -0.34, -1.0), (1.0, 0.05, 0.18),
             grip=0.22, thumb=0.22)

    # outreach: hand forward, palm down, so the port's face points down the line of the arm
    reach = with_(stand(), hips_z=-0.072, hips_y=-0.030, hips_pitch=1.0, hips_yaw=-15.0,
                  spine_pitch=6.0, spine_yaw=13.0, chest_pitch=2.0, chest_yaw=7.0,
                  neck_pitch=-6.0, neck_yaw=-4.0, head_pitch=-2.0, head_yaw=-3.0,
                  shoulder_r=-12.0)
    set_feet(reach, "L", 0.184, -0.132, yaw=23.0)
    set_feet(reach, "R", -0.166, 0.088, yaw=-15.0)
    set_hand(reach, "R", (-0.246, -0.452, 1.196), (0.02, -1.0, -0.14), (0.12, 0.16, -1.0),
             grip=0.14, thumb=0.18)
    set_hand(reach, "L", (0.214, -0.196, 1.118), (0.46, -0.62, -0.62), (-1.0, 0.0, 0.18),
             grip=0.5, thumb=0.38)

    # the coil before the shot: elbow drawn back, shoulder loaded
    coil = with_(reach, hips_y=0.026, hips_z=-0.098, hips_pitch=-3.0, spine_pitch=-1.0,
                 chest_pitch=-4.0, neck_pitch=3.0, head_pitch=3.0, shoulder_r=-18.0)
    set_hand(coil, "R", (-0.232, -0.286, 1.312), (0.14, -0.92, 0.34), (0.10, 0.10, -1.0),
             grip=0.16, thumb=0.2)
    out.append(keys_clip("Neuromancer_Tendril_React", 20,
                         [(0.0, stowed), (0.42, coil, "in"), (0.62, coil, "smooth"),
                          (1.0, reach, "out")],
                         tag="tendril", events=[(6, "tendril_port"), (19, "tendril_fire")]))

    def live(t):
        st = dict(reach)
        tremor = math.sin(2.0 * math.pi * t * 3.0)
        breathe = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.004 * breathe
        st["spine_pitch"] += 0.8 * breathe
        st["hrz"] += 0.006 * tremor
        st["hry"] += 0.008 * breathe
        st["hrx"] += 0.004 * math.sin(2.0 * math.pi * t * 2.0 + 1.1)
        st["head_pitch"] += 0.7 * tremor
        st["head_yaw"] += 0.9 * breathe
        st["shoulder_r"] += 0.8 * tremor
        return st

    out.append(Clip("Neuromancer_Tendril_Fire", 60, loop=True, tag="tendril", fn=live))

    # recoil: the current throws the arm back before the wires are home
    recoil = with_(reach, hips_y=0.062, hips_z=-0.126, hips_pitch=-7.0, spine_pitch=-11.0,
                   chest_pitch=-6.0, neck_pitch=9.0, head_pitch=9.0, head_yaw=-5.0,
                   shoulder_r=-6.0)
    set_feet(recoil, "L", 0.196, -0.086, pitch=-9.0, yaw=26.0)
    set_feet(recoil, "R", -0.178, 0.116, pitch=5.0, yaw=-18.0)
    set_hand(recoil, "R", (-0.318, -0.212, 1.294), (-0.34, -0.60, 0.62), (1.0, 0.0, 0.25),
             grip=0.18, thumb=0.22)
    set_hand(recoil, "L", (0.238, -0.128, 1.196), (0.42, -0.50, -0.72), (-1.0, 0.0, 0.2),
             grip=0.45, thumb=0.35)
    out.append(keys_clip("Neuromancer_Tendril_Retract", 24,
                         [(0.0, reach), (0.18, recoil, "snap"), (0.42, recoil, "smooth"),
                          (1.0, stowed, "smooth")],
                         tag="tendril", events=[(2, "tendril_retract"), (21, "tendril_stow")]))

    def stow_idle(t):
        st = dict(stowed)
        breathe = math.sin(2.0 * math.pi * t)
        shift = math.sin(2.0 * math.pi * t + 0.7)
        st["hips_z"] += 0.005 * breathe
        st["spine_pitch"] += 1.0 * breathe
        st["chest_pitch"] += 0.5 * breathe
        st["neck_pitch"] += -0.6 * breathe
        st["head_yaw"] += 1.4 * shift
        st["hrz"] += 0.005 * breathe
        st["hlz"] += 0.004 * shift
        return st

    out.append(Clip("Neuromancer_Tendril_Idle", 96, loop=True, tag="tendril", fn=stow_idle))
    return out


# --- reactions ----------------------------------------------------------------


def reaction_clips():
    out = []
    st0 = stand()
    g = with_(st0, hips_z=-0.070, spine_pitch=8.0, hips_yaw=-4.0)

    hit_f = with_(g, hips_y=0.095, hips_pitch=-11.0, spine_pitch=-15.0, chest_pitch=-8.0,
                  neck_pitch=11.0, head_pitch=14.0, head_yaw=-9.0, hips_z=-0.105,
                  hips_roll=4.0)
    set_feet(hit_f, "L", 0.190, 0.090, yaw=24.0)
    set_feet(hit_f, "R", -0.160, -0.095, yaw=-12.0)
    set_hand(hit_f, "L", (0.295, -0.115, 1.320), (0.52, -0.42, -0.35), (-1.0, 0.0, 0.2),
             grip=0.4)
    set_hand(hit_f, "R", (-0.300, -0.245, 1.235), (-0.50, -0.55, -0.30), (1.0, 0.0, 0.2),
             grip=0.3)
    out.append(keys_clip("Neuromancer_Hit_Front", 22,
                         [(0.0, g), (0.20, hit_f, "snap"), (0.45, hit_f, "smooth"),
                          (0.62, with_(g, hips_y=0.030), "out"), (1.0, g, "smooth")],
                         tag="reaction", events=[(4, "impact")]))

    hit_b = with_(g, hips_y=-0.065, hips_pitch=16.0, spine_pitch=25.0, chest_pitch=8.0,
                  neck_pitch=-17.0, head_pitch=-13.0, hips_z=-0.155, head_yaw=8.0)
    set_feet(hit_b, "L", 0.175, -0.060, yaw=22.0)
    set_feet(hit_b, "R", -0.165, 0.045, pitch=13.0, yaw=-12.0)
    set_hand(hit_b, "L", (0.235, -0.335, 1.095), (0.52, -0.70, -0.42), (-1.0, 0.0, 0.2),
             grip=0.35)
    set_hand(hit_b, "R", (-0.225, -0.310, 1.040), (-0.55, -0.65, -0.48), (1.0, 0.0, 0.2),
             grip=0.35)
    out.append(keys_clip("Neuromancer_Hit_Back", 22,
                         [(0.0, g), (0.20, hit_b, "snap"), (0.48, hit_b, "smooth"),
                          (0.68, with_(g, hips_z=-0.095), "out"), (1.0, g, "smooth")],
                         tag="reaction", events=[(4, "impact")]))

    st1 = with_(g, hips_y=0.165, hips_z=-0.150, hips_pitch=-13.0, spine_pitch=-9.0,
                spine_roll=9.0, head_yaw=-15.0, head_pitch=6.0)
    set_feet(st1, "L", 0.215, 0.190, pitch=-9.0, yaw=25.0)
    set_feet(st1, "R", -0.175, 0.095, pitch=21.0, lift=0.070, yaw=-14.0)
    set_hand(st1, "L", (0.425, 0.135, 1.265), (0.62, 0.40, -0.10), (-1.0, 0.0, 0.1),
             grip=0.2)
    set_hand(st1, "R", (-0.400, 0.065, 1.215), (-0.62, 0.25, -0.25), (1.0, 0.0, 0.1),
             grip=0.2)
    st2 = with_(st1, hips_y=0.285, hips_z=-0.215, hips_pitch=6.0, spine_pitch=8.0,
                spine_roll=-9.0, head_yaw=9.0)
    set_feet(st2, "L", 0.215, 0.320, pitch=-7.0, yaw=25.0)
    set_feet(st2, "R", -0.195, 0.225, yaw=-14.0)
    set_hand(st2, "L", (0.465, 0.055, 1.135), (0.70, 0.20, -0.50), (-1.0, 0.0, 0.1),
             grip=0.2)
    out.append(keys_clip("Neuromancer_Stagger", 46,
                         [(0.0, hit_f), (0.16, st1, "out"), (0.34, st2, "in"),
                          (0.48, with_(st1, hips_y=0.325), "out"),
                          (0.70, with_(g, hips_y=0.150, hips_z=-0.130), "smooth"),
                          (1.0, g, "smooth")], tag="reaction",
                         events=[(8, "footstep"), (20, "footstep")]))

    fall = with_(g, hips_z=-0.175, hips_pitch=-26.0, spine_pitch=-12.0, neck_pitch=14.0,
                 head_pitch=10.0, hips_y=0.105)
    set_feet(fall, "L", 0.185, -0.230, pitch=-15.0, lift=0.045, yaw=20.0)
    set_feet(fall, "R", -0.165, -0.195, pitch=-9.0, lift=0.030, yaw=-18.0)
    set_hand(fall, "L", (0.345, 0.095, 1.235), (0.62, 0.40, 0.0), (-1.0, 0.0, 0.1), grip=0.2)
    set_hand(fall, "R", (-0.335, -0.050, 1.270), (-0.62, 0.20, 0.0), (1.0, 0.0, 0.1),
             grip=0.2)
    lying = with_(g, hips_z=-0.715, hips_pitch=-80.0, hips_y=0.105, spine_pitch=-4.0,
                  chest_pitch=0.0, neck_pitch=10.0, head_pitch=10.0, hips_roll=6.0,
                  head_yaw=-11.0)
    set_feet(lying, "L", 0.195, -0.430, pitch=-8.0, yaw=18.0)
    set_feet(lying, "R", -0.175, -0.550, pitch=-6.0, yaw=-22.0)
    set_hand(lying, "L", (0.390, 0.410, 0.115), (0.52, -0.20, 0.60), (-0.4, 0.0, 1.0),
             grip=0.25)
    set_hand(lying, "R", (-0.330, 0.430, 0.135), (-0.52, 0.25, 0.55), (0.4, 0.0, 1.0),
             grip=0.3)
    out.append(keys_clip("Neuromancer_Knockdown", 48,
                         [(0.0, fall), (0.22, with_(fall, hips_z=-0.415, hips_pitch=-50.0),
                                        "in"), (0.42, lying, "snap"),
                          (0.55, with_(lying, hips_roll=2.0), "out"), (0.75, lying, "smooth"),
                          (1.0, lying, "smooth")], tag="reaction",
                         events=[(18, "impact")]))

    side = with_(lying, hips_pitch=-60.0, hips_roll=40.0, hips_z=-0.655, hips_yaw=18.0,
                 spine_pitch=10.0, head_yaw=19.0)
    set_feet(side, "L", 0.255, -0.295, pitch=10.0, yaw=30.0)
    set_feet(side, "R", -0.100, -0.295, pitch=16.0, yaw=0.0)
    set_hand(side, "L", (0.350, 0.255, 0.175), (0.42, -0.30, 0.40), (-0.5, 0.0, 1.0),
             grip=0.3)
    set_hand(side, "R", (-0.295, 0.295, 0.215), (-0.42, 0.30, 0.35), (0.5, 0.0, 1.0),
             grip=0.3)
    push = with_(g, hips_z=-0.470, hips_pitch=44.0, spine_pitch=29.0, neck_pitch=-23.0,
                 head_pitch=-11.0, hips_yaw=14.0)
    set_feet(push, "L", 0.175, -0.330, pitch=-6.0, yaw=20.0)
    set_feet(push, "R", -0.155, 0.055, pitch=33.0, lift=0.095, yaw=-10.0)
    set_hand(push, "L", (0.255, -0.330, 0.510), (0.42, -0.80, -0.20), (-1.0, 0.0, 0.4),
             grip=0.5)
    set_hand(push, "R", (-0.245, -0.255, 0.470), (-0.42, -0.72, -0.30), (1.0, 0.0, 0.4),
             grip=0.5)
    kneel = with_(g, hips_z=-0.295, hips_pitch=24.0, spine_pitch=20.0, neck_pitch=-14.0)
    set_feet(kneel, "L", 0.175, -0.195, yaw=18.0)
    set_feet(kneel, "R", -0.155, 0.155, pitch=29.0, lift=0.015, yaw=-10.0)
    out.append(keys_clip("Neuromancer_Get_Up", 56,
                         [(0.0, lying), (0.22, side, "smooth"), (0.46, push, "in"),
                          (0.70, kneel, "out"), (1.0, g, "smooth")], tag="reaction"))

    # deaths: one folds forward onto his face, one spins down onto his back
    fold = with_(g, hips_z=-0.230, hips_pitch=30.0, spine_pitch=32.0, chest_pitch=8.0,
                 neck_pitch=-14.0, head_pitch=-16.0, hips_yaw=-8.0)
    set_feet(fold, "L", 0.165, -0.045, pitch=14.0, yaw=12.0)
    set_feet(fold, "R", -0.165, 0.075, pitch=10.0, yaw=-10.0)
    set_hand(fold, "L", (0.215, -0.240, 1.020), (0.30, -0.70, -0.62), (-1.0, 0.0, 0.2),
             grip=0.2)
    set_hand(fold, "R", (-0.215, -0.215, 0.990), (-0.30, -0.70, -0.62), (1.0, 0.0, 0.2),
             grip=0.2)
    face_down = with_(fold, hips_z=-0.870, hips_pitch=86.0, hips_y=-0.140, spine_pitch=4.0,
                      chest_pitch=2.0, neck_pitch=-10.0, head_pitch=-8.0, head_yaw=24.0,
                      hips_roll=-5.0)
    set_feet(face_down, "L", 0.175, 0.560, pitch=-8.0, yaw=14.0)
    set_feet(face_down, "R", -0.165, 0.520, pitch=-6.0, yaw=-12.0)
    set_hand(face_down, "L", (0.320, -0.380, 0.055), (0.60, -0.25, -0.35), (-0.5, 0.0, -1.0),
             grip=0.15)
    set_hand(face_down, "R", (-0.310, -0.360, 0.060), (-0.60, -0.20, -0.35), (0.5, 0.0, -1.0),
             grip=0.15)
    out.append(keys_clip("Neuromancer_Death_Front", 54,
                         [(0.0, hit_f), (0.20, fold, "in"), (0.40, with_(fold, hips_z=-0.500,
                                                                         hips_pitch=58.0),
                                                          "in"),
                          (0.62, face_down, "snap"), (0.78, face_down, "smooth"),
                          (1.0, with_(face_down, hips_z=-0.880), "smooth")], tag="reaction",
                         events=[(30, "impact")]))

    spin = with_(g, hips_z=-0.185, hips_yaw=26.0, spine_yaw=-16.0, hips_roll=12.0,
                 hips_pitch=-8.0, spine_pitch=-6.0, head_yaw=18.0, neck_pitch=8.0)
    set_feet(spin, "L", 0.205, 0.145, pitch=-10.0, lift=0.060, yaw=30.0)
    set_feet(spin, "R", -0.155, -0.080, pitch=6.0, yaw=-20.0)
    set_hand(spin, "L", (0.415, 0.095, 1.330), (0.62, 0.42, 0.10), (-1.0, 0.0, 0.1),
             grip=0.15)
    set_hand(spin, "R", (-0.420, 0.045, 1.290), (-0.62, 0.32, 0.05), (1.0, 0.0, 0.1),
             grip=0.15)
    back_down = with_(g, hips_z=-0.855, hips_pitch=-88.0, hips_y=0.190, spine_pitch=4.0,
                      chest_pitch=2.0, neck_pitch=12.0, head_pitch=8.0, head_yaw=-16.0,
                      hips_roll=4.0)
    set_feet(back_down, "L", 0.185, -0.520, pitch=16.0, yaw=12.0)
    set_feet(back_down, "R", -0.170, -0.470, pitch=12.0, yaw=-14.0)
    set_hand(back_down, "L", (0.360, 0.400, 0.090), (0.55, -0.30, 0.45), (-0.4, 0.0, 1.0),
             grip=0.2)
    set_hand(back_down, "R", (-0.350, 0.380, 0.105), (-0.55, -0.25, 0.45), (0.4, 0.0, 1.0),
             grip=0.2)
    out.append(keys_clip("Neuromancer_Death_Back", 58,
                         [(0.0, hit_b), (0.20, spin, "out"),
                          (0.44, with_(spin, hips_z=-0.560, hips_pitch=-52.0), "in"),
                          (0.66, back_down, "snap"), (0.82, back_down, "smooth"),
                          (1.0, with_(back_down, hips_z=-0.865), "smooth")], tag="reaction",
                         events=[(34, "impact")]))
    return out


def manifest():
    """JSON-ready summary of the set: name, frames, duration, loop flag and event tracks."""
    out = []
    for group, clips in all_clips().items():
        for clip in clips:
            out.append({
                "name": clip.name,
                "group": group,
                "frames": clip.frames,
                "duration": round((clip.frames if clip.loop else clip.frames - 1) / 30.0, 3),
                "loop": clip.loop,
                "tag": clip.tag,
                "events": [[int(f), e] for f, e in clip.frame_events()],
            })
    return out


def all_clips():
    """Every clip in build order. Groups keep the export files small and readable."""
    groups = {
        "locomotion": locomotion_clips() + crouch_clips() + turn_clips() + start_stop_clips(),
        "traversal": traversal_clips(),
        "devices": deck_clips() + tablet_clips(),
        "hacks": sight_clips() + cloak_clips(),
        "tendril": tendril_clips(),
        "combat": dagger_clips(),
        "reactions": reaction_clips(),
    }
    return groups
