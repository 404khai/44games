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
    if surface == "grass":
        # Tall grass: the boot parts the stand, so the layer is air not impact. A broad swish
        # swells as the shin goes through, the stalks tick as they whip back, and the body thud
        # underneath is small because the ground never gets the sole.
        swish = dsp.bp(dsp.pink(n, rng), 620.0, 4600.0) * dsp.env_points(
            n, [(0.0, 0.05), (0.02, 0.9), (0.09, 0.55), (0.24, 0.0)])
        stalks = np.zeros(n)
        for _ in range(int(rng.integers(5, 10))):
            t = dsp.bp(dsp.white(dsp.nsamp(0.014), rng), 1800.0, 7200.0)
            t *= dsp.env_exp(len(t), 0.00015, 0.005, -60)
            stalks = dsp.place(stalks, t, float(rng.uniform(0.004, 0.11)),
                               float(rng.uniform(0.12, 0.34)))
        body = dsp.membrane(n, 64.0, rng, decay=0.03, count=3) * 0.35
        layer = 1.0 * dsp.norm_unit(swish) + stalks + dsp.norm_unit(body)
        return dsp.norm_unit(layer), 0.55
    if surface == "leaf":
        # Dry leaf litter: dozens of small brittle breaks, tightly packed, no tonal body at all.
        crackle = np.zeros(n)
        for _ in range(int(rng.integers(14, 22))):
            g = dsp.bp(dsp.white(dsp.nsamp(0.012), rng), 1600.0, 8200.0)
            g *= dsp.env_exp(len(g), 0.00012, 0.004, -60)
            crackle = dsp.place(crackle, g, float(rng.uniform(0.0, 0.14)),
                                float(rng.uniform(0.25, 0.85)))
        bed = dsp.bp(dsp.pink(n, rng), 900.0, 6000.0) * dsp.env_exp(n, 0.001, 0.045, -60)
        body = dsp.lp(dsp.membrane(n, 70.0, rng, decay=0.025, count=3), 500.0) * 0.3
        layer = crackle + 0.55 * dsp.norm_unit(bed) + dsp.norm_unit(body)
        return dsp.norm_unit(layer), 0.5
    if surface == "gravel":
        # Gravel: a compacted bed with a hard low slap and a scatter of grit ringing off stones.
        slap = dsp.lp(dsp.white(n, rng), 2400.0) * dsp.env_exp(n, 0.0003, 0.018, -60)
        grit = np.zeros(n)
        for _ in range(int(rng.integers(6, 11))):
            g = dsp.bp(dsp.white(dsp.nsamp(0.016), rng), 1100.0, 5200.0)
            g *= dsp.env_exp(len(g), 0.0001, 0.006, -60)
            grit = dsp.place(grit, g, float(rng.uniform(0.0, 0.09)), float(rng.uniform(0.2, 0.55)))
        thud = dsp.membrane(n, 92.0, rng, decay=0.032, count=3)
        layer = 0.85 * dsp.norm_unit(slap) + grit + 0.5 * dsp.norm_unit(thud)
        return dsp.norm_unit(layer), 1.05
    if surface == "water":
        # A puddle: the sole breaks a skin of water, then the hole swallows itself with bubbles.
        splash = dsp.bp(dsp.white(n, rng), 700.0, 5200.0) * dsp.env_exp(n, 0.0004, 0.055, -60)
        bubbles = np.zeros(n)
        for _ in range(int(rng.integers(3, 7))):
            f0 = float(rng.uniform(420.0, 1300.0))
            b = dsp.sweep(dsp.nsamp(0.05), f0, f0 * float(rng.uniform(1.5, 2.6)), curve=0.7)
            b *= dsp.env_exp(len(b), 0.001, 0.012, -60)
            bubbles = dsp.place(bubbles, b, float(rng.uniform(0.008, 0.16)),
                                float(rng.uniform(0.2, 0.45)))
        body = dsp.membrane(n, 58.0, rng, decay=0.03, count=3) * 0.3
        layer = 0.9 * dsp.norm_unit(splash) + bubbles + dsp.norm_unit(body)
        return dsp.norm_unit(dsp.lp(layer, 7000.0)), 0.8
    if surface == "mud":
        # Mud: no transient worth the name. A low resonant suck that bends up as the boot leaves.
        suck = dsp.sweep(n, 150.0, 260.0, curve=1.4)
        suck *= dsp.env_points(n, [(0.0, 0.15), (0.03, 1.0), (0.12, 0.3), (0.2, 0.0)])
        wet = dsp.bp(dsp.pink(n, rng), 260.0, 1400.0) * dsp.env_exp(n, 0.002, 0.045, -60)
        release = dsp.bp(dsp.white(n, rng), 420.0, 2200.0) * dsp.env_points(
            n, [(0.0, 0.0), (0.05, 0.0), (0.09, 0.7), (0.16, 0.0)])
        body = dsp.membrane(n, 74.0, rng, decay=0.035, count=3)
        layer = 0.55 * dsp.norm_unit(suck) + 0.8 * dsp.norm_unit(wet) + release + \
            0.40 * dsp.norm_unit(body)
        # mud has no top end and no sub: without this the low band carries all the energy and the
        # step measures several LU louder than the same step on concrete
        layer = dsp.hp(dsp.lp(layer, 3200.0), 110.0)
        return dsp.norm_unit(layer), 0.7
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


