"""The Sentinel animation catalogue: every clip, its timing and its body keys.

Each clip either drives the Body directly per frame (`fn`) or is built from pose keys (`keys`),
which are complete body states blended with easing. Distances are metres, angles degrees,
armature space (+Z up, facing -Y, left +X).

Naming: Sentinel_<Group>_<Name>[_<Variant>], see docs/animation-pipeline.md.
"""

import math

import numpy as np

from sentinel_anim_rig import (
    DEG,
    FPS,
    Body,
    Foot,
    Hand,
    clamp,
    ease,
    ease_out,
    lerp,
    norm,
    smooth,
    vlerp,
)

# --- ground contact -----------------------------------------------------------
# Sole corners relative to the ankle (ankle sits 0.23 m up in the rest pose).
SOLE = np.array([[0.075, -0.23], [-0.075, -0.23], [-0.19, -0.23], [0.06, -0.20]])


def ankle_height(pitch, footprint_y=0.0):
    """Ankle height that keeps the lowest sole corner on z = 0 for a foot pitched by `pitch`."""
    p = pitch * DEG
    best = 0.0
    for y, z in SOLE:
        zz = y * math.sin(p) + z * math.cos(p)
        best = max(best, -zz)
    return best


def foot_target(side, x, y, pitch=0.0, lift=0.0, yaw=4.0, toe=0.0):
    f = Foot(side)
    f.pos = np.array([x, y, ankle_height(pitch) + lift])
    f.pitch = pitch
    f.yaw = yaw * (1.0 if side == "L" else -1.0)
    f.toe = toe
    return f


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
        "cape_windx": 0.0, "cape_windy": 0.0, "cape_windz": 0.0,
        "cape_stiff": 0.0,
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
    b.cape_wind = np.array([st["cape_windx"], st["cape_windy"], st["cape_windz"]])
    b.cape_stiff = st["cape_stiff"]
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


def set_hand(st, side, pos, fingers, palm, grip=0.3, thumb=0.3):
    pre = "hl" if side == "L" else "hr"
    st[pre + "x"], st[pre + "y"], st[pre + "z"] = pos
    st[pre + "fx"], st[pre + "fy"], st[pre + "fz"] = fingers
    st[pre + "px"], st[pre + "py"], st[pre + "pz"] = palm
    st[pre + "g"] = grip
    st[pre + "t"] = thumb


def sword_hand(st, grip_point, blade, edge, wrist_off=None):
    """Pose the right hand so the sword's grip sits at `grip_point` with the blade/edge given."""
    from sentinel_anim_rig import GRIP_POS, GRIP_ROT

    y_s = norm(np.array(blade, float))
    z_s = np.array(edge, float) - y_s * float(np.dot(edge, y_s))
    if np.linalg.norm(z_s) < 1e-6:
        z_s = np.array([0.0, 0.0, 1.0]) - y_s * y_s[2]
    z_s = norm(z_s)
    x_s = np.cross(y_s, z_s)
    sword_rot = np.column_stack([x_s, y_s, z_s])
    hand_rot = sword_rot @ GRIP_ROT.T
    wrist = np.array(grip_point, float) - hand_rot @ GRIP_POS
    set_hand(
        st,
        "R",
        wrist,
        hand_rot[:, 1],
        -hand_rot[:, 2],
        grip=0.92,
        thumb=0.8,
    )
    return st


# --- clips --------------------------------------------------------------------


class Clip:
    """One animation. `fn(t)` returns a body state; `keys` is the alternative declarative form."""

    def __init__(self, name, frames, loop=False, tag="", fn=None, keys=None, events=(), cape=None):
        self.name = name
        self.frames = frames
        self.loop = loop
        self.tag = tag
        self.fn = fn
        self.keys = keys
        self.events = list(events)
        self.cape = cape or {}

    def state(self, t):
        if self.fn is not None:
            return self.fn(t)
        return eval_keys(self.keys, t)

    def frame_events(self):
        return list(self.events)


def dir_vector(angle_deg):
    """0 = forward (-Y), 90 = left (+X)."""
    a = angle_deg * DEG
    return np.array([math.sin(a), -math.cos(a), 0.0])


# Sentinel's leg is 0.73 m from hip joint to ankle with the boot raising the ankle to 0.23 m, so a
# step can only reach about 0.42 m ahead of the hip. The cycle lengths below come from that limit:
# stance travel s = speed * duty * cycle_time stays under ~0.83 m at every pace, which is what keeps
# the feet planted instead of sliding, at the cost of a quick cadence.
STYLES = {
    "Walk": dict(frames=20, speed=2.0, duty=0.62, lift=0.075, lean=3.0, arm=0.11, bob=0.026,
                 sway=0.014, elbow=0.05, shoulder=6.0, stride=1.0, hip_yaw=6.0, hip_roll=2.5,
                 drop=0.085),
    "Jog": dict(frames=16, speed=3.1, duty=0.46, lift=0.13, lean=6.5, arm=0.19, bob=0.034,
                sway=0.010, elbow=0.14, shoulder=10.0, stride=1.0, hip_yaw=8.0, hip_roll=3.5,
                drop=0.100),
    "Run": dict(frames=14, speed=4.6, duty=0.36, lift=0.20, lean=11.0, arm=0.27, bob=0.042,
                sway=0.008, elbow=0.22, shoulder=14.0, stride=1.0, hip_yaw=10.0, hip_roll=4.0,
                drop=0.110),
    "Sprint": dict(frames=11, speed=7.4, duty=0.29, lift=0.26, lean=17.0, arm=0.33, bob=0.050,
                   sway=0.006, elbow=0.30, shoulder=18.0, stride=1.0, hip_yaw=12.0, hip_roll=4.5,
                   drop=0.120),
}

DIRECTIONS = {
    "F": 0.0, "B": 180.0, "L": 90.0, "R": -90.0,
    "FL": 45.0, "FR": -45.0, "BL": 135.0, "BR": -135.0,
}


class Locomotion:
    """Parametric directional gait: one cycle, feet on a planted-stance / swing arc."""

    def __init__(self, style="Walk", direction="F", crouch=False, combat=False):
        self.style = style
        self.p = STYLES[style]
        self.dir = DIRECTIONS[direction]
        self.d = dir_vector(self.dir)
        self.lateral = abs(math.sin(self.dir * DEG))
        self.crouch = crouch
        self.combat = combat
        # feet must reach as far as the body travels during stance
        T = self.p["frames"] / FPS
        self.s = self.p["speed"] * self.p["duty"] * T
        # strafes and backpedals keep the same stride as forward: the graph plays them at the
        # same ground speed, so a shorter stride would slide the feet (reach budget allows it)
        self.crouch_drop = 0.30 if crouch else 0.0

    def cycle_time(self):
        return self.p["frames"] / FPS

    def foot_phase(self, t, side, offset=0.0):
        foot_p = (t + offset + (0.5 if side == "R" else 0.0)) % 1.0
        duty = self.p["duty"]
        if foot_p < duty:
            u = foot_p / duty
            r = self.s * (0.5 - u)
            lift = 0.0
            if u < 0.18:
                pitch = lerp(-9.0, 0.0, smooth(u / 0.18))
            elif u < 0.70:
                pitch = 0.0
            else:
                pitch = lerp(0.0, 34.0, smooth((u - 0.70) / 0.30))
        else:
            u = (foot_p - duty) / (1.0 - duty)
            r = self.s * (-0.5 + smooth(u))
            lift = self.p["lift"] * math.sin(math.pi * min(u * 1.05, 1.0)) ** 1.1
            if u < 0.25:
                pitch = lerp(34.0, 2.0, smooth(u / 0.25))
            elif u < 0.75:
                pitch = lerp(2.0, -10.0, smooth((u - 0.25) / 0.5))
            else:
                pitch = lerp(-10.0, -9.0, smooth((u - 0.75) / 0.25))
        return r, lift, pitch

    def state(self, t):
        p = self.p
        st = S()
        c = math.cos(2.0 * math.pi * t)
        s2 = math.sin(2.0 * math.pi * t)
        c2 = math.cos(4.0 * math.pi * t)
        ground = ankle_height(0.0)
        scale = 1.0 if not self.crouch else 0.62
        # feet
        for side in ("L", "R"):
            r, lift, pitch = self.foot_phase(t, side)
            base_x = (0.132 if side == "L" else -0.132) * (1.15 if self.crouch else 1.0)
            x = base_x + self.d[0] * r
            y = self.d[1] * r
            if self.crouch:
                x = base_x + self.d[0] * r * 0.8
                y = self.d[1] * r * 0.8 + 0.06
            set_feet(st, side, x, y, pitch=pitch, lift=lift,
                     yaw=(4.0 + self.dir * 0.06) * (1.0 if side == "L" else -1.0))
        # pelvis
        st["hips_z"] = -p["drop"] - p["bob"] * c2 - self.crouch_drop
        st["hips_x"] = p["sway"] * s2 + (self.d[0] * 0.05 * c)
        st["hips_y"] = p["sway"] * c * self.d[1] * 0.5 + self.d[1] * 0.04
        st["hips_yaw"] = -p["hip_yaw"] * c + self.dir * 0.10
        st["hips_roll"] = -p["hip_roll"] * s2
        st["hips_pitch"] = p["lean"] * 0.25
        st["spine_pitch"] = p["lean"] * 0.7 + (12.0 if self.crouch else 0.0)
        st["spine_yaw"] = p["hip_yaw"] * 0.55 * c + self.dir * 0.06
        st["chest_pitch"] = p["lean"] * 0.25
        st["chest_yaw"] = p["hip_yaw"] * 0.25 * c
        st["spine_roll"] = -(p["hip_roll"] * 0.5 * s2) + (-self.d[0] * 6.0)
        st["neck_pitch"] = -p["lean"] * 0.55 - (12.0 if self.crouch else 0.0)
        st["head_pitch"] = -p["lean"] * 0.25
        st["head_yaw"] = self.dir * 0.20
        # arms swing opposite the legs
        arm = p["arm"] * scale
        elbow = p["elbow"]
        for side, sign in (("L", 1.0), ("R", -1.0)):
            swing = c * sign
            if abs(self.dir) > 30.0:
                swing *= 0.55
            wrist = np.array([
                (0.235 if side == "L" else -0.235) + self.d[0] * 0.05,
                swing * arm + 0.02,
                0.99 + elbow + 0.012 * c2 - 0.02,
            ])
            if self.crouch:
                wrist[2] -= 0.28
                wrist[1] -= 0.10
            fingers = np.array([0.15 if side == "L" else -0.15, 0.35 + swing * 0.2, -1.0])
            palm = np.array([-1.0 if side == "L" else 1.0, 0.0, 0.1])
            set_hand(st, side, wrist, fingers, palm, grip=0.28 + 0.25 * max(0.0, swing),
                     thumb=0.25)
        st["shoulder_l"] = p["shoulder"] * 0.4 * c
        st["shoulder_r"] = -p["shoulder"] * 0.4 * c
        # air resistance: the cape is dragged against the movement direction
        wind = -self.d * (p["speed"] * 0.55)
        st["cape_windx"], st["cape_windy"], st["cape_windz"] = wind[0], wind[1], -wind[2] * 0.4
        st["cape_windz"] += p["speed"] * 0.22
        st["cape_stiff"] = clamp(p["speed"] / 12.0)
        return st


