"""UI and cinematic audio: the system talking to the runner.

The HUD is graphic and digital (see docs/style-guide.md §6), so its sounds are clean edges, short
sine blips, hard clicks and a little quantisation — never cartoon zaps. Mission states get a
physical layer under them (servo, airlock, structural hit) so they still belong to the world.
"""

from __future__ import annotations

import numpy as np

import dsp
from dsp import SR


def _blip(freq: float, dur: float, rng: np.random.Generator, *, upper: float = 0.0,
          bits: int = 0, odd: float = 0.0, attack: float = 0.0015) -> np.ndarray:
    """Short digital tone; `upper` adds a soft octave-ish partial for a little body."""
    n = dsp.nsamp(dur)
    x = dsp.sine(n, freq)
    if upper:
        x += upper * dsp.sine(n, freq * 2.01)
    if odd:
        x += odd * dsp.sine(n, freq * 3.02) * 0.5
    x *= dsp.env_exp(n, attack, dur * 0.35, -60)
    click = dsp.bp(dsp.white(n, rng), 2500.0, 9000.0) * dsp.transient(n, 0.0015) * 0.25
    x = x + click
    if bits:
        x = dsp.bitcrush(x, bits, 2)
    return dsp.fade_edges(dsp.norm_unit(x), 0.0003, 0.006)


def _chatter(rng: np.random.Generator, dur: float, density: float = 60.0) -> np.ndarray:
    """Data chatter: crushed noise ticks, the sound of the HUD writing itself."""
    n = dsp.nsamp(dur)
    out = np.zeros(n)
    for _ in range(int(dur * density)):
        m = dsp.nsamp(0.008)
        g = dsp.bp(dsp.white(m, rng), 1500.0, 8000.0) * dsp.env_exp(m, 0.0001, 0.0015, -60)
        out = dsp.place(out, dsp.norm_unit(g), float(rng.uniform(0.0, dur - 0.01)),
                        float(rng.uniform(0.2, 0.7)))
    out = dsp.bitcrush(out, 7, 2)
    return dsp.lp(out, 9000.0)


def ui_move(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.09)
    out = dsp.place(np.zeros(n), _blip(1650.0, 0.05, rng, bits=9), 0.0, 1.0)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0003, 0.01)


def ui_back(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.22)
    out = dsp.place(np.zeros(n), _blip(1320.0, 0.06, rng, bits=9), 0.0, 0.9)
    out = dsp.place(out, _blip(880.0, 0.09, rng, bits=9), 0.055, 0.8)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0003, 0.02)


def ui_confirm(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.30)
    out = dsp.place(np.zeros(n), _blip(880.0, 0.08, rng, bits=10), 0.0, 0.9)
    out = dsp.place(out, _blip(1320.0, 0.14, rng, bits=10, upper=0.25), 0.06, 1.0)
    out = dsp.place(out, dsp.norm_unit(_chatter(rng, 0.05, 80.0)) * 0.18, 0.06, 1.0)
    out = dsp.lp(out, 12000.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.16, wet=0.10, rng=rng)),
                          0.0005, 0.03)


def ui_objective(rng: np.random.Generator) -> np.ndarray:
    """Objective set: a three-note rise under a burst of HUD chatter."""
    n = dsp.nsamp(0.85)
    out = np.zeros(n)
    for i, f in enumerate((660.0, 880.0, 1320.0)):
        out = dsp.place(out, _blip(f, 0.16, rng, bits=10, upper=0.2), i * 0.085, 0.8 - 0.1 * i)
    out = dsp.place(out, dsp.norm_unit(_chatter(rng, 0.4, 55.0)), 0.0, 0.35)
    pad = dsp.bp(dsp.white(n, rng), 1200.0, 5200.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.2, 0.25), (0.6, 0.12), (0.85, 0.0)])
    out += 0.3 * dsp.norm_unit(pad)
    out = dsp.peak_eq(out, 2200.0, 1.0, 2.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.3, wet=0.14, rng=rng)),
                          0.0005, 0.05)


