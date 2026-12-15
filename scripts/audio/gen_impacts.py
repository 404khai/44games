"""Impacts, bodies, footsteps and takedowns.

Surfaces are built from what the material actually does: metals ring in inharmonic modes and
decay slowly, concrete answers with a mid-band dust puff and no ringing, glass rings high and
short with shards, water swallows the transient and bubbles, foliage is a granular high-band
burst, and a WARDEN's body is armour plate over hydraulics.
"""

from __future__ import annotations

import numpy as np

import dsp
import spec
from dsp import SR


# ---------------------------------------------------------------------------------------------
# bullet impacts
# ---------------------------------------------------------------------------------------------

def impact_metal(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.55)
    base = float(rng.uniform(1700.0, 2600.0))
    ring = dsp.plate(n, base, rng, decay=0.28, count=7, tilt=0.78)
    ring *= dsp.env_exp(n, 0.0003, 0.34, -60)
    spall = dsp.bp(dsp.white(n, rng), 1800.0, 11000.0) * dsp.env_exp(n, 0.0002, 0.03, -60)
    thud = dsp.membrane(n, 150.0, rng, decay=0.03, count=3) * 0.7
    out = 0.85 * dsp.norm_unit(ring) + 0.9 * spall + 0.5 * dsp.norm_unit(thud)
    out = dsp.saturate(out, 1.4, 0.05)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.4, wet=0.18, rng=rng)), 0.001, 0.05)


def impact_concrete(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.40)
    puff = dsp.bp(dsp.white(n, rng), 350.0, 4200.0) * dsp.env_exp(n, 0.0004, 0.045, -60)
    grit = np.zeros(n)
    for _ in range(int(rng.integers(5, 9))):
        at = float(rng.uniform(0.0, 0.16))
        g = dsp.bp(dsp.white(dsp.nsamp(0.012), rng), 900.0, 6000.0)
        g *= dsp.env_exp(len(g), 0.0001, 0.004, -60)
        grit = dsp.place(grit, g, at, float(rng.uniform(0.15, 0.5)))
    dust = dsp.lp(dsp.pink(n, rng), 900.0) * dsp.env_exp(n, 0.002, 0.09, -60)
    thud = dsp.membrane(n, 120.0, rng, decay=0.025, count=3) * 0.5
    out = 0.95 * dsp.norm_unit(puff) + grit + 0.55 * dsp.norm_unit(dust) + 0.45 * dsp.norm_unit(thud)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.25, wet=0.12, rng=rng)), 0.001, 0.03)


def impact_glass(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.65)
    shards = np.zeros(n)
    for _ in range(int(rng.integers(6, 12))):
        at = float(rng.uniform(0.0, 0.25))
        f = float(rng.uniform(4500.0, 9500.0))
        s = dsp.plate(dsp.nsamp(0.18), f, rng, decay=0.05, count=4, tilt=0.7)
        s *= dsp.env_exp(len(s), 0.0001, 0.06, -60)
        shards = dsp.place(shards, s, at, float(rng.uniform(0.2, 0.6)))
    burst = dsp.hp(dsp.white(n, rng), 3000.0) * dsp.env_exp(n, 0.0002, 0.035, -60)
    tinkle = dsp.hp(dsp.pink(n, rng), 6000.0) * dsp.env_exp(n, 0.002, 0.22, -60)
    out = 0.85 * burst + shards + 0.35 * dsp.norm_unit(tinkle)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.45, wet=0.20, predelay=0.006,
                                                  rng=rng)), 0.001, 0.04)


def impact_water(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.55)
    splat = dsp.lp(dsp.white(n, rng), 2600.0) * dsp.env_exp(n, 0.0004, 0.06, -60)
    spray = dsp.bp(dsp.white(n, rng), 1600.0, 8000.0) * dsp.env_exp(n, 0.001, 0.18, -60)
    bubbles = np.zeros(n)
    for _ in range(int(rng.integers(4, 8))):
        f0 = float(rng.uniform(500.0, 1400.0))
        b = dsp.sweep(dsp.nsamp(0.05), f0, f0 * float(rng.uniform(1.4, 2.4)), curve=0.7)
        b *= dsp.env_exp(len(b), 0.001, 0.012, -60)
        bubbles = dsp.place(bubbles, b, float(rng.uniform(0.0, 0.22)), float(rng.uniform(0.15, 0.4)))
    out = 0.9 * dsp.norm_unit(splat) + 0.5 * dsp.norm_unit(spray) + bubbles
    out = dsp.lp(out, 7000.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.3, wet=0.15, rng=rng)), 0.001, 0.04)


