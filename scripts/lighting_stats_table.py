#!/usr/bin/env python3
"""Turn the lighting suite's before/after stats into the markdown table the report quotes.

    scripts/lighting_stats_table.py <frames-dir> [out.md]

Reads `before_stats.json` and `after_stats.json` from the frames directory (written by
`tools/lighting_suite.gd`) and prints, per proof frame: mean and peak luminance, the darkest-2% mean,
the clipped fraction, draw calls and light count, for each side, with the style guide's targets as the
verdict.
"""
import json
import os
import sys

CLIP = 0.0005
PEAK = (0.80, 0.99)

TARGETS = {
    "exterior": (0.28, 0.38),
    "night": (0.10, 0.22),
    "interior": (0.12, 0.22),
}
FLOOR = {"exterior": 0.05, "night": 0.03, "interior": 0.03}
# A clear sky has no shadow; the character select is a UI frame and its mean is the interface's.
EXEMPT = {"00_sky_day": {"floor"}, "00_sky_night": {"floor"}, "07_character_select": {"mean"}}
KIND = {
    "00_sky_day": "exterior",
    "00_sky_night": "night",
    "01_island_drop_zone": "exterior",
    "02_marsh_crossing": "exterior",
    "03_facility_approach": "exterior",
    "04_facility_tower_interior": "interior",
    "05_oil_platform_deck": "night",
    "06_derelict_tower_floor": "night",
    "07_character_select": "night",
}


def load(path):
    with open(path) as handle:
        return {row["name"]: row for row in json.load(handle)}


def verdict(row, kind, name):
    low, high = TARGETS[kind]
    skip = EXEMPT.get(name, set())
    bad = []
    if row["clipped"] > CLIP:
        bad.append("clips")
    if not (PEAK[0] <= row["peak"] <= PEAK[1]):
        bad.append("peak")
    if "mean" not in skip and not (low <= row["mean"] <= high):
        bad.append("mean")
    if "floor" not in skip and row["shadow_floor"] > FLOOR[kind]:
        bad.append("floor")
    return "ok" if not bad else ", ".join(bad)


def main():
    frames = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else None
    before = load(os.path.join(frames, "before_stats.json"))
    after = load(os.path.join(frames, "after_stats.json"))
    lines = [
        "| Frame | mean before | mean after | peak before | peak after | shadow before "
        "| shadow after | clipped before | clipped after | draws | lights | target |",
        "|---|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for name in after:
        b = before.get(name, {})
        a = after[name]
        kind = KIND.get(name, "exterior")
        lines.append(
            "| `%s` | %.3f | %.3f | %.3f | %.3f | %.3f | %.3f | %.2f%% | %.2f%% | %d | %d | %s |"
            % (
                name,
                b.get("mean", 0.0), a["mean"],
                b.get("peak", 0.0), a["peak"],
                b.get("shadow_floor", 0.0), a["shadow_floor"],
                b.get("clipped", 0.0) * 100.0, a["clipped"] * 100.0,
                a["draws"], a["lights"],
                verdict(a, kind, name),
            )
        )
    table = "\n".join(lines) + "\n"
    if out:
        with open(out, "w") as handle:
            handle.write(table)
    sys.stdout.write(table)


if __name__ == "__main__":
    main()
