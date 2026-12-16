"""The WARDEN enemy animation catalogue: every clip, its timing and its body keys, for all four
archetypes.

One generator set, four profiles. A profile carries the archetype's weight and posture (stance
width, hip drop, lean, cadence, recoil, breathing) and the way it carries its weapon, so the cast
shares one pipeline and still reads as four different bodies:

    SCOUT     quick and loose   - narrow stance, forward chest, fast cadence, gun loose at the hip
    GUNNER    slow and planted  - wide stance, low hips, heavy gun braced high, long settles
    MARKSMAN  precise and still - narrow stance, upright, minimal sway, cheek-weld aim
    OFFICER   upright and commanding - chest up, chin level, low-ready, slow deliberate scan

Clips are in place, 30 fps, root motion off: only the hips translate. The gun is authored in chest
space (grip point, muzzle direction, weapon up) and both hands are solved off the weapon's sockets,
so the weapon stays in the hands in every clip and the magazine rides the left hand through a reload.

Naming: `<Archetype>_<Group>_<Name>[_<Variant>]`, mirroring `Sentinel_<Group>_<Name>`.
"""

import math

import numpy as np

import locomotion_standard as L
from sentinel_anim_rig import DEG, FPS, clamp, ease, ease_out, lerp, norm, smooth
from warden_anim_rig import SOCKET_MAG, ankle_height, foot_target

# --- shared numbers ------------------------------------------------------------

EIGHT = {"F": 0.0, "B": 180.0, "L": 90.0, "R": -90.0,
         "FL": 45.0, "FR": -45.0, "BL": 135.0, "BR": -135.0}
CARDINAL = ("F", "B", "L", "R")


# --- archetype profiles --------------------------------------------------------


class Profile:
    """Everything that makes one archetype's motion its own."""

    def __init__(self, key, arch, **kw):
        self.key = key            # Action prefix: Scout_, Gunner_, Marksman_, Officer_
        self.arch = arch          # asset folder under game/assets/characters/enemies/
        self.scale = 1.0
        self.walk_speed = 2.2
        self.jog_speed = 3.2
        self.run_speed = 4.4
        self.walk_frames = 20
        self.jog_frames = 16
        self.run_frames = 14
        self.duty = {"walk": 0.56, "jog": 0.44, "run": 0.34}
        self.lift = {"walk": 0.07, "jog": 0.12, "run": 0.19}
        self.lean = {"walk": 3.0, "jog": 6.0, "run": 10.0}
        self.bob = {"walk": 0.024, "jog": 0.032, "run": 0.040}
        self.sway = {"walk": 0.014, "jog": 0.011, "run": 0.008}
        self.hip_yaw = {"walk": 6.0, "jog": 8.0, "run": 10.0}
        self.hip_roll = {"walk": 2.4, "jog": 3.2, "run": 3.8}
        # posture
        self.hips_drop = 0.020
        self.stance = 0.145
        self.foot_yaw = 8.0
        self.spine_bias = 0.0
        self.chest_bias = 0.0
        self.neck_bias = 0.0
        self.head_bias = 0.0
        self.shoulder_bias = 0.0
        self.hunch = 0.0
        # weapon
        self.carry = ((-0.17, -0.15, 1.07), (0.10, -0.88, -0.46), (0.0, 0.15, 1.0))
        self.aim = ((-0.145, -0.225, 1.445), (0.05, -1.0, 0.02), (-0.02, 0.0, 1.0))
        self.crouch_carry = ((-0.15, -0.20, 0.96), (0.10, -0.92, -0.34), (0.0, 0.1, 1.0))
        self.recoil_pitch = 6.0
        self.recoil_back = 0.026
        self.recoil_roll = 2.0
        self.burst_pitch = 8.5
        # life
        self.breath = 0.007
        self.breath_rate = 1.0     # cycles per idle loop
        self.scan = 0.0            # head scan amplitude in degrees
        self.weight_shift = 0.012
        self.crouch_drop = 0.30
        # measured off each archetype's own rest skeleton (Hips, LeftUpperLeg, LeftFoot in
        # enemies_animations.blend) - the locomotion standard needs them to size the stride
        self.hip = 0.960
        self.ankle = 0.230
        self.leg = 0.730
        self.hip_x = 0.145
        self.hips_bias = 0.0
        self.turn_frames = 28
        self.support = 0.125
        self.death_style = "collapse"
        self.extra_clips = ()      # archetype-only clip builders
        # where the game keeps the numbers this profile has to agree with: the speed caps on the
        # archetype resource and the gait blend points in the animation tree
        self.definition = None
        self.tree = None
        self.speeds = {}
        for k, v in kw.items():
            setattr(self, k, v)
        if self.definition:
            self.speeds = L.game_speeds(self.definition, self.tree)
            self.walk_speed = self.speeds["Walk"]
            self.jog_speed = self.speeds["Jog"]
            self.run_speed = self.speeds["Run"]


PROFILES = {
    "scout": Profile(
        "Scout", "scout",
        scale=0.97, definition="game/combat/archetypes/scout.tres",
        tree="game/scenes/enemies/scout_animation_tree.tres",
        walk_frames=18, jog_frames=14, run_frames=12,
        hips_drop=0.022, stance=0.148, foot_yaw=9.0, spine_bias=4.0, chest_bias=2.0,
        neck_bias=-3.0, hunch=3.0,
        carry=((-0.116, -0.140, 1.172), (0.30, -0.82, -0.48), (0.0, 0.2, 1.0)),
        aim=((-0.145, -0.210, 1.645), (0.06, -1.0, 0.01), (-0.03, 0.0, 1.0)),
        crouch_carry=((-0.114, -0.170, 1.180), (0.30, -0.86, -0.40), (0.0, 0.15, 1.0)),
        recoil_pitch=6.5, recoil_back=0.030, recoil_roll=2.6, burst_pitch=9.0,
        breath=0.009, breath_rate=3.0, scan=4.0, weight_shift=0.020,
        crouch_drop=0.29, turn_frames=26, hip=0.931, ankle=0.223, leg=0.709, hip_x=0.148,
    ),
    "gunner": Profile(
        "Gunner", "gunner",
        scale=1.04, definition="game/combat/archetypes/gunner.tres",
        tree="game/scenes/enemies/gunner_animation_tree.tres",
        walk_frames=22, jog_frames=18, run_frames=16,
        duty={"walk": 0.60, "jog": 0.48, "run": 0.38},
        lift={"walk": 0.055, "jog": 0.10, "run": 0.16},
        lean={"walk": 2.0, "jog": 4.0, "run": 7.0},
        bob={"walk": 0.020, "jog": 0.028, "run": 0.034},
        sway={"walk": 0.018, "jog": 0.015, "run": 0.012},
        hip_yaw={"walk": 4.5, "jog": 6.0, "run": 8.0},
        hip_roll={"walk": 3.0, "jog": 3.6, "run": 4.2},
        hips_drop=0.045, stance=0.195, foot_yaw=13.0, spine_bias=-1.5, chest_bias=-2.0,
        neck_bias=2.0, head_bias=1.0, shoulder_bias=5.0, hunch=6.0,
        carry=((-0.118, -0.170, 1.240), (0.12, -1.00, -0.10), (0.0, 0.0, 1.0)),
        aim=((-0.150, -0.190, 1.645), (0.04, -1.0, 0.0), (-0.02, 0.0, 1.0)),
        crouch_carry=((-0.096, -0.190, 1.224), (0.12, -0.99, -0.14), (0.0, 0.0, 1.0)),
        recoil_pitch=8.5, recoil_back=0.042, recoil_roll=3.2, burst_pitch=11.0,
        breath=0.012, breath_rate=2.0, scan=3.0, weight_shift=0.024,
        crouch_drop=0.34, turn_frames=34, hip=0.998, ankle=0.239, leg=0.760, hip_x=0.150,
    ),
    "marksman": Profile(
        "Marksman", "marksman",
        scale=1.02, definition="game/combat/archetypes/marksman.tres",
        tree="game/scenes/enemies/marksman_animation_tree.tres",
        walk_frames=20, jog_frames=16, run_frames=14,
        hips_drop=0.016, stance=0.152, foot_yaw=6.0, spine_bias=1.0, chest_bias=1.0,
        neck_bias=-2.0, head_bias=-1.0,
        carry=((-0.104, -0.160, 1.244), (0.20, -0.84, 0.50), (0.0, 0.0, 1.0)),
        aim=((-0.140, -0.215, 1.655), (0.03, -1.0, 0.02), (-0.02, 0.0, 1.0)),
        crouch_carry=((-0.102, -0.180, 1.244), (0.18, -0.88, 0.42), (0.0, 0.0, 1.0)),
        recoil_pitch=4.5, recoil_back=0.018, recoil_roll=1.2, burst_pitch=6.0,
        breath=0.004, breath_rate=1.0, scan=1.5, weight_shift=0.008,
        crouch_drop=0.33, turn_frames=30, hip=0.979, ankle=0.235, leg=0.745, hip_x=0.152,
    ),
    "id_officer": Profile(
        "Officer", "id_officer",
        scale=1.06, definition="game/combat/archetypes/id_officer.tres",
        tree="game/scenes/enemies/id_officer_animation_tree.tres",
        walk_frames=20, jog_frames=16, run_frames=14,
        hips_drop=0.014, stance=0.150, foot_yaw=10.0, spine_bias=-2.0, chest_bias=-3.0,
        neck_bias=-1.0, head_bias=-2.0, shoulder_bias=-2.0,
        carry=((-0.086, -0.150, 1.208), (0.28, -0.84, -0.46), (0.0, 0.1, 1.0)),
        aim=((-0.150, -0.205, 1.645), (0.05, -1.0, 0.02), (-0.02, 0.0, 1.0)),
        crouch_carry=((-0.084, -0.180, 1.220), (0.26, -0.88, -0.40), (0.0, 0.1, 1.0)),
        recoil_pitch=6.0, recoil_back=0.026, recoil_roll=2.0, burst_pitch=8.0,
        breath=0.007, breath_rate=2.0, scan=9.0, weight_shift=0.012,
        crouch_drop=0.30, turn_frames=30, hip=1.018, ankle=0.244, leg=0.774, hip_x=0.150,
    ),
}

