#!/usr/bin/env python3
"""Rebuild the whole DROP soundtrack from source.

  scripts/audio/build_audio.py              # synthesise, conform, write assets + manifest
  scripts/audio/build_audio.py --only ui    # a subset, for iterating
  scripts/audio/build_audio.py --dry        # synthesise and measure, write nothing

Every write is checked against the family targets in `spec.py` before it lands: one-shots are
peak-normalised and must sit in their family's LUFS window, loops are loudness-normalised, and
nothing may exceed its true-peak ceiling. The numbers go to `scripts/audio/build_report.json`;
`measure_audio.py` then re-measures the committed files independently with ffmpeg.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

import dsp
import gen_ambience
import gen_impacts
import gen_music
import gen_tech
import gen_ui
import gen_weapons
import loudness
import spec

AUDIO_DIR = Path(__file__).resolve().parents[2] / "game" / "assets" / "audio"
MANIFEST = Path(__file__).resolve().parents[2] / "game" / "audio" / "audio_manifest.json"
REPORT = Path(__file__).resolve().parent / "build_report.json"

GENERATORS = {
    "weapon": gen_weapons,
    "impact": gen_impacts,
    "sword": gen_impacts,
    "footstep": gen_impacts,
    "movement": gen_impacts,
    "contact": gen_impacts,
    "takedown": gen_impacts,
    "ambience": gen_ambience,
    "ui": gen_ui,
    "tech": gen_tech,
    "music": gen_music,
}


# ---------------------------------------------------------------------------------------------
# conformance
# ---------------------------------------------------------------------------------------------

def _to_true_peak_ceiling(x: np.ndarray, ceiling: float, margin: float = 0.15) -> np.ndarray:
    """Trim to the ceiling with the family's margin: 16-bit dither and Vorbis both add a tenth of a
    dB, and the most impulsive one-shots need a little more before ffmpeg agrees."""
    target = ceiling - margin
    tp = loudness.true_peak_db(x)
    if tp > target:
        x = x * (10.0 ** ((target - tp) / 20.0))
    return x


def conform(x: np.ndarray, family: spec.Family, ogg: bool = False) -> tuple[np.ndarray, dict]:
    """Bring one asset to its family's level. Returns the audio and its measured numbers."""
    x = np.asarray(x, dtype=np.float64)
    if not family.normalise == "lufs":
        x = dsp.trim_tail(x)
    if family.normalise == "peak":
        headroom = 0.9      # intersample peaks and 16-bit dither sit above the sample peak
        x = dsp.normalize(x, family.target - headroom)
    else:
        # loops: hit the loudness, and shave peaks with a limiter rather than turning the bed down
        for _ in range(4):
            current = loudness.integrated_lufs(x)
            if abs(current - family.target) < 0.05:
                break
            x = x * (10.0 ** ((family.target - current) / 20.0))
            if loudness.true_peak_db(x) > family.peak_dbtp - 0.4:
                ceiling_lin = 10.0 ** ((family.peak_dbtp - 0.4) / 20.0)
                x = dsp.soft_limit(x, 20.0 * np.log10(ceiling_lin * 1.15), knee=0.72)
    # Vorbis can overshoot the encoded true peak by a few tenths of a dB; reserve for it
    x = _to_true_peak_ceiling(x, family.peak_dbtp - (0.5 if ogg else 0.0))
    x = np.clip(x, -1.0, 1.0)
    return x, _measure(x)


def _measure(x: np.ndarray) -> dict:
    info = {
        "peak_dbfs": round(loudness.sample_peak_db(x), 2),
        "true_peak_dbtp": round(loudness.true_peak_db(x), 2),
        "rms_dbfs": round(loudness.rms_db(x), 2),
        "lufs_i": round(loudness.integrated_lufs(x), 2),
        "lufs_s_max": round(loudness.short_term_max_lufs(x), 2),
        "seconds": round(x.shape[-1] / dsp.SR, 3),
        "channels": int(x.shape[0]) if x.ndim == 2 else 1,
    }
    return info


