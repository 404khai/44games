# Building Sector 44

The playable artifact is a macOS app bundle, `Sector 44.app`, exported from the preset
`macOS` in `game/export_presets.cfg`: universal architecture (arm64 + x86_64), with
Godot's built-in ad-hoc signature (`codesign/codesign=1`, identity type Ad-Hoc) so the
bundle is already signed when it leaves the exporter; a packager can re-sign it with
its own tool afterwards.
(The console wrapper is a Windows-only build option in 4.7.2; a macOS bundle has none.)
Godot 4.7.2 is the only engine that can open the project, and the export templates must
match it exactly.

Two hosts can produce the same bundle:

- **macOS** — the Godot editor (`File > Export > macOS`) with the same `macOS` preset.
- **Linux, headless** — `scripts/build_macos_cloud.sh`. A macOS bundle is a directory
  tree plus a Mach-O binary, and Godot cross-exports it from Linux; this is how the
  downloadable build in `sector44-macos.zip` was produced, on a machine that cannot
  launch the result. Everything below is written so that path is reproducible.

## Requirements

- Godot **4.7.2** (`4.7.2.stable`). `scripts/setup-cloud-toolchain.sh` installs it to
  `~/.local/opt/44games-toolchain/godot` and links `~/.local/bin/godot`.
- The **4.7.2 export templates**, 1.28 GB, from
  `https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz`.
  Godot reads them from `~/.local/share/godot/export_templates/<version>/` where
  `<version>` must be exactly `4.7.2.stable`; only `macos.zip` (124 MB) is used by this
  build, but install the whole archive so the editor does not warn.
- **rcodesign** for the ad-hoc signature on Linux (see *Signing*).
- For a render-based check of the packaged data, an X display: `Xvfb :9` from
  `scripts/setup-cloud-toolchain.sh`, or `DISPLAY` pointing at any running server.

### Installing the templates on Linux

```bash
mkdir -p ~/.local/share/godot/export_templates/4.7.2.stable
curl -fL -o /tmp/templates.tpz \
  https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
unzip -q /tmp/templates.tpz -d /tmp/tpl
cp -a /tmp/tpl/templates/. ~/.local/share/godot/export_templates/4.7.2.stable/

cat ~/.local/share/godot/export_templates/4.7.2.stable/version.txt   # 4.7.2.stable
unzip -l ~/.local/share/godot/export_templates/4.7.2.stable/macos.zip | grep MacOS
#   macos_template.app/Contents/MacOS/godot_macos_release.universal
```

The template already ships a universal binary, so the universal build is a copy of that
binary with the game's pack beside it — no `lipo` step is required.

## The project setting the export depends on

`game/project.godot` enables ETC2/ASTC texture import:

```ini
[rendering]
textures/vram_compression/import_etc2_astc=true
```

Without it Godot refuses the export outright: `Cannot export for universal or arm64 if
ETC2 ASTC texture format is disabled. Enable it in the Project Settings (Rendering >
Textures > VRAM Compression > Import ETC2 ASTC).` Apple Silicon asks for ASTC texture
data, so this is not optional for a build that has to run on an M-series Mac. The cost
is one extra compressed variant per texture at import time.

## Build on this Mac in one command

`scripts/build_macos.sh` is the macOS-host path: export, sign, name and place the bundle.

```bash
scripts/build_macos.sh                                    # -> ~/Documents/sector44/Sector 44.app
OUT_DIR=/tmp/s44 scripts/build_macos.sh                   # somewhere else
GODOT=/Applications/Godot.app/Contents/MacOS/Godot scripts/build_macos.sh
```

It is deliberately the same export as the cloud path, with the two checks a local build can
add: it refuses unless `Godot --version` is exactly `4.7.2.stable` (a template mismatch fails
silently at export time), and it refuses if the macOS template is missing. Then it warms the
import cache with `--headless --editor --quit`, runs
`--headless --path game --export-release macOS "<out>/Sector 44.app"`, sets `CFBundleName`,
`CFBundleDisplayName` and `CFBundleIdentifier` (the project name is `DROP`, so the Finder entry
would otherwise read that), ad-hoc signs with `codesign --force --deep --sign -`, verifies with
`codesign --verify --deep --strict`, clears any quarantine attribute, and prints the app path,
version, architecture and size.

