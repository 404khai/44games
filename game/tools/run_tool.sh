#!/usr/bin/env bash
# Run a bootstrap tool, e.g. tools/run_tool.sh build_graybox
set -euo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . res://tools/tool_runner.tscn -- "$1"
