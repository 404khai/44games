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

# The runtime loads imported assets and global class names from game/.godot, which only the
# editor writes. A checkout that has never been opened has none, and one whose scripts moved
# on since (another graft landed, a file was edited) has a stale class cache; either way the
# game starts into a parse-error cascade. Refresh it when it is missing or older than the
# newest script, scene or model, and skip it otherwise so a launch stays immediate.
CACHE="$HERE/game/.godot/global_script_class_cache.cfg"
refresh=0
if [ ! -f "$CACHE" ]; then
	refresh=1
elif [ -n "$(find "$HERE/game" -name .godot -prune -o -type f \
		\( -name '*.gd' -o -name '*.tscn' -o -name '*.tres' -o -name '*.glb' \) \
		-newer "$CACHE" -print -quit)" ]; then
	refresh=1
fi
if [ "$refresh" = 1 ]; then
	printf 'Sector 44: refreshing the import cache (a few seconds on the first run)...\n'
	"$GODOT" --headless --path "$HERE/game" --editor --quit >/dev/null 2>&1 || true
fi

exec "$GODOT" --path "$HERE/game" "$@"
