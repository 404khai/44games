"""Loudness measurement: ITU-R BS.1770-4 integrated loudness, short-term loudness and true peak.

Used by the build to hit documented targets before writing, and mirrored by
`scripts/audio/measure_audio.py`, which measures the committed files with ffmpeg's independent
ebur128 implementation so the two can be compared.

BS.1770 k-weighting is a +4 dB high shelf at 1681.97 Hz (Q 0.7072) into a 38.13 Hz high-pass
(Q 0.5003), applied per channel; mean-square is summed with channel weights (1.0 for L and R,
pre-summed), gated at -70 LUFS absolute and -10 LU relative.
"""

from __future__ import annotations

import math

import numpy as np
from scipy import signal

from dsp import SR


def _k_filters(sr: int = SR) -> tuple[np.ndarray, np.ndarray]:
    # stage 1: high shelf (analog prototype, bilinear via RBJ)
    f0, gain_db, q = 1681.974450955533, 3.999843853973347, 0.7071752369554196
    a_lin = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * f0 / sr
    alpha = math.sin(w0) / (2.0 * q) * math.sqrt(2.0)
    cosw = math.cos(w0)
    sa = math.sqrt(a_lin)
    b1 = np.array([a_lin * ((a_lin + 1) + (a_lin - 1) * cosw + 2 * sa * alpha),
                   -2 * a_lin * ((a_lin - 1) + (a_lin + 1) * cosw),
                   a_lin * ((a_lin + 1) + (a_lin - 1) * cosw - 2 * sa * alpha)])
    a1 = np.array([(a_lin + 1) - (a_lin - 1) * cosw + 2 * sa * alpha,
                   2 * ((a_lin - 1) - (a_lin + 1) * cosw),
                   (a_lin + 1) - (a_lin - 1) * cosw - 2 * sa * alpha])
    b1, a1 = b1 / a1[0], a1 / a1[0]

    # stage 2: high-pass
    f0, q = 38.13547087602444, 0.5003270373238773
    w0 = 2.0 * math.pi * f0 / sr
    alpha = math.sin(w0) / (2.0 * q)
    cosw = math.cos(w0)
    b2 = np.array([(1 + cosw) / 2, -(1 + cosw), (1 + cosw) / 2])
    a2 = np.array([1 + alpha, -2 * cosw, 1 - alpha])
    b2, a2 = b2 / a2[0], a2 / a2[0]
    return (b1, a1), (b2, a2)


def k_weight(x: np.ndarray) -> np.ndarray:
    (b1, a1), (b2, a2) = _k_filters()
    y = signal.lfilter(b1, a1, x)
    return signal.lfilter(b2, a2, y)


def _blocks(y: np.ndarray, sr: int = SR, block_s: float = 0.4, step_s: float = 0.1) -> np.ndarray:
    """Mean-square per 400 ms block, 75 % overlap, summed over channels."""
    n = y.shape[-1]
    block = max(int(block_s * sr), 1)
    step = max(int(step_s * sr), 1)
    if n < block:
        return np.array([float(np.sum(np.mean(np.square(y), axis=-1)))])
    starts = range(0, n - block + 1, step)
    return np.array([float(np.sum(np.mean(np.square(y[..., s:s + block]), axis=-1)))
                     for s in starts])


def integrated_lufs(x: np.ndarray, sr: int = SR) -> float:
    """Integrated (gated) loudness in LUFS. `x` may be (n,) mono or (channels, n)."""
    y = np.atleast_2d(x)
    y = np.stack([k_weight(ch) for ch in y])
    ms = _blocks(y, sr)
    if ms.size == 0:
        return -70.0
    with np.errstate(divide="ignore"):
        lufs = -0.691 + 10.0 * np.log10(np.maximum(ms, 1e-20))
    gated = lufs[lufs > -70.0]
    if gated.size == 0:
        return -70.0
    relative = -0.691 + 10.0 * math.log10(np.mean(10.0 ** ((gated + 0.691) / 10.0))) - 10.0
    gated = gated[gated > relative]
    if gated.size == 0:
        return -70.0
    return float(-0.691 + 10.0 * math.log10(np.mean(10.0 ** ((gated + 0.691) / 10.0))))


def short_term_max_lufs(x: np.ndarray, sr: int = SR, window_s: float = 0.4) -> float:
    """Max momentary (400 ms) loudness: the peak the mix engineer actually hears."""
    y = np.atleast_2d(x)
    y = np.stack([k_weight(ch) for ch in y])
    n = y.shape[-1]
    w = max(int(window_s * sr), 1)
    if n < w:
        ms = np.array([float(np.mean(np.square(y)))])
    else:
        ms = _blocks(y, sr, block_s=window_s, step_s=0.05)
    with np.errstate(divide="ignore"):
        lufs = -0.691 + 10.0 * np.log10(np.maximum(ms, 1e-20))
    return float(np.max(lufs)) if lufs.size else -70.0


def true_peak_db(x: np.ndarray, sr: int = SR, oversample: int = 4) -> float:
    """True peak: 4x polyphase oversampled peak, per ITU-R BS.1770-4 Annex 2."""
    y = np.atleast_2d(x)
    peak = 0.0
    for ch in y:
        up = signal.resample_poly(ch, oversample, 1)
        peak = max(peak, float(np.max(np.abs(up))))
    return 20.0 * math.log10(max(peak, 1e-12))


def sample_peak_db(x: np.ndarray) -> float:
    y = np.atleast_2d(x)
    return 20.0 * math.log10(max(float(np.max(np.abs(y))), 1e-12))


def rms_db(x: np.ndarray) -> float:
    y = np.atleast_2d(x)
    return 20.0 * math.log10(max(float(np.sqrt(np.mean(np.square(y)))), 1e-12))


def lra_lu(x: np.ndarray, sr: int = SR) -> float:
    """Loudness range (LU): 10th to 95th percentile of gated short-term loudness."""
    y = np.atleast_2d(x)
    y = np.stack([k_weight(ch) for ch in y])
    ms = _blocks(y, sr)
    if ms.size == 0:
        return 0.0
    lufs = -0.691 + 10.0 * np.log10(np.maximum(ms, 1e-20))
    gated = lufs[lufs > -70.0]
    if gated.size < 2:
        return 0.0
    lo = float(np.percentile(gated, 10))
    hi = float(np.percentile(gated, 95))
    return max(hi - lo, 0.0)