def ui_pickup(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.40)
    out = np.zeros(n)
    clink = dsp.plate(n, 1750.0, rng, decay=0.06, count=5)
    clink *= dsp.env_exp(n, 0.0002, 0.06, -60)
    out += 0.8 * dsp.norm_unit(clink)
    out = dsp.place(out, _blip(990.0, 0.12, rng, bits=10), 0.03, 0.7)
    out = dsp.place(out, _blip(1480.0, 0.14, rng, bits=10), 0.10, 0.6)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.2, wet=0.12, rng=rng)),
                          0.0005, 0.04)


def ui_chip(rng: np.random.Generator) -> np.ndarray:
    """The ID chip: bright bell, ascending shimmer, a low confirmation."""
    n = dsp.nsamp(1.5)
    out = np.zeros(n)
    bell = dsp.fm(n, 2210.0, 1.41, 2.2, index_env=6.0)
    bell *= dsp.env_exp(n, 0.0008, 0.5, -60)
    out += 0.9 * dsp.norm_unit(bell)
    rise = dsp.sweep(dsp.nsamp(0.5), 520.0, 1560.0, curve=0.8)
    rise *= dsp.env_points(dsp.nsamp(0.5), [(0.0, 0.0), (0.2, 0.9), (0.5, 0.0)])
    out = dsp.place(out, dsp.norm_unit(rise), 0.12, 0.5)
    sub = dsp.sweep(dsp.nsamp(0.6), 92.0, 62.0, curve=1.2) * dsp.env_exp(dsp.nsamp(0.6), 0.004, 0.2)
    out = dsp.place(out, dsp.norm_unit(sub), 0.0, 0.6)
    out = dsp.place(out, dsp.norm_unit(_chatter(rng, 0.35, 70.0)) * 0.4, 0.1, 1.0)
    out = dsp.peak_eq(out, 4400.0, 1.4, 3.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.6, wet=0.2, rng=rng)),
                          0.0008, 0.1)


def ui_clearance_granted(rng: np.random.Generator) -> np.ndarray:
    """Clearance granted: an authorised triad, a servo, a door that actually moves."""
    n = dsp.nsamp(1.9)
    out = np.zeros(n)
    for i, f in enumerate((440.0, 554.37, 659.25)):   # A major triad
        tone = dsp.sine(dsp.nsamp(1.2), f) + 0.3 * dsp.sine(dsp.nsamp(1.2), f * 2.0)
        tone *= dsp.env_points(dsp.nsamp(1.2), [(0.0, 0.0), (0.04, 0.8), (0.5, 0.4), (1.2, 0.0)])
        out = dsp.place(out, dsp.norm_unit(tone), i * 0.045, 0.55 - 0.08 * i)
    servo = dsp.bp(dsp.white(n, rng), 300.0, 1800.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.25, 0.5), (0.75, 0.35), (1.3, 0.0)])
    servo *= 0.5 + 0.5 * np.sin(2.0 * np.pi * 14.0 * dsp.t_axis(n)) ** 2
    out = dsp.place(out, dsp.norm_unit(servo), 0.45, 0.45)
    lock = dsp.plate(dsp.nsamp(0.2), 720.0, rng, decay=0.03, count=5)
    lock *= dsp.env_exp(dsp.nsamp(0.2), 0.0003, 0.05, -60)
    out = dsp.place(out, dsp.norm_unit(lock), 1.15, 0.5)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.7, wet=0.22, rng=rng)),
                          0.001, 0.12)


def ui_clearance_denied(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.85)
    out = np.zeros(n)
    for f in (220.0, 233.08):       # a semitone clash: unmistakable, and unpleasant
        tone = dsp.saturate(dsp.sine(n, f), 2.4) * dsp.env_points(
            n, [(0.0, 0.0), (0.02, 0.9), (0.22, 0.7), (0.26, 0.0), (0.32, 0.8), (0.5, 0.6),
                (0.55, 0.0), (0.85, 0.0)])
        out += dsp.norm_unit(tone) * 0.5
    out = dsp.bitcrush(out, 6, 3)
    err = dsp.bp(dsp.white(n, rng), 900.0, 4000.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.1, 0.3), (0.2, 0.0)])
    out += 0.3 * dsp.norm_unit(err)
    out = dsp.lp(out, 7000.0)
    return dsp.fade_edges(dsp.norm_unit(out), 0.001, 0.06)


