#!/usr/bin/env bash
# Build and package "Sector 44.app" — a universal macOS bundle — on a Linux host, where
# the game cannot be launched. Everything the build can be held to here is checked by
# inspection: the .pck carries the game's scenes, models and audio, the executable is a
# Mach-O universal binary, Info.plist carries the project's name and bundle id, the icon
# is in the bundle, and the packaged .pck boots in the Linux engine. Run
# game/tests/run_smoke_tests.sh on the same commit to prove the package matches a green
# tree; the launch itself is only testable on macOS.
#
#   scripts/build_macos_cloud.sh                    build into ~/sector44-build
#   OUT=/somewhere scripts/build_macos_cloud.sh     build elsewhere
#   SIGN=0 scripts/build_macos_cloud.sh             skip the ad-hoc signature
#   CAPTURE=1 scripts/build_macos_cloud.sh          also record a still from the packaged pck
#
# Needs the Godot 4.7.2 editor (scripts/setup-cloud-toolchain.sh) and the matching
# export templates in ~/.local/share/godot/export_templates/4.7.2.stable; only
# macos.zip out of that 1.28 GB archive is used. The preset is game/export_presets.cfg
# ("macOS"): universal architecture, console wrapper off, codesign left to us — so the
# ad-hoc signature is applied here with rcodesign. An unsigned or stale signature does
# not launch on Apple Silicon: Godot replaces the template's Info.plist, which breaks
# the template's signature.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PROJECT="$ROOT/game"
OUT="${OUT:-$HOME/sector44-build}"
GODOT="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"
TEMPLATES="${TEMPLATES:-$HOME/.local/share/godot/export_templates/4.7.2.stable}"
PRESET="${PRESET:-macOS}"
SIGN="${SIGN:-1}"
CAPTURE="${CAPTURE:-0}"
APP="$OUT/Sector 44.app"
LOG="$OUT/logs"
ZIP="$OUT/sector44-macos.zip"

