"""DSP toolkit for the DROP soundtrack.

Every asset under `game/assets/audio/` is synthesised from the primitives in this file: noise,
oscillators, modal resonance, envelopes, filters, convolution reverb, saturation and loop tools.
Nothing is sampled from outside the repository.

Conventions
-----------
* Mono is the working format for one-shots (Godot positions them in 3D); music and ambience beds
  are stereo. `SR` is 44100 for everything.
* Amplitude helpers work in dBFS throughout (`normalize`, `peak_db`, `rms_db`). 0 dBFS is a full
  scale sample.
* Randomness is seeded from the asset name (`rng_for`), so a rebuild is byte-identical.
"""

from __future__ import annotations

import math
import subprocess
import tempfile
import wave
import zlib
from pathlib import Path

import numpy as np
from scipy import signal

SR = 44100
_PI = math.pi


# --------------------------------------------------------------------------------------------
# time and randomness
# --------------------------------------------------------------------------------------------

def nsamp(seconds: float) -> int:
    return max(1, int(round(seconds * SR)))


def t_axis(n: int) -> np.ndarray:
    return np.arange(n, dtype=np.float64) / SR


def rng_for(name: str) -> np.random.Generator:
    """Deterministic generator keyed by asset name."""
    return np.random.default_rng(zlib.crc32(name.encode("utf-8")) & 0xFFFFFFFF)


# --------------------------------------------------------------------------------------------
# sources
# --------------------------------------------------------------------------------------------

def white(n: int, rng: np.random.Generator) -> np.ndarray:
    return rng.standard_normal(n)


