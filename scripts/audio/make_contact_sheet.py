#!/usr/bin/env python3
"""Render the soundtrack's evidence: a waveform contact sheet and a spectral sheet.

  scripts/audio/make_contact_sheet.py --out ~/.capy/artifacts/captain-andre/renders/CAPY-17

Sheet 1 (`audio-contact-sheet.png`) draws every committed asset as a peak envelope, grouped by
family in the style guide's palette, with its peak and integrated loudness printed under the name.
Shape, attack and decay are readable at a glance — a shot that has lost its transient or a bed that
is clipping stands out immediately.

Sheet 2 (`audio-spectra.png`) draws log-frequency spectrograms (0.02–16 kHz) for one representative
of each family plus the music beds, so the spectral balance — the thing that decides whether the
set sounds like one product — can be checked without listening.
"""

from __future__ import annotations

import argparse
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))

import spec

ROOT = Path(__file__).resolve().parents[2]
AUDIO_DIR = ROOT / "game" / "assets" / "audio"

BG = (10, 11, 13)
PANEL = (18, 20, 23)
INK = (230, 232, 227)
DIM = (142, 148, 153)
GRID = (38, 41, 45)

FAMILY_COLOUR = {
    "weapons.shot": (255, 42, 61),
    "weapons.foley": (255, 106, 26),
    "weapons.casing": (255, 210, 31),
    "impacts.bullet": (34, 224, 214),
    "impacts.ricochet": (53, 213, 209),
    "impacts.whizzby": (30, 53, 200),
    "impacts.sword": (122, 44, 255),
    "footsteps.player": (200, 255, 30),
    "footsteps.enemy": (150, 190, 40),
    "movement": (217, 220, 122),
    "takedown": (255, 30, 158),
    "ambience.loop": (70, 103, 127),
    "ambience.oneshot": (120, 160, 180),
    "ui": (141, 193, 236),
    "music": (90, 200, 255),
}


def load_audio(path: Path) -> np.ndarray:
    """Return (channels, samples) float32 at the file's own rate."""
    if path.suffix == ".wav":
        import wave
        with wave.open(str(path), "rb") as fh:
            frames = fh.getnframes()
            channels = fh.getnchannels()
            raw = fh.readframes(frames)
        data = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
        return data.reshape(-1, channels).T if channels > 1 else data.reshape(1, -1)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp_path = Path(tmp.name)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path), "-c:a", "pcm_s16le",
                    str(tmp_path)], check=True)
    try:
        return load_audio(tmp_path)
    finally:
        tmp_path.unlink(missing_ok=True)


def envelope(x: np.ndarray, width: int) -> tuple[np.ndarray, np.ndarray]:
    mono = np.max(np.abs(x), axis=0)
    if mono.size < width:
        mono = np.pad(mono, (0, width - mono.size))
    step = max(mono.size // width, 1)
    trimmed = mono[: step * width].reshape(width, step)
    return trimmed.min(axis=1), trimmed.max(axis=1)


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono%s.ttf" % ("-Bold" if bold else ""),
        "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if bold else ""),
    ]
    for candidate in candidates:
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def contact_sheet(rows: list[dict], out: Path) -> None:
    columns = 5
    cell_w, cell_h = 380, 118
    pad, header_h = 18, 64
    groups: dict[str, list[dict]] = {}
    for row in rows:
        groups.setdefault(row["family"], []).append(row)
    ordered = [f for f in spec.FAMILIES if f in groups]

    height = pad + header_h
    for family in ordered:
        items = groups[family]
        height += 34 + math.ceil(len(items) / columns) * cell_h + pad
    width = pad * 2 + columns * cell_w

    image = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(image)
    title_font, family_font = font(26, True), font(17, True)
    name_font, meta_font = font(12), font(11)

    draw.text((pad, pad), "DROP // SOUNDTRACK CONTACT SHEET", font=title_font, fill=INK)
    draw.text((pad, pad + 32),
              "every committed asset, peak-normalised one-shots and loudness-normalised beds, "
              "%.1f MB total" % (sum(r["bytes"] for r in rows) / 1e6),
              font=meta_font, fill=DIM)

    y = pad + header_h
    for family in ordered:
        colour = FAMILY_COLOUR.get(family, INK)
        family_info = spec.FAMILIES[family]
        draw.text((pad, y), family_info.label.upper(), font=family_font, fill=colour)
        draw.text((pad + 260, y + 2),
                  "ceiling %+.1f dBTP · %s" % (family_info.peak_dbtp, family_info.note),
                  font=meta_font, fill=DIM)
        y += 30
        for index, row in enumerate(groups[family]):
            col = index % columns
            line = index // columns
            x = pad + col * cell_w
            top = y + line * cell_h
            box = (x, top, x + cell_w - 10, top + cell_h - 12)
            draw.rectangle(box, fill=PANEL, outline=GRID)
            audio = load_audio(AUDIO_DIR / row["file"])
            low, high = envelope(audio, box[2] - box[0] - 16)
            mid = (box[1] + box[3]) // 2
            half = (box[3] - box[1]) // 2 - 22
            for i, (lo, hi) in enumerate(zip(low, high)):
                px = box[0] + 8 + i
                draw.line((px, mid - hi * half, px, mid + lo * half + 1), fill=colour)
            draw.line((box[0] + 8, mid, box[2] - 8, mid), fill=GRID)
            label = row["variant"].replace("#", " v")
            draw.text((box[0] + 8, box[1] + 5), label[:46], font=name_font, fill=INK)
            meta = "%+5.1f dBTP  %+5.1f LUFS  %5.2fs" % (row["true_peak_dbtp"], row["lufs_i"],
                                                        row["seconds"])
            draw.text((box[0] + 8, box[3] - 16), meta, font=meta_font, fill=DIM)
        y += math.ceil(len(groups[family]) / columns) * cell_h + pad

    image.save(out)
    print("wrote", out)