ARCHES = ("scout", "gunner", "marksman", "id_officer")


# --- pose states ---------------------------------------------------------------


def S(**kw):
    """A full body state; unset fields fall back to the neutral stand."""
    st = {
        "hips_x": 0.0, "hips_y": 0.0, "hips_z": 0.0,
        "hips_pitch": 0.0, "hips_roll": 0.0, "hips_yaw": 0.0,
        "spine_pitch": 0.0, "spine_roll": 0.0, "spine_yaw": 0.0,
        "chest_pitch": 0.0, "chest_roll": 0.0, "chest_yaw": 0.0,
        "neck_pitch": 0.0, "neck_roll": 0.0, "neck_yaw": 0.0,
        "head_pitch": 0.0, "head_roll": 0.0, "head_yaw": 0.0,
        "shoulder_l": 0.0, "shoulder_r": 0.0,
        "flx": 0.132, "fly": 0.0, "flz": 0.23, "flp": 0.0, "flyaw": 4.0, "flt": 0.0,
        "frx": -0.132, "fry": 0.0, "frz": 0.23, "frp": 0.0, "fryaw": 4.0, "frt": 0.0,
        "wpx": -0.12, "wpy": -0.15, "wpz": 1.20,
        "wax": 0.24, "way": -0.86, "waz": -0.40,
        "wux": 0.0, "wuy": 0.15, "wuz": 1.0,
        "lmode": "support", "mag": 0.0,
        "grip_r": 0.92, "grip_l": 0.86, "thumb_r": 0.75, "thumb_l": 0.6,
        "hlx": 0.24, "hly": -0.05, "hlz": 1.0,
        "hlfx": 0.2, "hlfy": -0.3, "hlfz": -1.0,
        "hlpx": -1.0, "hlpy": 0.0, "hlpz": 0.0,
    }
    st.update(kw)
    return st


STRINGS = ("lmode",)


def mix(a, b, t):
    out = {}
    for k in a:
        if k in STRINGS:
            out[k] = b[k] if t >= 0.5 else a[k]
        else:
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
    if t <= keys[0][0]:
        return keys[0][1]
    for i in range(1, len(keys)):
        t1, s1 = keys[i][0], keys[i][1]
        if t <= t1:
            t0, s0 = keys[i - 1][0], keys[i - 1][1]
            f = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
            return mix(s0, s1, EASES[keys[i][2]](f))
    return keys[-1][1]


def with_(st, **kw):
    out = dict(st)
    out.update(kw)
    return out


def set_feet(st, side, x, y, pitch=0.0, lift=0.0, yaw=None, toe=0.0):
    pre = "fl" if side == "L" else "fr"
    st[pre + "x"] = x
    st[pre + "y"] = y
    st[pre + "z"] = ankle_height(pitch) + lift
    st[pre + "p"] = pitch
    if yaw is not None:
        st[pre + "yaw"] = yaw
    st[pre + "t"] = toe


def carry(st, weapon):
    """Point the carried weapon at a (grip, aim, up) triple; also sets the weapon-space fields."""
    pos, aim, up = weapon
    st["wpx"], st["wpy"], st["wpz"] = pos
    st["wax"], st["way"], st["waz"] = aim
    st["wux"], st["wuy"], st["wuz"] = up
    return st


def weapon_pose(st, **kw):
    """Shift/rotate the carried weapon from the state it is already in."""
    out = dict(st)
    for k, v in kw.items():
        if k in out:
            out[k] = v
    return out


def free_hand(st, pos, fingers, palm, grip=0.35, thumb=0.4):
    st["lmode"] = "free"
    st["hlx"], st["hly"], st["hlz"] = pos
    st["hlfx"], st["hlfy"], st["hlfz"] = fingers
    st["hlpx"], st["hlpy"], st["hlpz"] = palm
    st["grip_l"] = grip
    st["thumb_l"] = thumb
    return st


# --- clips ---------------------------------------------------------------------


class Clip:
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
    keys = [(k[0], k[1], k[2] if len(k) > 2 else "smooth") for k in keys]
    return Clip(name, frames, loop=loop, tag=tag, keys=keys, events=events)


def gait_speed(p, style):
    return {"walk": p.walk_speed, "jog": p.jog_speed, "run": p.run_speed}[style]


def gait_frames(p, style):
    return {"walk": p.walk_frames, "jog": p.jog_frames, "run": p.run_frames}[style]


# --- idle ----------------------------------------------------------------------


def idle_clip(p):
    """Weapon-dependent breathing and a slow weight shift; the profile sets the tempo."""
    tag = p.key.lower()

    def fn(t):
        # breath_rate is cycles per idle loop: 3 breaths for the scout, 1 for the marksman
        br = math.sin(2.0 * math.pi * t * p.breath_rate)
        shift = math.sin(2.0 * math.pi * t)
        shift2 = math.cos(2.0 * math.pi * t)
        st = S(hips_z=-p.hips_drop + p.breath * 0.35 * br,
               hips_x=p.weight_shift * shift,
               hips_roll=-1.6 * shift,
               hips_yaw=1.2 * shift,
               hips_pitch=p.spine_bias * 0.15,
               spine_pitch=p.spine_bias + p.breath * 26.0 * br,
               spine_roll=0.8 * shift,
               chest_pitch=p.chest_bias + p.breath * 20.0 * br,
               chest_yaw=-0.8 * shift,
               neck_pitch=p.neck_bias - p.breath * 12.0 * br,
               head_pitch=p.head_bias,
               head_yaw=p.scan * math.sin(2.0 * math.pi * t * 0.5) + 2.0 * shift2,
               shoulder_l=p.shoulder_bias + 1.2 * br,
               shoulder_r=p.shoulder_bias - 1.2 * br)
        set_feet(st, "L", p.stance + 0.004 * shift, -0.02, yaw=p.foot_yaw)
        set_feet(st, "R", -p.stance + 0.004 * shift, 0.035, yaw=-p.foot_yaw)
        pos, aim, up = p.carry
        lift = p.breath * 1.6 * br
        carry(st, ((pos[0] + 0.004 * shift, pos[1] - 0.004 * br, pos[2] + lift),
                   (aim[0] + 0.02 * shift, aim[1], aim[2] + 0.03 * br), up))
        st["lmode"] = "support"
        return st

    return Clip("%s_Idle" % p.key, 96, loop=True, tag=tag, fn=fn,
                events=[(0, "settle"), (48, "settle")])


# --- gait ----------------------------------------------------------------------