The bundle is self-contained: the assets are packed inside it, so it needs neither Godot nor the
project folder to run. It does not track later code changes; rebuild after a change.

What the preset states, and why:

| Setting | Value | Why |
|---|---|---|
| `export_filter` | `all_resources` | every scene, script, shader, audio bank and .glb the runtime opens |
| `export_path` | `build/Sector 44.app` | editor default; both scripts pass an absolute path |
| `export/distribution_type` | `Testing` | a playtest build: no App Store wrapper, no notarization |
| `binary_format/architecture` | `universal` | arm64 native on Apple Silicon, x86_64 under Rosetta |
| `application/icon` | `res://icon.svg` | the project icon, converted to `.icns` during export |
| `application/bundle_identifier` | `com.44games.sector44` | unique id for the local bundle |
| `codesign/codesign` / `identity_type` | `Built-in (ad-hoc only)` / `Ad-Hoc` | no Developer ID here; ad-hoc keeps arm64 alive |
| `notarization/notarization` | off | nothing ships outside this Mac |

Audio and rendering are not export settings: the mix bus layout, `forward_plus`, and the shipped
PERFORMANCE defaults (0.85 scale, 2x MSAA, 2048 shadow maps, `docs/style-guide.md` 3.1) come from
`project.godot` and are carried into the export unchanged. Settings -> Graphics switches PRESET to
NATIVE at runtime.

Verification on this Mac:

```bash
codesign --verify --deep --strict "$HOME/Documents/sector44/Sector 44.app"
lipo -archs "$HOME/Documents/sector44/Sector 44.app/Contents/MacOS/Sector 44"   # x86_64 arm64
```

## Export on a Linux host

```bash
export PATH="$HOME/.local/bin:$PATH" DISPLAY=:9 XDG_RUNTIME_DIR=/tmp/xdg
CAPTURE=1 scripts/build_macos_cloud.sh
```

Output defaults to `~/sector44-build`: `Sector 44.app`, `sector44-macos.zip`,
`README.txt`, `PLAY.command`, `fallback-launcher/`, and `logs/`. Environment overrides:
`OUT=` (output directory), `GODOT=`, `TEMPLATES=`, `PRESET=`, `SIGN=0` (skip signing),
`CAPTURE=1` (record a still from the packaged pack).

The script runs, and fails on, these steps:

1. **Engine and template versions** — `godot --version` starts with `4.7.2.stable` and
   `templates/version.txt` reads `4.7.2.stable`.
2. **Import** — `godot --headless --path game --import`. A warm cache makes this a
   no-op, a cold one takes a few minutes.
3. **Export** — `godot --headless --path game --export-release macOS "Sector 44.app"`.
4. **Bundle structure** — `Contents/Info.plist`, `Contents/Resources/icon.icns`,
   `Contents/MacOS/<CFBundleExecutable>`, and `file` on that binary reporting
   `Mach-O universal binary with 2 architectures`.
5. **Info.plist** — `CFBundleName` and `CFBundleDisplayName` must equal the project's
   `config/name` (`SECTOR 44`), `CFBundleIdentifier` must be `com.44games.sector44`,
   `CFBundleIconFile` must be `icon.icns`, and both architectures must be listed.
6. **Pack contents** — the exporter logs `Storing File: res://…` for every file it
   packs; the script requires more than 1000 entries, the project's `run/main_scene`,
   and at least one scene, `.glb`, `.ctex` and `res://audio/` entry.
7. **Boot the pack** — `godot --headless --main-pack <pck> --quit-after 240`. Pack data
   is platform-neutral, so the Linux engine loads and runs exactly the bytes that ship.
   Any `ERROR`/`SCRIPT ERROR` line fails the build.
