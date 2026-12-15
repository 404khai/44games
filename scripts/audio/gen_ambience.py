"""World ambience: looping beds for the island and the facility, plus randomised one-shots.

Beds are rendered longer than their loop and folded back with `dsp.loopify`, so the reverb and
modulation tails wrap into the head and the loop has no seam. Slow LFOs are set to whole numbers
of cycles per loop so the modulation itself loops.
"""

from __future__ import annotations

import math

import numpy as np

import dsp
import spec
from dsp import SR


def _cycles(rate_hz: float, loop_seconds: float) -> float:
    """Snap an LFO rate so it completes a whole number of cycles in the loop."""
    n = max(1.0, round(rate_hz * loop_seconds))
    return n / loop_seconds


def _lfo(n: int, rate: float, phase: float = 0.0) -> np.ndarray:
    return np.sin(2.0 * math.pi * rate * dsp.t_axis(n) + phase)


def _slow_random(n: int, rng: np.random.Generator, rate: float, smooth: float = 0.15) -> np.ndarray:
    """Smooth random drift: interpolation between random points at `rate` per second."""
    points = max(int(rate * n / SR) + 2, 3)
    vals = rng.uniform(-1.0, 1.0, points)
    tt = np.linspace(0.0, 1.0, points)
    drift = np.interp(np.linspace(0.0, 1.0, n), tt, vals)
    return dsp.lp(drift, 1.0 / max(smooth, 1e-3), 2)


# ---------------------------------------------------------------------------------------------
# island
# ---------------------------------------------------------------------------------------------

def island_wind(rng: np.random.Generator, seconds: float) -> np.ndarray:
    n = dsp.nsamp(seconds)
    t = dsp.t_axis(n)
    body_l = dsp.brown(n, rng)
    body_r = dsp.brown(n, rng)
    # one shared gust envelope so the stereo field breathes together
    gust = 0.55 + 0.45 * np.clip(_slow_random(n, rng, 0.08, 1.6) * 1.6, -1.0, 1.0) ** 2
    smooth = _slow_random(n, rng, 0.05, 2.5)
    cutoff_l = 1500.0 + 1500.0 * (0.5 + 0.5 * smooth) + 500.0 * _lfo(n, _cycles(0.11, seconds))
    cutoff_r = 1500.0 + 1500.0 * (0.5 + 0.5 * smooth) + 500.0 * _lfo(n, _cycles(0.11, seconds), 0.9)
    left = dsp.hp(dsp.time_varying_lp(body_l, np.clip(cutoff_l, 120.0, 4000.0), order=2), 130.0)
    right = dsp.hp(dsp.time_varying_lp(body_r, np.clip(cutoff_r, 120.0, 4000.0), order=2), 130.0)
    # edge whistle: a narrow band that wanders, giving the wind a coastline and a height
    whistle_f = 620.0 + 260.0 * _lfo(n, _cycles(0.07, seconds), 2.1)
    wl = dsp.time_varying_lp(dsp.white(n, rng), np.clip(whistle_f, 300.0, 1600.0), order=2)
    wr = dsp.time_varying_lp(dsp.white(n, rng), np.clip(whistle_f * 1.02, 300.0, 1600.0), order=2)
    wl = dsp.bp(wl, 450.0, 1400.0) * (0.35 + 0.35 * np.clip(_slow_random(n, rng, 0.06, 0.8), -1, 1))
    wr = dsp.bp(wr, 450.0, 1400.0) * (0.35 + 0.35 * np.clip(_slow_random(n, rng, 0.06, 0.8), -1, 1))
    # the air band is what makes wind read as wind rather than as a rumble
    air_l = dsp.hp(dsp.white(n, rng), 1800.0) * (0.30 + 0.45 * np.clip(gust - 0.55, 0.0, 1.0))
    air_r = dsp.hp(dsp.white(n, rng), 1800.0) * (0.30 + 0.45 * np.clip(gust - 0.55, 0.0, 1.0))
    mid_l = dsp.bp(dsp.white(n, rng), 700.0, 3200.0) * 0.22
    mid_r = dsp.bp(dsp.white(n, rng), 700.0, 3200.0) * 0.22
    low = dsp.lp(dsp.pink(n, rng), 110.0) * 0.22
    left = gust * dsp.norm_unit(left) + 0.16 * dsp.norm_unit(wl) + dsp.norm_unit(air_l) * 0.42 + \
        dsp.norm_unit(mid_l) * gust + low
    right = gust * dsp.norm_unit(right) + 0.16 * dsp.norm_unit(wr) + \
        dsp.norm_unit(air_r) * 0.42 + dsp.norm_unit(mid_r) * gust + low
    st = np.stack([left, right])
    return st