## Surfaces where the ground never meets the sole: the step is a body pushing foliage aside, so the
## hard layers are pulled back and the surface layer gets a second, delayed release as the stand
## whips back behind the leg.
SOFT_SURFACES = ("grass", "leaf", "mud")


def footstep(rng: np.random.Generator, runner: str, surface: str) -> np.ndarray:
    soft = surface in SOFT_SURFACES
    dur = (0.34 if soft else 0.30) if runner in ("killshot", "sentinel") else \
        (0.32 if soft else 0.28)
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
        hard = 0.35 if soft else 1.0
        out += (1.05 if soft else 0.95) * dsp.norm_unit(surface_sig) + \
            hard * 0.5 * dsp.norm_unit(chassis) + hard * 0.55 * dsp.norm_unit(heel) + servo
        out = dsp.saturate(out, 1.5, 0.05)
    elif runner == "sentinel":
        # lighter boot, cloth and cape, a soft plant rather than a scuff: less top, more thud
        cloth = dsp.bp(dsp.pink(n, rng), 400.0, 2600.0) * dsp.env_ar(n, 0.015, 0.13, 0.02) * 0.30
        heel = dsp.membrane(n, 82.0, rng, decay=0.055, count=5)
        out += (0.95 if soft else 0.80) * dsp.norm_unit(surface_sig) + \
            (0.40 if soft else 0.70) * dsp.norm_unit(heel) + cloth
        out = dsp.lp(out, 4600.0 if not soft else 5200.0)
        out = dsp.shelf(out, 3000.0, -3.5 if not soft else -1.5)
    else:
        # WARDEN archetypes: scout light and bright, gunner standard, marksman crisp,
        # officer heavy with strapping that jingles
        bright = {"scout": 1.25, "gunner": 1.0, "marksman": 1.1, "officer": 0.85}[runner]
        weight = {"scout": 0.45, "gunner": 0.8, "marksman": 0.6, "officer": 1.1}[runner]
        plate = dsp.plate(n, float(rng.uniform(400.0, 700.0)) * bright, rng, decay=0.05, count=5,
                          tilt=0.65)
        plate *= dsp.env_exp(n, 0.0005, 0.06, -60)
        thud = dsp.membrane(n, 55.0 * bright, rng, decay=0.05, count=4)
        out += (0.9 if soft else 0.7) * dsp.norm_unit(surface_sig) + \
            weight * (0.6 if soft else 1.0) * dsp.norm_unit(thud) + \
            (0.25 if soft else 0.4) * dsp.norm_unit(plate)
        if runner == "officer":
            for _ in range(3):
                jing = dsp.plate(dsp.nsamp(0.06), float(rng.uniform(2400.0, 3800.0)), rng,
                                 decay=0.02, count=3)
                jing *= dsp.transient(len(jing), 0.004)
                out = dsp.place(out, dsp.norm_unit(jing), float(rng.uniform(0.02, 0.09)), 0.13)
        out = dsp.saturate(out, 1.2)

    if soft:
        # the stand closes behind the leg: the same layer again, later and quieter, which is what
        # makes a step in grass read as a swish rather than a scuff
        out = dsp.place(out, dsp.norm_unit(surface_sig), 0.055, 0.40)
        out = dsp.shelf(out, 1400.0, 1.2)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out,
                                                  decay=0.22 if surface != "metal" else 0.35,
                                                  wet=0.08 if soft else 0.10, rng=rng)), 0.001,
                          0.04)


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
# vegetation contact: the foliage's own voice when a body leans on it
# ---------------------------------------------------------------------------------------------

def _leaf_scatter(rng: np.random.Generator, n: int, count: int, lo: float, hi: float,
                  density: float) -> np.ndarray:
    """Granular leaf breaks: each one a 12 ms band-limited crack, spread over `density` seconds."""
    out = np.zeros(n)
    for _ in range(count):
        g = dsp.bp(dsp.white(dsp.nsamp(0.012), rng), lo, hi)
        g *= dsp.env_exp(len(g), 0.00012, 0.004, -60)
        latest = max((n - len(g) - 1) / dsp.SR, 0.0)
        at = float(rng.uniform(0.0, min(density, latest)))
        out = dsp.place(out, g, at, float(rng.uniform(0.2, 0.6)))
    return out[:n]


