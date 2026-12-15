"""Music: three pieces in the DROP idiom, built on one 84 BPM grid so the layers stack.

The idiom is Marathon's: industrial percussion and processed noise rather than melody, a cold
harmonic field (natural plus harmonic minor), tape-like saturation, wide convolution reverb, and
one short motif that recurs. Nothing here is a drone: every piece has a grid, accents and space.

  explore  84 BPM, 16 bars (45.71 s): percussion enters in waves over a detuned drone
  combat   84 BPM, 16 bars (45.71 s): the same grid, 16th pulse, ostinato bass, dissonant stabs
  menu     72 BPM, 16 bars (53.33 s): pad progression in D harmonic minor, FM bell motif

Each piece renders its reverb tail past the loop and folds it back (`dsp.loopify`), so the loop
point is seamless. Stems are documented in docs/audio-guide.md; the runtime cross-fades the
explore bed and the combat layer as two players on the music bus.
"""

from __future__ import annotations

import math

import numpy as np

import dsp
import spec
from dsp import SR


def midi_hz(note: int) -> float:
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6,
        "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def hz(name: str) -> float:
    """'D2' -> 73.42 Hz."""
    pitch, octave = name[:-1], int(name[-1])
    return midi_hz(12 * (octave + 1) + NOTE[pitch])


# ---------------------------------------------------------------------------------------------
# instruments
# ---------------------------------------------------------------------------------------------

def kick(rng: np.random.Generator, dur: float = 0.6, weight: float = 1.0) -> np.ndarray:
    n = dsp.nsamp(dur)
    tt = dsp.t_axis(n)
    f = 44.0 + 96.0 * np.exp(-tt / 0.028)
    body = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / (0.16 * weight))
    sub = dsp.sine(n, 41.0) * np.exp(-tt / 0.26) * 0.55
    click = dsp.bp(dsp.white(n, rng), 1800.0, 7000.0) * dsp.transient(n, 0.0025) * 0.35
    out = dsp.saturate(body + sub + click, 1.7, 0.05)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0005, 0.02)


def sub_note(freq: float, dur: float, rng: np.random.Generator, glide: float = 1.0) -> np.ndarray:
    n = dsp.nsamp(dur)
    tt = dsp.t_axis(n)
    f = freq * (1.0 + 0.004 * np.exp(-tt / 0.05))
    tone = np.sin(2.0 * np.pi * np.cumsum(f) / SR)
    tone += 0.25 * np.sin(4.0 * np.pi * np.cumsum(f) / SR)
    env = dsp.env_points(n, [(0.0, 0.0), (0.01, 1.0), (dur * 0.7, 0.55 * glide), (dur, 0.0)])
    return dsp.fade_edges(dsp.norm_unit(dsp.saturate(tone * env, 1.3)), 0.002, 0.03)


def clang(rng: np.random.Generator, base: float, dur: float = 1.2,
          decay: float = 0.45) -> np.ndarray:
    n = dsp.nsamp(dur)
    body = dsp.plate(n, base, rng, decay=decay, count=8, tilt=0.8)
    body *= dsp.env_exp(n, 0.0004, decay * 0.9, -60)
    strike = dsp.bp(dsp.white(n, rng), base * 0.8, base * 5.0) * dsp.env_exp(n, 0.0002, 0.02, -60)
    thud = dsp.membrane(n, base * 0.12, rng, decay=0.06, count=4) * 0.4
    out = dsp.saturate(0.9 * dsp.norm_unit(body) + 0.8 * strike + dsp.norm_unit(thud), 1.4, 0.06)
    return dsp.fade_edges(dsp.norm_unit(out), 0.0005, 0.05)