def island_surf(rng: np.random.Generator, seconds: float) -> np.ndarray:
    """Six irregular breakers over the loop: crash, wash, then the drag back over shingle."""
    n = dsp.nsamp(seconds)
    out = np.zeros((2, n))
    count = max(4, int(round(seconds / 8.0)))
    for i in range(count):
        at = seconds * i / count + float(rng.uniform(-0.9, 0.9))
        dur = float(rng.uniform(4.5, 7.5))
        m = dsp.nsamp(dur)
        peak = float(rng.uniform(0.55, 1.0))
        # low body of the wave
        body = dsp.lp(dsp.white(m, rng), 1800.0, 2)
        body *= dsp.env_points(m, [(0.0, 0.0), (0.12, 1.0), (0.45, 0.55), (1.0, 0.0)])
        # the wash: bright, arrives slightly after the crest
        wash = dsp.bp(dsp.white(m, rng), 1800.0, 7000.0)
        wash *= dsp.env_points(m, [(0.0, 0.0), (0.25, 0.35), (0.55, 0.7), (1.0, 0.0)])
        # shingle drag: granular, decaying, panned wide
        drag = np.zeros(m)
        for _ in range(int(m / SR * 40)):
            g = dsp.bp(dsp.white(dsp.nsamp(0.01), rng), 2500.0, 9000.0)
            g *= dsp.env_exp(len(g), 0.0001, 0.003, -60)
            dsp.place_wrap(drag, g, float(rng.uniform(0.25, 0.95)) * dur,
                           float(rng.uniform(0.02, 0.1)))
        sig = peak * (dsp.norm_unit(body) + 1.15 * dsp.norm_unit(wash) + drag)
        pan = float(rng.uniform(-0.35, 0.35))
        st = dsp.pan(dsp.norm_unit(sig), pan)
        for ch in range(2):
            dsp.place_wrap(out[ch], st[ch], at)
    # constant bed under the breakers: the sea is never silent
    bed = dsp.bp(dsp.pink(n, rng), 200.0, 2600.0) * 0.26
    out[0] += bed
    out[1] += dsp.bp(dsp.pink(n, rng), 200.0, 2600.0) * 0.26
    low = dsp.lp(dsp.pink(n, rng), 120.0) * 0.18
    out[0] += low
    out[1] += low
    return out


def island_rain(rng: np.random.Generator, seconds: float) -> np.ndarray:
    n = dsp.nsamp(seconds)
    hiss = dsp.lp(dsp.white(n, rng), 6500.0) * 0.5
    hiss2 = dsp.lp(dsp.white(n, rng), 6000.0) * 0.5
    # drop impacts as a Poisson stream, with a few heavy ones on metal or roof panels
    drops = np.zeros((2, n))
    count = int(seconds * 38)
    for _ in range(count):
        at = float(rng.uniform(0.0, seconds))
        m = dsp.nsamp(0.02)
        d = dsp.bp(dsp.white(m, rng), 1200.0, 9000.0) * dsp.env_exp(m, 0.0001, 0.004, -60)
        g = float(rng.uniform(0.02, 0.09))
        dsp.place_wrap(drops[0], dsp.norm_unit(d), at, g)
        dsp.place_wrap(drops[1], dsp.norm_unit(d), at + 0.0015, g * 0.9)
    for _ in range(int(seconds * 1.5)):
        at = float(rng.uniform(0.0, seconds))
        m = dsp.nsamp(0.3)
        ping = dsp.plate(m, float(rng.uniform(900.0, 2200.0)), rng, decay=0.06, count=4)
        ping *= dsp.env_exp(m, 0.0002, 0.05, -60)
        ch = int(rng.integers(0, 2))
        dsp.place_wrap(drops[ch], dsp.norm_unit(ping), at, float(rng.uniform(0.05, 0.14)))
    rumble = dsp.lp(dsp.pink(n, rng), 160.0) * 0.18
    out = np.stack([dsp.norm_unit(hiss) + drops[0] + rumble, dsp.norm_unit(hiss2) + drops[1] + rumble])
    return dsp.bp(out, 60.0, 14000.0)