def keys_clip(name, frames, keys, loop=False, tag="", events=(), cape=None):
    keys = [(t, s, e) for (t, s, e, *rest) in [(k[0], k[1], k[2] if len(k) > 2 else "smooth") for k in keys]]
    return Clip(name, frames, loop=loop, tag=tag, keys=keys, events=events, cape=cape)


def with_(st, **kw):
    out = dict(st)
    out.update(kw)
    return out


# --- shared poses -------------------------------------------------------------


def neutral():
    return S()


def guard_state(t=0.0):
    st = S(
        hips_z=-0.055, hips_yaw=-14.0, hips_pitch=2.0, hips_roll=-2.0,
        spine_pitch=8.0, spine_yaw=13.0, chest_yaw=7.0, chest_pitch=2.0,
        head_yaw=-8.0, head_pitch=-3.0, neck_pitch=-3.0,
        shoulder_l=4.0, shoulder_r=-3.0,
        cape_windx=0.0, cape_windy=0.4, cape_windz=0.1, cape_stiff=0.15,
    )
    set_feet(st, "L", 0.205, 0.075, pitch=0.0, yaw=26.0)
    set_feet(st, "R", -0.155, -0.145, pitch=0.0, yaw=-14.0)
    sword_hand(st, (-0.155, -0.355, 1.095), (-0.30, -1.0, 0.40), (0.0, 0.35, -1.0))
    set_hand(st, "L", (0.135, -0.285, 1.265), (0.55, -1.0, -0.18), (-1.0, 0.05, 0.2),
             grip=0.5, thumb=0.5)
    return st


def sheathed_state():
    """Relaxed stand with the sword slung hilt-at-right-shoulder and both hands low at the sides."""
    st = S(hips_z=-0.012, spine_pitch=1.5)
    set_feet(st, "L", 0.135, -0.02, pitch=0.0, yaw=7.0)
    set_feet(st, "R", -0.135, 0.02, pitch=0.0, yaw=-7.0)
    set_hand(st, "L", (0.255, -0.10, 1.03), (0.35, -0.55, -1.0), (-1.0, 0.0, 0.15),
             grip=0.3, thumb=0.3)
    set_hand(st, "R", (-0.255, 0.015, 1.005), (-0.12, 0.3, -1.0), (1.0, 0.0, 0.1),
             grip=0.28, thumb=0.25)
    return st


def two_hand(st, grip_point, blade, edge, spread=0.135):
    """Right hand on the hilt, left hand stacked below it on the pommel."""
    sword_hand(st, grip_point, blade, edge)
    b = norm(np.array(blade, float))
    left_grip = np.array(grip_point, float) - b * spread
    from sentinel_anim_rig import GRIP_POS, GRIP_ROT

    y_s = b
    z_s = norm(np.array(edge, float) - y_s * float(np.dot(edge, y_s)))
    x_s = np.cross(y_s, z_s)
    sword_rot = np.column_stack([x_s, y_s, z_s])
    hand_rot = sword_rot @ GRIP_ROT.T
    wrist = left_grip - hand_rot @ np.array([-GRIP_POS[0], GRIP_POS[1], GRIP_POS[2]])
    set_hand(st, "L", wrist, hand_rot[:, 1], hand_rot[:, 2], grip=0.95, thumb=0.6)
    return st


# --- locomotion clips ---------------------------------------------------------