def snare(rng: np.random.Generator) -> np.ndarray:
    n = dsp.nsamp(0.32)
    noise = dsp.bp(dsp.white(n, rng), 900.0, 7000.0) * dsp.env_exp(n, 0.0005, 0.085, -60)
    body = dsp.membrane(n, 190.0, rng, decay=0.045, count=4)
    body *= dsp.env_exp(n, 0.0005, 0.07, -60)
    rattle = dsp.bp(dsp.white(n, rng), 4000.0, 11000.0) * dsp.env_exp(n, 0.001, 0.05, -60) * 0.4
    out = 0.9 * dsp.norm_unit(noise) + 0.6 * dsp.norm_unit(body) + rattle
    return dsp.fade_edges(dsp.norm_unit(dsp.saturate(out, 1.4)), 0.0005, 0.02)


def hat(rng: np.random.Generator, open_hat: bool = False) -> np.ndarray:
    dur = 0.22 if open_hat else 0.07
    n = dsp.nsamp(dur)
    metal = dsp.plate(n, float(rng.uniform(7000.0, 9500.0)), rng, decay=0.02, count=4, tilt=0.6)
    noise = dsp.hp(dsp.white(n, rng), 6500.0)
    env = dsp.env_exp(n, 0.0003, 0.07 if open_hat else 0.016, -60)
    out = (0.6 * dsp.norm_unit(noise) + 0.4 * dsp.norm_unit(metal)) * env
    return dsp.fade_edges(dsp.norm_unit(out), 0.0002, 0.01)


def tock(rng: np.random.Generator) -> np.ndarray:
    """The 16th pulse: a dry woodblock-with-metal tick."""
    n = dsp.nsamp(0.09)
    body = dsp.plate(n, float(rng.uniform(620.0, 860.0)), rng, decay=0.02, count=4, tilt=0.6)
    body *= dsp.env_exp(n, 0.0003, 0.025, -60)
    click = dsp.bp(dsp.white(n, rng), 1800.0, 6000.0) * dsp.transient(n, 0.0015)
    return dsp.fade_edges(dsp.norm_unit(dsp.norm_unit(body) + 0.5 * click), 0.0002, 0.01)


def stab(rng: np.random.Generator, freqs, dur: float = 0.9) -> np.ndarray:
    n = dsp.nsamp(dur)
    out = np.zeros(n)
    for f in freqs:
        out += dsp.saw(n, f, harmonics=12, detune=0.002) * 0.5 + dsp.pulse(n, f, 0.3) * 0.3
    env = dsp.env_points(n, [(0.0, 0.0), (0.006, 1.0), (0.12, 0.55), (dur, 0.0)])
    out = dsp.saturate(out * env, 2.6, 0.08)
    out = dsp.lp(out, 2600.0, 2)
    return dsp.fade_edges(dsp.norm_unit(out), 0.001, 0.04)


def drone(freqs, dur: float, rng: np.random.Generator, cutoff: float = 520.0) -> np.ndarray:
    n = dsp.nsamp(dur)
    out = np.zeros(n)
    for i, f in enumerate(freqs):
        for det, gain in ((-0.004, 0.5), (0.0, 1.0), (0.005, 0.45)):
            out += gain * dsp.saw(n, f * (1.0 + det), harmonics=16)
    out = dsp.lp(out, cutoff, 2)
    breathe = 0.7 + 0.3 * np.sin(2.0 * np.pi * 0.055 * dsp.t_axis(n))
    out = dsp.saturate(out * breathe, 1.4, 0.03)
    return dsp.fade_edges(dsp.norm_unit(out), 0.02, 0.02)


def pad(rng: np.random.Generator, notes, dur: float, cutoff: float = 1400.0) -> np.ndarray:
    n = dsp.nsamp(dur)
    out = np.zeros(n)
    for f in notes:
        for det in (-0.006, -0.002, 0.002, 0.006):
            out += dsp.saw(n, f * (1.0 + det), harmonics=14)
    out = dsp.lp(out, cutoff, 2)
    out = dsp.allpass(out, 0.011, 0.5) + 0.5 * out
    env = dsp.env_points(n, [(0.0, 0.0), (min(0.7, dur * 0.25), 1.0), (dur * 0.75, 0.85),
                             (dur, 0.0)])
    return dsp.fade_edges(dsp.norm_unit(out * env), 0.01, 0.05)