class Gait:
    """One cycle of a directional gait, from the shared locomotion standard.

    A WARDEN does not swing its arms - the gun owns both hands - so the standard's free-arm swing is
    replaced by the weapon pump: the gun lags the chest by two frames, which is the whole reason a
    carried rifle reads as heavy. The archetype's own body is `Profile`, mapped onto the standard's
    personality so the GUNNER walks planted and wide and the SCOUT walks loose and quick."""

    def __init__(self, p, style, direction, crouch=False):
        self.p = p
        self.style = style
        self.dir = EIGHT[direction]
        self.crouch = crouch
        base = "Crouch" if crouch else style.capitalize()
        # the archetype carries a body scale, and the rig applies it to every exported bone
        # position, so a stride authored at the published speed comes out at scale x that speed
        # and skates by exactly the scale. Author it in the rig's units instead. The speed itself
        # comes from the game - the archetype's own caps and the graph's own blend points - so the
        # clip cannot disagree with the controller that plays it (see `L.game_speeds`).
        speed = p.speeds["Crouch" if crouch else style.capitalize()] / p.scale
        duty = p.duty[style]
        self.g = L.GaitSpec(
            base=base, direction=direction, speed=speed, duty=duty,
            personality=p.key, crouch=crouch, crouch_drop=p.crouch_drop * (1.0 if crouch else 0.0),
            name="%s_%s_%s" % (p.key, style, direction), yaw=p.foot_yaw,
            **L.rig_spec(p.scale, leg=p.leg, hip=p.hip, ankle=p.ankle, hip_x=p.hip_x,
                         side_x=p.stance))
        self.track = L.Track(self.g)
        self.frames = self.g.frames
        self.duty = self.g.duty
        self.s = self.g.stride
        self.drop = self.g.crouch_drop
        self.lift = self.g.lift
        self.bob = self.g.bob

    def contacts(self):
        return self.g.contacts()

    def state(self, t):
        p = self.p
        smp = self.track.sample(t)
        st = S(hips_x=smp.hips_x, hips_y=smp.hips_y, hips_z=smp.hips_z + p.hips_bias,
               hips_pitch=smp.hips_pitch + p.spine_bias * 0.2,
               hips_roll=smp.hips_roll, hips_yaw=smp.hips_yaw,
               spine_pitch=smp.spine_pitch + p.spine_bias,
               spine_roll=smp.spine_roll, spine_yaw=smp.spine_yaw,
               chest_pitch=smp.chest_pitch + p.chest_bias, chest_roll=smp.chest_roll,
               chest_yaw=smp.chest_yaw,
               neck_pitch=smp.neck_pitch + p.neck_bias, neck_yaw=smp.neck_yaw,
               head_pitch=smp.head_pitch + p.head_bias, head_yaw=smp.head_yaw,
               shoulder_l=p.shoulder_bias + smp.shoulder_l,
               shoulder_r=p.shoulder_bias + smp.shoulder_r)
        for side in ("L", "R"):
            f = smp.foot[side]
            set_feet(st, side, f.x, f.y, pitch=f.pitch,
                     lift=f.z - ankle_height(f.pitch), yaw=f.yaw, toe=f.toe)
        carry(st, self._carried(smp))
        st["lmode"] = "support"
        return st

    def _carried(self, smp):
        """The gun rides the chest, lags it by two frames and pumps with the stride."""
        p = self.p
        pos, aim, up = p.crouch_carry if self.crouch else p.carry
        return ((pos[0] - smp.weapon_dy * 0.6, pos[1] + smp.weapon_dy,
                 pos[2] + smp.weapon_dz),
                (aim[0] + 0.03 * smp.weapon_pitch * 0.1, aim[1],
                 aim[2] + 0.10 * smp.weapon_pitch), up)


def L_GUN_SPEED(p, style):
    return {"walk": p.walk_speed, "jog": p.jog_speed, "run": p.run_speed}[style]


def gait_clips(p):
    out = []
    for style in ("walk", "jog", "run"):
        for direction, _ in EIGHT.items():
            g = Gait(p, style, direction)
            name = "%s_%s_%s" % (p.key, style.capitalize(), direction)
            tag = "sprint" if style == "run" else style
            steps = [(int(g.frames * 0.25), "footstep"), (int(g.frames * 0.75), "footstep")]
            out.append(Clip(name, g.frames, loop=True, tag=tag, fn=g.state, events=steps))
    return out


def crouch_clips(p):
    out = []

    def idle(t):
        br = math.sin(2.0 * math.pi * t * 2.0)
        shift = math.sin(2.0 * math.pi * t)
        st = S(hips_z=-p.hips_drop - p.crouch_drop + 0.006 * br,
               hips_x=0.006 * shift, hips_roll=-0.8 * shift,
               spine_pitch=p.spine_bias + 14.0 + 0.8 * br,
               chest_pitch=p.chest_bias + 5.0,
               neck_pitch=-12.0 + p.neck_bias,
               head_pitch=p.head_bias + 4.0,
               head_yaw=p.scan * 0.6 * math.sin(2.0 * math.pi * t * 0.5))
        set_feet(st, "L", p.stance * 1.16, 0.02, yaw=p.foot_yaw)
        set_feet(st, "R", -p.stance * 1.16, 0.09, yaw=-p.foot_yaw)
        pos, aim, up = p.crouch_carry
        carry(st, ((pos[0], pos[1] - 0.004, pos[2] + p.breath * br),
                   (aim[0], aim[1], aim[2] + 0.02 * br), up))
        return st

    out.append(Clip("%s_Crouch_Idle" % p.key, 84, loop=True, tag="crouch", fn=idle,
                    events=[(0, "settle")]))
    for direction in CARDINAL:
        g = Gait(p, "walk", direction, crouch=True)
        out.append(Clip("%s_Crouch_%s" % (p.key, direction), g.frames, loop=True, tag="crouch",
                        fn=g.state, events=[(int(g.frames * 0.25), "footstep"),
                                            (int(g.frames * 0.75), "footstep")]))
    return out


def turn_clips(p):
    """Turn in place: the pivot foot takes the weight, the other steps around and lands square."""
    out = []
    n = p.turn_frames
    for sign, side in ((1.0, "L"), (-1.0, "R")):
        base = S(hips_z=-p.hips_drop)
        set_feet(base, "L", p.stance, -0.015, yaw=p.foot_yaw)
        set_feet(base, "R", -p.stance, 0.03, yaw=-p.foot_yaw)
        carry(base, p.carry)
        lead = with_(base, hips_yaw=sign * 12.0, hips_roll=sign * 2.0, spine_yaw=sign * 8.0,
                     chest_yaw=sign * 10.0, head_yaw=sign * 18.0, hips_z=-p.hips_drop - 0.012)
        if side == "L":
            set_feet(lead, "R", -p.stance * 0.9, -0.03, lift=0.06, pitch=12.0,
                     yaw=-p.foot_yaw + sign * 26.0)
        else:
            set_feet(lead, "L", p.stance * 0.9, -0.03, lift=0.06, pitch=12.0,
                     yaw=p.foot_yaw + sign * 26.0)
        carry(lead, ((p.carry[0][0] + sign * 0.012, p.carry[0][1] - 0.012, p.carry[0][2]),
                     (p.carry[1][0] + sign * 0.25, p.carry[1][1], p.carry[1][2]), p.carry[2]))
        mid = with_(lead, hips_yaw=sign * 26.0, spine_yaw=sign * 10.0, chest_yaw=sign * 14.0,
                    head_yaw=sign * 10.0)
        if side == "L":
            set_feet(mid, "R", -p.stance * 0.7, 0.06, lift=0.0, pitch=0.0,
                     yaw=-p.foot_yaw + sign * 34.0)
        else:
            set_feet(mid, "L", p.stance * 0.7, 0.06, lift=0.0, pitch=0.0,
                     yaw=p.foot_yaw + sign * 34.0)
        settle = with_(base, hips_yaw=sign * 4.0, head_yaw=sign * 4.0)
        out.append(keys_clip("%s_Turn_%s" % (p.key, side), n,
                             [(0.0, base), (0.18, with_(base, hips_z=-p.hips_drop - 0.026), "out"),
                              (0.42, lead, "smooth"), (0.66, mid, "smooth"),
                              (0.86, settle, "out"), (1.0, base, "smooth")],
                             tag="locomotion", events=[(int(n * 0.42), "footstep"),
                                                       (int(n * 0.68), "footstep")]))
    return out


# --- combat ---------------------------------------------------------------------


def aim_state(p, t=0.0, extra=None):
    """The profile's aim pose: butt in the shoulder, cheek down, both hands on the gun."""
    br = math.sin(2.0 * math.pi * t * 2.0) if t else 0.0
    st = S(hips_z=-p.hips_drop - 0.018 - 0.004 * br,
           hips_yaw=-6.0, hips_pitch=1.0,
           spine_pitch=p.spine_bias + 3.0 + 0.5 * br, spine_yaw=6.0,
           chest_pitch=p.chest_bias + 2.0, chest_yaw=8.0, chest_roll=-1.5,
           neck_pitch=p.neck_bias - 7.0, neck_yaw=-4.0,
           head_pitch=p.head_bias + 9.0, head_yaw=-5.0,
           shoulder_l=p.shoulder_bias + 4.0, shoulder_r=p.shoulder_bias - 1.0)
    set_feet(st, "L", p.stance * 0.92, -0.10, yaw=p.foot_yaw + 10.0)
    set_feet(st, "R", -p.stance * 1.08, 0.09, yaw=-p.foot_yaw + 4.0)
    pos, aim, up = p.aim
    carry(st, ((pos[0], pos[1] - 0.003 * br, pos[2] + 0.004 * br),
               (aim[0], aim[1], aim[2] + 0.05 + 0.004 * br), up))
    st["grip_l"] = 0.9
    if extra:
        st = with_(st, **extra)
    return st


def aim_idle_clip(p):
    def fn(t):
        br = math.sin(2.0 * math.pi * t * 2.0)
        drift = math.sin(2.0 * math.pi * t * 0.5)
        st = aim_state(p, t)
        st["head_yaw"] = st["head_yaw"] + 0.8 * drift
        st["wax"] = st["wax"] + 0.012 * drift
        st["waz"] = st["waz"] + p.breath * 0.6 * br
        return st

    return Clip("%s_Aim_Idle" % p.key, 72, loop=True, tag="aim", fn=fn)