def locomotion_clips():
    out = []
    for style in ("Walk", "Jog", "Run", "Sprint"):
        for d in ("F", "B", "L", "R", "FL", "FR", "BL", "BR"):
            loc = Locomotion(style, d)
            frames = loc.p["frames"]
            events = [(0, "footstep"), (frames // 2, "footstep")] if d in ("F", "B") else []
            out.append(Clip("Sentinel_%s_%s" % (style, d), frames, loop=True, tag="locomotion",
                            fn=loc.state, events=events))
    sh = sheathed_state()

    def idle(t):
        st = dict(sh)
        w = math.sin(2.0 * math.pi * t)
        w_slow = math.sin(2.0 * math.pi * t + 1.7)
        breathe = math.sin(2.0 * math.pi * t * 2.0)
        st["hips_x"] += 0.020 * w
        st["hips_z"] += -0.004 + 0.006 * breathe
        st["hips_roll"] += -1.5 * w
        st["spine_roll"] += 1.0 * w
        st["spine_pitch"] += 1.2 * breathe
        st["head_yaw"] += 4.0 * w_slow
        st["head_pitch"] += 0.8 * breathe
        st["hlx"] += 0.012 * w
        st["hly"] += 0.010 * w_slow
        st["hlz"] += 0.006 * breathe
        st["hrx"] += 0.010 * w
        st["hrz"] += 0.005 * breathe
        st["flz"] = ankle_height(0.0) - min(0.0, 0.006 * w)
        st["frz"] = ankle_height(0.0) - min(0.0, -0.006 * w)
        st["cape_windx"] = 0.15 * w_slow
        st["cape_windy"] = 0.10 + 0.06 * breathe
        st["cape_windz"] = 0.05
        return st

    out.append(Clip("Sentinel_Idle", 132, loop=True, tag="locomotion", fn=idle,
                    events=[(0, "settle")]))
    return out


def combat_locomotion_clips():
    out = []
    for style in ("Walk", "Jog", "Run"):
        for d in ("F", "B", "L", "R"):
            loc = Locomotion(style, d, combat=True)

            def fn(t, loc=loc):
                st = loc.state(t)
                g = guard_state()
                for k in ("hlx", "hly", "hlz", "hlfx", "hlfy", "hlfz", "hlpx", "hlpy", "hlpz",
                          "hlg", "hlt", "hrx", "hry", "hrz", "hrfx", "hrfy", "hrfz", "hrpx",
                          "hrpy", "hrpz", "hrg", "hrt", "neck_pitch", "head_pitch", "head_yaw",
                          "shoulder_l", "shoulder_r", "cape_stiff"):
                    st[k] = g[k]
                sway = st["hips_z"]
                for pre in ("hl", "hr"):
                    st[pre + "z"] += sway * 0.8
                st["spine_yaw"] = g["spine_yaw"] * 0.7 + st["spine_yaw"] * 0.5
                st["hips_yaw"] = g["hips_yaw"] * 0.55 + st["hips_yaw"] * 0.5
                st["chest_yaw"] = g["chest_yaw"] + st["chest_yaw"] * 0.4
                return st

            out.append(Clip("Sentinel_Combat_%s_%s" % (style, d), loc.p["frames"], loop=True,
                            tag="combat", fn=fn))
    return out


def crouch_clips():
    out = []
    base = S(hips_z=-0.34, hips_pitch=6.0, spine_pitch=20.0, chest_pitch=4.0, neck_pitch=-16.0,
             head_pitch=-8.0)
    set_feet(base, "L", 0.175, 0.03, yaw=9.0)
    set_feet(base, "R", -0.175, -0.03, yaw=-9.0)
    set_hand(base, "L", (0.24, -0.18, 0.80), (0.2, -0.7, -1.0), (-1.0, 0.0, 0.1), grip=0.4)
    set_hand(base, "R", (-0.24, -0.22, 0.78), (-0.2, -0.7, -1.0), (1.0, 0.0, 0.1), grip=0.4)
    base["cape_stiff"] = 0.1

    def idle(t):
        st = dict(base)
        breathe = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.008 * breathe
        st["spine_pitch"] += 1.2 * breathe
        st["head_yaw"] = 5.0 * math.sin(2.0 * math.pi * (t * 0.5 + 0.1))
        st["hlx"] += 0.006 * breathe
        return st

    out.append(Clip("Sentinel_Crouch_Idle", 96, loop=True, tag="locomotion", fn=idle))
    for d, frames in (("F", 26), ("B", 30), ("L", 28), ("R", 28)):
        loc = Locomotion("Walk", d, crouch=True)
        loc.p = dict(loc.p)
        loc.p["frames"] = frames
        loc.p["speed"] = 2.0
        loc.p["duty"] = 0.66
        loc.p["lift"] = 0.05
        loc.p["bob"] = 0.012
        loc.p["arm"] = 0.05
        T = frames / FPS
        loc.s = 2.0 * 0.66 * T * (0.62 if abs(loc.dir) < 1 else 0.5)

        def fn(t, loc=loc):
            st = loc.state(t)
            st.update({k: v for k, v in base.items() if k.startswith(("hl", "hr"))})
            st["spine_pitch"] = base["spine_pitch"] + 2.0
            st["neck_pitch"] = base["neck_pitch"]
            st["head_pitch"] = base["head_pitch"]
            st["cape_stiff"] = 0.12
            return st

        out.append(Clip("Sentinel_Crouch_%s" % d, frames, loop=True, tag="locomotion", fn=fn))
    return out


def turn_clips():
    out = []
    for side, sign in (("L", 1.0), ("R", -1.0)):
        pivot = "L" if side == "L" else "R"
        other = "R" if side == "L" else "L"
        k0 = sheathed_state()
        k1 = with_(k0, hips_yaw=-14.0 * sign, spine_yaw=8.0 * sign, head_yaw=26.0 * sign,
                   hips_z=-0.06, spine_pitch=4.0)
        set_feet(k1, pivot, 0.14 * sign, 0.0, pitch=10.0, yaw=16.0 * sign)
        set_feet(k1, other, -0.14 * sign, 0.0, pitch=2.0, yaw=-6.0 * sign)
        k2 = with_(k1, hips_yaw=-34.0 * sign, spine_yaw=14.0 * sign, head_yaw=40.0 * sign,
                   hips_z=-0.10, spine_pitch=8.0, head_pitch=4.0)
        set_feet(k2, pivot, 0.14 * sign, -0.02, pitch=24.0, yaw=22.0 * sign)
        set_feet(k2, other, -0.15 * sign, 0.10, pitch=0.0, lift=0.06, yaw=-2.0 * sign)
        k3 = with_(k0, hips_yaw=-6.0 * sign, head_yaw=6.0 * sign)
        out.append(keys_clip("Sentinel_Turn_%s" % side, 26,
                             [(0.0, k0), (0.30, k1, "smooth"), (0.55, k2, "in"),
                              (0.78, k3, "out"), (1.0, k0, "smooth")],
                             tag="locomotion", cape={"wind": (0.0, 0.4 * sign, 0.0)}))
    return out


def start_stop_clips():
    out = []
    stand = sheathed_state()
    lean = with_(stand, hips_z=-0.05, hips_y=0.04, spine_pitch=12.0, hips_pitch=6.0,
                 neck_pitch=-6.0)
    set_feet(lean, "L", 0.135, -0.06, pitch=-8.0, yaw=6.0)
    set_feet(lean, "R", -0.135, 0.12, pitch=26.0, lift=0.05, yaw=-6.0)
    push = with_(stand, hips_z=-0.10, hips_y=0.02, hips_pitch=8.0, spine_pitch=18.0,
                 neck_pitch=-12.0, hips_yaw=-4.0)
    set_feet(push, "L", 0.135, -0.26, pitch=-12.0, yaw=6.0)
    set_feet(push, "R", -0.135, 0.30, pitch=34.0, lift=0.06, yaw=-6.0)
    # the graph hands back to `locomotion`, which resumes Sentinel_Walk_F at its frame 0: the
    # last key of a start and the first key of a stop are that exact pose so the seam does not pop
    stride = Locomotion("Walk", "F").state(0.0)
    out.append(keys_clip("Sentinel_Start", 16,
                         [(0.0, stand), (0.35, lean, "in"), (0.6, push, "snap"),
                          (1.0, stride, "out")], tag="locomotion"))

    skid = with_(stand, hips_z=-0.16, hips_pitch=-6.0, spine_pitch=-4.0, spine_roll=6.0,
                 neck_pitch=8.0, head_pitch=6.0)
    set_feet(skid, "L", 0.20, -0.22, pitch=-18.0, yaw=14.0)
    set_feet(skid, "R", -0.19, 0.10, pitch=10.0, yaw=-12.0)
    set_hand(skid, "L", (0.45, 0.10, 1.28), (0.6, 0.4, 0.2), (-1, 0, 0), grip=0.2)
    set_hand(skid, "R", (-0.44, -0.08, 1.20), (-0.7, -0.3, 0.1), (1, 0, 0), grip=0.2)
    upright = with_(stand, hips_z=-0.04, spine_pitch=4.0)
    out.append(keys_clip("Sentinel_Stop", 24,
                         [(0.0, stride), (0.30, skid, "out"), (0.62, upright, "smooth"),
                          (1.0, stand, "smooth")], tag="locomotion"))
    # a heavier stop, planted wide with a hand out for balance
    skid2 = with_(skid, hips_z=-0.26, hips_pitch=-12.0, spine_roll=-10.0, head_yaw=12.0)
    set_feet(skid2, "L", 0.26, -0.34, pitch=-22.0, yaw=20.0)
    set_feet(skid2, "R", -0.26, 0.06, pitch=6.0, yaw=-20.0)
    set_hand(skid2, "L", (0.52, -0.05, 1.05), (0.6, -0.3, -0.4), (-1, 0, 0), grip=0.15)
    set_hand(skid2, "R", (-0.50, 0.06, 1.02), (-0.7, 0.2, -0.4), (1, 0, 0), grip=0.15)
    out.append(keys_clip("Sentinel_Stop_Hard", 28,
                         [(0.0, stride), (0.24, skid2, "out"), (0.55, skid, "smooth"),
                          (0.8, upright, "smooth"), (1.0, stand, "smooth")], tag="locomotion"))
    return out


# --- traversal ----------------------------------------------------------------


def traversal_clips():
    out = []
    stand = sheathed_state()

    # --- jump takeoff ---
    crouch = with_(stand, hips_z=-0.21, hips_pitch=12.0, spine_pitch=24.0, neck_pitch=-16.0)
    set_feet(crouch, "L", 0.135, -0.03, pitch=-4.0, yaw=7.0)
    set_feet(crouch, "R", -0.135, 0.03, pitch=-4.0, yaw=-7.0)
    set_hand(crouch, "L", (0.25, 0.24, 0.90), (0.1, 0.7, -0.7), (-1, 0, 0.1), grip=0.3)
    set_hand(crouch, "R", (-0.25, 0.26, 0.88), (-0.1, 0.7, -0.7), (1, 0, 0.1), grip=0.3)
    launch = with_(stand, hips_z=0.07, hips_pitch=4.0, spine_pitch=4.0, neck_pitch=-4.0,
                   head_pitch=-6.0)
    set_feet(launch, "L", 0.13, -0.05, pitch=28.0, yaw=6.0)
    set_feet(launch, "R", -0.13, 0.05, pitch=28.0, yaw=-6.0)
    set_hand(launch, "L", (0.22, -0.30, 1.42), (0.2, -0.5, -0.8), (-1, 0, 0.2), grip=0.25)
    set_hand(launch, "R", (-0.22, -0.30, 1.42), (-0.2, -0.5, -0.8), (1, 0, 0.2), grip=0.25)
    rise = with_(stand, hips_z=0.17, hips_pitch=6.0, spine_pitch=8.0, neck_pitch=-6.0,
                 head_pitch=-8.0)
    set_feet(rise, "L", 0.145, -0.20, pitch=36.0, lift=0.16, yaw=6.0)
    set_feet(rise, "R", -0.135, 0.16, pitch=44.0, lift=0.10, yaw=-6.0)
    set_hand(rise, "L", (0.30, -0.14, 1.50), (0.4, -0.2, -0.8), (-1, 0, 0.3), grip=0.2)
    set_hand(rise, "R", (-0.30, -0.10, 1.48), (-0.4, -0.2, -0.8), (1, 0, 0.3), grip=0.2)
    out.append(keys_clip("Sentinel_Jump_Start", 14,
                         [(0.0, stand), (0.30, crouch, "in"), (0.58, launch, "snap"),
                          (1.0, rise, "out")], tag="traversal",
                         cape={"wind": (0.0, 0.6, 1.4)}))

    # --- airborne loop ---
    air = with_(stand, hips_z=0.10, hips_pitch=-4.0, spine_pitch=6.0, neck_pitch=-4.0,
                head_pitch=-4.0)
    set_feet(air, "L", 0.155, -0.24, pitch=30.0, lift=0.20, yaw=8.0)
    set_feet(air, "R", -0.145, 0.22, pitch=38.0, lift=0.16, yaw=-8.0)
    set_hand(air, "L", (0.34, -0.10, 1.44), (0.4, -0.1, -0.9), (-1, 0, 0.3), grip=0.22)
    set_hand(air, "R", (-0.34, -0.06, 1.42), (-0.4, -0.1, -0.9), (1, 0, 0.3), grip=0.22)

    def air_fn(t, air=air):
        st = dict(air)
        w = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.012 * w
        st["hlz"] += 0.02 * w
        st["hrz"] -= 0.02 * w
        st["hlx"] += 0.012 * w
        st["hrx"] -= 0.012 * w
        st["spine_pitch"] += 1.5 * w
        st["cape_windz"] += 2.2 + 0.8 * w
        return st

    out.append(Clip("Sentinel_Airborne", 28, loop=True, tag="traversal", fn=air_fn,
                    cape={"wind": (0.0, 0.6, 2.4)}))

    # --- landings ---
    reach = with_(air, hips_z=0.06)
    set_feet(reach, "L", 0.14, -0.06, pitch=-6.0, lift=0.02, yaw=6.0)
    set_feet(reach, "R", -0.14, 0.05, pitch=-6.0, lift=0.02, yaw=-6.0)
    soft = with_(stand, hips_z=-0.16, hips_pitch=10.0, spine_pitch=20.0, neck_pitch=-12.0)
    set_feet(soft, "L", 0.15, -0.08, pitch=0.0, yaw=8.0)
    set_feet(soft, "R", -0.15, 0.06, pitch=0.0, yaw=-8.0)
    set_hand(soft, "L", (0.34, -0.16, 1.16), (0.5, -0.4, -0.7), (-1, 0, 0.2), grip=0.25)
    set_hand(soft, "R", (-0.34, -0.16, 1.14), (-0.5, -0.4, -0.7), (1, 0, 0.2), grip=0.25)
    out.append(keys_clip("Sentinel_Land_Soft", 18,
                         [(0.0, reach), (0.22, with_(soft, hips_z=-0.05), "out"),
                          (0.45, soft, "smooth"), (0.75, with_(stand, hips_z=-0.06), "smooth"),
                          (1.0, stand, "smooth")], tag="traversal",
                         events=[(4, "footstep")], cape={"wind": (0.0, -0.9, 0.4)}))

    hard = with_(stand, hips_z=-0.44, hips_pitch=18.0, spine_pitch=42.0, chest_pitch=6.0,
                 neck_pitch=-18.0, head_pitch=-10.0, hips_yaw=-6.0)
    set_feet(hard, "L", 0.19, -0.18, pitch=4.0, yaw=14.0)
    set_feet(hard, "R", -0.19, 0.10, pitch=16.0, yaw=-16.0)
    set_hand(hard, "L", (0.30, -0.28, 0.80), (0.4, -0.6, -0.7), (-1, 0, 0.2), grip=0.15)
    set_hand(hard, "R", (-0.32, -0.34, 0.82), (-0.4, -0.7, -0.5), (1, 0, 0.3), grip=0.1)
    out.append(keys_clip("Sentinel_Land_Hard", 30,
                         [(0.0, with_(reach, hips_z=0.12)), (0.14, with_(hard, hips_z=-0.10), "out"),
                          (0.32, hard, "out"), (0.55, with_(hard, hips_z=-0.30, spine_pitch=30.0), "smooth"),
                          (0.80, with_(stand, hips_z=-0.10, spine_pitch=10.0), "smooth"),
                          (1.0, stand, "smooth")], tag="traversal",
                         events=[(4, "footstep")], cape={"wind": (0.0, -1.4, 0.2)}))

    # --- vault over a waist-high obstacle (0.9 m) ---
    run_in = with_(stand, hips_z=-0.06, hips_pitch=8.0, spine_pitch=12.0, neck_pitch=-8.0)
    set_feet(run_in, "L", 0.135, -0.18, pitch=6.0, yaw=5.0)
    set_feet(run_in, "R", -0.135, 0.22, pitch=20.0, lift=0.12, yaw=-5.0)
    plant = with_(stand, hips_z=-0.12, hips_pitch=26.0, spine_pitch=30.0, chest_pitch=8.0,
                  hips_yaw=-10.0, neck_pitch=-24.0)
    set_feet(plant, "L", 0.16, -0.10, pitch=-6.0, yaw=6.0)
    set_feet(plant, "R", -0.16, 0.26, pitch=26.0, lift=0.16, yaw=-6.0)
    set_hand(plant, "L", (0.16, -0.46, 0.94), (0.2, -0.8, -0.4), (-1, 0, 0.4), grip=0.1)
    set_hand(plant, "R", (-0.30, -0.10, 1.18), (-0.4, -0.4, -0.6), (1, 0, 0.2), grip=0.2)
    over = with_(plant, hips_z=0.28, hips_pitch=48.0, spine_pitch=44.0, chest_pitch=6.0,
                 hips_yaw=-30.0, hips_roll=16.0, neck_pitch=-30.0, head_yaw=18.0)
    set_feet(over, "L", 0.34, -0.02, pitch=10.0, lift=0.42, yaw=30.0)
    set_feet(over, "R", -0.12, 0.30, pitch=28.0, lift=0.36, yaw=-20.0)
    set_hand(over, "L", (0.14, -0.40, 1.10), (0.2, -0.6, -0.6), (-1, 0, 0.3), grip=0.1)
    set_hand(over, "R", (-0.36, 0.14, 1.24), (-0.5, 0.2, -0.6), (1, 0, 0.2), grip=0.2)
    clear = with_(over, hips_z=0.16, hips_pitch=26.0, spine_pitch=24.0, hips_yaw=-14.0,
                  hips_roll=6.0, neck_pitch=-14.0)
    set_feet(clear, "L", 0.16, -0.30, pitch=-12.0, lift=0.10, yaw=8.0)
    set_feet(clear, "R", -0.14, 0.20, pitch=10.0, lift=0.30, yaw=-8.0)
    set_hand(clear, "L", (0.36, -0.10, 1.20), (0.4, -0.2, -0.6), (-1, 0, 0.2), grip=0.2)
    set_hand(clear, "R", (-0.34, 0.04, 1.16), (-0.4, 0.0, -0.6), (1, 0, 0.2), grip=0.2)
    out.append(keys_clip("Sentinel_Vault", 36,
                         [(0.0, run_in), (0.22, plant, "snap"), (0.44, over, "in"),
                          (0.66, clear, "out"), (0.85, soft, "smooth"), (1.0, stand, "smooth")],
                         tag="traversal", events=[(24, "footstep")],
                         cape={"wind": (0.0, -1.2, 1.2)}))

    # --- mantle a 1.6 m ledge ---
    look = with_(stand, spine_pitch=-4.0, neck_pitch=-14.0, head_pitch=-10.0, hips_z=-0.05)
    set_feet(look, "L", 0.14, -0.08, pitch=6.0, yaw=6.0)
    set_feet(look, "R", -0.14, 0.06, pitch=6.0, yaw=-6.0)
    reach_pose = with_(stand, hips_z=0.02, spine_pitch=6.0, neck_pitch=-12.0, head_pitch=-10.0)
    set_feet(reach_pose, "L", 0.13, -0.06, pitch=32.0, lift=0.04, yaw=6.0)
    set_feet(reach_pose, "R", -0.13, 0.04, pitch=32.0, lift=0.04, yaw=-6.0)
    set_hand(reach_pose, "L", (0.21, -0.16, 1.70), (0.1, -0.5, -0.2), (-1, 0, 0.1), grip=0.95)
    set_hand(reach_pose, "R", (-0.21, -0.16, 1.70), (-0.1, -0.5, -0.2), (1, 0, 0.1), grip=0.95)
    hang = with_(stand, hips_z=-0.40, hips_pitch=-6.0, spine_pitch=4.0, neck_pitch=-10.0,
                 head_pitch=-6.0)
    set_feet(hang, "L", 0.12, -0.14, pitch=18.0, yaw=5.0)
    set_feet(hang, "R", -0.12, 0.06, pitch=18.0, yaw=-5.0)
    set_hand(hang, "L", (0.21, -0.14, 1.64), (0.1, -0.5, -0.1), (-1, 0, 0.1), grip=0.95)
    set_hand(hang, "R", (-0.21, -0.14, 1.64), (-0.1, -0.5, -0.1), (1, 0, 0.1), grip=0.95)
    pull = with_(hang, hips_z=-0.16, hips_pitch=8.0, spine_pitch=14.0, neck_pitch=-6.0)
    set_feet(pull, "L", 0.13, -0.16, pitch=20.0, yaw=5.0)
    set_feet(pull, "R", -0.13, 0.02, pitch=20.0, yaw=-5.0)
    set_hand(pull, "L", (0.20, -0.20, 1.58), (0.1, -0.6, -0.1), (-1, 0, 0.1), grip=0.95)
    set_hand(pull, "R", (-0.20, -0.20, 1.58), (-0.1, -0.6, -0.1), (1, 0, 0.1), grip=0.95)
    knee = with_(pull, hips_z=0.10, hips_pitch=20.0, spine_pitch=26.0, neck_pitch=-16.0,
                 hips_yaw=8.0)
    set_feet(knee, "L", 0.16, -0.34, pitch=-8.0, lift=0.52, yaw=10.0)
    set_feet(knee, "R", -0.13, 0.05, pitch=26.0, lift=0.02, yaw=-6.0)
    set_hand(knee, "L", (0.24, -0.40, 1.40), (0.2, -0.7, -0.3), (-1, 0, 0.2), grip=0.6)
    set_hand(knee, "R", (-0.26, -0.30, 1.44), (-0.2, -0.6, -0.3), (1, 0, 0.2), grip=0.5)
    up = with_(stand, hips_z=0.06, hips_pitch=16.0, spine_pitch=22.0, neck_pitch=-14.0)
    set_feet(up, "L", 0.15, -0.26, pitch=6.0, yaw=8.0)
    set_feet(up, "R", -0.14, 0.06, pitch=14.0, yaw=-8.0)
    set_hand(up, "L", (0.28, -0.30, 1.24), (0.2, -0.6, -0.6), (-1, 0, 0.2), grip=0.3)
    set_hand(up, "R", (-0.28, -0.24, 1.20), (-0.2, -0.6, -0.6), (1, 0, 0.2), grip=0.3)
    out.append(keys_clip("Sentinel_Mantle", 64,
                         [(0.0, look), (0.12, reach_pose, "out"), (0.30, hang, "smooth"),
                          (0.52, pull, "in"), (0.70, knee, "smooth"), (0.85, up, "out"),
                          (1.0, stand, "smooth")], tag="traversal",
                         cape={"wind": (0.0, -0.6, 0.6)}))

    # --- ledge hang idle ---
    def hang_fn(t, hang=hang):
        st = dict(hang)
        w = math.sin(2.0 * math.pi * t)
        st["hips_x"] += 0.012 * w
        st["hips_roll"] += 1.6 * w
        st["hips_z"] += 0.008 * math.sin(4.0 * math.pi * t)
        st["flx"] += 0.02 * w
        st["frx"] -= 0.02 * w
        st["fly"] += 0.05 * math.sin(2.0 * math.pi * t + 0.7)
        st["fry"] += 0.05 * math.sin(2.0 * math.pi * t + 0.9)
        return st

    out.append(Clip("Sentinel_Ledge_Hang_Idle", 96, loop=True, tag="traversal", fn=hang_fn,
                    cape={"wind": (0.0, 0.2, 0.1)}))

    # --- climb up from the hang ---
    out.append(keys_clip("Sentinel_Climb_Up", 56,
                         [(0.0, hang), (0.20, with_(pull, hips_z=-0.22), "in"),
                          (0.42, pull, "in"), (0.62, knee, "smooth"),
                          (0.84, up, "out"), (1.0, stand, "smooth")], tag="traversal"))

    # --- sprint slide ---
    sprint = Locomotion("Sprint", "F")
    skid_in = with_(stand, hips_z=-0.14, hips_pitch=16.0, spine_pitch=22.0, neck_pitch=-16.0)
    set_feet(skid_in, "L", 0.14, -0.22, pitch=-10.0, yaw=6.0)
    set_feet(skid_in, "R", -0.14, 0.20, pitch=24.0, lift=0.10, yaw=-6.0)
    low = with_(stand, hips_z=-0.62, hips_pitch=-22.0, spine_pitch=-8.0, spine_roll=-8.0,
                chest_pitch=-4.0, neck_pitch=16.0, head_pitch=10.0, hips_yaw=10.0)
    set_feet(low, "L", 0.20, -0.46, pitch=-24.0, yaw=10.0)
    set_feet(low, "R", -0.16, 0.12, pitch=36.0, yaw=-14.0)
    set_hand(low, "L", (0.34, 0.26, 0.70), (0.4, 0.6, -0.6), (-1, 0, 0.2), grip=0.15)
    set_hand(low, "R", (-0.30, -0.24, 1.02), (-0.4, -0.5, -0.5), (1, 0, 0.2), grip=0.2)
    slide_hold = with_(low, hips_z=-0.58, hips_pitch=-18.0, hips_yaw=6.0)
    rise = with_(stand, hips_z=-0.24, hips_pitch=18.0, spine_pitch=26.0, neck_pitch=-16.0)
    set_feet(rise, "L", 0.16, -0.30, pitch=0.0, yaw=8.0)
    set_feet(rise, "R", -0.15, 0.16, pitch=26.0, lift=0.06, yaw=-8.0)
    out.append(keys_clip("Sentinel_Sprint_Slide", 46,
                         [(0.0, sprint.state(0.0)), (0.14, skid_in, "in"), (0.28, low, "snap"),
                          (0.55, slide_hold, "smooth"), (0.76, rise, "out"),
                          (1.0, stand, "smooth")], tag="traversal",
                         cape={"wind": (0.0, -1.6, 1.0)}))

    # --- freefall ---
    spread = with_(stand, hips_z=0.02, hips_pitch=-10.0, spine_pitch=4.0, neck_pitch=-8.0,
                   head_pitch=-6.0)
    set_feet(spread, "L", 0.30, -0.10, pitch=26.0, yaw=18.0)
    set_feet(spread, "R", -0.30, -0.10, pitch=26.0, yaw=-18.0)
    set_hand(spread, "L", (0.58, -0.10, 1.50), (0.7, -0.3, 0.2), (-1, 0, 0.2), grip=0.1)
    set_hand(spread, "R", (-0.58, -0.10, 1.50), (-0.7, -0.3, 0.2), (1, 0, 0.2), grip=0.1)

    def spread_fn(t, spread=spread):
        st = dict(spread)
        w = math.sin(2.0 * math.pi * t)
        w2 = math.sin(2.0 * math.pi * t * 2.0 + 0.8)
        st["hips_z"] += 0.02 * w
        st["hips_roll"] += 2.2 * w
        st["hips_pitch"] += 2.0 * w2
        st["hlz"] += 0.03 * w
        st["hrz"] -= 0.03 * w
        st["cape_windz"] = 5.0 + 1.4 * w
        st["cape_windy"] = 1.2
        return st

    out.append(Clip("Sentinel_Freefall_Spread", 84, loop=True, tag="traversal", fn=spread_fn,
                    cape={"wind": (0.0, 1.2, 5.0)}, ))
    dive = with_(stand, hips_z=0.0, hips_pitch=74.0, spine_pitch=6.0, chest_pitch=4.0,
                 neck_pitch=-34.0, head_pitch=-18.0)
    set_feet(dive, "L", 0.10, 0.38, pitch=24.0, yaw=6.0)
    set_feet(dive, "R", -0.10, 0.36, pitch=24.0, yaw=-6.0)
    set_hand(dive, "L", (0.30, -0.13, 1.26), (0.4, 0.7, -0.2), (-1, 0, 0.2), grip=0.15)
    set_hand(dive, "R", (-0.30, -0.13, 1.24), (-0.4, 0.7, -0.2), (1, 0, 0.2), grip=0.15)

    def dive_fn(t, dive=dive):
        st = dict(dive)
        w = math.sin(2.0 * math.pi * t)
        st["hips_roll"] += 1.4 * w
        st["flz"] += 0.02 * w
        st["frz"] -= 0.02 * w
        st["cape_windz"] = 4.0 + 0.8 * w
        return st

    out.append(Clip("Sentinel_Freefall_Dive", 72, loop=True, tag="traversal", fn=dive_fn,
                    cape={"wind": (0.0, 0.6, 4.0)}))
    return out


# --- sword combat -------------------------------------------------------------


def combat_clips():
    out = []
    g = guard_state()
    sh = sheathed_state()

    # --- draw / sheathe -------------------------------------------------------
    to_hip = with_(g, hips_yaw=-4.0, spine_yaw=18.0, hips_z=-0.07, head_yaw=-14.0)
    set_feet(to_hip, "L", 0.19, 0.06, yaw=22.0)
    set_feet(to_hip, "R", -0.14, -0.10, yaw=-10.0)
    # the hand meets the hilt exactly where the sheathed sword sits
    from sentinel_anim_rig import SHEATH_BLADE, SHEATH_EDGE, SHEATH_GRIP

    on_hilt = with_(to_hip, spine_pitch=6.0, neck_pitch=-6.0)
    sword_hand(on_hilt, SHEATH_GRIP, SHEATH_BLADE, SHEATH_EDGE)
    draw_pull = with_(g, hips_yaw=-18.0, spine_yaw=6.0, hips_z=-0.05)
    sword_hand(draw_pull, (-0.36, 0.10, 1.72), (-0.28, -0.42, 0.86), (0.0, 0.9, 0.2))
    set_hand(draw_pull, "L", (0.16, -0.18, 1.28), (0.5, -0.6, -0.3), (-1, 0, 0.2), grip=0.45)
    draw_sweep = with_(g, hips_yaw=-24.0, spine_yaw=22.0)
    sword_hand(draw_sweep, (-0.30, -0.34, 1.40), (-0.45, -0.75, 0.5), (0.0, 0.5, -1.0))
    set_hand(draw_sweep, "L", (0.16, -0.30, 1.30), (0.5, -0.9, -0.2), (-1, 0, 0.2), grip=0.5)
    out.append(keys_clip("Sentinel_Draw", 34,
                         [(0.0, sh), (0.20, on_hilt, "out"), (0.42, draw_pull, "in"),
                          (0.68, draw_sweep, "out"), (1.0, g, "smooth")], tag="sword",
                         events=[(7, "sword_hand")], cape={"wind": (0.0, 0.4, 0.2)}))
    sheathe_up = with_(g, hips_yaw=-20.0, spine_yaw=16.0, hips_z=-0.04)
    sword_hand(sheathe_up, (-0.24, -0.26, 1.50), (-0.12, -0.30, 0.95), (0.0, 1.0, 0.2))
    sheathe_to_back = with_(to_hip, spine_pitch=4.0)
    sword_hand(sheathe_to_back, (-0.30, 0.18, 1.68), (0.10, 0.30, 0.95), (0.0, 0.9, 0.1))
    sheathe_at = with_(on_hilt, hips_z=-0.03)
    out.append(keys_clip("Sentinel_Sheathe", 38,
                         [(0.0, g), (0.24, sheathe_up, "smooth"),
                          (0.52, sheathe_to_back, "in"), (0.70, sheathe_at, "smooth"),
                          (0.86, with_(sh, hips_z=-0.02), "smooth"), (1.0, sh, "smooth")],
                         tag="sword", events=[(24, "sword_hip")]))

    # --- combat idle ----------------------------------------------------------
    def combat_idle(t):
        st = dict(g)
        w = math.sin(2.0 * math.pi * t)
        w2 = math.sin(2.0 * math.pi * t * 2.0 + 1.1)
        st["hips_z"] += 0.010 * w2
        st["hips_x"] += 0.008 * w
        st["spine_pitch"] += 1.4 * w2
        st["head_yaw"] += 3.0 * math.sin(2.0 * math.pi * t * 0.5)
        st["hrz"] += 0.012 * w2
        st["hlz"] += 0.010 * w
        st["hlx"] += 0.008 * w
        return st

    out.append(Clip("Sentinel_Combat_Idle", 96, loop=True, tag="sword", fn=combat_idle))

    # --- light combo ----------------------------------------------------------
    l1_wind = with_(g, hips_yaw=-32.0, spine_yaw=-6.0, chest_yaw=-14.0, head_yaw=-24.0,
                    hips_z=-0.06, spine_pitch=6.0)
    set_feet(l1_wind, "L", 0.20, 0.06, yaw=24.0)
    set_feet(l1_wind, "R", -0.17, -0.18, yaw=-6.0)
    sword_hand(l1_wind, (-0.34, -0.06, 1.36), (-0.62, 0.62, 0.48), (0.0, 0.4, -1.0))
    set_hand(l1_wind, "L", (0.10, -0.30, 1.32), (0.4, -0.9, -0.2), (-1, 0, 0.2), grip=0.5)
    l1_hit = with_(g, hips_yaw=6.0, spine_yaw=26.0, chest_yaw=16.0, head_yaw=6.0,
                   hips_z=-0.08, spine_pitch=10.0, hips_roll=-4.0)
    set_feet(l1_hit, "L", 0.21, -0.02, yaw=26.0)
    set_feet(l1_hit, "R", -0.16, -0.14, yaw=-16.0)
    sword_hand(l1_hit, (-0.06, -0.46, 1.20), (0.80, -0.56, 0.20), (0.0, -0.2, -1.0))
    set_hand(l1_hit, "L", (0.24, -0.10, 1.24), (0.6, -0.3, -0.6), (-1, 0, 0.2), grip=0.55)
    l1_follow = with_(g, hips_yaw=26.0, spine_yaw=34.0, chest_yaw=18.0, head_yaw=22.0,
                      hips_z=-0.07, spine_pitch=8.0)
    set_feet(l1_follow, "L", 0.21, 0.04, yaw=26.0)
    set_feet(l1_follow, "R", -0.14, -0.10, yaw=-18.0)
    sword_hand(l1_follow, (0.14, -0.34, 1.12), (0.86, 0.20, -0.20), (0.0, -0.4, -0.9))
    set_hand(l1_follow, "L", (0.30, 0.02, 1.20), (0.6, 0.2, -0.7), (-1, 0, 0.2), grip=0.5)
    out.append(keys_clip("Sentinel_Attack_L1", 24,
                         [(0.0, g), (0.20, l1_wind, "out"), (0.40, l1_hit, "snap"),
                          (0.55, l1_follow, "out"), (0.78, with_(g, hips_yaw=-4.0), "smooth"),
                          (1.0, g, "smooth")], tag="sword",
                         events=[(9, "hit")], cape={"wind": (0.0, 0.6, 0.0)}))

    l2_wind = with_(g, hips_yaw=18.0, spine_yaw=34.0, chest_yaw=16.0, head_yaw=20.0,
                    hips_z=-0.05, spine_pitch=4.0, hips_roll=4.0)
    set_feet(l2_wind, "L", 0.21, 0.06, yaw=26.0)
    set_feet(l2_wind, "R", -0.15, -0.12, yaw=-10.0)
    sword_hand(l2_wind, (0.02, -0.26, 1.46), (0.52, -0.42, 0.74), (0.0, 0.8, 0.4))
    set_hand(l2_wind, "L", (0.26, -0.24, 1.20), (0.5, -0.8, -0.3), (-1, 0, 0.2), grip=0.5)
    l2_hit = with_(g, hips_yaw=-24.0, spine_yaw=-8.0, chest_yaw=-18.0, head_yaw=-26.0,
                   hips_z=-0.12, spine_pitch=16.0, hips_roll=-6.0)
    set_feet(l2_hit, "L", 0.20, 0.04, yaw=24.0)
    set_feet(l2_hit, "R", -0.19, -0.20, yaw=-6.0)
    sword_hand(l2_hit, (-0.28, -0.40, 1.06), (-0.72, -0.62, -0.32), (0.0, -0.3, -0.9))
    set_hand(l2_hit, "L", (0.16, -0.14, 1.34), (0.5, -0.5, -0.5), (-1, 0, 0.2), grip=0.5)
    l2_follow = with_(g, hips_yaw=-30.0, spine_yaw=-16.0, chest_yaw=-20.0, head_yaw=-20.0,
                      hips_z=-0.14, spine_pitch=18.0)
    sword_hand(l2_follow, (-0.30, -0.28, 0.92), (-0.60, -0.30, -0.74), (0.0, -0.4, -0.4))
    set_hand(l2_follow, "L", (0.18, -0.10, 1.30), (0.5, -0.4, -0.6), (-1, 0, 0.2), grip=0.5)
    set_feet(l2_follow, "L", 0.20, 0.04, yaw=24.0)
    set_feet(l2_follow, "R", -0.19, -0.18, yaw=-6.0)
    out.append(keys_clip("Sentinel_Attack_L2", 26,
                         [(0.0, l1_follow), (0.22, l2_wind, "out"), (0.44, l2_hit, "snap"),
                          (0.58, l2_follow, "out"), (0.80, with_(g, hips_yaw=-18.0), "smooth"),
                          (1.0, g, "smooth")], tag="sword",
                         events=[(11, "hit")], cape={"wind": (0.0, 0.6, 0.0)}))

    l3_coil = with_(g, hips_yaw=-30.0, spine_yaw=-12.0, chest_yaw=-10.0, head_yaw=-18.0,
                    hips_z=-0.16, spine_pitch=20.0, hips_roll=-6.0)
    set_feet(l3_coil, "L", 0.19, 0.08, yaw=22.0)
    set_feet(l3_coil, "R", -0.20, -0.22, yaw=-8.0)
    set_hand(l3_coil, "L", (0.20, -0.26, 1.20), (0.4, -0.7, -0.5), (-1, 0, 0.2), grip=0.5)
    out.append(keys_clip("Sentinel_Attack_L3", 32,
                         [(0.0, l2_follow), (0.24, l3_coil, "out"),
                          (0.40, with_(l3_coil, hips_z=-0.20, hips_yaw=-34.0), "smooth"),
                          (0.56, with_(g, hips_yaw=18.0, spine_yaw=28.0, chest_yaw=16.0,
                                       hips_z=-0.02, spine_pitch=-4.0, head_yaw=14.0,
                                       hips_pitch=-6.0), "snap"),
                          (0.72, with_(g, hips_yaw=22.0, spine_yaw=32.0, hips_z=-0.04), "smooth"),
                          (1.0, g, "smooth")], tag="sword",
                         events=[(17, "hit")], cape={"wind": (0.0, 0.5, 0.2)}))
    out[-1].keys[2] = (0.56, _rise_slash(), "snap")

    # --- heavy overhead -------------------------------------------------------
    oh_wind = with_(g, hips_z=-0.02, hips_pitch=-6.0, spine_pitch=-10.0, neck_pitch=8.0,
                    head_pitch=10.0, hips_yaw=-10.0, spine_yaw=4.0)
    set_feet(oh_wind, "L", 0.20, 0.10, yaw=26.0)
    set_feet(oh_wind, "R", -0.16, -0.20, pitch=6.0, yaw=-12.0)
    two_hand(oh_wind, (-0.10, 0.12, 1.68), (0.05, 0.52, 0.85), (0.0, 0.85, -0.5))
    oh_hit = with_(g, hips_z=-0.24, hips_pitch=24.0, spine_pitch=34.0, chest_pitch=8.0,
                   neck_pitch=-14.0, head_pitch=-6.0, hips_yaw=4.0)
    set_feet(oh_hit, "L", 0.20, -0.26, yaw=22.0)
    set_feet(oh_hit, "R", -0.18, 0.08, pitch=18.0, lift=0.02, yaw=-12.0)
    two_hand(oh_hit, (-0.10, -0.44, 1.14), (0.0, -0.22, -0.97), (0.0, 0.97, -0.22))
    oh_follow = with_(oh_hit, hips_z=-0.30, spine_pitch=42.0, hips_pitch=30.0)
    set_feet(oh_follow, "L", 0.20, -0.28, yaw=22.0)
    set_feet(oh_follow, "R", -0.18, 0.06, pitch=20.0, yaw=-12.0)
    two_hand(oh_follow, (-0.08, -0.50, 0.96), (0.0, -0.30, -0.95), (0.0, 0.95, -0.30))
    out.append(keys_clip("Sentinel_Attack_Heavy_Overhead", 44,
                         [(0.0, g), (0.26, oh_wind, "out"),
                          (0.44, with_(oh_wind, hips_z=0.02), "smooth"),
                          (0.58, oh_hit, "snap"), (0.70, oh_follow, "out"),
                          (0.86, with_(g, spine_pitch=14.0, hips_z=-0.10), "smooth"),
                          (1.0, g, "smooth")], tag="sword", events=[(25, "hit")],
                         cape={"wind": (0.0, -0.8, 0.4)}))

    th_coil = with_(g, hips_z=-0.14, hips_yaw=-28.0, spine_yaw=-10.0, spine_pitch=10.0,
                    head_yaw=-24.0, hips_roll=-4.0)
    set_feet(th_coil, "L", 0.19, 0.12, yaw=22.0)
    set_feet(th_coil, "R", -0.20, -0.20, yaw=-8.0)
    two_hand(th_coil, (-0.30, -0.10, 1.10), (-0.10, -0.95, 0.28), (0.0, 0.28, -0.95))
    th_lunge = with_(g, hips_z=-0.18, hips_yaw=-6.0, spine_yaw=12.0, spine_pitch=18.0,
                     head_yaw=0.0, hips_pitch=8.0)
    set_feet(th_lunge, "L", 0.20, -0.34, yaw=20.0)
    set_feet(th_lunge, "R", -0.16, 0.30, pitch=26.0, lift=0.05, yaw=-10.0)
    two_hand(th_lunge, (-0.14, -0.70, 1.26), (-0.04, -0.99, 0.10), (0.0, 0.10, -0.99))
    out.append(keys_clip("Sentinel_Attack_Heavy_Thrust", 38,
                         [(0.0, g), (0.28, th_coil, "out"),
                          (0.46, with_(th_coil, hips_z=-0.18), "smooth"),
                          (0.60, th_lunge, "snap"), (0.74, th_lunge, "smooth"),
                          (0.88, with_(g, spine_pitch=12.0), "smooth"), (1.0, g, "smooth")],
                         tag="sword", events=[(23, "hit")], cape={"wind": (0.0, 0.8, 0.0)}))

    # --- block / parry / riposte ---------------------------------------------
    blk = with_(g, hips_z=-0.10, hips_yaw=-6.0, spine_yaw=14.0, spine_pitch=6.0, head_yaw=-4.0)
    set_feet(blk, "L", 0.19, -0.02, yaw=26.0)
    set_feet(blk, "R", -0.17, -0.20, yaw=-14.0)
    two_hand(blk, (-0.16, -0.34, 1.28), (0.15, -0.30, 0.94), (0.0, 0.94, 0.30), spread=0.10)
    def block_idle(t):
        st = dict(blk)
        w = math.sin(2.0 * math.pi * t)
        st["hips_z"] += 0.006 * w
        st["hrz"] += 0.008 * w
        st["hlz"] += 0.008 * w
        st["spine_pitch"] += 0.8 * w
        return st

    out.append(Clip("Sentinel_Block_Idle", 72, loop=True, tag="sword", fn=block_idle))
    recoil = with_(blk, hips_z=-0.16, hips_y=0.12, spine_pitch=-6.0, chest_pitch=-4.0,
                   neck_pitch=6.0, head_pitch=8.0)
    set_feet(recoil, "L", 0.19, 0.02, yaw=26.0)
    set_feet(recoil, "R", -0.17, -0.14, yaw=-14.0)
    two_hand(recoil, (-0.16, -0.24, 1.24), (0.20, -0.22, 0.95), (0.0, 0.95, 0.25), spread=0.10)
    out.append(keys_clip("Sentinel_Block_Impact", 20,
                         [(0.0, blk), (0.18, recoil, "snap"), (0.45, with_(blk, hips_z=-0.12), "out"),
                          (1.0, blk, "smooth")], tag="sword", events=[(3, "block")],
                         cape={"wind": (0.0, 1.4, 0.2)}))

    par_wind = with_(g, hips_yaw=10.0, spine_yaw=20.0, hips_z=-0.08, head_yaw=8.0)
    set_feet(par_wind, "L", 0.20, 0.02, yaw=26.0)
    set_feet(par_wind, "R", -0.16, -0.16, yaw=-12.0)
    sword_hand(par_wind, (-0.10, -0.34, 1.16), (0.30, -0.72, -0.62), (0.0, -0.6, 0.6))
    set_hand(par_wind, "L", (0.16, -0.26, 1.24), (0.5, -0.8, -0.3), (-1, 0, 0.2), grip=0.5)
    par_snap = with_(par_wind, hips_yaw=-16.0, spine_yaw=2.0, chest_yaw=-8.0, hips_z=-0.06,
                     spine_pitch=4.0, head_yaw=-14.0)
    sword_hand(par_snap, (-0.30, -0.30, 1.44), (-0.52, -0.34, 0.78), (0.0, 0.9, 0.3))
    set_hand(par_snap, "L", (0.24, -0.14, 1.20), (0.5, -0.4, -0.5), (-1, 0, 0.2), grip=0.5)
    out.append(keys_clip("Sentinel_Parry", 24,
                         [(0.0, g), (0.18, par_wind, "out"), (0.32, par_snap, "snap"),
                          (0.60, with_(g, hips_yaw=-12.0), "smooth"), (1.0, g, "smooth")],
                         tag="sword", events=[(8, "parry")]))

    rip = with_(g, hips_z=-0.20, hips_yaw=-4.0, spine_yaw=8.0, spine_pitch=16.0,
                hips_pitch=8.0, head_yaw=2.0)
    set_feet(rip, "L", 0.20, -0.36, yaw=20.0)
    set_feet(rip, "R", -0.16, 0.26, pitch=28.0, lift=0.04, yaw=-12.0)
    two_hand(rip, (-0.06, -0.62, 1.34), (0.05, -0.98, 0.18), (0.0, 0.18, -0.98), spread=0.10)
    out.append(keys_clip("Sentinel_Riposte", 30,
                         [(0.0, par_snap), (0.22, with_(g, hips_yaw=-10.0, hips_z=-0.10), "smooth"),
                          (0.44, rip, "snap"), (0.62, rip, "smooth"),
                          (0.82, with_(g, spine_pitch=10.0), "smooth"), (1.0, g, "smooth")],
                         tag="sword", events=[(14, "hit")]))

    # --- dodge roll / backstep ------------------------------------------------
    roll_tuck = with_(g, hips_z=-0.34, hips_pitch=26.0, spine_pitch=34.0, neck_pitch=-26.0,
                      hips_yaw=-10.0)
    set_feet(roll_tuck, "L", 0.16, -0.10, pitch=8.0, yaw=12.0)
    set_feet(roll_tuck, "R", -0.14, 0.06, pitch=18.0, yaw=-8.0)
    def roll_pose(pitch_deg, z, curl, yaw=0.0):
        # the body turns over the shoulders, so the arms tuck against the chest instead of
        # reaching for a fixed world point: an absolute hand target here is out of reach and
        # the head would sweep below the floor (see validate_sentinel_animations.py)
        st = with_(g, hips_pitch=pitch_deg, hips_z=z, spine_pitch=34.0 * curl,
                   chest_pitch=14.0 * curl, neck_pitch=-30.0 * curl, hips_yaw=yaw,
                   head_pitch=-10.0 * curl)
        set_feet(st, "L", 0.15, -0.30 * curl, pitch=30.0, lift=0.30 * curl + 0.02, yaw=12.0)
        set_feet(st, "R", -0.14, -0.24 * curl, pitch=30.0, lift=0.26 * curl + 0.02, yaw=-8.0)
        set_hand(st, "L", (0.22, -0.16, 0.92), (0.4, -0.6, -0.5), (-1, 0, 0.2), grip=0.7)
        sword_hand(st, (-0.22, -0.12, 0.90), (-0.3, -0.7, -0.6), (0, 0.5, -0.8))
        return st

    out.append(keys_clip("Sentinel_Dodge_Roll", 34,
                         [(0.0, g), (0.14, roll_tuck, "in"),
                          (0.30, roll_pose(120.0, -0.17, 1.0), "linear"),
                          (0.46, roll_pose(240.0, -0.19, 1.0), "linear"),
                          (0.62, roll_pose(340.0, -0.14, 0.6), "linear"),
                          (0.78, with_(g, hips_z=-0.16, spine_pitch=18.0), "out"),
                          (1.0, g, "smooth")], tag="sword", cape={"wind": (0.0, -1.0, 0.4)}))

    back_air = with_(g, hips_z=0.02, hips_y=0.16, hips_pitch=-12.0, spine_pitch=-4.0,
                     neck_pitch=-2.0)
    set_feet(back_air, "L", 0.19, 0.16, pitch=24.0, lift=0.14, yaw=24.0)
    set_feet(back_air, "R", -0.16, 0.10, pitch=30.0, lift=0.12, yaw=-14.0)
    sword_hand(back_air, (-0.18, -0.30, 1.24), (-0.2, -0.6, 0.77), (0, 0.77, 0.6))
    set_hand(back_air, "L", (0.22, -0.20, 1.30), (0.4, -0.8, -0.2), (-1, 0, 0.2), grip=0.5)
    out.append(keys_clip("Sentinel_Backstep", 24,
                         [(0.0, g), (0.22, back_air, "snap"),
                          (0.55, with_(g, hips_y=0.10, hips_z=-0.08), "out"), (1.0, g, "smooth")],
                         tag="sword", events=[(12, "footstep")]))

    # --- takedowns ------------------------------------------------------------
    tk_reach = with_(g, hips_z=-0.10, hips_pitch=8.0, spine_pitch=16.0, hips_yaw=-4.0,
                     neck_pitch=-10.0, head_pitch=-6.0)
    set_feet(tk_reach, "L", 0.20, -0.16, yaw=22.0)
    set_feet(tk_reach, "R", -0.16, -0.10, yaw=-12.0)
    set_hand(tk_reach, "L", (0.08, -0.52, 1.44), (0.2, -1.0, -0.1), (-1, 0, 0.2), grip=0.95,
             thumb=0.7)
    sword_hand(tk_reach, (-0.26, -0.16, 1.12), (-0.3, -0.6, 0.7), (0, 0.7, 0.6))
    tk_pull = with_(tk_reach, hips_z=-0.20, spine_pitch=26.0, hips_pitch=14.0, head_pitch=-10.0)
    set_hand(tk_pull, "L", (0.10, -0.36, 1.10), (0.2, -0.9, -0.4), (-1, 0, 0.1), grip=0.95,
             thumb=0.7)
    set_feet(tk_pull, "L", 0.18, -0.06, yaw=22.0)
    set_feet(tk_pull, "R", -0.16, -0.06, pitch=20.0, lift=0.06, yaw=-12.0)
    tk_stab = with_(tk_pull, hips_z=-0.34, spine_pitch=40.0, hips_pitch=22.0, head_pitch=-16.0)
    set_feet(tk_stab, "R", -0.16, -0.10, pitch=0.0, yaw=-12.0)
    set_hand(tk_stab, "L", (0.14, -0.30, 0.86), (0.2, -0.8, -0.5), (-1, 0, 0.1), grip=0.95,
             thumb=0.7)
    two_hand(tk_stab, (-0.08, -0.40, 1.18), (-0.05, -0.32, -0.95), (0.0, 0.95, -0.32),
             spread=0.10)
    out.append(keys_clip("Sentinel_Takedown_Front", 92,
                         [(0.0, g), (0.16, tk_reach, "out"), (0.34, tk_pull, "in"),
                          (0.52, tk_stab, "snap"), (0.62, with_(tk_stab, hips_z=-0.30), "smooth"),
                          (0.80, with_(g, spine_pitch=16.0, hips_z=-0.14), "smooth"),
                          (1.0, g, "smooth")], tag="sword", events=[(50, "hit")],
                         cape={"wind": (0.0, -0.6, 0.2)}))

    bk_reach = with_(g, hips_z=-0.06, spine_pitch=10.0, hips_yaw=-16.0, spine_yaw=22.0,
                     head_yaw=-10.0)
    set_feet(bk_reach, "L", 0.20, 0.02, yaw=24.0)
    set_feet(bk_reach, "R", -0.16, -0.16, yaw=-12.0)
    set_hand(bk_reach, "L", (-0.02, -0.44, 1.62), (0.0, -1.0, 0.05), (-1, 0, 0.1), grip=0.95,
             thumb=0.7)
    sword_hand(bk_reach, (-0.28, -0.20, 1.20), (-0.4, -0.5, 0.6), (0, 0.6, 0.5))
    bk_clamp = with_(bk_reach, hips_z=-0.10, spine_pitch=-6.0, neck_pitch=6.0, hips_yaw=-24.0)
    set_hand(bk_clamp, "L", (-0.02, -0.36, 1.66), (0.0, -1.0, 0.1), (-1, 0, 0.1), grip=0.95,
             thumb=0.7)
    bk_cut = with_(bk_clamp, hips_yaw=-8.0, spine_yaw=6.0, spine_pitch=6.0, hips_z=-0.12)
    sword_hand(bk_cut, (-0.22, -0.34, 1.50), (-0.94, -0.24, 0.24), (0.0, 0.24, -0.94))
    out.append(keys_clip("Sentinel_Takedown_Back", 92,
                         [(0.0, g), (0.18, bk_reach, "out"), (0.36, bk_clamp, "in"),
                          (0.54, bk_cut, "snap"), (0.66, bk_cut, "smooth"),
                          (0.82, with_(g, hips_yaw=-14.0), "smooth"), (1.0, g, "smooth")],
                         tag="sword", events=[(52, "hit")], cape={"wind": (0.0, 0.4, 0.0)}))
    return out


def _rise_slash():
    """The rising cut of the light combo's third hit."""
    from sentinel_anim_rig import GRIP_POS, GRIP_ROT

    st = with_(guard_state(), hips_z=-0.02, hips_yaw=16.0, spine_yaw=26.0, chest_yaw=12.0,
               spine_pitch=-6.0, hips_pitch=-4.0, head_yaw=12.0, head_pitch=4.0)
    set_feet(st, "L", 0.21, -0.06, yaw=24.0)
    set_feet(st, "R", -0.18, 0.10, pitch=24.0, lift=0.04, yaw=-12.0)
    sword_hand(st, (-0.02, -0.40, 1.42), (0.62, -0.52, 0.58), (0.0, 0.7, 0.7))
    set_hand(st, "L", (0.28, -0.06, 1.16), (0.6, 0.1, -0.7), (-1, 0, 0.2), grip=0.5)
    return st


# --- reactions ----------------------------------------------------------------


def reaction_clips():
    out = []
    g = guard_state()
    hit_f = with_(g, hips_y=0.09, hips_pitch=-10.0, spine_pitch=-16.0, chest_pitch=-8.0,
                  neck_pitch=10.0, head_pitch=14.0, head_yaw=-10.0, hips_z=-0.08,
                  hips_roll=4.0)
    set_feet(hit_f, "L", 0.20, 0.10, yaw=26.0)
    set_feet(hit_f, "R", -0.16, -0.10, yaw=-12.0)
    set_hand(hit_f, "L", (0.30, -0.12, 1.34), (0.5, -0.4, -0.3), (-1, 0, 0.2), grip=0.4)
    sword_hand(hit_f, (-0.28, -0.22, 1.24), (-0.5, -0.4, 0.7), (0, 0.7, 0.5))
    out.append(keys_clip("Sentinel_Hit_Front", 22,
                         [(0.0, g), (0.20, hit_f, "snap"), (0.45, hit_f, "smooth"),
                          (0.62, with_(g, hips_y=0.03), "out"), (1.0, g, "smooth")],
                         tag="reaction", events=[(4, "impact")]))

    hit_b = with_(g, hips_y=-0.06, hips_pitch=16.0, spine_pitch=26.0, chest_pitch=8.0,
                  neck_pitch=-18.0, head_pitch=-14.0, hips_z=-0.14, head_yaw=8.0)
    set_feet(hit_b, "L", 0.19, -0.06, yaw=24.0)
    set_feet(hit_b, "R", -0.17, 0.04, pitch=14.0, yaw=-12.0)
    set_hand(hit_b, "L", (0.24, -0.34, 1.10), (0.5, -0.7, -0.4), (-1, 0, 0.2), grip=0.35)
    sword_hand(hit_b, (-0.20, -0.30, 0.96), (-0.3, -0.5, -0.5), (0, -0.5, -0.5))
    out.append(keys_clip("Sentinel_Hit_Back", 22,
                         [(0.0, g), (0.20, hit_b, "snap"), (0.48, hit_b, "smooth"),
                          (0.68, with_(g, hips_z=-0.08), "out"), (1.0, g, "smooth")],
                         tag="reaction", events=[(4, "impact")]))

    st1 = with_(g, hips_y=0.18, hips_z=-0.14, hips_pitch=-14.0, spine_pitch=-10.0,
                spine_roll=10.0, head_yaw=-16.0, head_pitch=6.0)
    set_feet(st1, "L", 0.22, 0.20, pitch=-10.0, yaw=26.0)
    set_feet(st1, "R", -0.18, 0.10, pitch=22.0, lift=0.08, yaw=-14.0)
    set_hand(st1, "L", (0.44, 0.14, 1.30), (0.6, 0.4, -0.1), (-1, 0, 0.1), grip=0.2)
    sword_hand(st1, (-0.32, -0.14, 1.36), (-0.4, -0.2, 0.86), (0, 0.86, 0.3))
    st2 = with_(st1, hips_y=0.30, hips_z=-0.20, hips_pitch=6.0, spine_pitch=8.0,
                spine_roll=-10.0, head_yaw=10.0)
    set_feet(st2, "L", 0.22, 0.34, pitch=-8.0, yaw=26.0)
    set_feet(st2, "R", -0.20, 0.24, pitch=0.0, yaw=-14.0)
    set_hand(st2, "L", (0.48, 0.06, 1.16), (0.7, 0.2, -0.5), (-1, 0, 0.1), grip=0.2)
    out.append(keys_clip("Sentinel_Stagger", 46,
                         [(0.0, hit_f), (0.16, st1, "out"), (0.34, st2, "in"),
                          (0.48, with_(st1, hips_y=0.34), "out"),
                          (0.70, with_(g, hips_y=0.16, hips_z=-0.12), "smooth"),
                          (1.0, g, "smooth")], tag="reaction",
                         events=[(8, "footstep"), (20, "footstep")]))

    fall = with_(g, hips_z=-0.16, hips_pitch=-26.0, spine_pitch=-12.0, neck_pitch=14.0,
                 head_pitch=10.0, hips_y=0.10)
    set_feet(fall, "L", 0.19, -0.24, pitch=-16.0, lift=0.05, yaw=20.0)
    set_feet(fall, "R", -0.17, -0.20, pitch=-10.0, lift=0.03, yaw=-18.0)
    set_hand(fall, "L", (0.36, 0.10, 1.26), (0.6, 0.4, 0.0), (-1, 0, 0.1), grip=0.2)
    sword_hand(fall, (-0.34, -0.06, 1.30), (-0.4, 0.2, 0.86), (0, 0.86, 0.2))
    lying = with_(g, hips_z=-0.72, hips_pitch=-80.0, hips_y=0.10, spine_pitch=-4.0,
                  chest_pitch=0.0, neck_pitch=10.0, head_pitch=10.0, hips_roll=6.0,
                  head_yaw=-12.0)
    set_feet(lying, "L", 0.20, -0.44, pitch=-8.0, yaw=18.0)
    set_feet(lying, "R", -0.18, -0.56, pitch=-6.0, yaw=-22.0)
    set_hand(lying, "L", (0.40, 0.42, 0.12), (0.5, -0.2, 0.6), (-0.4, 0, 1.0), grip=0.25)
    sword_hand(lying, (-0.32, 0.44, 0.14), (-0.5, 0.2, 0.4), (0, 0.8, -0.3))
    out.append(keys_clip("Sentinel_Knockdown", 48,
                         [(0.0, fall), (0.22, with_(fall, hips_z=-0.42, hips_pitch=-50.0), "in"),
                          (0.42, lying, "snap"), (0.55, with_(lying, hips_roll=2.0), "out"),
                          (0.75, lying, "smooth"), (1.0, lying, "smooth")],
                         tag="reaction", events=[(18, "impact")],
                         cape={"wind": (0.0, 0.8, -0.4)}))

    side = with_(lying, hips_pitch=-60.0, hips_roll=40.0, hips_z=-0.66, hips_yaw=18.0,
                 spine_pitch=10.0, head_yaw=20.0)
    set_feet(side, "L", 0.26, -0.30, pitch=10.0, yaw=30.0)
    set_feet(side, "R", -0.10, -0.30, pitch=16.0, yaw=0.0)
    set_hand(side, "L", (0.36, 0.26, 0.18), (0.4, -0.3, 0.4), (-0.5, 0, 1.0), grip=0.3)
    sword_hand(side, (-0.30, 0.30, 0.22), (-0.4, 0.3, 0.6), (0, 0.8, -0.3))
    push = with_(g, hips_z=-0.48, hips_pitch=44.0, spine_pitch=30.0, neck_pitch=-24.0,
                 head_pitch=-12.0, hips_yaw=14.0)
    set_feet(push, "L", 0.18, -0.34, pitch=-6.0, yaw=20.0)
    set_feet(push, "R", -0.16, 0.06, pitch=34.0, lift=0.10, yaw=-10.0)
    set_hand(push, "L", (0.26, -0.34, 0.52), (0.4, -0.8, -0.2), (-1, 0, 0.4), grip=0.5)
    sword_hand(push, (-0.30, -0.24, 0.62), (-0.3, -0.5, -0.4), (0, -0.4, -0.5))
    kneel = with_(g, hips_z=-0.30, hips_pitch=24.0, spine_pitch=20.0, neck_pitch=-14.0)
    set_feet(kneel, "L", 0.18, -0.20, pitch=0.0, yaw=18.0)
    set_feet(kneel, "R", -0.16, 0.16, pitch=30.0, lift=0.02, yaw=-10.0)
    out.append(keys_clip("Sentinel_Get_Up", 56,
                         [(0.0, lying), (0.22, side, "smooth"), (0.46, push, "in"),
                          (0.70, kneel, "out"), (1.0, g, "smooth")], tag="reaction"))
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
        "combat": combat_clips() + combat_locomotion_clips(),
        "reactions": reaction_clips(),
    }
    return groups