def bell(rng: np.random.Generator, freq: float, dur: float = 1.8) -> np.ndarray:
    n = dsp.nsamp(dur)
    tone = dsp.fm(n, freq, 2.0, 1.4, index_env=3.2)
    tone += 0.4 * dsp.fm(n, freq * 1.5, 1.5, 0.6, index_env=2.0)
    env = dsp.env_exp(n, 0.0015, dur * 0.28, -60)
    return dsp.fade_edges(dsp.norm_unit(tone * env), 0.001, 0.05)


def riser(rng: np.random.Generator, dur: float) -> np.ndarray:
    n = dsp.nsamp(dur)
    cut = np.geomspace(400.0, 7000.0, n)
    noise = dsp.time_varying_lp(dsp.white(n, rng), cut, 2)
    tone = dsp.sweep(n, 90.0, 420.0, curve=0.7) * 0.25
    env = dsp.env_points(n, [(0.0, 0.0), (dur * 0.85, 0.9), (dur, 0.0)])
    return dsp.fade_edges(dsp.norm_unit((dsp.norm_unit(noise) + tone) * env), 0.01, 0.05)


def metal_hit(rng: np.random.Generator, base: float) -> np.ndarray:
    """Anvil-scale impact: heavy, dark, long. The loudest thing in the music."""
    return clang(rng, base, dur=2.4, decay=0.9)


# ---------------------------------------------------------------------------------------------
# mix bus
# ---------------------------------------------------------------------------------------------

class Mix:
    def __init__(self, seconds: float, tail: float = 3.0):
        self.seconds = seconds
        self.n = dsp.nsamp(seconds + tail)
        self.buf = np.zeros((2, self.n))

    def add(self, sig: np.ndarray, at: float, gain: float = 1.0, pan: float = 0.0) -> None:
        if sig.ndim == 1:
            st = dsp.pan(sig, pan)
        else:
            st = sig
        start = dsp.nsamp(at)
        end = min(start + st.shape[1], self.n)
        if start >= self.n or end <= start:
            return
        self.buf[:, start:end] += gain * st[:, : end - start]

    def master(self, loop_seconds: float, reverb_wet: float = 0.16, drive: float = 1.25,
               bright_db: float = 1.5) -> np.ndarray:
        rng = dsp.rng_for("music-master")
        wet = np.stack([
            dsp.reverb(ch, decay=2.6, wet=1.0, damp=3800.0, predelay=0.03, rng=rng)
            for ch in self.buf
        ])
        n = self.buf.shape[1]
        if wet.shape[1] < n:
            wet = np.pad(wet, ((0, 0), (0, n - wet.shape[1])))
        wet = wet[:, :n]
        mix = (1.0 - reverb_wet) * self.buf + reverb_wet * np.stack(
            [dsp.norm_unit(w) * np.max(np.abs(self.buf)) for w in wet])
        mix = dsp.hp(mix, 34.0, 2)
        mix = np.stack([dsp.peak_eq(ch, 2200.0, 0.8, 1.5) for ch in mix])
        mix = np.stack([dsp.saturate(ch, drive, 0.02) for ch in mix])
        mix = np.stack([dsp.shelf(ch, 3200.0, bright_db) for ch in mix])
        loop_n = dsp.nsamp(loop_seconds)
        return np.stack([dsp.loopify(ch, loop_n) for ch in mix])


# ---------------------------------------------------------------------------------------------
# pieces
# ---------------------------------------------------------------------------------------------