def impact_foliage(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.38)
    leaves = np.zeros(n)
    for _ in range(int(rng.integers(8, 14))):
        at = float(rng.uniform(0.0, 0.20))
        g = dsp.bp(dsp.white(dsp.nsamp(0.02), rng), 2400.0, 9000.0)
        g *= dsp.env_exp(len(g), 0.0002, 0.008, -60)
        leaves = dsp.place(leaves, g, at, float(rng.uniform(0.1, 0.4)))
    rustle = dsp.bp(dsp.pink(n, rng), 1200.0, 6000.0) * dsp.env_exp(n, 0.004, 0.09, -60)
    thud = dsp.lp(dsp.membrane(n, 90.0, rng, decay=0.02, count=3), 400.0) * 0.4
    out = leaves + 0.8 * dsp.norm_unit(rustle) + 0.4 * dsp.norm_unit(thud)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.22, wet=0.10, rng=rng)), 0.001, 0.03)


def impact_body(rng: np.random.Generator) -> np.ndarray:
    """A WARDEN taking a round: hydraulic thud under a struck armour plate."""
    n = dsp.nsamp(0.62)
    thud = dsp.membrane(n, 95.0, rng, decay=0.09, count=5)
    thud *= dsp.env_exp(n, 0.0006, 0.13, -60)
    plate_hit = dsp.plate(n, float(rng.uniform(900.0, 1400.0)), rng, decay=0.22, count=6, tilt=0.75)
    plate_hit *= dsp.env_exp(n, 0.0003, 0.26, -60)
    wet = dsp.bp(dsp.white(n, rng), 500.0, 2600.0) * dsp.env_exp(n, 0.0008, 0.05, -60)
    servo = dsp.bp(dsp.white(n, rng), 220.0, 900.0) * dsp.env_ar(n, 0.01, 0.2, 0.04) * 0.25
    out = 1.0 * dsp.norm_unit(thud) + 0.55 * dsp.norm_unit(plate_hit) + 0.9 * wet + servo
    out = dsp.saturate(out, 1.5, 0.04)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.45, wet=0.16, rng=rng)), 0.001, 0.05)


def ricochet(rng: np.random.Generator) -> np.ndarray:
    dur = float(rng.uniform(0.45, 0.75))
    n = dsp.nsamp(dur)
    f0 = float(rng.uniform(2800.0, 4200.0))
    bend = dsp.sweep(n, f0, f0 * float(rng.uniform(0.45, 0.62)), curve=1.6)
    bend2 = dsp.sweep(n, f0 * 1.51, f0 * 0.83, curve=1.5)
    tone = (bend + 0.4 * bend2) * dsp.env_points(
        n, [(0.0, 0.9), (dur * 0.15, 1.0), (dur * 0.7, 0.25), (dur, 0.0)])
    hiss = dsp.bp(dsp.white(n, rng), 3000.0, 12000.0) * dsp.env_points(
        n, [(0.0, 0.8), (dur * 0.08, 0.5), (dur, 0.0)])
    out = 0.75 * dsp.norm_unit(tone) + 0.5 * dsp.norm_unit(hiss)
    out = dsp.saturate(out, 1.3)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.5, wet=0.25, rng=rng)), 0.001, 0.05)


def whizzby(rng: np.random.Generator) -> np.ndarray:
    """A round passing the ear: the band sweeps up into the pass, then away and down."""
    dur = 0.30
    n = dsp.nsamp(dur)
    cut = np.concatenate([
        np.geomspace(700.0, 4200.0, n // 2),
        np.geomspace(4200.0, 520.0, n - n // 2),
    ])
    core = dsp.time_varying_lp(dsp.white(n, rng), cut, order=2)
    crack = dsp.bp(dsp.white(n, rng), 2500.0, 9000.0) * dsp.transient(n, 0.003)
    env = dsp.env_points(n, [(0.0, 0.15), (dur * 0.5, 1.0), (dur, 0.0)])
    out = dsp.norm_unit(core) * env * 0.9 + 0.5 * dsp.norm_unit(crack) * env
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.18, wet=0.10, rng=rng)), 0.001, 0.03)