def coloured_noise(n: int, rng: np.random.Generator, exponent: float, lo: float = 20.0,
                   hi: float = 16000.0) -> np.ndarray:
    """1/f**exponent noise band-limited to [lo, hi]. exponent 0 = white, .5 = pink, 1 = brown."""
    n_fft = 1 << int(math.ceil(math.log2(max(n, 4))))
    spec = rng.standard_normal(n_fft // 2 + 1) + 1j * rng.standard_normal(n_fft // 2 + 1)
    f = np.fft.rfftfreq(n_fft, 1.0 / SR)
    f[0] = f[1]
    shape = (f / 1000.0) ** (-exponent)
    band = np.clip((f - lo) / max(lo, 1.0), 0.0, 1.0) * np.clip((hi - f) / max(hi * 0.25, 1.0), 0.0, 1.0)
    x = np.fft.irfft(spec * shape * band, n_fft)[:n]
    return norm_unit(x)


def pink(n: int, rng: np.random.Generator) -> np.ndarray:
    return coloured_noise(n, rng, 0.5, 12.0, 17000.0)


def brown(n: int, rng: np.random.Generator) -> np.ndarray:
    return coloured_noise(n, rng, 1.0, 8.0, 11000.0)


def sine(n: int, freq: float, phase: float = 0.0) -> np.ndarray:
    return np.sin(2.0 * _PI * freq * t_axis(n) + phase)


def sweep(n: int, f0: float, f1: float, curve: float = 2.0, phase: float = 0.0) -> np.ndarray:
    """Exponential-ish glide; curve 1 = linear, >1 = fast departure."""
    u = np.linspace(0.0, 1.0, n) ** curve
    f = f0 + (f1 - f0) * u
    phase_arr = 2.0 * _PI * np.cumsum(f) / SR
    return np.sin(phase_arr + phase)


def saw(n: int, freq: float, harmonics: int = 24, detune: float = 0.0) -> np.ndarray:
    """Band-limited additive saw (falls off 1/k), optionally detuned against itself."""
    out = np.zeros(n)
    tt = t_axis(n)
    for k in range(1, harmonics + 1):
        f = freq * k * (1.0 + detune)
        if f > SR * 0.45:
            break
        out += np.sin(2.0 * _PI * f * tt) / k
    return out


def pulse(n: int, freq: float, width: float = 0.35, harmonics: int = 32) -> np.ndarray:
    out = np.zeros(n)
    tt = t_axis(n)
    for k in range(1, harmonics + 1):
        f = freq * k
        if f > SR * 0.45:
            break
        out += (2.0 / (k * _PI)) * math.sin(_PI * k * width) * np.cos(2.0 * _PI * f * tt)
    return out


def fm(n: int, carrier: float, ratio: float, index: float, index_env: float = 0.0) -> np.ndarray:
    tt = t_axis(n)
    env = np.exp(-tt * index_env) if index_env > 0 else np.ones(n)
    mod = np.sin(2.0 * _PI * carrier * ratio * tt) * index * env
    return np.sin(2.0 * _PI * carrier * tt + mod)


def impulse(n: int, at: int, value: float = 1.0) -> np.ndarray:
    out = np.zeros(n)
    if 0 <= at < n:
        out[at] = value
    return out


# --------------------------------------------------------------------------------------------
# modal / struck-body synthesis
# --------------------------------------------------------------------------------------------

INHARMONIC = (1.0, 1.73, 2.41, 3.17, 4.53, 5.91, 7.29, 8.86)


def modal(n: int, modes, rng: np.random.Generator | None = None, bright: float = 1.0) -> np.ndarray:
    """Sum of decaying sinusoids. `modes` is [(freq, decay_seconds, amplitude), ...]."""
    out = np.zeros(n)
    tt = t_axis(n)
    for i, (freq, decay, amp) in enumerate(modes):
        if freq >= SR * 0.46 or decay <= 0.0:
            continue
        phase = float(rng.uniform(0.0, 2.0 * _PI)) if rng is not None else 0.0
        beat = 1.0 + 0.0007 * i
        out += amp * bright**i * np.exp(-tt / decay) * np.sin(2.0 * _PI * freq * beat * tt + phase)
    return out


def plate(n: int, base: float, rng: np.random.Generator, decay: float = 0.35, count: int = 7,
          tilt: float = 0.75, spread: float = 1.0) -> np.ndarray:
    """Inharmonic struck-metal body: the sound of armour, a magazine, a casing, a bolt."""
    modes = []
    for i, ratio in enumerate(INHARMONIC[:count]):
        f = base * ratio * (1.0 + spread * rng.uniform(-0.012, 0.012))
        modes.append((f, decay * (tilt**i), (0.85**i)))
    return modal(n, modes, rng)


def membrane(n: int, base: float, rng: np.random.Generator, decay: float = 0.25,
             count: int = 5, ratio: float = 1.59) -> np.ndarray:
    """Bessel-like drum head (kick body, boot thud, body drop)."""
    modes = []
    for i in range(count):
        f = base * (1.0 + ratio * i) * (1.0 + 0.01 * i)
        modes.append((f, decay * (0.7**i), 0.9**i))
    return modal(n, modes, rng)


# --------------------------------------------------------------------------------------------
# envelopes
# --------------------------------------------------------------------------------------------

def env_exp(n: int, attack: float = 0.001, decay: float = 0.2, floor_db: float = -90.0) -> np.ndarray:
    tt = t_axis(n)
    decay_env = np.exp(-tt / max(decay, 1e-4))
    a = max(int(attack * SR), 1)
    attack_env = np.clip(tt / max(attack, 1e-5), 0.0, 1.0)
    return attack_env * decay_env


def env_points(n: int, points) -> np.ndarray:
    """Piecewise-linear envelope from [(time_seconds, value), ...] (values 0..1)."""
    times = np.array([p[0] for p in points], dtype=np.float64)
    values = np.array([p[1] for p in points], dtype=np.float64)
    tt = t_axis(n)
    return np.interp(tt, times, values, left=values[0], right=values[-1])


def env_ar(n: int, attack: float, release: float, hold: float = 0.0) -> np.ndarray:
    a = max(int(attack * SR), 1)
    h = int(hold * SR)
    r = max(int(release * SR), 1)
    env = np.ones(n)
    env[:a] = np.linspace(0.0, 1.0, a)
    start = min(a + h, n)
    tail = np.linspace(1.0, 0.0, r)
    end = min(start + len(tail), n)
    env[start:end] = tail[: end - start]
    if end < n:
        env[end:] = 0.0
    return env


def transient(n: int, length: float = 0.004) -> np.ndarray:
    """A sharp click/differentiation envelope for attack transients."""
    k = nsamp(length)
    env = np.zeros(n)
    env[:k] = np.exp(-np.linspace(0.0, 6.0, k))
    return env


# --------------------------------------------------------------------------------------------
# filters
# --------------------------------------------------------------------------------------------

def _sos(kind: str, cutoff, order: int, fs: int = SR):
    return signal.butter(order, cutoff, btype=kind, fs=fs, output="sos")


def lp(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("lowpass", cutoff, order), x)


def hp(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("highpass", cutoff, order), x)


def bp(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("bandpass", [lo, min(hi, SR * 0.49)], order), x)


def notch(x: np.ndarray, f: float, q: float = 4.0) -> np.ndarray:
    b, a = signal.iirnotch(f, q, fs=SR)
    return signal.lfilter(b, a, x)


def _rbj(kind: str, f0: float, q: float, gain_db: float) -> tuple[np.ndarray, np.ndarray]:
    a_lin = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * _PI * f0 / SR
    alpha = math.sin(w0) / (2.0 * q)
    cosw = math.cos(w0)
    if kind == "peaking":
        b = np.array([1 + alpha * a_lin, -2 * cosw, 1 - alpha * a_lin])
        a = np.array([1 + alpha / a_lin, -2 * cosw, 1 - alpha / a_lin])
    elif kind == "highshelf":
        alpha *= math.sqrt(2.0)
        b = np.array([a_lin * ((a_lin + 1) + (a_lin - 1) * cosw + 2 * math.sqrt(a_lin) * alpha),
                      -2 * a_lin * ((a_lin - 1) + (a_lin + 1) * cosw),
                      a_lin * ((a_lin + 1) + (a_lin - 1) * cosw - 2 * math.sqrt(a_lin) * alpha)])
        a = np.array([(a_lin + 1) - (a_lin - 1) * cosw + 2 * math.sqrt(a_lin) * alpha,
                      2 * ((a_lin - 1) - (a_lin + 1) * cosw),
                      (a_lin + 1) - (a_lin - 1) * cosw - 2 * math.sqrt(a_lin) * alpha])
    elif kind == "lowshelf":
        alpha *= math.sqrt(2.0)
        b = np.array([a_lin * ((a_lin + 1) - (a_lin - 1) * cosw + 2 * math.sqrt(a_lin) * alpha),
                      2 * a_lin * ((a_lin - 1) - (a_lin + 1) * cosw),
                      a_lin * ((a_lin + 1) - (a_lin - 1) * cosw - 2 * math.sqrt(a_lin) * alpha)])
        a = np.array([(a_lin + 1) + (a_lin - 1) * cosw + 2 * math.sqrt(a_lin) * alpha,
                      -2 * ((a_lin - 1) + (a_lin + 1) * cosw),
                      (a_lin + 1) + (a_lin - 1) * cosw - 2 * math.sqrt(a_lin) * alpha])
    else:
        raise ValueError(kind)
    return b / a[0], a / a[0]


def peak_eq(x: np.ndarray, f0: float, q: float, gain_db: float) -> np.ndarray:
    b, a = _rbj("peaking", f0, q, gain_db)
    return signal.lfilter(b, a, x)


def shelf(x: np.ndarray, f0: float, gain_db: float, kind: str = "highshelf", q: float = 0.707) -> np.ndarray:
    b, a = _rbj(kind, f0, q, gain_db)
    return signal.lfilter(b, a, x)


def resonant(x: np.ndarray, f: float, q: float = 8.0, gain: float = 1.0) -> np.ndarray:
    return x + gain * peak_eq(x, f, q, 12.0)


def comb(x: np.ndarray, delay_s: float, feedback: float = 0.6, wet: float = 0.4) -> np.ndarray:
    d = max(int(delay_s * SR), 1)
    b = np.zeros(d + 1)
    b[0] = 1.0
    b[d] = feedback
    y = signal.lfilter(b, [1.0], x)
    return (1.0 - wet) * x + wet * y / (1.0 + abs(feedback))


def allpass(x: np.ndarray, delay_s: float, g: float = 0.6) -> np.ndarray:
    d = max(int(delay_s * SR), 1)
    b = np.zeros(d + 1)
    a = np.zeros(d + 1)
    b[0], b[d] = -g, 1.0
    a[0], a[d] = 1.0, -g
    return signal.lfilter(b, a, x)


def time_varying_lp(x: np.ndarray, cutoff_curve: np.ndarray, order: int = 2,
                    block: int = 512) -> np.ndarray:
    """Low-pass whose cutoff follows a per-sample curve (block-rate coefficient updates)."""
    out = np.zeros_like(x)
    zi = None
    for start in range(0, len(x), block):
        end = min(start + block, len(x))
        cutoff = float(np.clip(cutoff_curve[start], 40.0, SR * 0.45))
        sos = _sos("lowpass", cutoff, order)
        if zi is None:
            zi = signal.sosfilt_zi(sos) * x[start]
        out[start:end], zi = signal.sosfilt(sos, x[start:end], zi=zi)
    return out


# --------------------------------------------------------------------------------------------
# dynamics and colour
# --------------------------------------------------------------------------------------------

def saturate(x: np.ndarray, drive: float = 2.0, asym: float = 0.0) -> np.ndarray:
    """tanh saturation with optional asymmetry (adds even harmonics, tube-like)."""
    y = np.tanh(x * drive + asym) - np.tanh(asym)
    return y / max(np.max(np.abs(y)), 1e-9)


def fold(x: np.ndarray, drive: float = 1.5) -> np.ndarray:
    y = np.sin(np.clip(x * drive, -6.0, 6.0))
    return y / max(np.max(np.abs(y)), 1e-9)


def bitcrush(x: np.ndarray, bits: int = 8, downsample: int = 3) -> np.ndarray:
    if downsample > 1:
        keep = x[::downsample]
        x = np.repeat(keep, downsample)[: len(x)]
    levels = 2 ** (bits - 1)
    return np.round(x * levels) / levels


def tape_wobble(x: np.ndarray, wow: float = 0.4, flutter: float = 6.0, depth: float = 0.0015,
                rng: np.random.Generator | None = None) -> np.ndarray:
    n = len(x)
    tt = t_axis(n)
    mod = (np.sin(2.0 * _PI * wow * tt) * 0.7 + np.sin(2.0 * _PI * flutter * tt) * 0.3)
    ratio = 1.0 + depth * mod / max(np.max(np.abs(mod)), 1e-9)
    idx = np.clip(np.arange(n) * ratio, 0, n - 1)
    return np.interp(idx, np.arange(n), x)


def soft_limit(x: np.ndarray, ceiling_db: float = -1.0, knee: float = 0.7) -> np.ndarray:
    """Look-ahead-free soft ceiling: transparent below `knee`, tanh-shaped above."""
    c = 10.0 ** (ceiling_db / 20.0)
    peak = np.max(np.abs(x))
    if peak <= c * knee:
        return x
    scale = c / peak
    y = x * scale
    over = np.abs(y) > c * knee
    sign = np.sign(y)
    y[over] = sign[over] * (c * knee + (c - c * knee) * np.tanh((np.abs(y[over]) - c * knee) / (c - c * knee)))
    return y


def normalize(x: np.ndarray, peak_db: float = -3.0) -> np.ndarray:
    peak = np.max(np.abs(x))
    if peak < 1e-9:
        return x
    return x * (10.0 ** (peak_db / 20.0) / peak)


def norm_unit(x: np.ndarray) -> np.ndarray:
    return normalize(x, 0.0)


def peak_db(x: np.ndarray) -> float:
    p = float(np.max(np.abs(x))) if len(x) else 0.0
    return 20.0 * math.log10(max(p, 1e-12))


def rms_db(x: np.ndarray) -> float:
    r = float(np.sqrt(np.mean(np.square(x)))) if len(x) else 0.0
    return 20.0 * math.log10(max(r, 1e-12))


def dc_block(x: np.ndarray) -> np.ndarray:
    return hp(x, 18.0, 2)


def fade_edges(x: np.ndarray, fade_in: float = 0.0005, fade_out: float = 0.01) -> np.ndarray:
    n = len(x)
    a = min(nsamp(fade_in), n // 2)
    b = min(nsamp(fade_out), n // 2)
    if a > 1:
        x[:a] *= np.linspace(0.0, 1.0, a)
    if b > 1:
        x[-b:] *= np.linspace(1.0, 0.0, b)
    return x


# --------------------------------------------------------------------------------------------
# reverb and space
# --------------------------------------------------------------------------------------------

def make_ir(decay: float = 1.2, rng: np.random.Generator | None = None, predelay: float = 0.012,
            damp: float = 5000.0, early: int = 7, bright: float = 1.0) -> np.ndarray:
    """Synthetic impulse response: decorrelated noise, exponential decay, air damping, early taps."""
    rng = rng or np.random.default_rng(7)
    n = nsamp(decay * 1.15)
    tt = t_axis(n)
    body = rng.standard_normal(n) * np.exp(-tt * (5.9 / decay))
    body = lp(body, damp, 2)
    if bright > 1.0:
        body = body + bright * 0.35 * hp(body, damp * 1.6, 2)
    ir = np.zeros(n + nsamp(predelay))
    ir[nsamp(predelay):] = body
    for i in range(early):
        at = nsamp(predelay + 0.004 + 0.011 * i * (1.0 + 0.13 * rng.uniform()))
        if at < len(ir):
            ir[at] += 0.5 * rng.uniform(0.3, 1.0) * (0.8**i) * (1 if i % 2 else -1)
    return ir / max(np.max(np.abs(ir)), 1e-9)


def reverb(x: np.ndarray, decay: float = 1.0, wet: float = 0.35, damp: float = 5000.0,
           predelay: float = 0.012, rng: np.random.Generator | None = None,
           tail: int = 0) -> np.ndarray:
    """Convolution reverb; returns `len(x)+tail` samples so the tail is audible."""
    ir = make_ir(decay, rng, predelay=predelay, damp=damp)
    total = len(x) + max(tail, nsamp(decay * 0.9))
    wet_sig = signal.fftconvolve(x, ir)[:total]
    dry = np.zeros(total)
    dry[: len(x)] = x
    out = (1.0 - wet) * dry + wet * np.max(np.abs(x) if len(x) else 1.0) * wet_sig / max(np.max(np.abs(wet_sig)), 1e-9)
    return out


def stereoise(x: np.ndarray, width: float = 0.5, rng: np.random.Generator | None = None,
              delay_ms: float = 0.0, haas: float = 6.0) -> np.ndarray:
    """Mono -> stereo pair. `width` decorrelates the sides with a short allpass difference."""
    rng = rng or np.random.default_rng(11)
    n = len(x)
    d = nsamp(delay_ms / 1000.0)
    right = np.zeros(n)
    if d > 0:
        right[d:] = x[:-d]
    else:
        right = x.copy()
    diff = right - x
    right = x + width * diff
    left = x - width * 0.35 * diff
    if haas > 0:
        # decorrelate tone slightly so pads and wind do not collapse in mono
        left = 0.97 * left + 0.03 * np.roll(left, int(haas))
    return np.stack([left, right], axis=0)


def pan(x: np.ndarray, p: float) -> np.ndarray:
    """Constant-power pan, p in [-1, 1]."""
    angle = (p + 1.0) * _PI / 4.0
    return np.stack([np.cos(angle) * x, np.sin(angle) * x], axis=0)


# --------------------------------------------------------------------------------------------
# mixing and loops
# --------------------------------------------------------------------------------------------

def place(dst: np.ndarray, src: np.ndarray, at: float, gain: float = 1.0) -> np.ndarray:
    """Add `src` into `dst` at `at` seconds (grows dst if needed)."""
    start = nsamp(at)
    end = start + len(src)
    if end > len(dst):
        grown = np.zeros(end)
        grown[: len(dst)] = dst
        dst = grown
    dst[start:end] += gain * src
    return dst


def place_wrap(dst: np.ndarray, src: np.ndarray, at: float, gain: float = 1.0) -> np.ndarray:
    """Add `src` into a loop buffer at `at`, wrapping past the end back to the head."""
    n = dst.shape[-1]
    start = int(round(at * SR)) % n
    end = start + len(src)
    if end <= n:
        dst[..., start:end] += gain * src
    else:
        k = n - start
        dst[..., start:] += gain * src[:k]
        dst[..., : end - n] += gain * src[k:]
    return dst


def trim_tail(x: np.ndarray, threshold_db: float = -70.0, keep: float = 0.06,
              fade: float = 0.02) -> np.ndarray:
    """Drop inaudible silence from the end, keeping a short tail and a clean fade."""
    y = np.atleast_2d(x)
    peak = np.max(np.abs(y))
    if peak < 1e-9:
        return x
    level = np.abs(y).max(axis=0) if y.shape[0] > 1 else np.abs(y[0])
    live = np.nonzero(level > peak * 10.0 ** (threshold_db / 20.0))[0]
    if live.size == 0:
        return x
    end = min(live[-1] + nsamp(keep), y.shape[1])
    out = y[:, :end].copy()
    k = min(nsamp(fade), max(end // 4, 1))
    if k > 1:
        out[:, -k:] *= np.linspace(1.0, 0.0, k)
    return out[0] if x.ndim == 1 else out


def loopify(x: np.ndarray, loop_len: int, fade_ms: float = 0.0) -> np.ndarray:
    """Close a loop whose render ran past `loop_len`.

    The tail is crossfaded into the head with equal-gain curves rather than added, so the loop's
    first second is not hotter than the rest (adding the tail raises the head by up to +7 dB on a
    dense bed) and there is still no seam.
    """
    n = loop_len
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    out = x[:n].copy()
    tail = x[n:]
    if len(tail) > 0:
        k = min(len(tail), n // 3)
        ramp = np.linspace(0.0, 1.0, k)
        out[:k] = out[:k] * ramp + tail[:k] * (1.0 - ramp)
    if fade_ms > 0:
        k = min(nsamp(fade_ms / 1000.0), n // 4)
        ramp = np.linspace(0.0, 1.0, k)
        out[:k] *= ramp
        out[-k:] *= ramp[::-1]
    return out


def crossfade_loop(x: np.ndarray, loop_len: int, xfade: float = 0.25) -> np.ndarray:
    """Equal-power crossfade of the tail into the head: texture loops that must not click."""
    n = loop_len
    k = min(nsamp(xfade), n // 4)
    if len(x) < n + k:
        x = np.pad(x, (0, n + k - len(x)))
    out = x[:n].copy()
    ramp = np.linspace(0.0, 1.0, k)
    out[:k] = out[:k] * np.sin(ramp * _PI / 2) + x[n:n + k] * np.cos(ramp * _PI / 2)
    return out


# --------------------------------------------------------------------------------------------
# render / write
# --------------------------------------------------------------------------------------------

def to_int16(x: np.ndarray, rng: np.random.Generator | None = None) -> np.ndarray:
    rng = rng or np.random.default_rng(3)
    y = np.atleast_2d(x)
    dither = (rng.uniform(-1.0, 1.0, y.shape) - rng.uniform(-1.0, 1.0, y.shape)) / 32768.0
    y = np.clip(y + dither, -1.0, 1.0)
    return (y * 32767.0).astype("<i2")


def write_wav(path: Path, x: np.ndarray, gain_db: float = 0.0) -> int:
    """Write 16-bit PCM (mono if 1-D, stereo if 2-D) and return the file size in bytes."""
    path.parent.mkdir(parents=True, exist_ok=True)
    y = np.atleast_2d(x)
    if gain_db:
        y = y * (10.0 ** (gain_db / 20.0))
    if y.shape[0] > y.shape[1]:
        raise ValueError("expected channels x samples")
    data = to_int16(y)
    channels = data.shape[0]
    inter = data.T.reshape(-1) if channels > 1 else data[0]
    with wave.open(str(path), "wb") as fh:
        fh.setnchannels(channels)
        fh.setsampwidth(2)
        fh.setframerate(SR)
        fh.writeframes(inter.tobytes())
    return path.stat().st_size


def write_ogg(path: Path, x: np.ndarray, quality: float = 6.0) -> int:
    """Encode to Vorbis through ffmpeg, `quality` on the 0–10 oggenc scale (writes a temp WAV)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    y = np.atleast_2d(x)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp_path = Path(tmp.name)
    write_wav(tmp_path, y)
    cmd = ["ffmpeg", "-v", "error", "-y", "-i", str(tmp_path), "-c:a", "libvorbis",
           "-q:a", str(quality), str(path)]
    subprocess.run(cmd, check=True)
    tmp_path.unlink(missing_ok=True)
    return path.stat().st_size


def duration(path: Path) -> float:
    with wave.open(str(path), "rb") as fh:
        return fh.getnframes() / fh.getframerate()