def render_explore(seconds: float) -> np.ndarray:
    """84 BPM. Sparse industrial percussion over a detuned drone, one motif, one build."""
    bpm = spec.MUSIC_TEMPOS["explore"]
    beat = 60.0 / bpm
    bar = beat * 4
    rng = dsp.rng_for("music.explore")
    m = Mix(seconds)

    d2, a2, f2 = hz("D2"), hz("A2"), hz("F2")
    m.add(drone((d2, a2), seconds, rng, cutoff=980.0), 0.0, 0.30)
    m.add(drone((f2, hz("C3")), seconds, rng, cutoff=900.0), 0.0, 0.13)

    # the noise field: filtered, slowly opening and closing on a bar-rate LFO
    n_bed = dsp.nsamp(seconds + 2.0)
    bed_l = dsp.bp(dsp.coloured_noise(n_bed, rng, 0.6), 220.0, 2600.0)
    bed_r = dsp.bp(dsp.coloured_noise(n_bed, rng, 0.6), 220.0, 2600.0)
    tt = dsp.t_axis(n_bed)
    swell = 0.4 + 0.6 * np.clip(np.sin(2.0 * np.pi * tt / (bar * 4.0)) ** 2, 0.0, 1.0)
    m.add(np.stack([dsp.norm_unit(bed_l) * swell, dsp.norm_unit(bed_r) * swell]), 0.0, 0.09)
    air_l = dsp.hp(dsp.white(n_bed, rng), 1500.0) * 0.10
    air_r = dsp.hp(dsp.white(n_bed, rng), 1500.0) * 0.10
    m.add(np.stack([air_l, air_r]), 0.0, 1.0)

    # clangs: an anvil tuning down the scale across the loop
    for i, (note, at) in enumerate((
        ("D3", 0.0), ("F3", bar * 2 + beat * 2), ("C3", bar * 4), ("A2", bar * 6 + beat * 2),
        ("D3", bar * 8 + beat * 1), ("G2", bar * 10 + beat * 2.5), ("F3", bar * 12),
        ("D3", bar * 14 + beat * 2), ("A2", bar * 15 + beat * 0.5),
    )):
        m.add(metal_hit(rng, hz(note) * 4.0), at, 0.42 - 0.01 * i, pan=float(rng.uniform(-0.3, 0.3)))

    # kick: enters in waves and never stops once it has arrived
    kicks = []
    for b in (2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15):
        kicks.append(bar * b)
        if b >= 8:
            kicks.append(bar * b + beat * 2.0)
        if b >= 12:
            kicks.append(bar * b + beat * 3.5)
    for at in kicks:
        m.add(kick(rng, weight=0.8), at, 0.80 if at >= bar * 8 else 0.62)

    # a greased 8th pulse from the halfway point: the grid the motif rides on
    for b in range(8, 16):
        for e in range(8):
            if e % 2 == 1:
                m.add(tock(rng), bar * b + beat * e * 0.5, 0.16, pan=0.2 if e % 4 else -0.2)
    # and a clang accent closing every other bar
    for b in range(1, 16, 2):
        m.add(metal_hit(rng, hz("D3") * 3.0), bar * b + beat * 3.5, 0.18, pan=-0.35)

    # sub: D pedal, dropping to Bb at bar 12
    for b in range(16):
        root = d2 if b < 12 else hz("Bb1")
        m.add(sub_note(root, beat * 3.4, rng), bar * b, 0.20 if b < 8 else 0.26)

    # hats: sparse 8ths in the back half
    for b in range(4, 16):
        for e in range(8):
            if e % 2 == 1 and rng.uniform() < 0.6:
                m.add(hat(rng), bar * b + beat * e * 0.5, 0.16, pan=float(rng.uniform(-0.5, 0.5)))

    # the motif: three notes, wide delay, very quiet
    motif = [("D5", 0.0), ("F5", beat * 1.5), ("C5", beat * 3.0)]
    for start_bar in (8, 11, 13):
        for note, off in motif:
            sig = bell(rng, hz(note), 2.2)
            m.add(sig, bar * start_bar + off, 0.21)
            m.add(sig, bar * start_bar + off + beat * 1.5, 0.05, pan=0.6)

    m.add(riser(rng, bar * 2.0), seconds - bar * 2.0, 0.10)
    m.add(metal_hit(rng, d2 * 8.0), seconds - bar * 0.05, 0.12)
    tone = dsp.bp(dsp.coloured_noise(n_bed, rng, 0.5), 500.0, 2600.0) * 0.09
    m.add(dsp.norm_unit(tone), 0.0, 1.0)
    return m.master(seconds, reverb_wet=0.12, bright_db=2.2)


