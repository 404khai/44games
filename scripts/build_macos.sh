#!/usr/bin/env bash
# Builds Sector 44 for macOS: export, ad-hoc sign, and place the .app where PLAY.md points.
#
#   scripts/build_macos.sh                           # release export into ~/Documents/sector44
#   OUT_DIR=/tmp/s44 scripts/build_macos.sh          # somewhere else
#   GODOT=/Applications/Godot.app/Contents/MacOS/Godot PRESET=macOS scripts/build_macos.sh
#
# Needs Godot 4.7.2 with its matching export templates installed; see docs/build.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PRESET="${PRESET:-macOS}"
OUT_DIR="${OUT_DIR:-$HOME/Documents/sector44}"
APP_NAME="Sector 44"
APP="$OUT_DIR/$APP_NAME.app"
TEMPLATE_VERSION="4.7.2.stable"
TEMPLATE_DIR="$HOME/Library/Application Support/Godot/export_templates/$TEMPLATE_VERSION"

die() { printf 'build_macos: %s\n' "$*" >&2; exit 1; }

[ -x "$GODOT" ] || die "Godot not found at $GODOT (set GODOT=/path/to/Godot)"
ENGINE_VERSION="$("$GODOT" --version 2>/dev/null | awk '{print $1}')"
[ "$ENGINE_VERSION" = "$TEMPLATE_VERSION" ] || \
	die "Godot is $ENGINE_VERSION but this build targets $TEMPLATE_VERSION: the templates would not match"
[ -f "$TEMPLATE_DIR/macos.zip" ] || \
	die "no macOS export template at $TEMPLATE_DIR/macos.zip (install the $TEMPLATE_VERSION templates)"

# Warm the import cache first so an export from a fresh checkout is deterministic.
"$GODOT" --headless --path "$ROOT/game" --editor --quit >/dev/null 2>&1 || true

mkdir -p "$OUT_DIR"
rm -rf "$APP"
printf 'build_macos: exporting "%s" -> %s\n' "$PRESET" "$APP"
"$GODOT" --headless --path "$ROOT/game" --export-release "$PRESET" "$APP"

[ -d "$APP" ] || die "the exporter produced no app at $APP"
[ -f "$APP/Contents/Info.plist" ] || die "$APP has no Info.plist: the export failed partway"

# The bundle name comes from project.godot ("DROP"); the Finder entry and Dock should read Sector 44.
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" "$PLIST" 2>/dev/null || \
	/usr/libexec/PlistBuddy -c "Add :CFBundleName string $APP_NAME" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $APP_NAME" "$PLIST" 2>/dev/null || \
	/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string $APP_NAME" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.44games.sector44" "$PLIST" 2>/dev/null || true

printf 'build_macos: ad-hoc signing\n'
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true

printf '\nbuild_macos: done\n'
printf '  app:     %s\n' "$APP"
printf '  version: %s\n' "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
printf '  arch:    %s\n' "$(lipo -archs "$APP/Contents/MacOS/"* 2>/dev/null | head -1)"
printf '  size:    %s\n' "$(du -sh "$APP" | cut -f1)"
printf '  launch:  open "%s"\n' "$APP"