def fire_clip(p, burst=False):
    """Recoil: the muzzle jumps, the chest takes it, the head follows, then it settles back."""
    n = 26 if burst else 14
    base = aim_state(p)
    kick = with_(base, hips_z=-p.hips_drop - 0.026, spine_pitch=p.spine_bias - p.recoil_pitch * 0.45,
                 chest_pitch=p.chest_bias - p.recoil_pitch * 0.55, chest_roll=2.5,
                 neck_pitch=p.neck_bias - p.recoil_pitch * 0.5, head_pitch=p.head_bias - p.recoil_pitch * 0.8,
                 shoulder_r=p.shoulder_bias - 6.0, hips_pitch=-2.0)
    set_feet(kick, "L", p.stance * 0.92, -0.105, yaw=p.foot_yaw + 10.0)
    set_feet(kick, "R", -p.stance * 1.08, 0.095, yaw=-p.foot_yaw + 4.0)
    pos, aim, up = p.aim
    carry(kick, ((pos[0], pos[1] + p.recoil_back, pos[2] + 0.012),
                 (aim[0], aim[1], aim[2] + (p.burst_pitch if burst else p.recoil_pitch) * 0.09),
                 up))
    if not burst:
        return keys_clip("%s_Fire" % p.key, n,
                         [(0.0, base), (0.14, kick, "snap"), (0.34, with_(kick, spine_pitch=kick["spine_pitch"] - 1.0), "hold"),
                          (0.62, with_(base, hips_z=base["hips_z"] - 0.008), "out"),
                          (1.0, base, "smooth")],
                         tag="fire", events=[(2, "fire"), (3, "recoil")])
    mid = with_(base, hips_z=-p.hips_drop - 0.022, chest_pitch=p.chest_bias - p.recoil_pitch * 0.3)
    carry(mid, ((pos[0], pos[1] + p.recoil_back * 0.5, pos[2] + 0.006),
                (aim[0], aim[1], aim[2] + p.burst_pitch * 0.05), up))
    return keys_clip("%s_Fire_Burst" % p.key, n,
                     [(0.0, base), (0.10, kick, "snap"), (0.22, mid, "out"),
                      (0.36, with_(kick, spine_pitch=kick["spine_pitch"] + 0.6), "snap"),
                      (0.48, mid, "out"), (0.62, with_(kick, spine_pitch=kick["spine_pitch"] + 1.2), "snap"),
                      (0.74, with_(base, hips_z=base["hips_z"] - 0.010), "out"),
                      (1.0, base, "smooth")],
                     tag="fire", events=[(2, "fire"), (9, "fire"), (16, "fire")])


def reload_clip(p, empty=False):
    """Magazine out, fresh one in, seat it, then back on the fore-end. Both hands stay on the gun.

    The left hand rides the magazine socket: `mag` 0 -> 1 pulls the mag out of the well and down,
    then the hand leaves for the pouch and comes back with `mag` 1 -> 0, seating it on the way up.
    """
    n = 84 if empty else 66
    base = aim_state(p)
    tilt = with_(base, chest_yaw=18.0, spine_yaw=10.0, neck_pitch=p.neck_bias - 6.0,
                 head_pitch=p.head_bias + 10.0, head_yaw=-12.0, hips_yaw=-2.0,
                 chest_pitch=p.chest_bias + 4.0, hips_z=-p.hips_drop - 0.030)
    pos, aim, up = p.aim
    rolled = ((pos[0] - 0.01, pos[1] + 0.02, pos[2] - 0.045),
              (aim[0] + 0.34, aim[1], aim[2] + 0.30), (-0.32, 0.0, 1.0))
    carry(tilt, rolled)
    tilt["lmode"] = "mag"
    tilt["mag"] = 0.0
    out = with_(tilt, mag=1.0, head_pitch=p.head_bias + 7.0)
    pouch = free_hand(with_(tilt, mag=1.0), (0.18, -0.06, 1.10), (0.35, 0.15, -1.0),
                      (-1.0, 0.0, 0.2), grip=0.8, thumb=0.6)
    seat = with_(tilt, mag=0.12, head_pitch=p.head_bias + 6.0)
    slap = with_(tilt, mag=0.0, hips_z=-p.hips_drop - 0.040, chest_pitch=p.chest_bias + 6.0)
    keys = [
        (0.0, base),
        (0.12, tilt, "out"),
        (0.24, out, "in"),
        (0.38, pouch, "out"),
        (0.52, with_(seat, hips_z=-p.hips_drop - 0.034), "in"),
        (0.64, slap, "snap"),
        (0.74, with_(tilt, mag=0.0), "out"),
        (1.0, base, "smooth"),
    ]
    events = [(int(n * 0.24), "mag_out"), (int(n * 0.52), "mag_in"), (int(n * 0.64), "mag_seat")]
    if empty:
        charge = free_hand(with_(tilt, mag=0.0), (-0.04, -0.26, 1.32), (0.1, -1.0, -0.2),
                           (-0.2, 0.0, -1.0), grip=0.75, thumb=0.5)
        keys = [
            (0.0, base), (0.10, tilt, "out"), (0.20, out, "in"), (0.32, pouch, "out"),
            (0.44, with_(seat, hips_z=-p.hips_drop - 0.034), "in"), (0.52, slap, "snap"),
            (0.62, charge, "out"), (0.70, with_(charge, hips_z=-p.hips_drop - 0.032,
                                                shoulder_l=p.shoulder_bias + 9.0), "snap"),
            (0.80, with_(tilt, mag=0.0), "out"), (1.0, base, "smooth"),
        ]
        events = [(int(n * 0.20), "mag_out"), (int(n * 0.44), "mag_in"),
                  (int(n * 0.52), "mag_seat"), (int(n * 0.70), "bolt")]
    name = "%s_Reload_Empty" % p.key if empty else "%s_Reload" % p.key
    return keys_clip(name, n, keys, tag="reload", events=events)


def raise_clip(p):
    low = S(hips_z=-p.hips_drop - 0.004)
    set_feet(low, "L", p.stance, -0.02, yaw=p.foot_yaw)
    set_feet(low, "R", -p.stance, 0.04, yaw=-p.foot_yaw)
    carry(low, p.carry)
    mid = with_(low, hips_z=-p.hips_drop - 0.014, spine_pitch=p.spine_bias + 2.0,
                chest_yaw=4.0, head_yaw=-2.0)
    pos = p.carry[0]
    aim = p.carry[1]
    carry(mid, ((pos[0] - 0.01, pos[1] - 0.05, pos[2] + 0.12),
                (aim[0] - 0.02, aim[1], aim[2] + 0.22), p.carry[2]))
    return keys_clip("%s_Raise" % p.key, 18,
                     [(0.0, low), (0.55, mid, "out"), (1.0, aim_state(p), "smooth")],
                     tag="weapon", events=[(10, "shoulder")])


def lower_clip(p):
    low = S(hips_z=-p.hips_drop - 0.004)
    set_feet(low, "L", p.stance, -0.02, yaw=p.foot_yaw)
    set_feet(low, "R", -p.stance, 0.04, yaw=-p.foot_yaw)
    carry(low, p.carry)
    base = aim_state(p)
    mid = with_(base, hips_z=-p.hips_drop - 0.016, chest_yaw=4.0)
    pos = p.carry[0]
    aim = p.carry[1]
    carry(mid, ((pos[0] - 0.01, pos[1] - 0.05, pos[2] + 0.12),
                (aim[0], aim[1], aim[2] + 0.22), p.carry[2]))
    return keys_clip("%s_Lower" % p.key, 20,
                     [(0.0, base), (0.45, mid, "out"), (1.0, low, "smooth")], tag="weapon")


def melee_clip(p):
    """Butt-stroke: the support hand leaves the fore-end, the stock swings through."""
    base = aim_state(p)
    wind = with_(base, hips_yaw=-16.0, spine_yaw=14.0, chest_yaw=16.0, chest_pitch=p.chest_bias - 4.0,
                 head_yaw=-10.0, hips_z=-p.hips_drop - 0.026, shoulder_r=p.shoulder_bias - 8.0)
    pos, aim, up = p.aim
    carry(wind, ((pos[0] - 0.02, pos[1] + 0.13, pos[2] + 0.05),
                 (aim[0] + 0.30, aim[1] + 0.10, aim[2] + 0.08), (-0.2, 0.0, 1.0)))
    free_hand(wind, (0.10, -0.12, 1.34), (0.4, -0.7, -0.5), (-1.0, 0.0, 0.2), grip=0.6, thumb=0.5)
    strike = with_(base, hips_yaw=14.0, spine_yaw=-16.0, chest_yaw=-18.0, chest_pitch=p.chest_bias + 6.0,
                   head_yaw=8.0, head_pitch=p.head_bias - 4.0, hips_z=-p.hips_drop - 0.034,
                   shoulder_r=p.shoulder_bias + 4.0)
    carry(strike, ((pos[0] + 0.04, pos[1] - 0.24, pos[2] - 0.06),
                   (aim[0] - 0.55, aim[1] - 0.55, aim[2] - 0.20), (0.2, 0.0, 1.0)))
    free_hand(strike, (0.24, 0.02, 1.26), (0.5, 0.4, -0.6), (-1.0, 0.0, 0.1), grip=0.5, thumb=0.4)
    follow = with_(strike, hips_yaw=18.0, chest_yaw=-22.0, hips_z=-p.hips_drop - 0.030)
    return keys_clip("%s_Melee_Butt" % p.key, 34,
                     [(0.0, base), (0.26, wind, "out"), (0.46, strike, "snap"),
                      (0.58, follow, "smooth"), (0.78, with_(base, hips_yaw=-4.0), "out"),
                      (1.0, base, "smooth")],
                     tag="melee", events=[(16, "hit"), (17, "impact")])