def check_family(x: np.ndarray, info: dict, family: spec.Family, name: str) -> list[str]:
    problems = []
    if info["true_peak_dbtp"] > family.peak_dbtp + 0.05:
        problems.append(f"{name}: true peak {info['true_peak_dbtp']} > {family.peak_dbtp}")
    if family.lufs_window and not (family.lufs_window[0] <= info["lufs_i"]
                                   <= family.lufs_window[1]):
        problems.append(f"{name}: LUFS {info['lufs_i']} outside {family.lufs_window}")
    if family.normalise == "lufs" and abs(info["lufs_i"] - family.target) > 0.5:
        problems.append(f"{name}: LUFS {info['lufs_i']} off target {family.target}")
    if info["rms_dbfs"] < -55.0:
        problems.append(f"{name}: silent or near-silent (RMS {info['rms_dbfs']} dBFS)")
    return problems


# ---------------------------------------------------------------------------------------------
# build
# ---------------------------------------------------------------------------------------------

def collect(only: str | None = None) -> dict[str, list[np.ndarray]]:
    renders: dict[str, list[np.ndarray]] = {}
    prefixes = list(GENERATORS) if only is None else [only]
    done: set[str] = set()
    for prefix in prefixes:
        module = GENERATORS[prefix]
        if id(module) in done:
            continue
        done.add(id(module))
        if only is not None:
            # a module may own several prefixes; only take the ones asked for
            subset = {k: v for k, v in module.build().items() if k.split(".")[0] == prefix}
            renders.update(subset)
        else:
            renders.update(module.build())
    return renders


def validate_coverage(renders: dict[str, list[np.ndarray]]) -> list[str]:
    problems = []
    for name, entry in spec.EVENTS.items():
        if name not in renders:
            problems.append(f"no render for {name}")
            continue
        if len(renders[name]) != entry["variants"]:
            problems.append(f"{name}: {len(renders[name])} renders, spec says {entry['variants']}")
    extra = set(renders) - set(spec.EVENTS)
    if extra:
        problems.append(f"renders with no event: {sorted(extra)[:5]}")
    return problems


def check_variant_spread(levels: dict) -> list[str]:
    """Variants of one event are the same sound four times: they must not jump in level."""
    problems = []
    grouped: dict[str, list[dict]] = {}
    for info in levels.values():
        grouped.setdefault(info["event"], []).append(info)
    for event, infos in grouped.items():
        if len(infos) < 2:
            continue
        peaks = [i["true_peak_dbtp"] for i in infos]
        if max(peaks) - min(peaks) > 1.5:
            problems.append(f"{event}: variant peak spread "
                            f"{max(peaks) - min(peaks):.1f} dB")
    return problems


def match_variants(conformed: list[np.ndarray], family: spec.Family,
                   ogg: bool = False) -> list[np.ndarray]:
    """Keep variants interchangeable.

    One-shots are conformed by peak, so their variants are matched on peak too: attenuating a
    variant to equalise its *loudness* would move the very peak the family target pins down (that
    is how a casing set ended up with 5 dB of transient spread). The ceiling is re-applied after
    the shared normalisation, which is the only correction allowed.
    """
    if len(conformed) < 2:
        return conformed
    return [_to_true_peak_ceiling(x, family.peak_dbtp - (0.6 if ogg else 0.0), family.peak_margin)
            for x in conformed]


def write_assets(renders: dict[str, list[np.ndarray]], dry: bool) -> tuple[dict, list[str]]:
    levels: dict[str, dict] = {}
    problems: list[str] = []
    written: list[dict] = []
    for name, entry in spec.EVENTS.items():
        family = spec.FAMILIES[entry["family"]]
        files = spec.files_for(name)
        raw = renders.get(name, [])
        conformed = [conform(samples, family, ogg=entry["ext"] == "ogg")[0]
                     for samples in raw]
        if entry["variants"] > 1 and not entry["loop"]:
            conformed = match_variants(conformed, family, ogg=entry["ext"] == "ogg")
        for index, x in enumerate(conformed):
            variant = name if entry["variants"] == 1 else f"{name}#{index + 1}"
            info = _measure(x)
            problems.extend(check_family(x, info, family, variant))
            info.update({"family": entry["family"], "file": files[index],
                         "event": name, "variant": index})
            target = AUDIO_DIR / files[index]
            if not dry:
                if entry["ext"] == "ogg":
                    size = dsp.write_ogg(target, x, quality=family.ogg_quality)
                else:
                    size = dsp.write_wav(target, x)
                info["bytes"] = size
                written.append({"file": files[index], "bytes": size})
            levels[variant] = info
    return {"levels": levels, "files": written}, problems


