#!/bin/bash
# Sector 44 playtest launcher.
#
# Double-click this file in Finder to play, or run it from a terminal:
#
#   ./PLAY.command                            the game, from the main menu
#   ./PLAY.command -- demo=1 runner=killshot  straight into the level, no menu
#
# It runs the game from game/ with Godot's runtime (no editor), so a change to a
# script or a scene shows up the next time you launch. The packaged .app in
# ~/Documents/sector44 is the frozen copy; see PLAY.md.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

if [ ! -x "$GODOT" ]; then
	printf 'Sector 44: Godot was not found at %s\n' "$GODOT" >&2
	printf 'Install Godot 4.7.2 there, or set GODOT=/path/to/Godot and run again.\n' >&2
	read -n 1 -s -r -p "Press any key to close."
	exit 1
fi

cd "$HERE"

# A checkout that has never been opened has no .godot cache, and the runtime would
# then fail to load every imported asset. One headless editor pass builds it; on a
# tree that has been opened before this is skipped and the launch is immediate.
if [ ! -d "$HERE/game/.godot" ]; then
	printf 'Sector 44: first run, importing assets (this takes a minute)...\n'
	"$GODOT" --headless --path "$HERE/game" --editor --quit >/dev/null 2>&1 || true
fi

exec "$GODOT" --path "$HERE/game" "$@"