def ui_checkpoint(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.9)
    out = np.zeros(n)
    for i, f in enumerate((523.25, 783.99)):
        tone = dsp.sine(dsp.nsamp(0.8), f) * dsp.env_points(
            dsp.nsamp(0.8), [(0.0, 0.0), (0.05, 0.7), (0.6, 0.2), (0.8, 0.0)])
        out = dsp.place(out, dsp.norm_unit(tone), i * 0.13, 0.6)
    pulse = dsp.bp(dsp.pink(n, rng), 400.0, 2200.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.2, 0.2), (0.6, 0.1), (0.9, 0.0)])
    out = dsp.place(out, dsp.norm_unit(pulse), 0.0, 0.25)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.55, wet=0.25, rng=rng)),
                          0.001, 0.08)


def ui_damage(rng: np.random.Generator) -> np.ndarray:
    """Taking a hit: a body thud under a short filtered snap. Belt-level, not a UI beep."""
    n = dsp.nsamp(0.36)
    thud = dsp.membrane(n, 62.0, rng, decay=0.07, count=5)
    thud *= dsp.env_exp(n, 0.0006, 0.1, -60)
    snap = dsp.bp(dsp.white(n, rng), 600.0, 5000.0) * dsp.env_exp(n, 0.0002, 0.02, -60)
    drop = dsp.sweep(n, 140.0, 70.0, curve=1.2) * dsp.env_exp(n, 0.002, 0.09)
    out = dsp.norm_unit(thud) + 0.65 * dsp.norm_unit(snap) + 0.35 * dsp.norm_unit(drop)
    out = dsp.saturate(out, 1.8, 0.06)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.25, wet=0.10, rng=rng)),
                          0.001, 0.04)


def ui_heartbeat(rng: np.random.Generator) -> np.ndarray:
    """Low-health loop: 1.2 s, two thumps, exactly periodic so it can loop under the HUD."""
    loop = 1.2
    n = dsp.nsamp(loop) + dsp.nsamp(0.4)
    out = np.zeros(n)
    for at, amp, f in ((0.0, 1.0, 44.0), (0.28, 0.72, 38.0)):
        m = dsp.nsamp(0.22)
        thump = dsp.membrane(m, f, rng, decay=0.05, count=4)
        thump *= dsp.env_exp(m, 0.002, 0.07, -60)
        thump = dsp.lp(thump, 260.0)
        out = dsp.place(out, dsp.norm_unit(thump), at, amp)
    breath = dsp.bp(dsp.pink(n, rng), 200.0, 900.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.2, 0.12), (0.7, 0.0), (1.2, 0.05), (1.6, 0.0)])
    out += 0.35 * dsp.norm_unit(breath)
    return dsp.loopify(dsp.hp(out, 30.0), dsp.nsamp(loop))


def ui_extraction_tick(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.08)
    out = dsp.place(np.zeros(n), _blip(2600.0, 0.035, rng, bits=8), 0.0, 1.0)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0003, 0.01)


def ui_countdown(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.30)
    out = dsp.place(np.zeros(n), _blip(880.0, 0.16, rng, bits=8, upper=0.15), 0.0, 1.0)
    out = dsp.place(out, dsp.norm_unit(dsp.bp(dsp.white(dsp.nsamp(0.02), rng), 2000.0, 6000.0)
                                       * dsp.transient(dsp.nsamp(0.02), 0.002)), 0.0, 0.3)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=0.3, wet=0.12, rng=rng)),
                          0.0005, 0.03)


