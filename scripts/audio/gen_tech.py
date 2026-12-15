"""Tech device audio: the Neuromancer's gadgets doing physical work.

The tendril lash is the loudest thing he owns, so it is built like the weapons: layers that separate
in a recording. A **whine** is a spinning drum coming up to speed (saw with a rising pitch and a
resonant filter band), a **servo** is a plate struck by a solenoid, a **crackle** is a dense field of
tiny electrical pops through a band-pass, and a **reel** is a motorised winch with its pitch falling
as the wire comes home. Nothing here is a cartoon zap: the failure sound is a solenoid that did not
fire, not a buzzer.
"""

from __future__ import annotations

import numpy as np

import dsp
from dsp import SR


def _sum(*layers: np.ndarray) -> np.ndarray:
    """Mix layers of different lengths, padding the short ones (place() grows its buffer)."""
    length = max(layer.shape[-1] for layer in layers)
    out = np.zeros(length)
    for layer in layers:
        out[: layer.shape[-1]] += layer
    return out


def _crackle(rng: np.random.Generator, dur: float, density: float = 220.0,
             lo: float = 1400.0, hi: float = 9000.0, decay: float = 0.9) -> np.ndarray:
    """Dense field of electrical pops: each one is a filtered click with its own amplitude."""
    n = dsp.nsamp(dur)
    out = np.zeros(n)
    for _ in range(int(dur * density)):
        seconds = float(rng.uniform(0.0015, 0.012))
        m = dsp.nsamp(seconds)
        body = dsp.bp(dsp.white(m, rng), lo, hi) * dsp.env_exp(m, 0.0002, seconds * 0.5, -60)
        level = float(rng.uniform(0.15, 1.0)) ** 2.2
        at = float(rng.uniform(0.0, max(dur - seconds, 0.001)))
        envelope = (1.0 - at / dur) ** decay
        out = dsp.place(out, dsp.norm_unit(body), at, level * envelope)
    return out


def _servo(rng: np.random.Generator, dur: float, base: float = 420.0) -> np.ndarray:
    """A solenoid throwing a plate: one struck mode plus the tick of the coil."""
    n = dsp.nsamp(dur)
    body = dsp.plate(n, base, rng, decay=0.18, count=6, tilt=0.62)
    tick = dsp.hp(dsp.white(n, rng), 3200.0) * dsp.transient(n, 0.002) * 0.5
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(body * 0.8 + tick)), 0.0002, 0.01)


def tech_tendril_whine(rng: np.random.Generator) -> np.ndarray:
    """The wind-up: a drum spinning up, the shutters letting go, and the air going stiff."""
    dur = 0.62
    n = dsp.nsamp(dur)
    pitch = dsp.env_points(n, [(0.0, 190.0), (0.55, 640.0), (0.80, 720.0), (1.0, 300.0)])
    spin = dsp.saw(n, 1.0)  # placeholder length; the real sweep is built below
    spin = np.zeros(n)
    phase = 0.0
    for i in range(n):
        at = i / n
        f = 190.0 + 470.0 * at ** 1.6
        phase += 2.0 * np.pi * f / SR
        spin[i] = np.sin(phase) * 0.6 + np.sin(phase * 2.01) * 0.25 + np.sin(phase * 3.02) * 0.15
    spin *= dsp.env_ar(n, 0.03, dur * 0.35, hold=dur * 0.5)
    air = dsp.bp(dsp.white(n, rng), 2400.0, 11000.0) * dsp.env_ar(n, 0.06, dur * 0.5, hold=dur * 0.3)
    whine = dsp.resonant(spin, 1150.0, q=6.0, gain=0.55) * 0.7 + spin * 0.35
    out = _sum(whine * 0.55, air * 0.22)
    out = dsp.place(out, _servo(rng, 0.14, 380.0), dur - 0.15, 0.85)
    out = dsp.place(out, _crackle(rng, 0.16, 150.0), dur - 0.10, 0.35)
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(out)), 0.002, 0.02)


def tech_tendril_fire(rng: np.random.Generator) -> np.ndarray:
    """The launch: a pressure pulse, the cables leaving, and the current catching up."""
    dur = 0.55
    n = dsp.nsamp(dur)
    pulse = dsp.membrane(n, 120.0, rng, decay=0.16) * dsp.env_exp(n, 0.0008, 0.16, -60)
    air = dsp.bp(dsp.white(n, rng), 600.0, 5200.0) * dsp.env_exp(n, 0.0006, 0.20, -60)
    snap = dsp.hp(dsp.white(n, rng), 5200.0) * dsp.transient(n, 0.003)
    out = _sum(pulse * 0.9, air * 0.42, snap * 0.3)
    out = dsp.place(out, _crackle(rng, 0.5, 240.0), 0.01, 0.5)
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(out)), 0.0003, 0.03)


