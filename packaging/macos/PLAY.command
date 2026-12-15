#!/bin/bash
# Play SECTOR 44 in your installed Godot editor, from a repository checkout.
# Double-click in Finder (macOS opens .command files in Terminal), or run
#   GODOT=/path/to/Godot SECTOR44_GAME=/path/to/game ./PLAY.command -- --demo
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
if [ ! -x "$GODOT" ]; then
	GODOT="$(command -v godot 2>/dev/null || true)"
fi
if [ -z "$GODOT" ] || [ ! -x "$GODOT" ]; then
	printf '%s\n' \
		"Godot was not found at /Applications/Godot.app or on PATH." \
		"Install Godot 4.7 from https://godotengine.org/download/macos/ (Godot.app in /Applications)," \
		"or point this script at your binary:  GODOT=/path/to/Godot ./PLAY.command"
	read -n 1 -s -r -p "Press any key to close..."
	exit 1
fi

GAME="${SECTOR44_GAME:-}"
if [ -z "$GAME" ]; then
	for guess in "$HERE/game" "$HERE/../game" "$HOME/Developer/44games/game" "$HOME/44games/game"; do
		if [ -f "$guess/project.godot" ]; then
			GAME="$guess"
			break
		fi
	done
fi
if [ -z "$GAME" ] || [ ! -f "$GAME/project.godot" ]; then
	GAME="$(osascript -e 'POSIX path of (choose folder with prompt "Choose the Sector 44 game folder (the one that holds project.godot)")' 2>/dev/null)"
	GAME="${GAME%/}"
fi
if [ -z "$GAME" ] || [ ! -f "$GAME/project.godot" ]; then
	printf '%s\n' \
		"No project.godot was found." \
		"Point this script at the game folder:  SECTOR44_GAME=/path/to/44games/game ./PLAY.command"
	read -n 1 -s -r -p "Press any key to close..."
	exit 1
fi

printf 'Godot:  %s\n' "$("$GODOT" --version 2>/dev/null || echo "$GODOT")"
printf 'Game:   %s\n\n' "$GAME"
exec "$GODOT" --path "$GAME" "$@"