def contact_grass_brush(rng: np.random.Generator) -> np.ndarray:
    """A coat or cape dragging through tall grass: a continuous swish with a slow swelled shape and
    stalks ticking past the fabric, not a footfall."""
    dur = 0.62
    n = dsp.nsamp(dur)
    drag = dsp.bp(dsp.pink(n, rng), 500.0, 5200.0)
    drag *= dsp.env_points(n, [(0.0, 0.0), (0.09, 0.55), (0.28, 1.0), (0.46, 0.5), (dur, 0.0)])
    flutter = 0.72 + 0.28 * np.sin(2.0 * np.pi * 5.5 * dsp.t_axis(n) + float(rng.uniform(0.0, 6.0)))
    stalks = np.zeros(n)
    for _ in range(int(rng.integers(9, 15))):
        t = dsp.bp(dsp.white(dsp.nsamp(0.016), rng), 1600.0, 7800.0)
        t *= dsp.env_exp(len(t), 0.00015, 0.006, -60)
        stalks = dsp.place(stalks, t, float(rng.uniform(0.02, 0.5)), float(rng.uniform(0.12, 0.3)))
    body = dsp.bp(dsp.pink(n, rng), 180.0, 900.0) * dsp.env_ar(n, 0.05, 0.4, 0.08) * 0.20
    out = dsp.norm_unit(drag * flutter) + 0.55 * stalks + body
    out = out[:n]
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.25, wet=0.10, rng=rng)), 0.004, 0.05)


def contact_bush_light(rng: np.random.Generator) -> np.ndarray:
    """A shoulder into a shrub at a walk: leaves displaced in waves, a couple of thin stems."""
    dur = 0.55
    n = dsp.nsamp(dur)
    leaves = _leaf_scatter(rng, n, int(rng.integers(18, 26)), 1400.0, 7600.0, 0.34)
    swell = dsp.bp(dsp.pink(n, rng), 700.0, 4200.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.06, 0.8), (0.18, 0.45), (dur, 0.0)])
    stems = np.zeros(n)
    for _ in range(int(rng.integers(2, 4))):
        c = dsp.plate(dsp.nsamp(0.10), float(rng.uniform(500.0, 900.0)), rng, decay=0.03, count=4)
        c *= dsp.env_exp(len(c), 0.0003, 0.05, -60)
        stems = dsp.place(stems, dsp.norm_unit(c), float(rng.uniform(0.0, 0.16)),
                          float(rng.uniform(0.12, 0.24)))
    out = leaves + 0.7 * dsp.norm_unit(swell) + stems
    out = out[:n]
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.22, wet=0.10, rng=rng)), 0.002, 0.05)


def contact_bush_heavy(rng: np.random.Generator) -> np.ndarray:
    """A sprint through a shrub: the whole branch goes, then sheds. Low knocks under a wide leaf
    burst, and the plant brushing itself back into shape for another half second."""
    dur = 0.85
    n = dsp.nsamp(dur)
    burst = _leaf_scatter(rng, n, int(rng.integers(30, 42)), 1100.0, 8200.0, 0.30)
    shed = _leaf_scatter(rng, n, int(rng.integers(14, 22)), 1500.0, 6800.0, dur)
    knock = dsp.membrane(n, float(rng.uniform(120.0, 170.0)), rng, decay=0.06, count=4)
    knock *= dsp.env_exp(n, 0.0008, 0.10, -60)
    creak = dsp.resonant(dsp.bp(dsp.white(n, rng), 300.0, 1400.0), 620.0, q=6.0, gain=0.8)
    creak *= dsp.env_points(n, [(0.0, 0.0), (0.05, 0.6), (0.22, 0.3), (dur, 0.0)]) * 0.4
    out = burst + 0.45 * shed + 0.8 * dsp.norm_unit(knock) + creak
    out = dsp.saturate(out, 1.2, 0.03)
    out = out[:n]
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.3, wet=0.12, rng=rng)), 0.002, 0.06)