8. **Sign, then package** (below).

## Signing

The export is unsigned, and an arm64 Mach-O with no valid signature is killed by the
kernel on Apple Silicon — Godot replaces the template's `Info.plist`, which invalidates
whatever signature the template shipped with. Sign the finished bundle ad-hoc:

```bash
# rcodesign (apple-codesign) 0.29.0, verified against the release's .sha256
curl -fLO https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign/0.29.0/apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz
curl -fLO https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign/0.29.0/apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz.sha256
sha256sum -c <(echo "$(cat apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz.sha256)  apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz")
tar xzf apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz
install -m755 apple-codesign-0.29.0-x86_64-unknown-linux-musl/rcodesign ~/.local/bin/

rcodesign sign "Sector 44.app"
rcodesign print-signature-info "Sector 44.app/Contents/MacOS/SECTOR 44" | grep flags:
#   flags: CodeSignatureFlags(ADHOC)
```

This is an ad-hoc signature, not notarization: there is no Apple developer identity on
the build machine, so Gatekeeper still quarantines the download. On the Mac the first
launch therefore needs right-click > **Open**, or once in Terminal

```bash
xattr -dr com.apple.quarantine "/Applications/Sector 44.app"
```

`rcodesign verify` is not usable as a gate here — it prints its own "known to be buggy"
warning and reports CMS errors on ad-hoc signatures. Check `print-signature-info`
instead: a `CodeDirectory` blob with the `ADHOC` flag is the signature this build ships.

## Packaging

```bash
cd ~/sector44-build
zip -r -y -X sector44-macos.zip "Sector 44.app" PLAY.command README.txt
shasum -a 256 sector44-macos.zip
```

`-y` stores symlinks as symlinks rather than following them, so the bundle survives the
round trip intact; `-X` drops Finder metadata. `README.txt` and `PLAY.command` come
from `packaging/macos/` (the script stamps the commit into the README). `PLAY.command`
is the fallback launcher: it opens the same commit in an installed Godot 4.7 editor, for
a machine that will not start the bundle.

## What a Linux build cannot prove

The package is verified by inspection, not by running it as a Mac app. These remain
unproven until someone launches it on macOS:

- **The launch itself**: Gatekeeper and the quarantine flag, LaunchServices registration,
  the first-run `README.txt`/right-click flow, and the `Metal` renderer path. The pck
  booting in the Linux engine proves the *data* is the game; it does not exercise the
  macOS runtime.
- **The arm64 slice at runtime.** `file` proves both slices exist; only an Apple Silicon
  machine proves the arm64 code path and Apple's own codesign verification of it.
- **Anything device-bound**: audio output device selection, gamepad/MFi input, window
  server behaviour at the Mac's Retina scale.
- **Notarization.** Not attempted: it needs an Apple developer certificate and
  `notarytool`.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| `Cannot export for universal or arm64 if ETC2 ASTC texture format is disabled` | The ASTC project setting above is missing from `game/project.godot`. |
| `No export template found at the expected path` / export silently produces nothing | Templates are in the wrong version directory; the folder must be `4.7.2.stable`, not `4.7.2`. |
| `No preset found with name "macOS"` | `game/export_presets.cfg` is missing, or the preset's `name=` is different; pass `PRESET=`. |
| `no Contents/MacOS/Sector 44` | The executable is named after the project's `config/name`, so it is `SECTOR 44`; read `CFBundleExecutable` from the plist instead of assuming. |
| `Can't connect to a Wayland display` / `Unable to create DisplayServer` during capture | `DISPLAY` points at nothing. Start `Xvfb :9` and pass `--display-driver x11`; headless exports do not need a display at all. |
| The app bounces once in the Dock and quits on macOS | Unsigned or stale signature. Re-run `rcodesign sign "Sector 44.app"` after any export. |
| `Sector 44 cannot be opened because the developer cannot be verified` | Quarantine, as designed for an ad-hoc build: right-click > Open, or `xattr -dr com.apple.quarantine`. |
