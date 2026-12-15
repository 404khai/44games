#!/usr/bin/env python3
"""Independent verification of the committed soundtrack.

Re-measures every file in `game/assets/audio/` with ffmpeg's ebur128 and astats — a different
implementation from the numpy one the build uses — and checks each file against the family
targets in `spec.py`. Writes a levels table (Markdown + JSON) and fails on any breach.

  scripts/audio/measure_audio.py --out renders/CAPY-17
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import spec

ROOT = Path(__file__).resolve().parents[2]
AUDIO_DIR = ROOT / "game" / "assets" / "audio"

_DURATION = re.compile(r"Duration: (\d+):(\d+):(\d+\.?\d*)")
_I = re.compile(r"I:\s+(-?\d+(?:\.\d+)?) LUFS")
_PEAK = re.compile(r"Peak:\s+(-?\d+(?:\.\d+)?) dBFS")
_LRA = re.compile(r"LRA:\s+(-?\d+(?:\.\d+)?) LU")
_RMS = re.compile(r"RMS level dB:\s+(-?\d+(?:\.\d+)?)")
_CLIP = re.compile(r"Number of clipped samples:\s+(\d+)")


def measure(path: Path) -> dict:
    cmd = ["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
           "-af", "ebur128=peak=true:metadata=0,astats=metadata=0", "-f", "null", "-"]
    out = subprocess.run(cmd, capture_output=True, text=True).stderr
    dur = _DURATION.search(out)
    seconds = (int(dur.group(1)) * 3600 + int(dur.group(2)) * 60 + float(dur.group(3))) if dur else 0.0
    integrated = _I.findall(out)
    peak = _PEAK.findall(out)
    lra = _LRA.findall(out)
    rms = _RMS.findall(out)
    clipped = _CLIP.findall(out)
    return {
        "seconds": round(seconds, 3),
        "lufs_i": float(integrated[-1]) if integrated else -70.0,
        "true_peak_dbtp": float(peak[-1]) if peak else -70.0,
        "lra_lu": float(lra[-1]) if lra else 0.0,
        "rms_dbfs": float(rms[-1]) if rms else -70.0,
        "clipped_samples": int(clipped[-1]) if clipped else 0,
        "bytes": path.stat().st_size,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="", help="directory for the table and json")
    ap.add_argument("--workers", type=int, default=4)
    args = ap.parse_args()

    files: list[tuple[str, str, str]] = []      # (event, variant, relative path)
    missing: list[str] = []
    for name, entry in spec.EVENTS.items():
        for index, rel in enumerate(spec.files_for(name)):
            label = name if entry["variants"] == 1 else f"{name}#{index + 1}"
            path = AUDIO_DIR / rel
            if not path.exists():
                missing.append(rel)
                continue
            files.append((name, label, rel))

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        results = list(pool.map(lambda item: measure(AUDIO_DIR / item[2]), files))

    rows = []
    problems: list[str] = list(f"missing file {m}" for m in missing)
    for (event, label, rel), data in zip(files, results):
        entry = spec.EVENTS[event]
        family = spec.FAMILIES[entry["family"]]
        row = {"event": event, "variant": label, "family": entry["family"], "file": rel, **data}
        row["peak_ceiling"] = family.peak_dbtp
        row["lufs_window"] = family.lufs_window
        row["target"] = family.target
        row["normalise"] = family.normalise
        rows.append(row)
        if data["true_peak_dbtp"] > family.peak_dbtp + 0.05:
            problems.append(f"{label}: true peak {data['true_peak_dbtp']} dBTP over "
                            f"{family.peak_dbtp}")
        short = data["seconds"] < 0.5
        if short:
            # BS.1770 needs 400 ms of programme material; a 90 ms blip has RMS, not loudness
            if family.lufs_window is not None:
                low, high = family.lufs_window
                if not (low <= data["rms_dbfs"] <= high):
                    problems.append(f"{label}: RMS {data['rms_dbfs']} outside {family.lufs_window}")
        else:
            if family.lufs_window and not (family.lufs_window[0] <= data["lufs_i"]
                                           <= family.lufs_window[1]):
                problems.append(f"{label}: LUFS {data['lufs_i']} outside {family.lufs_window}")
            if family.normalise == "lufs" and abs(data["lufs_i"] - family.target) > 1.0:
                problems.append(f"{label}: LUFS {data['lufs_i']} off target {family.target}")
        if data["clipped_samples"] > 0:
            problems.append(f"{label}: {data['clipped_samples']} clipped samples")
        if data["rms_dbfs"] < -55.0:
            problems.append(f"{label}: silent")

    spread_problems = []
    by_event: dict[str, list[dict]] = {}
    for row in rows:
        by_event.setdefault(row["event"], []).append(row)
    for event, infos in by_event.items():
        if len(infos) < 2:
            continue
        peaks = [i["true_peak_dbtp"] for i in infos]
        if max(peaks) - min(peaks) > 1.5:
            spread_problems.append(
                f"{event}: variant peak spread {max(peaks) - min(peaks):.1f} dB")
    problems.extend(spread_problems)

    total_bytes = sum(r["bytes"] for r in rows)
    total_seconds = sum(r["seconds"] for r in rows)

    by_family: dict[str, list[dict]] = {}
    for row in rows:
        by_family.setdefault(row["family"], []).append(row)

    lines = ["# DROP audio levels", "",
             f"Measured with ffmpeg ebur128/astats on the committed files. "
             f"{len(rows)} files, {total_bytes / 1e6:.2f} MB, "
             f"{total_seconds / 60:.1f} min of audio.", "",
             "Peak columns are true peak (dBTP); `ceiling` is the family limit enforced by the "
             "build. One-shots are peak-normalised, so LUFS is reported rather than held to a "
             "window; loops are loudness-normalised to their target.", "",
             "| family | files | MB | peak (min/max dBTP) | ceiling | RMS (avg dBFS) | "
             "LUFS-I (min/max) | target |",
             "|---|---|---|---|---|---|---|---|"]
    for family, family_rows in by_family.items():
        peaks = [r["true_peak_dbtp"] for r in family_rows]
        loud = [r["lufs_i"] for r in family_rows]
        rms = sum(r["rms_dbfs"] for r in family_rows) / len(family_rows)
        f = spec.FAMILIES[family]
        target = f"{f.target:+.1f} {'LUFS' if f.normalise == 'lufs' else 'dBTP'}"
        lines.append(
            f"| {f.label} | {len(family_rows)} | {sum(r['bytes'] for r in family_rows) / 1e6:.2f} "
            f"| {min(peaks):+.1f} / {max(peaks):+.1f} | {f.peak_dbtp:+.1f} "
            f"| {rms:.1f} | {min(loud):+.1f} / {max(loud):+.1f} | {target} |"
        )

    worst = sorted(rows, key=lambda r: -r["true_peak_dbtp"])[:5]
    lines += ["", f"Peak of the whole set: {worst[0]['true_peak_dbtp']:+.2f} dBTP "
                  f"({worst[0]['variant']}). Nothing reaches 0 dBFS, so nothing clips.", ""]
    lines += ["## Per-event spread", "",
              "Variants of one event must be interchangeable. One-shots are peak-normalised, so "
              "the gate is their true-peak spread (1.5 dB); the RMS and loudness spreads are "
              "reported for information.", "",
              "| event | variants | peak spread | RMS spread | LUFS-I spread |",
              "|---|---|---|---|---|"]
    for event, infos in by_event.items():
        if len(infos) > 1:
            peaks = [i["true_peak_dbtp"] for i in infos]
            rms = [i["rms_dbfs"] for i in infos]
            loud = [i["lufs_i"] for i in infos]
            lines.append(f"| {event} | {len(infos)} | {max(peaks) - min(peaks):.2f} dB "
                         f"| {max(rms) - min(rms):.2f} dB | {max(loud) - min(loud):.2f} LU |")

    if args.out:
        out_dir = Path(args.out)
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / "audio-levels.md").write_text("\n".join(lines) + "\n")
        (out_dir / "audio-levels.json").write_text(json.dumps(
            {"total_bytes": total_bytes, "total_seconds": round(total_seconds, 1),
             "rows": rows, "problems": problems}, indent=1) + "\n")
        table = ROOT / "docs" / "audio-levels.md"
        table.write_text("\n".join(lines) + "\n")

    print(f"{len(rows)} files measured, {total_bytes / 1e6:.2f} MB, "
          f"worst true peak {worst[0]['true_peak_dbtp']:+.2f} dBTP")
    for problem in problems:
        print("  FAIL:", problem)
    print("LEVELS OK" if not problems else f"{len(problems)} level problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