def suppress_clip(p):
    """Heavy suppression: the gun is pulled into the shoulder and swept across a beaten zone."""
    def fn(t):
        sweep = math.sin(2.0 * math.pi * t)
        chug = math.sin(2.0 * math.pi * t * 8.0)
        st = aim_state(p, t)
        st["hips_z"] = -p.hips_drop - 0.030 + 0.006 * chug
        st["hips_yaw"] = -9.0 + 2.5 * sweep
        st["spine_yaw"] = 8.0 + 3.0 * sweep
        st["chest_yaw"] = 10.0 + 4.0 * sweep
        st["chest_pitch"] = p.chest_bias + 3.0 - 1.5 * chug
        st["shoulder_l"] = p.shoulder_bias + 7.0
        st["head_yaw"] = -5.0 + 3.0 * sweep
        pos, aim, up = p.aim
        carry(st, ((pos[0] - 0.01, pos[1] + 0.02 + 0.006 * chug, pos[2] - 0.005),
                   (aim[0] + 0.10 * sweep, aim[1], aim[2] + 0.02 + 0.02 * chug),
                   (-0.06, 0.0, 1.0)))
        set_feet(st, "L", p.stance * 1.02, -0.14, yaw=p.foot_yaw + 12.0)
        set_feet(st, "R", -p.stance * 1.10, 0.12, yaw=-p.foot_yaw + 2.0)
        return st

    return Clip("%s_Suppress_Braced" % p.key, 60, loop=True, tag="suppress", fn=fn,
                events=[(0, "brace"), (30, "brace")])


def combat_clips(p):
    out = [aim_idle_clip(p), fire_clip(p), fire_clip(p, burst=True), reload_clip(p),
           reload_clip(p, empty=True), raise_clip(p), lower_clip(p), melee_clip(p)]
    if p.key == "Gunner":
        out.append(suppress_clip(p))
    return out


# --- reactions ------------------------------------------------------------------


def downed(st, aim=None, drop=0.0, **kw):
    """Weapon held tight across the chest: what the hands do when the body leaves its feet.

    The gun stays in the fists through every reaction, so a fall carries it in against the chest
    with the muzzle across the body instead of punching it through the floor.
    """
    out = with_(st, **kw)
    pos = (-0.10, -0.10, 1.27 - drop)
    carry(out, (pos, aim or (0.74, -0.34, 0.58), (0.0, 0.0, 1.0)))
    return out