say() { printf '\n== %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

say "engine and export templates"
[ -x "$GODOT" ] || die "no Godot binary at $GODOT"
"$GODOT" --version | grep -q '^4\.7\.2\.stable' || die "need Godot 4.7.2, have $("$GODOT" --version)"
[ -f "$TEMPLATES/macos.zip" ] || die "no $TEMPLATES/macos.zip; install the 4.7.2 export templates"
[ "$(cat "$TEMPLATES/version.txt")" = "4.7.2.stable" ] || die "templates are $(cat "$TEMPLATES/version.txt")"
"$GODOT" --version

say "import (a warm cache is a no-op)"
mkdir -p "$LOG"
cd "$PROJECT"
"$GODOT" --headless --path . --import >"$LOG/import.log" 2>&1 || tail -20 "$LOG/import.log"

say "export $PRESET to $APP"
rm -rf "$APP"
"$GODOT" --headless --path . --export-release "$PRESET" "$APP" 2>&1 | tee "$LOG/export.log"
[ -d "$APP" ] || die "no bundle at $APP"

say "verify the bundle"
[ -f "$APP/Contents/Info.plist" ] || die "no Contents/Info.plist"
[ -f "$APP/Contents/Resources/icon.icns" ] || die "no Contents/Resources/icon.icns"
EXE=$(python3 -c "import plistlib,sys;print(plistlib.load(open(sys.argv[1],'rb'))['CFBundleExecutable'])" "$APP/Contents/Info.plist")
BIN="$APP/Contents/MacOS/$EXE"
[ -f "$BIN" ] || die "no Contents/MacOS/$EXE"
file "$BIN" | grep -q 'Mach-O universal binary' || die "not universal: $(file -b "$BIN")"
file -b "$BIN" | sed 's/^/  ok   /'

python3 - "$APP" "$PROJECT" <<'PY'
import plistlib, re, sys, pathlib
app, project = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
plist = plistlib.loads((app / "Contents/Info.plist").read_bytes())
name, = re.findall(r'^config/name="(.*)"$', (project / "project.godot").read_text(), re.M)
checks = [
    ("CFBundleName", plist.get("CFBundleName"), name),
    ("CFBundleDisplayName", plist.get("CFBundleDisplayName"), name),
    ("CFBundleIdentifier", plist.get("CFBundleIdentifier"), "com.44games.sector44"),
    ("CFBundleIconFile", plist.get("CFBundleIconFile"), "icon.icns"),
    ("CFBundleShortVersionString", plist.get("CFBundleShortVersionString"), "1.0"),
    ("LSMinimumSystemVersionByArchitecture", sorted(plist.get("LSMinimumSystemVersionByArchitecture", {})), ["arm64", "x86_64"]),
    ("LSArchitecturePriority", plist.get("LSArchitecturePriority"), ["arm64", "x86_64"]),
]
bad = 0
for key, got, want in checks:
    ok = got == want
    bad += not ok
    print(f"  {'ok  ' if ok else 'BAD '} {key}: {got!r}" + ("" if ok else f" (want {want!r})"))
pcks = sorted((app / "Contents/Resources").glob("*.pck"))
print(f"  {'ok  ' if pcks else 'BAD '} pck: {[p.name for p in pcks]}")
bad += not pcks
sys.exit(1 if bad else 0)
PY

say "verify the .pck carries the game (the exporter logs every file it stores)"
PCK=$(ls "$APP/Contents/Resources/"*.pck | head -1)
python3 - "$LOG/export.log" "$PROJECT" <<'PY'
import re, sys, pathlib
log = pathlib.Path(sys.argv[1]).read_text(errors="replace")
project = pathlib.Path(sys.argv[2])
paths = set(re.findall(r"Storing File: (res://[^\s\x1b]+)", log))
assert len(paths) > 1000, f"only {len(paths)} files in the export log"
main, = re.findall(r'^run/main_scene="res://(.*)"$', (project / "project.godot").read_text(), re.M)
compiled = {f"res://{main}", f"res://{main}.remap"}
assert paths & compiled, f"main scene {main} is not in the pack"
assert any(p.endswith(".scn") for p in paths), "no compiled scene in the pack"
print(f"  ok   {len(paths)} files stored, main scene {main} present")
for kind, pred in (("scenes", lambda p: p.endswith(".scn")),
                   ("models", lambda p: ".glb-" in p),
                   ("scripts", lambda p: p.endswith(".gdc")),
                   ("textures", lambda p: p.endswith(".ctex")),
                   ("audio", lambda p: p.endswith((".sample", ".oggvorbisstr")))):
    xs = sorted(p for p in paths if pred(p))
    assert xs, f"no {kind} in the pack"
    print(f"  ok   {kind}: {len(xs)} (e.g. {xs[0]})")
PY

say "boot the packaged .pck in the Linux engine (pck data is platform-neutral)"
"$GODOT" --headless --main-pack "$PCK" --quit-after 240 >"$LOG/boot.log" 2>&1 || die "the packaged pck does not boot"
if grep -aE "^(ERROR|SCRIPT ERROR|USER ERROR)" "$LOG/boot.log"; then die "errors while booting the packaged pck"; fi
printf '  ok   booted %s for 240 frames with no errors\n' "$(basename "$PCK")"

if [ "$CAPTURE" = "1" ]; then
	say "record a still from the packaged .pck (software Vulkan, 1600x900)"
	mkdir -p "$LOG/frames"
	"$GODOT" --display-driver x11 --audio-driver Dummy --main-pack "$PCK" \
		--write-movie "$LOG/frames/frame.png" --fixed-fps 30 --quit-after 90 >"$LOG/capture.log" 2>&1 \
		|| die "capture failed, see $LOG/capture.log"
	cp "$(ls "$LOG"/frames/frame*.png | tail -1)" "$LOG/boot-still.png"
	printf '  ok   %s\n' "$LOG/boot-still.png"
fi

if [ "$SIGN" = "1" ]; then
	say "ad-hoc sign (the export is unsigned and will not launch on Apple Silicon)"
	if command -v rcodesign >/dev/null; then
		rcodesign sign "$APP" | sed 's/^/  /'
		rcodesign print-signature-info "$BIN" | grep -m1 'flags:' | sed 's/^/  /'
		rcodesign print-signature-info "$BIN" | grep -q ADHOC || die "signature is not ad-hoc"
	else
		printf '  warning: rcodesign is not on PATH, so the bundle ships unsigned and\n' >&2
		printf '  will not launch on Apple Silicon. See docs/build.md.\n' >&2
	fi
fi

say "package"
COMMIT=$(git -C "$ROOT" rev-parse --short HEAD)
sed -e "s/@COMMIT@/$COMMIT/" -e "s/@DATE@/$(date -u +%Y-%m-%d)/" \
	"$ROOT/packaging/macos/README.txt" >"$OUT/README.txt"
install -m755 "$ROOT/packaging/macos/PLAY.command" "$OUT/PLAY.command"
rm -rf "$OUT/fallback-launcher"
mkdir -p "$OUT/fallback-launcher"
cp "$OUT/PLAY.command" "$OUT/README.txt" "$OUT/fallback-launcher/"
rm -f "$ZIP"
(cd "$OUT" && zip -q -r -y -X "$ZIP" "$(basename "$APP")" PLAY.command README.txt)
unzip -l "$ZIP" | tail -6

say "summary"
printf '  bundle   %s (%s)\n' "$APP" "$(du -sh "$APP" | cut -f1)"
printf '  zip      %s (%s)\n' "$ZIP" "$(du -sh "$ZIP" | cut -f1)"
printf '  commit   %s\n' "$COMMIT"
printf '  sha256   %s  %s\n' "$(sha256sum "$ZIP" | cut -d' ' -f1)" "$(basename "$ZIP")"