def spectrogram(x: np.ndarray, width: int, height: int, colour: tuple[int, int, int]) -> Image.Image:
    mono = x.mean(axis=0)
    n_fft = 2048
    hop = max(len(mono) // width, 1)
    frames = max((len(mono) - n_fft) // hop, 1)
    window = np.hanning(n_fft)
    bins = np.fft.rfftfreq(n_fft, 1.0 / 44100)
    keep = np.nonzero((bins >= 20.0) & (bins <= 16000.0))[0]
    spec_img = np.zeros((len(keep), frames))
    for i in range(frames):
        chunk = mono[i * hop: i * hop + n_fft]
        if chunk.size < n_fft:
            chunk = np.pad(chunk, (0, n_fft - chunk.size))
        mag = np.abs(np.fft.rfft(chunk * window))[keep]
        spec_img[:, i] = mag
    spec_img = 20.0 * np.log10(spec_img + 1e-9)
    top = spec_img.max() if spec_img.size else 0.0
    spec_img = np.clip((spec_img - (top - 78.0)) / 78.0, 0.0, 1.0)
    img = np.zeros((height, width, 3), dtype=np.uint8)
    resized = np.array(Image.fromarray((spec_img * 255).astype(np.uint8)).resize((width, height),
                                                                                Image.BILINEAR))
    ramp = resized.astype(np.float32) / 255.0
    for channel in range(3):
        img[:, :, channel] = np.clip(ramp * colour[channel] +
                                     (ramp ** 3) * (255 - colour[channel]) * 0.55, 0, 255)
    return Image.fromarray(img[::-1])


def spectral_sheet(rows: list[dict], out: Path) -> None:
    picks = [
        ("weapon.pistol.fire#1", "pistol shot"),
        ("weapon.rifle.fire#1", "rifle shot"),
        ("weapon.enemy_heavy.fire_distant", "distant heavy shot"),
        ("impact.metal#1", "bullet on metal"),
        ("impact.concrete#1", "bullet on concrete"),
        ("sword.parry#1", "sword parry"),
        ("footstep.killshot.metal#1", "Killshot on metal"),
        ("footstep.sentinel.concrete#1", "Sentinel on concrete"),
        ("ui.chip", "ID chip acquired"),
        ("ui.clearance_denied", "clearance denied"),
        ("music.explore", "music: exploration bed"),
        ("music.combat", "music: combat layer"),
        ("ambience.island.wind", "ambience: island wind"),
        ("ambience.facility.hvac", "ambience: facility HVAC"),
    ]
    by_variant = {row["variant"]: row for row in rows}
    picks = [(name, label) for name, label in picks if name in by_variant]
    width, height, pad = 1500, 190, 16
    image = Image.new("RGB", (width + pad * 2, pad * 2 + 46 + len(picks) * (height + 26)), BG)
    draw = ImageDraw.Draw(image)
    draw.text((pad, pad), "DROP // SPECTRAL BALANCE (20 Hz – 16 kHz, 78 dB range)",
              font=font(22, True), fill=INK)
    y = pad + 40
    label_font = font(14)
    for name, label in picks:
        row = by_variant[name]
        family = row["family"]
        colour = FAMILY_COLOUR.get(family, INK)
        spectrogram(load_audio(AUDIO_DIR / row["file"]), width, height, colour)
        panel = spectrogram(load_audio(AUDIO_DIR / row["file"]), width, height, colour)
        image.paste(panel, (pad + 190, y))
        draw.text((pad, y + 6), label, font=label_font, fill=INK)
        draw.text((pad, y + 24), "%+.1f dBTP" % row["true_peak_dbtp"], font=label_font, fill=DIM)
        draw.text((pad, y + 40), "%+.1f LUFS" % row["lufs_i"], font=label_font, fill=DIM)
        y += height + 26
    image.save(out)
    print("wrote", out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    levels_file = out_dir / "audio-levels.json"
    if not levels_file.exists():
        print("run measure_audio.py --out %s first" % out_dir)
        return 1
    rows = json.loads(levels_file.read_text())["rows"]
    contact_sheet(rows, out_dir / "audio-contact-sheet.png")
    spectral_sheet(rows, out_dir / "audio-spectra.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