# ---------------------------------------------------------------------------------------------
# facility
# ---------------------------------------------------------------------------------------------

def facility_hvac(rng: np.random.Generator, seconds: float) -> np.ndarray:
    n = dsp.nsamp(seconds)
    tt = dsp.t_axis(n)
    hum = (dsp.sine(n, 47.0) + 0.45 * dsp.sine(n, 94.0) + 0.18 * dsp.sine(n, 141.0))
    hum *= 0.8 + 0.2 * _lfo(n, _cycles(0.2, seconds))
    fan_l = dsp.bp(dsp.brown(n, rng), 140.0, 2400.0)
    fan_r = dsp.bp(dsp.brown(n, rng), 140.0, 2400.0)
    fan_mod = 0.75 + 0.25 * _lfo(n, _cycles(0.33, seconds))
    air_l = dsp.hp(dsp.white(n, rng), 3000.0) * 0.07 + dsp.bp(dsp.white(n, rng), 700.0, 3200.0) * 0.13
    air_r = dsp.hp(dsp.white(n, rng), 3000.0) * 0.07 + dsp.bp(dsp.white(n, rng), 700.0, 3200.0) * 0.13
    rattle = np.zeros(n)
    for _ in range(int(seconds * 0.7)):
        at = float(rng.uniform(0.0, seconds))
        m = dsp.nsamp(0.04)
        r = dsp.bp(dsp.white(m, rng), 700.0, 2600.0) * dsp.transient(m, 0.006)
        dsp.place_wrap(rattle, dsp.norm_unit(r), at, float(rng.uniform(0.02, 0.07)))
    left = 0.30 * dsp.norm_unit(hum) + fan_mod * dsp.norm_unit(fan_l) + air_l + rattle
    right = 0.30 * dsp.norm_unit(hum) + fan_mod * dsp.norm_unit(fan_r) + air_r + rattle * 0.8
    return np.stack([left, right])


def facility_buzz(rng: np.random.Generator, seconds: float) -> np.ndarray:
    n = dsp.nsamp(seconds)
    tt = dsp.t_axis(n)
    mains = (dsp.sine(n, 50.0) * 0.22 + dsp.sine(n, 100.0) * 0.55 + dsp.sine(n, 150.0) * 0.45 +
             dsp.sine(n, 300.0) * 0.30 + dsp.sine(n, 600.0) * 0.16 + dsp.sine(n, 1200.0) * 0.09)
    flicker = 0.7 + 0.3 * (0.5 + 0.5 * _lfo(n, _cycles(7.3, seconds)))
    buzz = mains * flicker
    buzz = dsp.saturate(buzz, 2.2, 0.08) * 0.6
    whine = dsp.sine(n, 11800.0) * 0.05 * (0.6 + 0.4 * _lfo(n, _cycles(0.13, seconds), 1.0))
    sputter = np.zeros((2, n + dsp.nsamp(0.05)))
    for _ in range(int(seconds * 1.2)):
        at = float(rng.uniform(0.0, seconds))
        m = dsp.nsamp(0.03)
        s = dsp.bp(dsp.white(m, rng), 1500.0, 6000.0) * dsp.transient(m, 0.004)
        ch = int(rng.integers(0, 2))
        dsp.place_wrap(sputter[ch], dsp.norm_unit(s), at, float(rng.uniform(0.02, 0.06)))
    breath = dsp.bp(dsp.white(n, rng), 700.0, 3600.0) * 0.16
    left = dsp.norm_unit(buzz) + whine + sputter[0][:n] + breath
    right = dsp.norm_unit(buzz) + dsp.sine(n, 11800.0, 0.4) * 0.05 + sputter[1][:n] + breath
    return np.stack([left, right])