def manifest(levels: dict, files: list[dict]) -> dict:
    events = {}
    for name, entry in spec.EVENTS.items():
        durations = [levels[name if entry["variants"] == 1 else f"{name}#{i + 1}"]["seconds"]
                     for i in range(entry["variants"])]
        events[name] = {
            "family": entry["family"],
            "bus": entry["bus"],
            "gain_db": entry["gain_db"],
            "pitch": entry["pitch"],
            "spatial": entry["spatial"],
            "max_distance": entry["max_distance"],
            "unit_size": entry["unit_size"],
            "loop": entry["loop"],
            "variants": [f"res://assets/audio/{f}" for f in spec.files_for(name)],
            "seconds": durations,
        }
    music = {}
    for name, cfg in spec.MUSIC.items():
        music[name] = {
            "path": f"res://assets/audio/{cfg['path']}.ogg",
            "bpm": cfg["bpm"],
            "bars": cfg["bars"],
            "seconds": round(cfg["seconds"], 3),
            "note": cfg["note"],
        }
    ambience = {
        "island": {
            "beds": ["ambience.island.wind", "ambience.island.surf"],
            "oneshots": ["ambience.island.rustle_1", "ambience.island.rustle_2",
                         "ambience.island.rustle_3", "ambience.island.rustle_4",
                         "ambience.island.gust_1", "ambience.island.gust_2",
                         "ambience.island.gust_3"],
            "density_per_second": 0.55,
        },
        "island_rain": {
            "beds": ["ambience.island.wind", "ambience.island.rain", "ambience.island.surf"],
            "oneshots": ["ambience.island.rustle_1", "ambience.island.rustle_3",
                         "ambience.island.gust_2", "ambience.island.rain_hit_1",
                         "ambience.island.rain_hit_2"],
            "density_per_second": 0.8,
        },
        "facility": {
            "beds": ["ambience.facility.hvac", "ambience.facility.buzz",
                     "ambience.facility.machinery"],
            "oneshots": [n for n in spec.EVENTS if n.startswith("ambience.facility.")
                         and not spec.EVENTS[n]["loop"]],
            "density_per_second": 0.35,
        },
        "dropship": {
            "beds": ["ambience.dropship.engine"],
            "oneshots": [],
            "density_per_second": 0.0,
        },
        "freefall": {
            "beds": ["ambience.freefall.wind"],
            "oneshots": [],
            "density_per_second": 0.0,
        },
    }
    return {
        "version": 1,
        "generator": "scripts/audio/build_audio.py",
        "families": {k: {"peak_dbtp": v.peak_dbtp, "normalise": v.normalise, "target": v.target,
                         "lufs_window": v.lufs_window, "note": v.note}
                     for k, v in spec.FAMILIES.items()},
        "buses": spec.BUSES,
        "events": events,
        "music": music,
        "ambience": ambience,
        "weapons": [w.id for w in spec.WEAPONS],
        "enemy_archetypes": list(spec.ENEMY_ARCHETYPES),
        "player_runners": list(spec.PLAYER_RUNNERS),
        "footstep_surfaces": list(spec.FOOT_SURFACES) + list(spec.VEG_SURFACES),
        "disk": {"files": len(files), "bytes": sum(f["bytes"] for f in files)},
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only",
                    help="weapon|impact|footstep|movement|contact|takedown|ambience|ui|music")
    ap.add_argument("--dry", action="store_true")
    args = ap.parse_args()

    started = time.time()
    renders = collect(args.only)
    problems = validate_coverage(renders) if args.only is None else []
    report, write_problems = write_assets(renders, args.dry)
    problems.extend(write_problems)
    problems.extend(check_variant_spread(report["levels"]))

    if args.only is None and not args.dry:
        data = manifest(report["levels"], report["files"])
        MANIFEST.parent.mkdir(parents=True, exist_ok=True)
        MANIFEST.write_text(json.dumps(data, indent=1) + "\n")
        REPORT.write_text(json.dumps({
            "generated_unix": int(time.time()),
            "wall_seconds": round(time.time() - started, 1),
            "summary": spec.summary(),
            "disk_bytes": data["disk"]["bytes"],
            "levels": report["levels"],
            "problems": problems,
        }, indent=1) + "\n")

    total = sum(f["bytes"] for f in report["files"])
    print(f"{len(report['levels'])} files, {total / 1e6:.2f} MB, "
          f"{time.time() - started:.1f} s")
    for problem in problems:
        print("  PROBLEM:", problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