def render_combat(seconds: float) -> np.ndarray:
    """84 BPM, same grid as the bed: 16th pulse, ostinato, syncopated kick, dissonant stabs."""
    bpm = spec.MUSIC_TEMPOS["combat"]
    beat = 60.0 / bpm
    bar = beat * 4
    rng = dsp.rng_for("music.combat")
    m = Mix(seconds)

    d2, d3 = hz("D2"), hz("D3")

    # 16th pulse with an accent on the downbeat
    for b in range(16):
        for s in range(16):
            at = bar * b + beat * s * 0.25
            acc = 1.0 if s % 4 == 0 else (0.55 if s % 2 == 0 else 0.32)
            m.add(tock(rng), at, 0.28 * acc, pan=0.15 if s % 2 else -0.15)

    # kick: downbeat, three, and a syncopated push on the "and" of 2 every second bar
    for b in range(16):
        m.add(kick(rng), bar * b, 0.50)
        m.add(kick(rng, weight=0.8), bar * b + beat * 2.0, 0.42)
        if b % 2 == 0:
            m.add(kick(rng, weight=0.6), bar * b + beat * 1.5, 0.42)
        if b >= 12:
            m.add(kick(rng, weight=0.6), bar * b + beat * 3.25, 0.40)

    # snare on 2 and 4, with ghosts
    for b in range(16):
        m.add(snare(rng), bar * b + beat * 1.0, 0.62)
        m.add(snare(rng), bar * b + beat * 3.0, 0.64)
        if b % 4 == 3:
            m.add(snare(rng), bar * b + beat * 3.75, 0.26)

    # hats: straight 8ths, opening on the last beat of every 4th bar
    for b in range(16):
        for e in range(8):
            open_hat = (b % 4 == 3 and e == 7)
            m.add(hat(rng, open_hat), bar * b + beat * e * 0.5,
                  0.24 if e % 2 == 0 else 0.18, pan=-0.25 if e % 2 else 0.25)

    # ostinato bass: eighth notes, D with a Bb and C turn each four bars
    pattern = ["D2", "D2", "D3", "D2", "Bb1", "D2", "C2", "D2"]
    for b in range(16):
        for e in range(8):
            note = pattern[(e + b) % len(pattern)]
            m.add(sub_note(hz(note), beat * 0.42, rng, glide=0.8), bar * b + beat * e * 0.5,
                  0.18 if e % 2 == 0 else 0.13)

    # dissonant stabs: a minor second over the root
    for b in (2, 6, 10, 14):
        m.add(stab(rng, (d3, d3 * 1.0595, d3 * 1.4983)), bar * b + beat * 3.0, 0.40)
        m.add(stab(rng, (d2 * 2.0, d2 * 2.0 * 1.0293)), bar * b + beat * 3.5, 0.18)

    # noise sweeps and a two-bar riser into the loop point
    sweep_n = dsp.nsamp(bar * 2.0)
    sweep = dsp.bp(dsp.white(sweep_n, rng), 400.0, 8000.0) * dsp.env_points(
        sweep_n, [(0.0, 0.0), (bar * 1.6, 0.35), (bar * 2.0, 0.0)])
    m.add(dsp.norm_unit(sweep), bar * 8.0, 0.16)
    m.add(riser(rng, bar * 2.0), seconds - bar * 2.0, 0.20)
    m.add(metal_hit(rng, d2 * 6.0), seconds - bar * 0.03, 0.22)
    # an amp-like mid texture under the percussion: this is what carries on small speakers
    texture = dsp.bp(dsp.saw(dsp.nsamp(seconds), d2 * 2.0, harmonics=10, detune=0.003),
                     300.0, 2800.0)
    texture = dsp.saturate(texture * (0.6 + 0.4 * np.sign(np.sin(2.0 * np.pi * (beat) * 0.0 +
                                                               dsp.t_axis(dsp.nsamp(seconds)) / beat *
                                                               np.pi))), 1.4)
    m.add(dsp.norm_unit(texture) * 0.30, 0.0, 1.0)
    return m.master(seconds, reverb_wet=0.12, drive=1.45, bright_db=3.5)