def facility_machinery(rng: np.random.Generator, seconds: float) -> np.ndarray:
    """A pump working somewhere behind two walls: period 0.8 s, muffled, with a low bed."""
    n = dsp.nsamp(seconds)
    period = 0.8
    out = np.zeros((2, n + dsp.nsamp(2.0)))
    count = int(seconds / period)
    for i in range(count):
        at = i * period + float(rng.uniform(-0.01, 0.01))
        m = dsp.nsamp(0.5)
        thump = dsp.membrane(m, 48.0, rng, decay=0.09, count=5)
        thump *= dsp.env_exp(m, 0.002, 0.12, -60)
        tick = dsp.plate(m, float(rng.uniform(380.0, 520.0)), rng, decay=0.12, count=5, tilt=0.6)
        tick *= dsp.env_exp(m, 0.0005, 0.16, -60)
        sig = dsp.norm_unit(thump) + 0.45 * dsp.norm_unit(tick)
        if i % 4 == 3:
            sig = dsp.place(sig, dsp.norm_unit(dsp.plate(dsp.nsamp(0.6), 320.0, rng, decay=0.3,
                                                         count=6)), 0.25, 0.35)
        amp = 0.75 + 0.25 * float(rng.uniform())
        dsp.place_wrap(out[0], dsp.lp(sig, 2600.0), at, amp)
        dsp.place_wrap(out[1], dsp.lp(sig, 2400.0), at + 0.004, amp * 0.9)
    bed = dsp.lp(dsp.pink(n + dsp.nsamp(2.0), rng), 320.0) * 0.32
    out[0] += bed
    out[1] += dsp.lp(dsp.pink(n + dsp.nsamp(2.0), rng), 320.0) * 0.32
    air = dsp.bp(dsp.white(n + dsp.nsamp(2.0), rng), 900.0, 5000.0) * 0.05
    out[0] += air
    out[1] += air
    return out


def dropship_engine(rng: np.random.Generator, seconds: float) -> np.ndarray:
    """Turbine roar inside the hull: blade-pass pulse over low thrust and a gear whine."""
    n = dsp.nsamp(seconds)
    tt = dsp.t_axis(n)
    thrust = dsp.saw(n, 41.0, harmonics=18) + 0.7 * dsp.saw(n, 61.5, harmonics=14)
    thrust = dsp.lp(thrust, 320.0, 2) * 0.75
    roar = dsp.bp(dsp.brown(n, rng), 180.0, 5200.0)
    roar_r = dsp.bp(dsp.brown(n, rng), 180.0, 5200.0)
    blade = 0.7 + 0.3 * np.sin(2.0 * math.pi * 26.0 * tt) ** 2
    whine = dsp.sine(n, 1740.0) * 0.12 + dsp.sine(n, 2610.0) * 0.05
    flutter = 0.85 + 0.15 * _lfo(n, _cycles(0.6, seconds))
    low = dsp.lp(dsp.pink(n, rng), 90.0) * 0.45
    left = 0.48 * dsp.norm_unit(thrust) + blade * dsp.norm_unit(roar) * 1.25 + whine + low
    right = 0.48 * dsp.norm_unit(thrust) + blade * dsp.norm_unit(roar_r) * 1.25 + \
        dsp.sine(n, 1740.0, 1.1) * 0.12 + low
    return np.stack([left, right]) * flutter