def reaction_clips(p):
    out = []
    base = aim_state(p)
    carry_base = S(hips_z=-p.hips_drop - 0.004)
    set_feet(carry_base, "L", p.stance, -0.02, yaw=p.foot_yaw)
    set_feet(carry_base, "R", -p.stance, 0.04, yaw=-p.foot_yaw)
    carry(carry_base, p.carry)
    pos, aim, up = p.carry

    hit_f = with_(base, hips_y=0.085, hips_pitch=-9.0, spine_pitch=p.spine_bias - 13.0,
                  chest_pitch=p.chest_bias - 9.0, chest_roll=5.0, neck_pitch=p.neck_bias + 9.0,
                  head_pitch=p.head_bias + 13.0, head_yaw=-11.0, hips_z=-p.hips_drop - 0.035,
                  hips_roll=4.0)
    set_feet(hit_f, "L", p.stance * 0.98, -0.04, yaw=p.foot_yaw + 8.0)
    set_feet(hit_f, "R", -p.stance * 1.02, 0.05, yaw=-p.foot_yaw)
    carry(hit_f, ((p.aim[0][0] + 0.03, p.aim[0][1] + 0.05, p.aim[0][2] - 0.02),
                  (p.aim[1][0] + 0.24, p.aim[1][1], p.aim[1][2] + 0.24), p.aim[2]))
    out.append(keys_clip("%s_Hit_Front" % p.key, 20,
                         [(0.0, base), (0.18, hit_f, "snap"), (0.42, hit_f, "smooth"),
                          (0.66, with_(base, hips_y=0.02), "out"), (1.0, base, "smooth")],
                         tag="reaction", events=[(3, "impact")]))

    hit_b = with_(base, hips_y=-0.06, hips_pitch=14.0, spine_pitch=p.spine_bias + 18.0,
                  chest_pitch=p.chest_bias + 6.0, neck_pitch=p.neck_bias - 14.0,
                  head_pitch=p.head_bias - 12.0, hips_z=-p.hips_drop - 0.042, head_yaw=7.0)
    set_feet(hit_b, "L", p.stance * 0.95, -0.02, yaw=p.foot_yaw + 6.0)
    set_feet(hit_b, "R", -p.stance, 0.08, pitch=10.0, yaw=-p.foot_yaw)
    carry(hit_b, ((p.aim[0][0] + 0.02, p.aim[0][1] + 0.07, p.aim[0][2] - 0.03),
                  (p.aim[1][0] + 0.16, p.aim[1][1], p.aim[1][2] + 0.32), p.aim[2]))
    out.append(keys_clip("%s_Hit_Back" % p.key, 20,
                         [(0.0, base), (0.20, hit_b, "snap"), (0.46, hit_b, "smooth"),
                          (0.70, with_(base, hips_z=-p.hips_drop - 0.02), "out"), (1.0, base, "smooth")],
                         tag="reaction", events=[(4, "impact")]))

    s1 = with_(carry_base, hips_y=0.16, hips_z=-p.hips_drop - 0.10, hips_pitch=-12.0,
               spine_pitch=p.spine_bias - 8.0, spine_roll=9.0, chest_roll=5.0,
               head_yaw=-15.0, head_pitch=p.head_bias + 5.0)
    set_feet(s1, "L", p.stance * 1.12, 0.14, pitch=-8.0, yaw=p.foot_yaw + 10.0)
    set_feet(s1, "R", -p.stance * 0.95, 0.04, pitch=18.0, lift=0.06, yaw=-p.foot_yaw - 6.0)
    carry(s1, ((pos[0] + 0.03, pos[1] + 0.05, pos[2] - 0.05),
               (aim[0] + 0.30, aim[1] + 0.05, aim[2] + 0.26), up))
    s2 = with_(s1, hips_y=0.26, hips_z=-p.hips_drop - 0.15, hips_pitch=5.0,
               spine_pitch=p.spine_bias + 6.0, spine_roll=-9.0, head_yaw=9.0)
    set_feet(s2, "L", p.stance * 1.12, 0.24, pitch=-6.0, yaw=p.foot_yaw + 10.0)
    set_feet(s2, "R", -p.stance * 0.98, 0.16, pitch=0.0, yaw=-p.foot_yaw - 6.0)
    carry(s2, ((pos[0] + 0.01, pos[1] + 0.02, pos[2] - 0.07),
               (aim[0] + 0.18, aim[1], aim[2] + 0.10), up))
    out.append(keys_clip("%s_Stagger" % p.key, 44,
                         [(0.0, hit_f), (0.16, s1, "out"), (0.34, s2, "in"),
                          (0.48, with_(s1, hips_y=0.30), "out"),
                          (0.70, with_(carry_base, hips_y=0.12, hips_z=-p.hips_drop - 0.07), "smooth"),
                          (1.0, carry_base, "smooth")],
                         tag="reaction", events=[(7, "footstep"), (19, "footstep")]))

    flinch = with_(base, hips_y=0.05, spine_pitch=p.spine_bias - 6.0, chest_pitch=p.chest_bias - 5.0,
                   chest_roll=4.0, neck_pitch=p.neck_bias + 5.0, head_pitch=p.head_bias + 7.0,
                   head_yaw=-8.0, shoulder_l=p.shoulder_bias + 7.0, hips_z=-p.hips_drop - 0.026)
    carry(flinch, ((p.aim[0][0] + 0.02, p.aim[0][1] + 0.02, p.aim[0][2] - 0.01),
                   (p.aim[1][0] + 0.16, p.aim[1][1], p.aim[1][2] + 0.16), p.aim[2]))
    out.append(keys_clip("%s_Flinch_Aim" % p.key, 24,
                         [(0.0, base), (0.16, flinch, "snap"), (0.40, flinch, "smooth"),
                          (0.72, with_(base, head_pitch=p.head_bias - 2.0), "out"),
                          (1.0, base, "smooth")],
                         tag="reaction", events=[(3, "impact")]))

    fall = downed(carry_base, hips_z=-p.hips_drop - 0.20, hips_pitch=-22.0,
                  spine_pitch=p.spine_bias - 10.0, neck_pitch=p.neck_bias + 12.0,
                  head_pitch=p.head_bias + 8.0, hips_y=0.08, aim=(0.62, -0.55, 0.55), drop=0.02)
    set_feet(fall, "L", p.stance * 0.98, -0.22, pitch=-14.0, lift=0.03, yaw=p.foot_yaw + 8.0)
    set_feet(fall, "R", -p.stance * 0.94, -0.16, pitch=-8.0, lift=0.02, yaw=-p.foot_yaw - 8.0)
    lying = downed(carry_base, hips_z=-0.76, hips_pitch=-78.0, hips_y=0.10, spine_pitch=-4.0,
                   chest_pitch=-2.0, neck_pitch=p.neck_bias + 8.0, head_pitch=p.head_bias + 10.0,
                   hips_roll=5.0, head_yaw=-10.0, aim=(0.86, -0.20, 0.46), drop=0.05)
    set_feet(lying, "L", p.stance * 1.0, -0.44, pitch=-6.0, yaw=p.foot_yaw + 6.0)
    set_feet(lying, "R", -p.stance * 0.92, -0.52, pitch=-4.0, yaw=-p.foot_yaw - 12.0)
    out.append(keys_clip("%s_Knockdown" % p.key, 50,
                         [(0.0, fall), (0.22, downed(carry_base, hips_z=-p.hips_drop - 0.40,
                                                     hips_pitch=-48.0, aim=(0.70, -0.46, 0.54)), "in"),
                          (0.44, lying, "snap"), (0.58, with_(lying, hips_roll=1.0), "out"),
                          (0.78, lying, "smooth"), (1.0, lying, "smooth")],
                         tag="reaction", events=[(18, "impact"), (20, "ground")]))

    side = with_(lying, hips_pitch=-58.0, hips_roll=38.0, hips_z=-0.70, hips_yaw=16.0,
                 spine_pitch=8.0, head_yaw=18.0)
    set_feet(side, "L", p.stance * 1.3, -0.28, pitch=8.0, yaw=p.foot_yaw + 22.0)
    set_feet(side, "R", -p.stance * 0.55, -0.28, pitch=14.0, yaw=-p.foot_yaw - 10.0)
    carry(side, ((-0.10, -0.10, 1.22), (0.62, -0.10, 0.50), (0.2, 0.0, 1.0)))
    push = downed(carry_base, hips_z=-p.hips_drop - 0.44, hips_pitch=42.0,
                  spine_pitch=p.spine_bias + 26.0, neck_pitch=p.neck_bias - 20.0,
                  head_pitch=p.head_bias - 10.0, hips_yaw=12.0, aim=(0.60, -0.66, 0.45),
                  drop=0.10)
    set_feet(push, "L", p.stance * 0.9, -0.30, pitch=-4.0, yaw=p.foot_yaw + 8.0)
    set_feet(push, "R", -p.stance * 0.9, 0.10, pitch=30.0, lift=0.08, yaw=-p.foot_yaw)
    kneel = downed(carry_base, hips_z=-p.hips_drop - 0.28, hips_pitch=22.0,
                   spine_pitch=p.spine_bias + 16.0, neck_pitch=p.neck_bias - 12.0,
                   aim=(0.52, -0.76, 0.38), drop=0.06)
    set_feet(kneel, "L", p.stance * 0.88, -0.20, yaw=p.foot_yaw + 6.0)
    set_feet(kneel, "R", -p.stance * 0.9, 0.16, pitch=28.0, lift=0.02, yaw=-p.foot_yaw)
    out.append(keys_clip("%s_Get_Up" % p.key, 54,
                         [(0.0, lying), (0.22, side, "smooth"), (0.46, push, "in"),
                          (0.70, kneel, "out"), (1.0, carry_base, "smooth")], tag="reaction"))

    buckle = with_(carry_base, hips_z=-p.hips_drop - 0.10, hips_pitch=8.0,
                   spine_pitch=p.spine_bias + 14.0, neck_pitch=p.neck_bias - 10.0,
                   head_pitch=p.head_bias + 8.0, hips_yaw=-6.0)
    set_feet(buckle, "L", p.stance * 1.05, 0.03, pitch=6.0, yaw=p.foot_yaw + 12.0)
    set_feet(buckle, "R", -p.stance * 1.05, 0.06, pitch=10.0, yaw=-p.foot_yaw - 12.0)
    carry(buckle, ((pos[0], pos[1] + 0.02, pos[2] - 0.04), (aim[0] + 0.12, aim[1], aim[2] - 0.10), up))
    knees = downed(buckle, hips_z=-p.hips_drop - 0.52, hips_pitch=26.0,
                   spine_pitch=p.spine_bias + 22.0, neck_pitch=p.neck_bias - 14.0,
                   head_pitch=p.head_bias + 14.0, aim=(0.70, -0.42, 0.56), drop=0.06)
    set_feet(knees, "L", p.stance * 1.1, -0.10, pitch=-6.0, yaw=p.foot_yaw + 14.0)
    set_feet(knees, "R", -p.stance * 1.1, -0.06, pitch=-4.0, yaw=-p.foot_yaw - 14.0)
    face_down = downed(knees, hips_z=-0.78, hips_pitch=64.0, spine_pitch=p.spine_bias + 10.0,
                       chest_pitch=p.chest_bias + 4.0, neck_pitch=p.neck_bias + 14.0,
                       head_pitch=p.head_bias + 16.0, head_yaw=-14.0, hips_roll=8.0, hips_yaw=-4.0,
                       aim=(0.74, -0.26, 0.50), drop=0.04)
    set_feet(face_down, "L", p.stance * 1.12, -0.30, pitch=10.0, yaw=p.foot_yaw + 12.0)
    set_feet(face_down, "R", -p.stance * 1.0, -0.22, pitch=6.0, yaw=-p.foot_yaw - 16.0)
    out.append(keys_clip("%s_Death_Collapse" % p.key, 56,
                         [(0.0, base), (0.14, buckle, "in"), (0.34, knees, "in"),
                          (0.58, face_down, "snap"), (0.72, with_(face_down, hips_roll=4.0), "out"),
                          (1.0, face_down, "smooth")],
                         tag="death", events=[(6, "impact"), (32, "ground")]))

    blown = downed(carry_base, hips_z=-p.hips_drop - 0.06, hips_pitch=-26.0,
                   spine_pitch=p.spine_bias - 20.0, chest_pitch=p.chest_bias - 10.0,
                   neck_pitch=p.neck_bias + 16.0, head_pitch=p.head_bias + 14.0, hips_y=-0.06,
                   aim=(0.56, -0.62, 0.56), drop=0.0)
    set_feet(blown, "L", p.stance, -0.16, pitch=-16.0, lift=0.06, yaw=p.foot_yaw + 6.0)
    set_feet(blown, "R", -p.stance, -0.10, pitch=-12.0, lift=0.04, yaw=-p.foot_yaw - 10.0)
    airborne = downed(blown, hips_z=-p.hips_drop - 0.30, hips_y=-0.24, hips_pitch=-52.0,
                      spine_pitch=p.spine_bias - 8.0, neck_pitch=p.neck_bias + 20.0,
                      head_pitch=p.head_bias + 12.0, aim=(0.46, -0.55, 0.70), drop=0.0)
    set_feet(airborne, "L", p.stance * 1.1, -0.34, pitch=-24.0, lift=0.20, yaw=p.foot_yaw + 6.0)
    set_feet(airborne, "R", -p.stance * 1.0, -0.28, pitch=-20.0, lift=0.24, yaw=-p.foot_yaw - 12.0)
    on_back = downed(carry_base, hips_z=-0.82, hips_y=-0.34, hips_pitch=80.0, spine_pitch=2.0,
                     chest_pitch=2.0, neck_pitch=p.neck_bias - 6.0, head_pitch=p.head_bias - 8.0,
                     hips_roll=-6.0, head_yaw=12.0, aim=(0.80, 0.28, 0.52), drop=0.06)
    set_feet(on_back, "L", p.stance * 1.1, -0.52, pitch=16.0, lift=0.04, yaw=p.foot_yaw + 10.0)
    set_feet(on_back, "R", -p.stance * 0.98, -0.58, pitch=12.0, yaw=-p.foot_yaw - 14.0)
    out.append(keys_clip("%s_Death_Blown_Back" % p.key, 60,
                         [(0.0, base), (0.12, blown, "snap"), (0.34, airborne, "out"),
                          (0.56, on_back, "snap"), (0.68, with_(on_back, hips_roll=-2.0), "out"),
                          (1.0, on_back, "smooth")],
                         tag="death", events=[(4, "impact"), (36, "ground")]))
    return out


