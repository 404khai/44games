"""Weapon audio: shots, distant tails, reload foley, dry fire, swaps, casing tinkles, sword.

A shot is four layers, the way a real recording separates:
  transient  a 2–4 ms broadband crack that carries the "it fired" event;
  body       the muzzle blast: a pitch-dropping pressure pulse plus low-mid noise;
  mechanical the weapon answering: bolt, spring, plate resonance;
  tail       the space: early slapback plus convolution reverb, long and low.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

import dsp
import spec
from dsp import SR


@dataclass(frozen=True)
class ShotProfile:
    body_hi: float = 190.0       # pressure pulse start
    body_lo: float = 52.0        # ... end
    body_decay: float = 0.075
    sub: float = 1.0             # low-end weight
    mid_lo: float = 240.0
    mid_hi: float = 1500.0
    mid_decay: float = 0.055
    crack_lo: float = 1500.0
    crack_hi: float = 7000.0
    crack_decay: float = 0.018
    air_lo: float = 5000.0       # supersonic hiss
    air: float = 0.35
    ring: float = 0.0            # mechanical overtone frequency (0 = none)
    ring_gain: float = 0.0
    mech_delay: float = 0.085
    mech_gain: float = 0.35
    tail_decay: float = 0.55
    tail_wet: float = 0.30
    tail_damp: float = 4200.0
    slap: float = 0.038          # early reflection time (0 = none)
    drive: float = 1.7
    length: float = 0.95


PROFILES: dict[str, ShotProfile] = {
    # Killshot's sidearm: tight, dry, mechanical, almost no room.
    "pistol": ShotProfile(body_hi=210.0, body_lo=58.0, body_decay=0.070, sub=0.85,
                          mid_lo=260.0, mid_hi=1700.0, mid_decay=0.048,
                          crack_hi=8000.0, crack_decay=0.016, air=0.30,
                          ring=1850.0, ring_gain=0.10, mech_delay=0.072, mech_gain=0.30,
                          tail_decay=0.60, tail_wet=0.30, slap=0.030, drive=1.6,
                          length=0.80),
    # Killshot's longarm: deeper, heavier, a longer room.
    "rifle": ShotProfile(body_hi=170.0, body_lo=44.0, body_decay=0.105, sub=1.15,
                         mid_lo=190.0, mid_hi=1300.0, mid_decay=0.075,
                         crack_lo=1200.0, crack_hi=6500.0, crack_decay=0.022, air=0.45,
                         ring=1420.0, ring_gain=0.08, mech_delay=0.092, mech_gain=0.34,
                         tail_decay=1.05, tail_wet=0.40, tail_damp=3400.0, slap=0.046,
                         drive=1.9, length=1.30),
    # WARDEN rifle: harder and more metallic than Killshot's; machinery you can hear.
    "enemy_rifle": ShotProfile(body_hi=230.0, body_lo=62.0, body_decay=0.078, sub=0.95,
                               mid_lo=320.0, mid_hi=2000.0, mid_decay=0.052,
                               crack_lo=2000.0, crack_hi=9000.0, crack_decay=0.014, air=0.40,
                               ring=2380.0, ring_gain=0.22, mech_delay=0.066, mech_gain=0.42,
                               tail_decay=0.75, tail_wet=0.34, tail_damp=4600.0, slap=0.034,
                               drive=2.1, length=1.00),
    # WARDEN heavy: the low thud of something crew-served.
    "enemy_heavy": ShotProfile(body_hi=130.0, body_lo=36.0, body_decay=0.150, sub=1.45,
                               mid_lo=150.0, mid_hi=900.0, mid_decay=0.105,
                               crack_lo=900.0, crack_hi=4800.0, crack_decay=0.028, air=0.30,
                               ring=960.0, ring_gain=0.16, mech_delay=0.115, mech_gain=0.40,
                               tail_decay=1.35, tail_wet=0.44, tail_damp=2800.0, slap=0.058,
                               drive=2.2, length=1.55),
    # WARDEN marksman: a piercing crack with a long, empty tail.
    "enemy_marksman": ShotProfile(body_hi=200.0, body_lo=48.0, body_decay=0.090, sub=1.0,
                                  mid_lo=260.0, mid_hi=1600.0, mid_decay=0.060,
                                  crack_lo=2600.0, crack_hi=11000.0, crack_decay=0.011, air=0.55,
                                  ring=3100.0, ring_gain=0.12, mech_delay=0.080, mech_gain=0.26,
                                  tail_decay=1.55, tail_wet=0.46, tail_damp=5200.0, slap=0.070,
                                  drive=1.6, length=1.70),
}


# ---------------------------------------------------------------------------------------------
# shots
# ---------------------------------------------------------------------------------------------

def _transient(n: int, rng: np.random.Generator, p: ShotProfile) -> np.ndarray:
    """The crack. This is the layer that makes a shot read as a shot on a small speaker."""
    click = dsp.bp(dsp.white(n, rng), 2500.0, min(p.crack_hi, 16000.0)) * dsp.transient(n, 0.0025)
    crack = dsp.bp(dsp.white(n, rng), p.crack_lo, p.crack_hi) * dsp.env_exp(n, 0.0004,
                                                                          p.crack_decay * 1.5, -60)
    crack = dsp.shelf(crack, 1800.0, 3.0)
    air = dsp.hp(dsp.white(n, rng), p.air_lo) * dsp.env_exp(n, 0.0012, 0.030, -60)
    bark = dsp.bp(dsp.white(n, rng), 700.0, 3200.0) * dsp.env_exp(n, 0.0005, 0.045, -60)
    return dsp.norm_unit(1.35 * click + 1.9 * crack + p.air * air + 0.8 * bark)


def _body(n: int, rng: np.random.Generator, p: ShotProfile) -> np.ndarray:
    tt = dsp.t_axis(n)
    # pressure pulse: exponential glide from body_hi down to body_lo
    f = p.body_lo + (p.body_hi - p.body_lo) * np.exp(-tt / (p.body_decay * 0.55))
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    pulse = np.sin(phase) * np.exp(-tt / p.body_decay)
    thump = dsp.membrane(n, p.body_lo * 1.35, rng, decay=p.body_decay * 1.5, count=4)
    mid = dsp.bp(dsp.white(n, rng), p.mid_lo, p.mid_hi * 1.8) * dsp.env_exp(n, 0.0008,
                                                                          p.mid_decay, -60)
    low = dsp.lp(dsp.pink(n, rng), 320.0) * dsp.env_exp(n, 0.0015, p.body_decay * 2.6, -60)
    # the blast's weight is carried by 60–250 Hz, not by a 40 Hz thump nothing can reproduce
    body = p.sub * 0.42 * (0.9 * pulse + 0.45 * thump + 0.22 * low) + 1.9 * mid
    return dsp.norm_unit(dsp.hp(body, 48.0, 2))


def _mechanical(n: int, rng: np.random.Generator, p: ShotProfile) -> np.ndarray:
    out = np.zeros(n)
    if p.ring > 0.0:
        ring = dsp.plate(n, p.ring, rng, decay=0.10, count=5, tilt=0.6)
        ring *= dsp.env_exp(n, 0.0004, 0.14, -60)
        out += p.ring_gain * dsp.norm_unit(ring)
    # bolt cycling: two small plate ticks
    for i, (at, amp) in enumerate(((p.mech_delay, 1.0), (p.mech_delay + 0.026, 0.6))):
        tick = dsp.plate(dsp.nsamp(0.05), 2600.0 * (1.0 + 0.15 * i), rng, decay=0.006, count=4)
        tick *= dsp.env_exp(len(tick), 0.0002, 0.010, -60)
        out = dsp.place(out, tick, at, amp * p.mech_gain)
    return out


def _space(x: np.ndarray, rng: np.random.Generator, p: ShotProfile) -> np.ndarray:
    n = len(x)
    dry = np.zeros(n)
    dry[: len(x)] = x
    out = dry.copy()
    if p.slap > 0.0:
        slap = np.zeros(n)
        d = dsp.nsamp(p.slap)
        slap[d:] = dsp.lp(x, 2600.0, 2)[: n - d] * 0.32
        out += slap
    tail = dsp.reverb(dsp.norm_unit(x), decay=p.tail_decay, wet=1.0, damp=p.tail_damp,
                      predelay=0.006, rng=rng)
    if len(tail) < n:
        tail = np.pad(tail, (0, n - len(tail)))
    out += p.tail_wet * dsp.norm_unit(tail[:n])
    return out


def shot(name: str, weapon_id: str, rng: np.random.Generator) -> np.ndarray:
    p = PROFILES[weapon_id]
    n = dsp.nsamp(p.length)
    layers = (_transient(n, rng, p), _body(n, rng, p), _mechanical(n, rng, p))

    # a shot is a hard attack followed by a decay; give each layer its real offset
    out = np.zeros(n)
    t_len = dsp.nsamp(min(0.055, p.length * 0.2))
    out[:t_len] += layers[0][:t_len] * 1.05
    out += layers[1] * 1.0
    out += layers[2]
    out = dsp.saturate(out, drive=p.drive, asym=0.06)
    out = dsp.hp(out, 30.0, 2)
    out = _space(out, rng, p)

    # per-variant character: tiny pitch/level differences so repeated fire does not machine-gun
    jitter = float(rng.uniform(-0.018, 0.018))
    out = dsp.tape_wobble(out, wow=0.0, flutter=0.0, depth=0.0) if False else out
    out = _varispeed(out, 1.0 + jitter)
    if rng.uniform() < 0.5:
        out = dsp.peak_eq(out, float(rng.uniform(600.0, 1400.0)), 1.2,
                          float(rng.uniform(-1.5, 1.5)))
    return dsp.fade_edges(out, 0.0004, 0.03)


def _varispeed(x: np.ndarray, ratio: float) -> np.ndarray:
    n = len(x)
    idx = np.clip(np.arange(n) * ratio, 0, n - 1)
    return np.interp(idx, np.arange(n), x)


def distant_shot(name: str, weapon_id: str, rng: np.random.Generator) -> np.ndarray:
    """The same weapon heard across the island: dulled top, longer and wetter tail."""
    p = PROFILES[weapon_id]
    dry = shot(name + "|base", weapon_id, rng)
    # a shot heard across the island has no attack left: smear the transient before it travels
    body = dsp.reverb(dry, decay=0.09, wet=0.75, damp=6000.0, predelay=0.02, rng=rng)
    body = dsp.hp(body, 55.0, 2)
    body = dsp.peak_eq(body, 380.0, 0.9, 2.5)
    tail = dsp.reverb(dsp.norm_unit(body), decay=p.tail_decay * 4.2, wet=1.0, damp=5600.0,
                      predelay=0.045, rng=rng)
    out = np.zeros(max(len(body), len(tail)))
    out[: len(body)] += 0.34 * dsp.norm_unit(body)
    out += 1.0 * dsp.norm_unit(tail)
    # the crack that carries across the water: a dry-ish 1–6 kHz layer over the diffuse tail
    crack = dsp.bp(dsp.hp(dry, 900.0), 1200.0, 6000.0) * dsp.env_exp(len(dry), 0.004, 0.09, -60)
    out = dsp.place(out, 0.22 * dsp.norm_unit(crack), 0.0, 1.0)
    # two distinct slapbacks: cliff face, then tree line
    for at, gain in ((0.19, 0.22), (0.47, 0.12)):
        sl = np.zeros(len(out))
        d = dsp.nsamp(at)
        sl[d:] = dsp.lp(out[: len(out) - d], 2400.0) * gain
        out += sl
    return dsp.fade_edges(dsp.norm_unit(out), 0.002, 0.06)


# ---------------------------------------------------------------------------------------------
# reload foley
# ---------------------------------------------------------------------------------------------

def _metal_tick(rng: np.random.Generator, base: float, decay: float = 0.012, count: int = 5,
                dur: float = 0.06) -> np.ndarray:
    n = dsp.nsamp(dur)
    x = dsp.plate(n, base, rng, decay=decay, count=count, tilt=0.62)
    x += 0.5 * dsp.bp(dsp.white(n, rng), base * 0.8, base * 2.4) * dsp.transient(n, 0.0015)
    return dsp.fade_edges(dsp.norm_unit(x), 0.0002, 0.008)


def _slide(rng: np.random.Generator, dur: float, lo: float, hi: float, grit: float = 1.0) -> np.ndarray:
    n = dsp.nsamp(dur)
    env = dsp.env_points(n, [(0.0, 0.0), (dur * 0.25, 0.55), (dur * 0.75, 0.8), (dur, 0.0)])
    x = dsp.bp(dsp.white(n, rng), lo, hi) * env
    x = x + grit * 0.4 * dsp.bp(dsp.coloured_noise(n, rng, 0.7), lo * 0.7, hi) * env
    return dsp.norm_unit(x)


def mag_out(rng: np.random.Generator, heavy: bool = False) -> np.ndarray:
    n = dsp.nsamp(0.46 if heavy else 0.36)
    out = np.zeros(n)
    out = dsp.place(out, _metal_tick(rng, 1150.0, 0.010), 0.004, 1.0)
    out = dsp.place(out, _slide(rng, 0.16, 900.0, 3400.0), 0.012, 0.42)
    out = dsp.place(out, _metal_tick(rng, 720.0, 0.016, count=6), 0.17, 0.7)
    out = dsp.place(out, dsp.membrane(dsp.nsamp(0.2), 104.0 if heavy else 132.0, rng,
                                      decay=0.05) * (0.7 if heavy else 0.4), 0.18, 0.7)
    out = dsp.lp(out, 7000.0 if heavy else 9000.0)
    out = dsp.reverb(dsp.norm_unit(out), decay=0.25, wet=0.10, rng=rng)
    return dsp.fade_edges(dsp.norm_unit(out), 0.001, 0.03)


def mag_in(rng: np.random.Generator, heavy: bool = False) -> np.ndarray:
    n = dsp.nsamp(0.40)
    out = np.zeros(n)
    out = dsp.place(out, _slide(rng, 0.10, 700.0, 2600.0, grit=0.7), 0.0, 0.34)
    thunk = dsp.membrane(dsp.nsamp(0.18), 108.0 if heavy else 132.0, rng, decay=0.055, count=5)
    out = dsp.place(out, dsp.norm_unit(thunk) * 0.9, 0.095, 0.85)
    out = dsp.place(out, _metal_tick(rng, 960.0, 0.020, count=6), 0.098, 0.9)
    out = dsp.place(out, _metal_tick(rng, 1750.0, 0.008, count=4), 0.135, 0.35)
    out = dsp.saturate(out, 1.5, 0.03)
    out = dsp.reverb(dsp.norm_unit(out), decay=0.3, wet=0.12, rng=rng)
    return dsp.fade_edges(dsp.norm_unit(out), 0.001, 0.03)


def bolt(rng: np.random.Generator, base: float = 1450.0) -> np.ndarray:
    n = dsp.nsamp(0.34)
    out = np.zeros(n)
    out = dsp.place(out, _slide(rng, 0.09, 800.0, 3800.0), 0.0, 0.30)
    out = dsp.place(out, _metal_tick(rng, base, 0.014, count=6), 0.055, 0.95)
    out = dsp.place(out, _metal_tick(rng, base * 1.32, 0.010, count=5), 0.135, 0.8)
    out = dsp.place(out, dsp.bp(dsp.white(dsp.nsamp(0.04), rng), 3000.0, 9000.0)
                    * dsp.transient(dsp.nsamp(0.04), 0.002), 0.132, 0.35)
    out = dsp.reverb(dsp.norm_unit(out), decay=0.22, wet=0.10, rng=rng)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0005, 0.02)


def dry_fire(rng: np.random.Generator, scale: float = 1.0) -> np.ndarray:
    n = dsp.nsamp(0.14)
    out = dsp.place(np.zeros(n), _metal_tick(rng, 2300.0 * scale, 0.006, count=5, dur=0.04), 0.0, 1.0)
    out = dsp.place(out, dsp.membrane(dsp.nsamp(0.08), 210.0, rng, decay=0.02, count=3), 0.0, 0.35)
    out = dsp.hp(out, 260.0)
    out = dsp.reverb(dsp.norm_unit(out), decay=0.12, wet=0.06, rng=rng)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0003, 0.01)


def draw(rng: np.random.Generator, cloth_only: bool = False, scale: float = 1.0) -> np.ndarray:
    n = dsp.nsamp(0.46)
    out = np.zeros(n)
    out = dsp.place(out, _slide(rng, 0.14, 600.0, 2400.0, grit=1.4), 0.0, 0.30)
    if not cloth_only:
        out = dsp.place(out, _metal_tick(rng, 860.0 * scale, 0.018, count=6), 0.02, 0.55)
        out = dsp.place(out, _metal_tick(rng, 1520.0 * scale, 0.010, count=5), 0.19, 0.75)
        out = dsp.place(out, _metal_tick(rng, 1180.0 * scale, 0.012, count=5), 0.27, 0.30)
    cloth = dsp.bp(dsp.pink(n, rng), 400.0, 2600.0) * dsp.env_ar(n, 0.03, 0.3, 0.05)
    out += 0.16 * dsp.norm_unit(cloth)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.2, wet=0.08, rng=rng)), 0.002, 0.04)


def holster(rng: np.random.Generator, scale: float = 1.0) -> np.ndarray:
    n = dsp.nsamp(0.34)
    out = np.zeros(n)
    out = dsp.place(out, _slide(rng, 0.09, 500.0, 2000.0, grit=1.2), 0.0, 0.26)
    out = dsp.place(out, _metal_tick(rng, 700.0 * scale, 0.014, count=5), 0.1, 0.55)
    out = dsp.place(out, dsp.membrane(dsp.nsamp(0.10), 150.0, rng, decay=0.03, count=3), 0.11, 0.4)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.16, wet=0.07, rng=rng)), 0.002, 0.03)


def casing(rng: np.random.Generator) -> np.ndarray:
    """A brass casing landing on concrete: three decaying bounces, bright and small."""
    n = dsp.nsamp(0.75)
    out = np.zeros(n)
    at = 0.0
    amp = 1.0
    freq = float(rng.uniform(3800.0, 5200.0))
    for i in range(int(rng.integers(3, 5))):
        tink = dsp.plate(n, freq * (1.0 + 0.06 * i), rng, decay=0.05 / (1 + 0.4 * i), count=6,
                         tilt=0.72)
        tink *= dsp.env_exp(n, 0.0003, 0.055 / (1 + 0.5 * i), -60)
        out = dsp.place(out, tink, at, amp)
        at += float(rng.uniform(0.055, 0.12)) * (1.0 + 0.5 * i)
        amp *= 0.55
        freq *= float(rng.uniform(0.94, 1.06))
    out = dsp.hp(out, 900.0)
    out = dsp.reverb(dsp.norm_unit(out), decay=0.3, wet=0.16, predelay=0.008, rng=rng)
    return dsp.fade_edges(dsp.norm_unit(out), 0.001, 0.04)


def sword_draw(rng: np.random.Generator, sheathe: bool = False) -> np.ndarray:
    dur = 0.75 if not sheathe else 0.55
    n = dsp.nsamp(dur)
    sweep = dsp.time_varying_lp(dsp.white(n, rng),
                                np.linspace(1800.0, 9000.0, n) if not sheathe
                                else np.linspace(9000.0, 1500.0, n), order=2)
    env = dsp.env_points(n, [(0.0, 0.15), (dur * 0.3, 0.7), (dur * 0.7, 0.9), (dur, 0.0)])
    body = dsp.bp(dsp.white(n, rng), 1200.0, 7000.0) * env
    ring = dsp.plate(n, 2800.0, rng, decay=0.35, count=7, tilt=0.8)
    ring *= dsp.env_points(n, [(0.0, 0.0), (dur * 0.5, 1.0), (dur, 0.0)])
    out = 0.55 * dsp.norm_unit(body) + 0.35 * sweep * env + 0.35 * dsp.norm_unit(ring)
    out = dsp.hp(out, 400.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.35, wet=0.18, rng=rng)), 0.003, 0.05)


def sword_swoosh(rng: np.random.Generator) -> np.ndarray:
    dur = 0.26
    n = dsp.nsamp(dur)
    cut = np.concatenate([np.linspace(900.0, 3400.0, n // 2), np.linspace(3400.0, 700.0, n - n // 2)])
    core = dsp.time_varying_lp(dsp.white(n, rng), cut, order=2)
    core += 0.4 * dsp.bp(dsp.pink(n, rng), 500.0, 2200.0)
    env = dsp.env_points(n, [(0.0, 0.0), (dur * 0.45, 1.0), (dur, 0.0)])
    out = dsp.bp(core * env, 220.0, 6000.0, order=2)
    return dsp.fade_edges(dsp.norm_unit(dsp.saturate(out, 1.2)), 0.002, 0.03)


def sword_guard(rng: np.random.Generator) -> np.ndarray:
    """Idle guard: the blade's own quiet ring, 1 s, looped by the runtime."""
    n = dsp.nsamp(1.0)
    tt = dsp.t_axis(n)
    x = dsp.plate(n, 3150.0, rng, decay=1.6, count=6, tilt=0.9)
    x *= 0.6 + 0.4 * np.sin(2.0 * np.pi * 0.7 * tt) ** 2
    x += 0.3 * dsp.bp(dsp.white(n, rng), 5000.0, 9000.0)
    x = dsp.hp(x, 1500.0)
    return dsp.loopify(dsp.norm_unit(x), n, fade_ms=20.0)