def render_menu(seconds: float) -> np.ndarray:
    """72 BPM. D harmonic minor: pad progression, sub pulse, FM bell motif, one metal accent."""
    bpm = spec.MUSIC_TEMPOS["menu"]
    beat = 60.0 / bpm
    bar = beat * 4
    rng = dsp.rng_for("music.menu")
    m = Mix(seconds)

    progression = [
        ("D3", ("D3", "F3", "A3")),
        ("Bb2", ("Bb2", "D3", "F3")),
        ("G2", ("G2", "Bb2", "D3")),
        ("A2", ("A2", "C#3", "E3")),
    ]
    for b in range(16):
        root_name, chord = progression[(b // 4) % 4]
        notes = tuple(hz(x) for x in chord)
        m.add(pad(rng, notes, bar * 1.05, cutoff=1900.0 + 300.0 * (b // 4)), bar * b, 0.38)
        m.add(sub_note(hz(root_name) * 0.5, beat * 3.0, rng), bar * b, 0.26)
        if b % 4 == 3:
            m.add(metal_hit(rng, hz(root_name) * 6.0), bar * b + beat * 2.5, 0.16, pan=0.35)

    # bell motif: D5 A4 F5 E5, entering at bar 4 over a long delay
    motif = [("D5", 0.0), ("A4", beat * 1.5), ("F5", beat * 2.5), ("E5", beat * 4.0),
             ("D5", beat * 5.5), ("A4", beat * 7.0)]
    for start in (4, 8, 12):
        for note, off in motif:
            sig = bell(rng, hz(note), 3.0)
            m.add(sig, bar * start + off, 0.18)
            m.add(sig, bar * start + off + beat * 1.25, 0.055, pan=-0.5)
            m.add(sig, bar * start + off + beat * 2.5, 0.028, pan=0.5)

    # a soft pulse on the offbeats from bar 8 — the menu breathing with the player
    for b in range(8, 16):
        m.add(kick(rng, weight=0.5), bar * b + beat * 2.0, 0.20)

    sweep_n = dsp.nsamp(bar * 2.0)
    sweep = dsp.bp(dsp.white(sweep_n, rng), 300.0, 7000.0) * dsp.env_points(
        sweep_n, [(0.0, 0.0), (bar * 1.7, 0.2), (bar * 2.0, 0.0)])
    m.add(dsp.norm_unit(sweep), bar * 8.0, 0.10)
    m.add(riser(rng, bar * 1.5), seconds - bar * 1.5, 0.12)
    air = dsp.hp(dsp.white(dsp.nsamp(seconds), rng), 2000.0) * 0.05
    m.add(air, 0.0, 1.0)
    return m.master(seconds, reverb_wet=0.24, drive=1.15, bright_db=2.5)


RENDERERS = {
    "music.menu": render_menu,
    "music.explore": render_explore,
    "music.combat": render_combat,
}


def build() -> dict[str, list[np.ndarray]]:
    out: dict[str, list[np.ndarray]] = {}
    seconds_by_event = {
        "music.menu": spec.MUSIC["menu"]["seconds"],
        "music.explore": spec.MUSIC["explore"]["seconds"],
        "music.combat": spec.MUSIC["combat"]["seconds"],
    }
    for name, fn in RENDERERS.items():
        out[name] = [fn(seconds_by_event[name])]
    return out