def ui_mission_complete(rng: np.random.Generator) -> np.ndarray:
    """Extraction confirmed: a chord that opens upward, a sub drop and a long bright tail."""
    n = dsp.nsamp(5.0)
    out = np.zeros(n)
    chord = (392.0, 493.88, 587.33, 783.99)          # G major, open voicing
    for i, f in enumerate(chord):
        m = dsp.nsamp(3.6)
        tone = dsp.saw(m, f, harmonics=10) * 0.5 + dsp.sine(m, f) * 0.7
        tone *= dsp.env_points(m, [(0.0, 0.0), (0.08, 0.85), (1.2, 0.5), (3.6, 0.0)])
        out = dsp.place(out, dsp.norm_unit(tone), i * 0.06, 0.45)
    sub = dsp.sweep(dsp.nsamp(1.6), 58.0, 36.0, curve=1.5) * dsp.env_exp(dsp.nsamp(1.6), 0.004, 0.5)
    out = dsp.place(out, dsp.norm_unit(sub), 0.0, 0.9)
    shimmer = np.zeros(n)
    for i in range(9):
        at = 0.15 + i * 0.09
        b = dsp.fm(dsp.nsamp(0.9), 1320.0 * (1.0 + 0.06 * i), 1.5, 1.2, index_env=3.0)
        b *= dsp.env_exp(dsp.nsamp(0.9), 0.001, 0.25, -60)
        shimmer = dsp.place(shimmer, dsp.norm_unit(b), at, 0.18 * (1.0 - i / 12.0))
    out += shimmer
    out = dsp.peak_eq(out, 2600.0, 0.9, 2.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=1.4, wet=0.28, damp=5200.0,
                                                  rng=rng)), 0.01, 0.4)


def ui_mission_fail(rng: np.random.Generator) -> np.ndarray:
    """Mission failed: the system dropping out — descending drone, a flat bell, no resolution."""
    n = dsp.nsamp(4.2)
    out = np.zeros(n)
    drone = dsp.sweep(n, 98.0, 46.0, curve=1.6)
    drone = dsp.saturate(drone, 2.0, 0.1) * dsp.env_points(
        n, [(0.0, 0.0), (0.15, 0.8), (2.4, 0.45), (4.2, 0.0)])
    out += 0.8 * dsp.norm_unit(dsp.lp(drone, 900.0))
    bell = dsp.plate(n, 233.08, rng, decay=1.6, count=6, tilt=0.85)
    bell *= dsp.env_exp(n, 0.002, 1.4, -60)
    out += 0.35 * dsp.norm_unit(bell)
    static = dsp.bp(dsp.white(n, rng), 800.0, 6000.0) * dsp.env_points(
        n, [(0.0, 0.0), (0.05, 0.22), (0.6, 0.05), (1.2, 0.0)])
    out += 0.3 * dsp.norm_unit(static)
    out = dsp.lp(out, 6000.0)
    return dsp.fade_edges(dsp.norm_unit(dsp.reverb(out, decay=1.0, wet=0.22, rng=rng)),
                          0.01, 0.3)


BUILDERS = {
    "ui.move": (ui_move, 2),
    "ui.back": (ui_back, 1),
    "ui.confirm": (ui_confirm, 1),
    "ui.objective": (ui_objective, 1),
    "ui.pickup": (ui_pickup, 1),
    "ui.chip": (ui_chip, 1),
    "ui.clearance_granted": (ui_clearance_granted, 1),
    "ui.clearance_denied": (ui_clearance_denied, 1),
    "ui.checkpoint": (ui_checkpoint, 1),
    "ui.damage": (ui_damage, 2),
    "ui.heartbeat": (ui_heartbeat, 1),
    "ui.extraction_tick": (ui_extraction_tick, 1),
    "ui.countdown": (ui_countdown, 1),
    "ui.mission_complete": (ui_mission_complete, 1),
    "ui.mission_fail": (ui_mission_fail, 1),
}


def build() -> dict[str, list[np.ndarray]]:
    out: dict[str, list[np.ndarray]] = {}
    for name, (fn, count) in BUILDERS.items():
        rng = dsp.rng_for(name)
        out[name] = [fn(rng) for _ in range(count)]
    return out
