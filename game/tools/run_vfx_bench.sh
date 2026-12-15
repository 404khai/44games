#!/usr/bin/env bash
# Particle-budget bench at 1920x1080 with vsync off. Prints one line per phase (idle, combat, world,
# worst case) with avg/p95 frame time, FPS and particles in flight.
# Run when the machine is otherwise idle: results are only honest then.
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
"$GODOT" --path . --resolution 1920x1080 res://tools/vfx_bench.tscn -- "${@:-}"