def contact_branch(rng: np.random.Generator) -> np.ndarray:
    """A low branch taking a body and springing back: woody modal knock, a dry creak as the fibres
    take the load, and the leaves it was carrying coming off."""
    dur = 0.70
    n = dsp.nsamp(dur)
    thock = dsp.plate(n, float(rng.uniform(260.0, 380.0)), rng, decay=0.16, count=6, tilt=0.55)
    thock *= dsp.env_exp(n, 0.0006, 0.16, -60)
    creak = dsp.resonant(dsp.bp(dsp.white(n, rng), 240.0, 900.0), float(rng.uniform(380.0, 520.0)),
                         q=9.0, gain=1.0)
    creak *= dsp.env_points(n, [(0.0, 0.0), (0.04, 0.35), (0.30, 1.0), (0.52, 0.25), (dur, 0.0)])
    leaves = _leaf_scatter(rng, n, int(rng.integers(10, 16)), 1300.0, 7000.0, 0.32)
    out = 0.85 * dsp.norm_unit(thock) + 0.5 * dsp.norm_unit(creak) + leaves
    out = out[:n]
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.28, wet=0.12, rng=rng)), 0.001, 0.05)


def contact_twig_snap(rng: np.random.Generator) -> np.ndarray:
    """One dead twig under a boot: a hard broadband break, then the two pieces landing."""
    dur = 0.20
    n = dsp.nsamp(dur)
    crack = dsp.hp(dsp.white(n, rng), 1800.0) * dsp.transient(n, 0.0035)
    fibre = dsp.plate(n, float(rng.uniform(900.0, 1500.0)), rng, decay=0.03, count=5, tilt=0.8)
    fibre *= dsp.env_exp(n, 0.0002, 0.035, -60)
    pieces = np.zeros(n)
    for _ in range(2):
        q = dsp.membrane(dsp.nsamp(0.06), float(rng.uniform(220.0, 400.0)), rng, decay=0.02,
                         count=4)
        q *= dsp.env_exp(len(q), 0.0002, 0.02, -60)
        pieces = dsp.place(pieces, dsp.norm_unit(q), float(rng.uniform(0.01, 0.05)),
                            float(rng.uniform(0.08, 0.18)))
    out = 1.0 * crack + 0.7 * dsp.norm_unit(fibre) + pieces
    out = dsp.saturate(out, 1.4, 0.03)
    out = out[:n]
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.16, wet=0.08, rng=rng)), 0.0008, 0.03)


def land_vegetation(rng: np.random.Generator) -> np.ndarray:
    """Arriving into foliage from a height: the body's mass goes into the stand, which crushes and
    then sheds. No sole transient at all -- that is the whole point of landing in a bush."""
    dur = 0.95
    n = dsp.nsamp(dur)
    thud = dsp.membrane(n, 54.0, rng, decay=0.10, count=5)
    thud *= dsp.env_exp(n, 0.001, 0.14, -60)
    crush = _leaf_scatter(rng, n, int(rng.integers(34, 46)), 900.0, 7600.0, 0.18)
    swell = dsp.bp(dsp.pink(n, rng), 400.0, 3800.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.04, 1.0), (0.22, 0.45), (0.55, 0.2), (dur, 0.0)])
    shed = _leaf_scatter(rng, n, int(rng.integers(16, 24)), 1500.0, 6500.0, dur)
    stems = np.zeros(n)
    for _ in range(int(rng.integers(2, 5))):
        c = dsp.membrane(dsp.nsamp(0.18), float(rng.uniform(140.0, 320.0)), rng, decay=0.05,
                         count=4)
        c *= dsp.env_exp(len(c), 0.0004, 0.09, -60)
        stems = dsp.place(stems, dsp.norm_unit(c), float(rng.uniform(0.0, 0.2)),
                          float(rng.uniform(0.1, 0.25)))
    out = 1.0 * dsp.norm_unit(thud) + 0.75 * crush + 0.6 * dsp.norm_unit(swell) + 0.3 * shed +         stems
    out = dsp.saturate(out, 1.3, 0.04)
    out = out[:n]
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.3, wet=0.10, rng=rng)), 0.001, 0.06)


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
        for surface in spec.FOOT_SURFACES + spec.VEG_SURFACES:
            rng = dsp.rng_for(f"footstep.{runner}.{surface}")
            out[f"footstep.{runner}.{surface}"] = [footstep(rng, runner, surface) for _ in range(3)]
    for arch in spec.ENEMY_ARCHETYPES:
        for surface in spec.FOOT_SURFACES + spec.ENEMY_VEG_SURFACES:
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

    for event, fn in (("contact.grass_brush", contact_grass_brush),
                      ("contact.bush_light", contact_bush_light),
                      ("contact.bush_heavy", contact_bush_heavy),
                      ("contact.branch", contact_branch),
                      ("contact.twig_snap", contact_twig_snap)):
        rng = dsp.rng_for(event)
        out[event] = [fn(rng) for _ in range(spec.EVENTS[event]["variants"])]
    rng = dsp.rng_for("movement.land_vegetation")
    out["movement.land_vegetation"] = [land_vegetation(rng) for _ in range(3)]
    return out