def tech_tendril_crackle(rng: np.random.Generator) -> np.ndarray:
    """The discharge on a body: a hard field of pops with one low thump under it."""
    dur = 0.78
    n = dsp.nsamp(dur)
    thump = dsp.membrane(n, 78.0, rng, decay=0.22) * dsp.env_exp(n, 0.001, 0.22, -60)
    fizz = _crackle(rng, dur, 320.0, 900.0, 12000.0, decay=1.5)
    hiss = dsp.bp(dsp.white(n, rng), 3000.0, 12000.0) * dsp.env_exp(n, 0.002, 0.26, -60)
    out = _sum(fizz * 0.85, thump * 0.75, hiss * 0.25)
    out = dsp.saturate(out, 1.4)
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(out)), 0.0004, 0.04)


def tech_tendril_ground(rng: np.random.Generator) -> np.ndarray:
    """The wires hit the floor or a wall instead of a body: a short, dull fizzle."""
    dur = 0.42
    n = dsp.nsamp(dur)
    clank = dsp.plate(n, 260.0, rng, decay=0.10, count=5, tilt=0.5) * dsp.env_exp(n, 0.0006, 0.10)
    fizz = _crackle(rng, 0.30, 150.0, 1800.0, 8000.0, decay=1.8)
    out = _sum(clank * 0.6, dsp.hp(dsp.white(n, rng), 4000.0) * dsp.transient(n, 0.002) * 0.25)
    out = dsp.place(out, fizz, 0.01, 0.4)
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(out)), 0.0003, 0.03)


def tech_tendril_retract(rng: np.random.Generator) -> np.ndarray:
    """Reeling in: a motorised winch, its pitch climbing as the drum takes up the slack."""
    dur = 0.72
    n = dsp.nsamp(dur)
    phase = 0.0
    motor = np.zeros(n)
    for i in range(n):
        at = i / n
        f = 150.0 + 330.0 * at ** 0.7
        phase += 2.0 * np.pi * f / SR
        motor[i] = np.sin(phase) * 0.5 + np.sin(phase * 2.0) * 0.3 + np.sin(phase * 3.03) * 0.14
    motor *= dsp.env_ar(n, 0.02, dur * 0.3, hold=dur * 0.55)
    ticks = np.zeros(n)
    for i in range(9):
        ticks = dsp.place(ticks, _servo(rng, 0.05, 900.0), 0.02 + i * 0.065, 0.30)
    clunk = dsp.place(np.zeros(n), _servo(rng, 0.18, 220.0), dur - 0.12, 0.8)
    out = _sum(motor * 0.55, ticks, clunk)
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(out)), 0.002, 0.03)


def tech_tendril_dry(rng: np.random.Generator) -> np.ndarray:
    """Refused: the solenoid fails, a capacitor dumps, and the drum spins down."""
    dur = 0.5
    n = dsp.nsamp(dur)
    fail = dsp.place(np.zeros(n), _servo(rng, 0.12, 150.0), 0.0, 0.9)
    dump = dsp.bp(dsp.white(n, rng), 900.0, 5200.0) * dsp.env_exp(n, 0.002, 0.10, -60)
    phase = 0.0
    down = np.zeros(n)
    for i in range(n):
        at = i / n
        f = 430.0 * (1.0 - at) ** 1.3 + 60.0
        phase += 2.0 * np.pi * f / SR
        down[i] = np.sin(phase)
    down *= dsp.env_ar(n, 0.01, dur * 0.5, hold=0.02)
    out = _sum(fail, dsp.place(np.zeros(n), dump * 0.5, 0.02, 1.0), down * 0.16)
    return dsp.fade_edges(dsp.norm_unit(dsp.dc_block(out)), 0.0004, 0.03)


def build() -> dict[str, list[np.ndarray]]:
    jobs = {
        "tech.tendril.whine": (tech_tendril_whine, 1),
        "tech.tendril.fire": (tech_tendril_fire, 2),
        "tech.tendril.crackle": (tech_tendril_crackle, 3),
        "tech.tendril.ground": (tech_tendril_ground, 2),
        "tech.tendril.retract": (tech_tendril_retract, 1),
        "tech.tendril.dry": (tech_tendril_dry, 1),
    }
    out: dict[str, list[np.ndarray]] = {}
    for name, (fn, variants) in jobs.items():
        out[name] = [fn(dsp.rng_for(f"{name}#{i + 1}")) for i in range(variants)]
    return out
