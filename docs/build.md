# Building the macOS playtest app

`scripts/build_macos.sh` produces `~/Documents/sector44/Sector 44.app` in one command. The .app is a
frozen copy: the project, its assets and the engine runtime live inside the bundle, so it opens by
double-click and does not need Godot installed. To play the live code instead, use `PLAY.command`
(see [PLAY.md](../PLAY.md)).

```sh
scripts/build_macos.sh
open "$HOME/Documents/sector44/Sector 44.app"
```

Overrides: `OUT_DIR=<dir>`, `GODOT=<editor binary>`, `PRESET=<preset name>`.

## What the script does

1. **Version gate.** Reads `Godot --version` and refuses unless it is `4.7.2.stable`, the version the
   installed export templates are built for. A mismatched template fails silently at export time, so
   the script stops before starting. It also stops if the macOS template is missing.
2. **Warm the import cache.** `--headless --editor --quit` on `game/`, so a fresh checkout exports the
   same way a working one does.
3. **Export.** `--headless --path game --export-release macOS "<out>/Sector 44.app"`, using the
   committed preset in `game/export_presets.cfg`.
4. **Name the bundle.** The project is `DROP` in `project.godot`, so the script sets `CFBundleName`,
   `CFBundleDisplayName` and `CFBundleIdentifier` (`com.404khai.sector44`) in `Contents/Info.plist`.
5. **Ad-hoc sign.** `codesign --force --deep --sign -`, then `codesign --verify --deep --strict`, and it
   clears any quarantine attribute so the app launches locally without a Gatekeeper prompt.
6. Prints the app path, version, architecture, size and the `open` command.

## The export preset (`game/export_presets.cfg`)

| Setting | Value | Why |
|---|---|---|
| `name` / `platform` | `macOS` / `macOS` | the preset `--export-release` targets by name |
| `export_filter` | `all_resources` | every scene, script, shader, audio bank and .glb the runtime opens |
| `export_path` | `build/Sector 44.app` | the editor default; the script overrides it with an absolute path |
| `export/distribution_type` | `Testing` | a playtest build: no App Store wrapper, no notarization |
| `binary_format/architecture` | `universal` | arm64 native on the M3, x86_64 still runs under Rosetta |
| `debug/export_console_wrapper` | off | a release build: no console window, no debug stub |
| `application/icon` | `res://icon.svg` | the project icon, converted to `.icns` during export |
| `application/bundle_identifier` | `com.404khai.sector44` | unique id for the local bundle |
| `application/short_version` / `version` | `0.1.0` / `0.1.0` | shown in Finder's Get Info |
| `application/min_macos_version_arm64` | `11.0` | M-series floor |
| `codesign/codesign` | `Built-in (ad-hoc only)` | no Developer ID here; ad-hoc keeps the bundle intact |
| `codesign/identity_type` | `Ad-Hoc` | matches the line above |
| `notarization/notarization` | disabled | nothing ships outside this Mac |
| app sandbox | disabled | the game only reads its own user data; sandboxing buys nothing here |

Audio and rendering are not export settings: the mix bus layout
(`game/audio/default_bus_layout.tres`), the renderer (`forward_plus`) and the shipped PERFORMANCE
defaults (0.85 scale, 2x MSAA, 2048 shadow maps, `docs/style-guide.md` section 3.1) all come from
`project.godot` and are carried into the export unchanged. Settings -> Graphics switches PRESET to
NATIVE at runtime for the sharper version.

## Export templates (once per machine)

The editor needs templates for exactly `4.7.2`. Download `Godot_v4.7.2-stable_export_templates.tpz` from
the Godot releases page (Editor -> Manage Export Templates -> Download and Install does the same
thing), then install it with the version folder name intact:

```sh
mkdir -p "$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
unzip -o Godot_v4.7.2-stable_export_templates.tpz "templates/*" -d /tmp/tpl
cp /tmp/tpl/templates/* "$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable/"
```

Only `macos.zip` (124 MB) is needed here, and it is one entry inside the 1.28 GB archive, so on a
flaky link that entry can be carried over on its own. A build that stops with "no macOS export
template at ..." means this step has not been done on this machine yet.

## Checking the export

```sh
codesign --verify --deep --strict "$HOME/Documents/sector44/Sector 44.app"
lipo -archs "$HOME/Documents/sector44/Sector 44.app/Contents/MacOS/Sector 44"
```

`codesign` printing nothing means it verified; `lipo` printing `x86_64 arm64` means the universal
binary is in place. Then `open` the app and watch for the menu.

## Why an export can fail where the editor does not

Resources that only resolve through `res://` while the project sits in its working directory, scripts
a tool scene reaches by path, shaders compiled lazily on first sight, and anything read from a
`.godot/` import cache rather than from the asset itself. Everything the export loads must be
reachable from the scenes the game actually opens. `game/tests/run_smoke_tests.sh` proves the
project; this build proves the bundle.