# ---------------------------------------------------------------------------------------------
# sword
# ---------------------------------------------------------------------------------------------

def sword_hit_armour(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(1.0)
    base = float(rng.uniform(1150.0, 1500.0))
    clang = dsp.plate(n, base, rng, decay=0.55, count=8, tilt=0.82)
    clang *= dsp.env_exp(n, 0.0002, 0.62, -60)
    strike = dsp.bp(dsp.white(n, rng), 1800.0, 9000.0) * dsp.env_exp(n, 0.0002, 0.02, -60)
    body = dsp.membrane(n, 130.0, rng, decay=0.06, count=4) * 0.5
    out = 0.9 * dsp.norm_unit(clang) + 0.85 * strike + 0.45 * dsp.norm_unit(body)
    out = dsp.saturate(out, 1.5, 0.04)
    out = dsp.hp(out, 160.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.7, wet=0.24, damp=5000.0,
                                                  rng=rng)), 0.001, 0.08)


def sword_hit_concrete(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.62)
    crunch = dsp.bp(dsp.white(n, rng), 600.0, 5000.0) * dsp.env_exp(n, 0.0002, 0.035, -60)
    grit = np.zeros(n)
    for _ in range(int(rng.integers(4, 8))):
        g = dsp.bp(dsp.white(dsp.nsamp(0.02), rng), 1200.0, 7000.0)
        g *= dsp.env_exp(len(g), 0.0001, 0.006, -60)
        grit = dsp.place(grit, g, float(rng.uniform(0.0, 0.14)), float(rng.uniform(0.2, 0.5)))
    ring = dsp.plate(n, float(rng.uniform(2100.0, 2700.0)), rng, decay=0.22, count=6, tilt=0.7)
    ring *= dsp.env_exp(n, 0.0003, 0.3, -60)
    out = 0.95 * dsp.norm_unit(crunch) + grit + 0.35 * dsp.norm_unit(ring)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.4, wet=0.18, rng=rng)), 0.001, 0.05)


def sword_parry(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(1.3)
    a = dsp.plate(n, float(rng.uniform(2300.0, 2650.0)), rng, decay=0.7, count=8, tilt=0.86)
    b = dsp.plate(n, float(rng.uniform(3300.0, 3800.0)), rng, decay=0.5, count=6, tilt=0.9)
    ring = (dsp.norm_unit(a) + 0.6 * dsp.norm_unit(b)) * dsp.env_exp(n, 0.0002, 0.55, -60)
    spark = dsp.hp(dsp.white(n, rng), 5000.0) * dsp.env_exp(n, 0.0002, 0.02, -60)
    out = 0.95 * ring + 0.8 * spark
    out = dsp.hp(out, 500.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.9, wet=0.3, damp=6000.0,
                                                  rng=rng)), 0.0008, 0.1)


# ---------------------------------------------------------------------------------------------
# footsteps and movement
# ---------------------------------------------------------------------------------------------

