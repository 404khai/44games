# Sector 44

A third-person extraction game in the *Marathon* graphic-realism idiom, built in **Godot 4.7** (Forward+).

You wake in the back of a drop airship, the HUD framing the interior, and the camera pulls outside as the
ship crosses a fogged island. You freefall, land, and work down through a facility: take an ID off a
Warden to clear a sector, retrieve the charge, and carry it to extraction with whatever medkits and
collectibles you can hold. Pick **Killshot** (pistol and rifle), **Sentinel** (sword) or **Neuromancer**
(cyberdeck, tablet and quickhacks) from the character select.

`DROP 01` survives inside the game as the operation, not the product: the mission is **operation
DROP-01**, and the briefing, pause and results kickers read `OPERATION DROP-01` under the SECTOR 44
shell. The repository and the product are **Sector 44**.

## Requirements

- **Godot 4.7** — `/Applications/Godot.app`, or a `godot` binary on `PATH`.
- **Blender 5.3** — only to rebuild the art sources in `art/blender/`; the exported runtimes are committed.
- **Python 3** — for the audio synthesis scripts in `scripts/audio/`.

## Layout
```
game/                       the Godot project (project.godot)
  assets/<kind>/<name>/     exported runtime assets (.glb, textures, audio, fonts)
  scenes/                   player, levels, mission, ui
  scripts/                  core, player, mission, combat, ui, audio
  environments/ materials/ lighting and graybox presets
  tests/                    smoke, movement, hacking, mission, audio, UI and per-character suites
  tools/                    headless builders and capture tools
art/blender/                Blender sources
art/scripts/                Blender build, texture and export scripts
art/textures/               generated texture atlases and decals
references/                 Khai's art direction references; the reference always wins
docs/                       style guide, animation pipeline, audio, movement and system notes
scripts/                    audio synthesis, lighting reports, cloud toolchain provisioning
renders/                    review renders from each build thread
```

## Running

```sh
open game/project.godot          # or: godot --path game
```

The main scene is the **boot screen**: it hands a fresh profile to the first-run setup (resolution and
the six audio buses) and a set-up profile to the main menu. **PLAY** opens the briefing for operation
DROP-01 with the runner chosen in **CHARACTER SELECT**.

## Checks

```sh
game/tests/run_smoke_tests.sh
```

The harness imports the project, opens it headless in the editor, then runs the UI, settings-restart,
smoke, movement (parkour), hacking, level, structures, lighting, mission, flow, audio, Killshot and
tendril suites, and fails on any Godot `ERROR`/`WARNING` line as well as on a failed check. Logs land
in `$TMPDIR/drop-smoke`.

## The shell

Every screen around the mission shares one language: the palette, type and chamfer geometry of
[docs/style-guide.md](docs/style-guide.md) §6, built from `game/scripts/ui/drop_ui.gd`.
[docs/ui-shell.md](docs/ui-shell.md) has the screen table, the navigation map and the settings
checklist.

## Docs

- [docs/style-guide.md](docs/style-guide.md) — the art direction contract every asset follows.
- [docs/godot-project.md](docs/godot-project.md) — project layout, runtime wiring and test harness.
- [docs/animation-pipeline.md](docs/animation-pipeline.md) — rig, reference and retarget contract.
- [docs/audio-guide.md](docs/audio-guide.md), [docs/audio-levels.md](docs/audio-levels.md) — event catalogue and mix targets.
- [docs/movement-tuning.md](docs/movement-tuning.md), [docs/combat-animation.md](docs/combat-animation.md) — gameplay feel.
- [docs/vegetation-interaction.md](docs/vegetation-interaction.md) — grass that bends around movers, footsteps through cover, and stealth in tall grass.
- [docs/neuromancer.md](docs/neuromancer.md), [docs/hacking-contracts.md](docs/hacking-contracts.md) — the third runner and her systems.

## Cloud toolchain

`scripts/setup-cloud-toolchain.sh` provisions an Ubuntu 24.04 x86_64 machine with Godot, Blender, `graft`
and Python so the suite runs headless off-device.