def officer_clips(p):
    """The officer's own beats: the alert call and the ID chip he carries."""
    out = []
    base = S(hips_z=-p.hips_drop - 0.004)
    set_feet(base, "L", p.stance, -0.02, yaw=p.foot_yaw)
    set_feet(base, "R", -p.stance, 0.04, yaw=-p.foot_yaw)
    carry(base, p.carry)

    raise_arm = free_hand(with_(base, spine_pitch=p.spine_bias - 3.0, chest_pitch=p.chest_bias - 4.0,
                                chest_yaw=10.0, head_pitch=p.head_bias - 6.0, head_yaw=-6.0,
                                shoulder_l=p.shoulder_bias + 10.0),
                          (0.16, -0.24, 1.86), (0.05, -0.45, 0.90), (-1.0, 0.0, 0.1),
                          grip=1.0, thumb=0.6)
    pump = with_(raise_arm, hips_z=-p.hips_drop - 0.02, chest_pitch=p.chest_bias - 6.0,
                 neck_pitch=p.neck_bias - 6.0)
    pump = free_hand(pump, (0.16, -0.26, 1.93), (0.05, -0.45, 0.88), (-1.0, 0.0, 0.1),
                     grip=1.0, thumb=0.6)
    out.append(keys_clip("%s_Alert_Call" % p.key, 46,
                         [(0.0, base), (0.22, with_(base, shoulder_l=p.shoulder_bias + 6.0), "out"),
                          (0.42, raise_arm, "out"), (0.56, pump, "snap"),
                          (0.68, raise_arm, "out"), (0.88, with_(base, head_yaw=-4.0), "out"),
                          (1.0, base, "smooth")],
                         tag="behaviour", events=[(22, "call"), (32, "call")]))

    chip_pose = with_(base, chest_yaw=14.0, spine_yaw=9.0, head_pitch=p.head_bias + 8.0,
                      head_yaw=-10.0, neck_pitch=p.neck_bias - 5.0)
    belt = free_hand(with_(chip_pose, spine_pitch=p.spine_bias + 6.0),
                     (0.15, -0.19, 1.07), (0.3, -0.6, -0.7), (-1.0, 0.0, 0.1),
                     grip=0.9, thumb=0.6)
    pull = with_(chip_pose, hips_z=-p.hips_drop - 0.02, spine_pitch=p.spine_bias + 2.0,
                 head_pitch=p.head_bias + 6.0)
    hold = free_hand(pull, (0.10, -0.30, 1.20), (0.15, -0.9, -0.2), (-0.9, 0.0, -0.4),
                     grip=0.95, thumb=0.6)
    present = with_(base, spine_pitch=p.spine_bias - 1.0, chest_pitch=p.chest_bias - 3.0,
                    chest_yaw=6.0, head_pitch=p.head_bias + 2.0, head_yaw=-4.0)
    offered = free_hand(with_(present, hips_z=-p.hips_drop - 0.01),
                        (0.16, -0.42, 1.32), (0.25, -1.0, -0.1), (-0.9, 0.0, -0.3),
                        grip=0.85, thumb=0.6)
    out.append(keys_clip("%s_Chip_Handover" % p.key, 64,
                         [(0.0, base), (0.16, chip_pose, "out"), (0.30, belt, "in"),
                          (0.46, hold, "snap"), (0.62, offered, "out"),
                          (0.78, with_(offered, chest_yaw=9.0), "smooth"),
                          (1.0, base, "smooth")],
                         tag="behaviour", events=[(14, "chip_pull"), (39, "chip_out"),
                                                  (52, "chip_offer")]))

    yank_pose = with_(base, hips_y=0.05, chest_yaw=14.0, spine_yaw=10.0, spine_pitch=p.spine_bias + 9.0,
                      chest_pitch=p.chest_bias + 5.0, head_pitch=p.head_bias + 12.0,
                      head_yaw=-12.0, hips_z=-p.hips_drop - 0.03)
    yank = free_hand(yank_pose, (0.12, -0.25, 1.15), (0.3, -0.4, -0.9), (-1.0, 0.0, 0.0),
                     grip=0.0, thumb=0.1)
    yank_stumble = with_(yank_pose, hips_y=0.13, hips_pitch=-6.0, hips_z=-p.hips_drop - 0.06,
                         head_pitch=p.head_bias + 16.0)
    yank_stumble = free_hand(yank_stumble, (0.17, -0.20, 1.10), (0.4, -0.2, -0.9),
                             (-1.0, 0.0, 0.0), grip=0.0, thumb=0.1)
    recover = with_(base, chest_yaw=10.0, chest_pitch=p.chest_bias + 3.0, head_pitch=p.head_bias + 4.0)
    out.append(keys_clip("%s_Chip_Pull" % p.key, 40,
                         [(0.0, with_(yank_pose, lmode="support"), "linear"),
                          (0.12, yank, "snap"), (0.30, yank_stumble, "out"),
                          (0.52, with_(recover, lmode="support"), "out"), (1.0, base, "smooth")],
                         tag="behaviour", events=[(4, "chip_taken"), (5, "impact")]))
    return out


def scout_clips(p):
    """Sprint-and-flank and a vault: the gun comes in to the chest for both."""
    out = []
    tucked = ((-0.115, -0.185, 1.225), (0.16, -1.0, 0.10), (0.0, 0.0, 1.0))

    def flank(t):
        c = math.cos(2.0 * math.pi * t)
        c2 = math.cos(4.0 * math.pi * t)
        s2 = math.sin(2.0 * math.pi * t)
        st = S()
        stance = p.stance * 1.02
        for side in ("L", "R"):
            g = Gait(p, "run", "F")
            f = g.track.foot(t, side)
            r = f.y * 1.06
            lift = (f.z - ankle_height(f.pitch)) * 1.1
            pitch = f.pitch
            set_feet(st, side, (stance if side == "L" else -stance) + r * 0.15, r,
                     pitch=pitch, lift=lift,
                     yaw=(p.foot_yaw + 3.0) * (1.0 if side == "L" else -1.0))
        st["hips_z"] = -p.hips_drop - 0.075 - 0.038 * c2
        st["hips_x"] = 0.010 * s2
        st["hips_yaw"] = -13.0 * c
        st["hips_roll"] = -5.0 * s2
        st["hips_pitch"] = 6.0
        st["spine_pitch"] = p.spine_bias + 20.0
        st["spine_yaw"] = 9.0 * c
        st["spine_roll"] = -3.0 * s2
        st["chest_pitch"] = p.chest_bias + 7.0 + 1.4 * c2
        st["chest_yaw"] = 4.0 * c
        st["neck_pitch"] = p.neck_bias - 16.0
        st["head_pitch"] = p.head_bias - 5.0
        st["head_yaw"] = 4.0 * c
        st["shoulder_l"] = p.shoulder_bias + 3.0 * c
        st["shoulder_r"] = p.shoulder_bias - 3.0 * c
        carry(st, ((tucked[0][0], tucked[0][1] - 0.012 * c, tucked[0][2] + 0.014 * c2),
                   (tucked[1][0] + 0.05 * c, tucked[1][1], tucked[1][2] + 0.05 * c2), tucked[2]))
        return st

    out.append(Clip("%s_Sprint_Flank" % p.key, 13, loop=True, tag="sprint", fn=flank,
                    events=[(3, "footstep"), (9, "footstep")]))

    base = S(hips_z=-p.hips_drop - 0.05, spine_pitch=p.spine_bias + 10.0, chest_pitch=p.chest_bias + 3.0)
    set_feet(base, "L", p.stance, -0.10, yaw=p.foot_yaw)
    set_feet(base, "R", -p.stance, 0.12, yaw=-p.foot_yaw)
    carry(base, tucked)
    plant = with_(base, hips_z=-p.hips_drop - 0.12, spine_pitch=p.spine_bias + 26.0,
                  chest_pitch=p.chest_bias + 10.0, neck_pitch=p.neck_bias - 16.0, hips_pitch=10.0)
    set_feet(plant, "L", p.stance * 0.9, -0.30, pitch=-4.0, yaw=p.foot_yaw + 6.0)
    set_feet(plant, "R", -p.stance * 0.9, 0.10, pitch=26.0, lift=0.10, yaw=-p.foot_yaw)
    free_hand(plant, (0.20, -0.36, 0.96), (0.3, -0.8, -0.5), (-1.0, 0.0, 0.1), grip=0.2, thumb=0.2)
    over = with_(plant, hips_z=-p.hips_drop + 0.10, hips_pitch=26.0, spine_pitch=p.spine_bias + 20.0,
                 chest_pitch=p.chest_bias + 12.0, neck_pitch=p.neck_bias - 20.0, hips_yaw=14.0)
    set_feet(over, "L", p.stance * 0.6, -0.34, pitch=30.0, lift=0.34, yaw=p.foot_yaw + 16.0)
    set_feet(over, "R", -p.stance * 0.6, 0.02, pitch=34.0, lift=0.42, yaw=-p.foot_yaw)
    free_hand(over, (0.24, -0.20, 1.10), (0.3, -0.9, -0.2), (-1.0, 0.0, 0.1), grip=0.2, thumb=0.2)
    land = with_(base, hips_z=-p.hips_drop - 0.13, spine_pitch=p.spine_bias + 18.0,
                 hips_pitch=8.0, chest_pitch=p.chest_bias + 6.0)
    set_feet(land, "L", p.stance * 1.05, -0.16, pitch=-4.0, yaw=p.foot_yaw + 4.0)
    set_feet(land, "R", -p.stance * 1.05, 0.14, pitch=6.0, yaw=-p.foot_yaw)
    return out + [keys_clip("%s_Vault" % p.key, 38,
                            [(0.0, base), (0.18, plant, "in"), (0.44, over, "out"),
                             (0.68, land, "snap"), (0.82, with_(land, hips_z=-p.hips_drop - 0.09), "out"),
                             (1.0, with_(base, hips_z=-p.hips_drop - 0.03), "smooth")],
                            tag="behaviour", events=[(17, "hand"), (26, "vault"), (33, "land")])]