def freefall_wind(rng: np.random.Generator, seconds: float) -> np.ndarray:
    """Air at terminal velocity: dense broadband rush with fast gusts and a body rumble."""
    n = dsp.nsamp(seconds)
    rush_l = dsp.brown(n, rng)
    rush_r = dsp.brown(n, rng)
    gust = 0.7 + 0.3 * np.clip(_slow_random(n, rng, 0.6, 0.25) * 2.0, -1.0, 1.0)
    cut_l = 900.0 + 700.0 * _lfo(n, _cycles(0.9, seconds)) + 400.0 * _lfo(n, _cycles(2.3, seconds))
    cut_r = 900.0 + 700.0 * _lfo(n, _cycles(0.9, seconds), 1.4) + \
        400.0 * _lfo(n, _cycles(2.3, seconds), 2.0)
    left = dsp.time_varying_lp(rush_l, np.clip(cut_l, 300.0, 5000.0), 2) * gust
    right = dsp.time_varying_lp(rush_r, np.clip(cut_r, 300.0, 5000.0), 2) * gust
    hiss_l = dsp.hp(dsp.white(n, rng), 2200.0) * 0.19
    hiss_r = dsp.hp(dsp.white(n, rng), 2200.0) * 0.19
    mid = dsp.bp(dsp.white(n, rng), 500.0, 4200.0) * 0.55
    rumble = dsp.lp(dsp.pink(n, rng), 70.0) * 0.30
    return np.stack([dsp.norm_unit(left) + hiss_l + mid + rumble,
                     dsp.norm_unit(right) + hiss_r + mid + rumble])


# ---------------------------------------------------------------------------------------------
# one-shots
# ---------------------------------------------------------------------------------------------

def rustle(rng: np.random.Generator) -> np.ndarray:
    dur = float(rng.uniform(0.7, 1.5))
    n = dsp.nsamp(dur)
    leaves = np.zeros(n)
    count = int(dur * 90)
    for _ in range(count):
        m = dsp.nsamp(0.03)
        g = dsp.bp(dsp.white(m, rng), 1800.0, 9000.0) * dsp.env_exp(m, 0.0002, 0.008, -60)
        leaves = dsp.place(leaves, dsp.norm_unit(g), float(rng.uniform(0.0, dur - 0.03)),
                           float(rng.uniform(0.05, 0.35)) * rng.uniform(0.5, 1.0))
    body = dsp.bp(dsp.pink(n, rng), 700.0, 4000.0) * dsp.env_points(
        n, [(0.0, 0.0), (dur * 0.25, 0.55), (dur * 0.7, 0.35), (dur, 0.0)])
    out = leaves + 0.4 * dsp.norm_unit(body)
    return dsp.fade_edges(dsp.norm_unit(out), 0.004, 0.05)


def gust(rng: np.random.Generator) -> np.ndarray:
    dur = float(rng.uniform(2.6, 4.6))
    n = dsp.nsamp(dur)
    core = dsp.brown(n, rng)
    cut = np.concatenate([np.linspace(260.0, 1500.0, n // 2), np.linspace(1500.0, 300.0,
                                                                          n - n // 2)])
    wind = dsp.time_varying_lp(core, cut, 2)
    wind *= dsp.env_points(n, [(0.0, 0.0), (dur * 0.35, 1.0), (dur * 0.7, 0.5), (dur, 0.0)])
    whistle = dsp.bp(dsp.white(n, rng), 600.0, 1300.0) * dsp.env_points(
        n, [(0.0, 0.0), (dur * 0.5, 0.5), (dur, 0.0)]) * 0.25
    return dsp.fade_edges(dsp.norm_unit(dsp.norm_unit(wind) + whistle), 0.02, 0.08)


def rain_hit(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.28)
    ping = dsp.plate(n, float(rng.uniform(1100.0, 2400.0)), rng, decay=0.05, count=4)
    ping *= dsp.env_exp(n, 0.0002, 0.04, -60)
    splash = dsp.bp(dsp.white(n, rng), 2000.0, 8000.0) * dsp.env_exp(n, 0.0004, 0.02, -60)
    return dsp.fade_edges(dsp.norm_unit(ping + 0.5 * dsp.norm_unit(splash)), 0.0005, 0.02)


def drip(rng: np.random.Generator) -> np.ndarray:
    """A drop into standing water in a concrete room: chirp down, then the room answers."""
    dur = 1.6
    n = dsp.nsamp(dur)
    f0 = float(rng.uniform(900.0, 1500.0))
    chirp = dsp.sweep(dsp.nsamp(0.07), f0, f0 * 0.42, curve=0.55)
    chirp *= dsp.env_exp(len(chirp), 0.0004, 0.02, -60)
    splash = dsp.bp(dsp.white(dsp.nsamp(0.1), rng), 900.0, 6000.0)
    splash *= dsp.env_exp(len(splash), 0.0004, 0.012, -60)
    sig = np.zeros(n)
    sig = dsp.place(sig, dsp.norm_unit(chirp), 0.0, 1.0)
    sig = dsp.place(sig, dsp.norm_unit(splash), 0.005, 0.35)
    out = dsp.reverb(sig, decay=1.8, wet=0.55, damp=3000.0, predelay=0.02, rng=rng)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0008, 0.15)


def metal_moan(rng: np.random.Generator) -> np.ndarray:
    """Structure settling: two close resonances beating against each other under load."""
    dur = float(rng.uniform(2.2, 3.8))
    n = dsp.nsamp(dur)
    f0 = float(rng.uniform(120.0, 260.0))
    glide = dsp.sweep(n, f0, f0 * float(rng.uniform(0.72, 0.9)), curve=1.1)
    glide2 = dsp.sweep(n, f0 * 1.007, f0 * 0.74, curve=1.0)
    body = (glide + 0.7 * glide2) * dsp.env_points(
        n, [(0.0, 0.0), (dur * 0.3, 1.0), (dur * 0.75, 0.6), (dur, 0.0)])
    body = dsp.saturate(body, 1.6, 0.1)
    body = dsp.bp(body, 60.0, 1200.0)
    ring = dsp.plate(n, float(rng.uniform(420.0, 900.0)), rng, decay=dur * 0.5, count=6, tilt=0.7)
    ring *= dsp.env_points(n, [(0.0, 0.0), (dur * 0.4, 0.5), (dur, 0.0)])
    out = dsp.norm_unit(body) + 0.3 * dsp.norm_unit(ring)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=1.2, wet=0.35, rng=rng)), 0.01, 0.2)