def _surface_layer(rng: np.random.Generator, n: int, surface: str) -> tuple[np.ndarray, float]:
    if surface == "concrete":
        tick = dsp.bp(dsp.white(n, rng), 700.0, 5200.0) * dsp.env_exp(n, 0.0004, 0.018, -60)
        body = dsp.membrane(n, 85.0, rng, decay=0.035, count=3)
        return dsp.norm_unit(0.9 * tick + 0.55 * dsp.norm_unit(body)), 1.0
    if surface == "metal":
        tick = dsp.plate(n, float(rng.uniform(620.0, 980.0)), rng, decay=0.09, count=6, tilt=0.7)
        tick *= dsp.env_exp(n, 0.0003, 0.11, -60)
        body = dsp.membrane(n, 110.0, rng, decay=0.03, count=3)
        return dsp.norm_unit(0.8 * dsp.norm_unit(tick) + 0.45 * dsp.norm_unit(body)), 1.15
    # soil
    crunch = dsp.lp(dsp.white(n, rng), 2200.0) * dsp.env_exp(n, 0.0006, 0.03, -60)
    grains = np.zeros(n)
    for _ in range(int(rng.integers(3, 6))):
        g = dsp.lp(dsp.white(dsp.nsamp(0.01), rng), 4000.0) * dsp.env_exp(dsp.nsamp(0.01), 0.0001,
                                                                         0.003, -60)
        grains = dsp.place(grains, g, float(rng.uniform(0.0, 0.05)), float(rng.uniform(0.2, 0.5)))
    body = dsp.membrane(n, 70.0, rng, decay=0.04, count=3)
    return dsp.norm_unit(0.7 * dsp.norm_unit(crunch) + grains + 0.5 * dsp.norm_unit(body)), 0.85


def footstep(rng: np.random.Generator, runner: str, surface: str) -> np.ndarray:
    dur = 0.30 if runner in ("killshot", "sentinel") else 0.28
    n = dsp.nsamp(dur)
    surface_sig, _ = _surface_layer(rng, n, surface)
    out = np.zeros(n)

    if runner == "killshot":
        # heavy robot: servo whir into the plant, plate and chassis resonance, hard sole
        servo = dsp.bp(dsp.white(n, rng), 260.0, 1200.0) * dsp.env_ar(n, 0.02, 0.12, 0.03) * 0.3
        chassis = dsp.plate(n, float(rng.uniform(180.0, 260.0)), rng, decay=0.05, count=5,
                            tilt=0.6)
        chassis *= dsp.env_exp(n, 0.0006, 0.07, -60)
        heel = dsp.membrane(n, 62.0, rng, decay=0.055, count=4)
        out += 0.95 * dsp.norm_unit(surface_sig) + 0.5 * dsp.norm_unit(chassis) + \
            0.55 * dsp.norm_unit(heel) + servo
        out = dsp.saturate(out, 1.5, 0.05)
    elif runner == "sentinel":
        # lighter boot, cloth and cape, a soft plant rather than a scuff: less top, more thud
        cloth = dsp.bp(dsp.pink(n, rng), 400.0, 2600.0) * dsp.env_ar(n, 0.015, 0.13, 0.02) * 0.30
        heel = dsp.membrane(n, 82.0, rng, decay=0.055, count=5)
        out += 0.80 * dsp.norm_unit(surface_sig) + 0.70 * dsp.norm_unit(heel) + cloth
        out = dsp.lp(out, 4600.0)
        out = dsp.shelf(out, 3000.0, -3.5)
    else:
        # WARDEN archetypes: scout light and bright, gunner standard, marksman crisp,
        # officer heavy with strapping that jingles
        bright = {"scout": 1.25, "gunner": 1.0, "marksman": 1.1, "officer": 0.85}[runner]
        weight = {"scout": 0.45, "gunner": 0.8, "marksman": 0.6, "officer": 1.1}[runner]
        plate = dsp.plate(n, float(rng.uniform(400.0, 700.0)) * bright, rng, decay=0.05, count=5,
                          tilt=0.65)
        plate *= dsp.env_exp(n, 0.0005, 0.06, -60)
        thud = dsp.membrane(n, 55.0 * bright, rng, decay=0.05, count=4)
        out += 0.7 * dsp.norm_unit(surface_sig) + weight * dsp.norm_unit(thud) + \
            0.4 * dsp.norm_unit(plate)
        if runner == "officer":
            for _ in range(3):
                jing = dsp.plate(dsp.nsamp(0.06), float(rng.uniform(2400.0, 3800.0)), rng,
                                 decay=0.02, count=3)
                jing *= dsp.transient(len(jing), 0.004)
                out = dsp.place(out, dsp.norm_unit(jing), float(rng.uniform(0.02, 0.09)), 0.13)
        out = dsp.saturate(out, 1.2)

    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.22 if surface != "metal" else 0.35,
                                                  wet=0.10, rng=rng)), 0.001, 0.04)