# ---------------------------------------------------------------------------------------------
# build
# ---------------------------------------------------------------------------------------------

def build() -> dict[str, list[np.ndarray]]:
    out: dict[str, list[np.ndarray]] = {}
    for w in spec.WEAPONS:
        rng = dsp.rng_for(f"weapon.{w.id}")
        out[f"weapon.{w.id}.fire"] = [shot(f"{w.id}{i}", w.id, rng) for i in range(w.shots)]
        out[f"weapon.{w.id}.fire_distant"] = [distant_shot(w.id, w.id, rng)]
        heavy = w.id in ("enemy_heavy", "rifle", "enemy_marksman")
        out[f"weapon.{w.id}.mag_out"] = [mag_out(rng, heavy)]
        out[f"weapon.{w.id}.mag_in"] = [mag_in(rng, heavy)]
        base = {"pistol": 1850.0, "rifle": 1420.0, "enemy_rifle": 1620.0,
                "enemy_heavy": 1080.0, "enemy_marksman": 1980.0}[w.id]
        out[f"weapon.{w.id}.bolt"] = [bolt(rng, base), bolt(rng, base * 0.84)]
        # every weapon's own action sounds: the longarm's springs are slower and lower
        scale = {"pistol": 1.12, "rifle": 0.92, "enemy_rifle": 1.02, "enemy_heavy": 0.78,
                 "enemy_marksman": 1.18}[w.id]
        out[f"weapon.{w.id}.dry"] = [dry_fire(rng, scale)]
        out[f"weapon.{w.id}.draw"] = [draw(rng, scale=scale)]
        out[f"weapon.{w.id}.holster"] = [holster(rng, scale)]
        out[f"weapon.{w.id}.shell"] = [casing(rng), casing(rng)]

    rng = dsp.rng_for("weapon.sword")
    out["weapon.sword.draw"] = [sword_draw(rng), sword_draw(rng)]
    out["weapon.sword.sheathe"] = [sword_draw(rng, sheathe=True)]
    out["weapon.sword.swoosh"] = [sword_swoosh(rng), sword_swoosh(rng), sword_swoosh(rng)]
    out["weapon.sword.loop_guard"] = [sword_guard(rng)]
    return out