def distant_rumble(rng: np.random.Generator) -> np.ndarray:
    dur = 3.4
    n = dsp.nsamp(dur)
    body = dsp.lp(dsp.brown(n, rng), 160.0, 2)
    body *= dsp.env_points(n, [(0.0, 0.0), (0.08, 1.0), (0.4, 0.6), (dur, 0.0)])
    sub = dsp.sweep(n, 48.0, 30.0, curve=1.4) * dsp.env_exp(n, 0.01, 0.6, -60) * 0.5
    out = dsp.norm_unit(body) + sub
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=1.6, wet=0.4, damp=2000.0,
                                                  rng=rng)), 0.02, 0.2)


# ---------------------------------------------------------------------------------------------
# build
# ---------------------------------------------------------------------------------------------

BED_BUILDERS = {
    "ambience.island.wind": (island_wind, 0.9),      # extra 0.9 s of tail folded back
    "ambience.island.surf": (island_surf, 1.6),
    "ambience.island.rain": (island_rain, 0.6),
    "ambience.facility.hvac": (facility_hvac, 0.8),
    "ambience.facility.buzz": (facility_buzz, 1.4),
    "ambience.facility.machinery": (facility_machinery, 1.0),
    "ambience.dropship.engine": (dropship_engine, 1.0),
    "ambience.freefall.wind": (freefall_wind, 1.0),
}

ONESHOT_BUILDERS = {
    "ambience.island.rustle": rustle,
    "ambience.island.gust": gust,
    "ambience.island.rain_hit": rain_hit,
    "ambience.facility.drip": drip,
    "ambience.facility.moan": metal_moan,
    "ambience.facility.rumble": distant_rumble,
}


def build() -> dict[str, list[np.ndarray]]:
    out: dict[str, list[np.ndarray]] = {}
    for name, (fn, tail) in BED_BUILDERS.items():
        cfg = spec.AMBIENCE_LOOPS[name.split("ambience.", 1)[1]]
        loop_seconds = cfg["seconds"]
        rng = dsp.rng_for(name)
        rendered = fn(rng, loop_seconds + tail)
        n = dsp.nsamp(loop_seconds)
        # fold the rendered tail back over the head: the loop has no seam and no taper
        st = np.stack([dsp.loopify(ch, n) for ch in rendered])
        out[name] = [st]

    for prefix, fn in ONESHOT_BUILDERS.items():
        names = [n for n in spec.EVENTS if n.startswith(prefix)]
        for name in names:
            rng = dsp.rng_for(name)
            out[name] = [fn(rng)]
    return out