def jump(rng: np.random.Generator, runner: str) -> np.ndarray:
    n = dsp.nsamp(0.42)
    out = np.zeros(n)
    servo = dsp.bp(dsp.white(n, rng), 240.0, 2400.0) * dsp.env_points(
        n, [(0.0, 0.2), (0.08, 1.0), (0.3, 0.15), (0.42, 0.0)])
    cloth = dsp.bp(dsp.pink(n, rng), 600.0, 3000.0) * dsp.env_ar(n, 0.02, 0.25, 0.05) * 0.4
    tap = dsp.membrane(dsp.nsamp(0.12), 90.0, rng, decay=0.04, count=3)
    out += 0.55 * dsp.norm_unit(servo) + cloth
    out = dsp.place(out, dsp.norm_unit(tap), 0.0, 0.7)
    if runner == "sentinel":
        out = dsp.place(out, dsp.norm_unit(cloth) * 0.6, 0.06, 0.5)
    return dsp.fade_edges(dsp.norm_unit(out), 0.002, 0.05)


def land(rng: np.random.Generator, runner: str, hard: bool = False) -> np.ndarray:
    dur = 0.75 if hard else 0.45
    n = dsp.nsamp(dur)
    out = np.zeros(n)
    thud = dsp.membrane(n, 52.0 if hard else 72.0, rng, decay=0.10 if hard else 0.06, count=5)
    thud *= dsp.env_exp(n, 0.0008, 0.16 if hard else 0.09, -60)
    surface_sig, _ = _surface_layer(rng, n, "concrete")
    servo = dsp.bp(dsp.white(n, rng), 200.0, 1500.0) * dsp.env_ar(n, 0.005, 0.2, 0.04) * (
        0.4 if hard else 0.22)
    out += (1.0 if hard else 0.75) * dsp.norm_unit(thud) + 0.55 * dsp.norm_unit(surface_sig) + servo
    if hard:
        clatter = np.zeros(n)
        for i in range(int(rng.integers(3, 6))):
            c = dsp.plate(dsp.nsamp(0.09), float(rng.uniform(1200.0, 3200.0)), rng, decay=0.03,
                          count=4)
            c *= dsp.env_exp(len(c), 0.0002, 0.04, -60)
            clatter = dsp.place(clatter, dsp.norm_unit(c), float(rng.uniform(0.01, 0.18)),
                                float(rng.uniform(0.1, 0.28)))
        out += clatter
    if runner == "sentinel":
        out = dsp.lp(out, 6000.0)
        out *= 0.85
    out = dsp.saturate(out, 1.4, 0.04)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.3, wet=0.12, rng=rng)), 0.001, 0.05)


def enemy_land(rng: np.random.Generator, arch: str) -> np.ndarray:
    out = land(rng, arch, hard=False)
    weight = {"scout": 0.75, "gunner": 1.0, "marksman": 0.85, "officer": 1.15}[arch]
    return dsp.norm_unit(out * weight)


def takedown_drop(rng: np.random.Generator) -> np.ndarray:
    """A body hitting the deck: chassis thud, plate clatter, cloth, then settling servos."""
    n = dsp.nsamp(1.1)
    out = np.zeros(n)
    thud = dsp.membrane(n, 55.0, rng, decay=0.14, count=6)
    thud *= dsp.env_exp(n, 0.001, 0.22, -60)
    out += 1.0 * dsp.norm_unit(thud)
    clatter = np.zeros(n)
    for i in range(int(rng.integers(4, 7))):
        c = dsp.plate(dsp.nsamp(0.16), float(rng.uniform(700.0, 2600.0)), rng, decay=0.05, count=5)
        c *= dsp.env_exp(len(c), 0.0002, 0.07, -60)
        clatter = dsp.place(clatter, dsp.norm_unit(c), 0.02 + float(rng.uniform(0.0, 0.34)),
                            float(rng.uniform(0.15, 0.45)) * (0.8 ** i))
    out += clatter
    cloth = dsp.bp(dsp.pink(n, rng), 300.0, 2200.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.05, 0.7), (0.4, 0.2), (1.1, 0.0)]) * 0.35
    out += cloth
    settle = dsp.bp(dsp.white(n, rng), 180.0, 900.0) * dsp.env_points(
        n, [(0.4, 0.0), (0.7, 0.5), (1.1, 0.0)]) * 0.18
    out += settle
    out = dsp.saturate(out, 1.5, 0.05)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.5, wet=0.18, rng=rng)), 0.001, 0.06)