def gunner_clips(p):
    """Brace-and-advance: a planted, stomping push with the gun locked into the shoulder."""
    def fn(t):
        c = math.cos(2.0 * math.pi * t)
        c2 = math.cos(4.0 * math.pi * t)
        s2 = math.sin(2.0 * math.pi * t)
        st = aim_state(p, t)
        stance = p.stance * 1.05
        for side in ("L", "R"):
            g = Gait(p, "walk", "F")
            f = g.track.foot(t, side)
            r = f.y * 1.15
            lift = (f.z - ankle_height(f.pitch)) * 0.75
            pitch = f.pitch
            set_feet(st, side, (stance if side == "L" else -stance) + r * 0.08, r,
                     pitch=pitch, lift=lift,
                     yaw=(p.foot_yaw + 8.0) * (1.0 if side == "L" else -1.0))
        st["hips_z"] = -p.hips_drop - 0.055 - 0.020 * c2
        st["hips_x"] = 0.022 * s2
        st["hips_yaw"] = -5.0 * c
        st["hips_roll"] = -4.0 * s2
        st["hips_pitch"] = 3.0
        st["spine_pitch"] = p.spine_bias + 9.0
        st["chest_pitch"] = p.chest_bias + 5.0 + 1.2 * c2
        st["head_pitch"] = p.head_bias + 1.0
        pos, aim, up = p.aim
        carry(st, ((pos[0] - 0.01, pos[1] + 0.02 - 0.010 * c, pos[2] - 0.01 + 0.010 * c2),
                   (aim[0] + 0.04, aim[1], aim[2] - 0.02 + 0.03 * c2), (-0.05, 0.0, 1.0)))
        return st

    return [Clip("%s_Brace_Advance" % p.key, 26, loop=True, tag="behaviour", fn=fn,
                 events=[(6, "footstep"), (19, "footstep"), (7, "brace")])]


def marksman_clips(p):
    """Crouch-and-settle: drop to a knee, elbow on the knee, gun still, then breathe out."""
    base = S(hips_z=-p.hips_drop - 0.01)
    set_feet(base, "L", p.stance, -0.02, yaw=p.foot_yaw)
    set_feet(base, "R", -p.stance, 0.04, yaw=-p.foot_yaw)
    carry(base, p.carry)
    dip = with_(base, hips_z=-p.hips_drop - 0.16, hips_pitch=8.0, spine_pitch=p.spine_bias + 10.0,
                chest_pitch=p.chest_bias + 4.0, neck_pitch=p.neck_bias - 8.0)
    set_feet(dip, "L", p.stance * 1.1, -0.06, pitch=4.0, yaw=p.foot_yaw + 8.0)
    set_feet(dip, "R", -p.stance * 1.1, 0.10, pitch=8.0, yaw=-p.foot_yaw - 6.0)
    carry(dip, ((p.carry[0][0], p.carry[0][1] - 0.04, p.carry[0][2] - 0.10),
                (p.carry[1][0], p.carry[1][1], p.carry[1][2] + 0.10), p.carry[2]))
    knee = with_(base, hips_z=-p.hips_drop - p.crouch_drop - 0.02, hips_pitch=16.0,
                 spine_pitch=p.spine_bias + 12.0, chest_pitch=p.chest_bias + 3.0,
                 neck_pitch=p.neck_bias - 10.0, head_pitch=p.head_bias + 2.0, hips_yaw=-5.0)
    set_feet(knee, "L", p.stance * 1.2, -0.26, pitch=-2.0, yaw=p.foot_yaw + 12.0)
    set_feet(knee, "R", -p.stance * 1.1, 0.18, pitch=30.0, lift=0.02, yaw=-p.foot_yaw - 10.0)
    carry(knee, ((p.aim[0][0] + 0.02, p.aim[0][1] - 0.02, p.aim[0][2] - 0.20),
                 (p.aim[1][0], p.aim[1][1], p.aim[1][2] + 0.02), p.aim[2]))
    settled = with_(knee, hips_z=-p.hips_drop - p.crouch_drop - 0.035, spine_pitch=p.spine_bias + 13.0,
                    chest_pitch=p.chest_bias + 2.0, head_pitch=p.head_bias + 3.0)
    carry(settled, ((p.aim[0][0] + 0.01, p.aim[0][1] - 0.03, p.aim[0][2] - 0.21),
                    (p.aim[1][0], p.aim[1][1], p.aim[1][2] + 0.01), p.aim[2]))
    return [keys_clip("%s_Crouch_Settle" % p.key, 60,
                      [(0.0, base), (0.22, dip, "out"), (0.46, knee, "in"),
                       (0.72, settled, "out"), (1.0, settled, "smooth")],
                      tag="behaviour", events=[(16, "footstep"), (44, "settle")])]


BEHAVIOUR = {
    "id_officer": officer_clips,
    "scout": scout_clips,
    "gunner": gunner_clips,
    "marksman": marksman_clips,
}


# --- assembly ---------------------------------------------------------------------


def clips_for(arch):
    p = PROFILES[arch]
    return {
        "locomotion": [idle_clip(p)] + gait_clips(p) + crouch_clips(p) + turn_clips(p),
        "combat": combat_clips(p),
        "reactions": reaction_clips(p),
        "behaviour": BEHAVIOUR[arch](p),
    }


def all_clips():
    return {arch: clips_for(arch) for arch in ARCHES}


def manifest(arch):
    out = []
    for group, clips in clips_for(arch).items():
        for clip in clips:
            out.append({
                "arch": arch,
                "name": clip.name,
                "group": group,
                "frames": clip.frames,
                "duration": round((clip.frames if clip.loop else clip.frames - 1) / FPS, 3),
                "loop": clip.loop,
                "tag": clip.tag,
                "events": [[int(f), e] for f, e in clip.frame_events()],
            })
    return out


def state_to_body(st, profile):
    """A catalogue state into the rig's WBody: positions scale with the archetype."""
    from warden_anim_rig import WBody

    s = profile.scale
    b = WBody(s)
    b.hips_off = np.array([st["hips_x"], st["hips_y"], st["hips_z"]])
    b.hips = [st["hips_pitch"], st["hips_roll"], st["hips_yaw"]]
    b.spine = [st["spine_pitch"], st["spine_roll"], st["spine_yaw"]]
    b.chest_extra = [st["chest_pitch"], st["chest_roll"], st["chest_yaw"]]
    b.neck = [st["neck_pitch"], st["neck_roll"], st["neck_yaw"]]
    b.head = [st["head_pitch"], st["head_roll"], st["head_yaw"]]
    b.shoulders = [st["shoulder_l"], st["shoulder_r"]]
    for side, pre in (("L", "fl"), ("R", "fr")):
        f = b.foot[side]
        f.pos = np.array([st[pre + "x"], st[pre + "y"], st[pre + "z"]]) * s
        f.pitch = st[pre + "p"]
        f.yaw = st[pre + "yaw"]
        f.toe = st[pre + "t"]
    b.weapon = (np.array([st["wpx"], st["wpy"], st["wpz"]]),
                np.array([st["wax"], st["way"], st["waz"]]),
                np.array([st["wux"], st["wuy"], st["wuz"]]))
    b.left_mode = st["lmode"]
    b.mag = st["mag"]
    b.support = profile.support
    b.grip_r = st["grip_r"]
    b.grip_l = st["grip_l"]
    b.thumb_r = st["thumb_r"]
    b.thumb_l = st["thumb_l"]
    if st["lmode"] == "free":
        b.free_left = (np.array([st["hlx"], st["hly"], st["hlz"]]),
                       np.array([st["hlfx"], st["hlfy"], st["hlfz"]]),
                       np.array([st["hlpx"], st["hlpy"], st["hlpz"]]))
    b.elbow_r = np.array([-0.45, 1.0, -0.30]) * s
    b.elbow_l = np.array([0.60, 0.45, -0.80]) * s
    return b