def takedown_impact(rng: np.random.Generator) -> np.ndarray:
    """The grab and the strike: suit strain, a hard contact, a short metallic snap."""
    n = dsp.nsamp(0.55)
    out = np.zeros(n)
    strain = dsp.bp(dsp.pink(n, rng), 250.0, 1800.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.06, 0.8), (0.2, 0.4), (0.55, 0.0)])
    out += dsp.norm_unit(strain) * 0.7
    hit = dsp.membrane(dsp.nsamp(0.25), 88.0, rng, decay=0.05, count=5)
    out = dsp.place(out, dsp.norm_unit(hit), 0.05, 1.0)
    snap = dsp.plate(dsp.nsamp(0.14), float(rng.uniform(1600.0, 2400.0)), rng, decay=0.05, count=5)
    snap *= dsp.env_exp(len(snap), 0.0002, 0.06, -60)
    out = dsp.place(out, dsp.norm_unit(snap), 0.055, 0.6)
    out = dsp.saturate(out, 1.6, 0.05)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.32, wet=0.14, rng=rng)), 0.001, 0.04)


# ---------------------------------------------------------------------------------------------
# build
# ---------------------------------------------------------------------------------------------

def build() -> dict[str, list[np.ndarray]]:
    out: dict[str, list[np.ndarray]] = {}

    makers = {
        "metal": impact_metal, "concrete": impact_concrete, "glass": impact_glass,
        "water": impact_water, "foliage": impact_foliage, "body": impact_body,
    }
    for surface, fn in makers.items():
        rng = dsp.rng_for(f"impact.{surface}")
        count = spec.EVENTS[f"impact.{surface}"]["variants"]
        out[f"impact.{surface}"] = [fn(rng) for _ in range(count)]

    rng = dsp.rng_for("impact.ricochet")
    out["impact.ricochet"] = [ricochet(rng) for _ in range(3)]
    rng = dsp.rng_for("impact.whizzby")
    out["impact.whizzby"] = [whizzby(rng) for _ in range(3)]

    rng = dsp.rng_for("sword")
    out["sword.armour"] = [sword_hit_armour(rng), sword_hit_armour(rng)]
    out["sword.concrete"] = [sword_hit_concrete(rng), sword_hit_concrete(rng)]
    out["sword.parry"] = [sword_parry(rng), sword_parry(rng)]

    for runner in spec.PLAYER_RUNNERS:
        for surface in spec.FOOT_SURFACES:
            rng = dsp.rng_for(f"footstep.{runner}.{surface}")
            out[f"footstep.{runner}.{surface}"] = [footstep(rng, runner, surface) for _ in range(3)]
    for arch in spec.ENEMY_ARCHETYPES:
        for surface in spec.FOOT_SURFACES:
            rng = dsp.rng_for(f"footstep.{arch}.{surface}")
            out[f"footstep.{arch}.{surface}"] = [footstep(rng, arch, surface) for _ in range(2)]

    for runner in spec.PLAYER_RUNNERS:
        rng = dsp.rng_for(f"movement.{runner}")
        out[f"movement.{runner}.jump"] = [jump(rng, runner)]
        out[f"movement.{runner}.land"] = [land(rng, runner), land(rng, runner)]
    rng = dsp.rng_for("movement.player.land_hard")
    out["movement.player.land_hard"] = [land(rng, "killshot", hard=True),
                                        land(rng, "sentinel", hard=True)]
    for arch in spec.ENEMY_ARCHETYPES:
        rng = dsp.rng_for(f"movement.{arch}")
        out[f"movement.{arch}.land"] = [enemy_land(rng, arch)]

    rng = dsp.rng_for("takedown")
    out["takedown.drop"] = [takedown_drop(rng), takedown_drop(rng)]
    out["takedown.impact"] = [takedown_impact(rng), takedown_impact(rng)]
    return out
