# CAPY-62 — Release package v2 and the final footage

## Outcome

The macOS bundle is rebuilt from the merged tree and the game is filmed: three per-runner takes at
1280x720 and ten 1920x1080 stills, all rendered from the same commit the bundle was built from.

| | |
| --- | --- |
| Package | `~/.capy/artifacts/captain-andre/handoffs/CAPY-62/sector44-macos.zip` |
| Size | 121,213,444 bytes (115.6 MiB) |
| SHA-256 | `1ee2a46ec6551df85bc975152c9fab54603bdac8e56b19e7e9e7f27956a9ab82` |
| Built from | `c79518e` by `scripts/build_macos_cloud.sh` |
| Footage | `killshot.mp4` 12.8 s · `sentinel.mp4` 13.6 s · `neuromancer.mp4` 14.6 s, 1280x720, 48 kHz stereo |
| Stills | `stills/01…10` — aerial compound under the ringed planet, works interior, firefight, sight picture, thermal, scan pulse, runner select, cyber sight, fence walkway, cold start |

The bundle is a universal Mach-O with both slices, `CFBundleName`/`CFBundleDisplayName` `SECTOR 44`,
bundle id `com.44games.sector44`, ad-hoc signed (`ADHOC | RUNTIME`), the pack carries 2,297 files
including the project's `run/main_scene`, and the packaged `.pck` boots clean under the Linux engine.

Since the previous bundle (`6416702`) the tree moved 103 commits over 896 files: combat and AI,
mission systems, the UI shell, the three runners' rebuilt animation sets on one locomotion standard,
the VFX library rebuilt against the references, the Neuromancer's hacking layer, the vision modes, the
ammo economy, and Killshot's sight picture — the rifle's optic on the sight line with a real reticle,
and the pistol's eye relief.

## PR

None — crew rules: no branches. Lands on `main` through a graft:

- `game/tools/release_footage.gd` + `.tscn` — the capture rig (one take per runner off a fixed clock,
  a posed-still mode on the player's camera, a hand-placed camera for the hero frames).
- `reports/CAPY-62.md` — this report.

## Needs

Nothing blocks the release. Not finished, plainly:

- **The launch is unproven** — Gatekeeper, quarantine and the Metal path are macOS-only, and
  notarization needs an Apple identity this machine does not have.
- **No facility-map still**: a scripted `facility_map` press opened nothing to camera.
- **Thermal and scan pulse are staged**: they come from `tools/vision_capture.tscn` (real geometry,
  real rig) because the same modes driven by a scripted press inside the campaign level stayed off —
  a capture-harness limit, not a game defect.
- **A runtime error on the merged tree**, found while filming: the tendril lash's ground contact calls
  the thermal layer on a node no longer in the tree (`scripts/hacking/tendril_lash.gd:557` →
  `scripts/vision/thermal_view.gd:305`, `Condition "!is_inside_tree()" is true`). It logs per hit and
  does not stop the lash; it wants a guard.
- **The takes run 12.8–14.6 s**, just under the 15–25 s asked for.
- **Takes are shot at 1600x900 and delivered at 1280x720** (Movie Maker fixes its output size from
  `window_width_override` before a tool can resize the window), so the 720p is a lanczos downscale of
  a larger render.
- **No independent suite run**: `run_smoke_tests.sh` was started on the merged tree as a control and
  stopped after 75 minutes still inside its `transitions` step — this box has no GPU and runs the
  suite several times slower than the Mac. The packaged README's sentence claiming a green suite was
  replaced with the one claim the build host can prove (the pack boots out of the bundle), which is
  the `c79518e` rerun behind this hash.

## Cost

About 3.5 h of cloud machine time. Movie Maker on lavapipe holds **~670–800 ms/frame at 1600x900** in
the bay and the level; the takes are 307, 326 and 350 frames; a 1080p still costs ~2 min with the level
build. Two passes were wasted: 186 frames into a missing output directory, and a still batch whose
pose keys never reached the vision layer.

## Lesson

Movie Maker locks its output size before the game's first frame, so `window_set_size` in `_ready`
prints the size you asked for and still writes 1600x900 — `game/override.cfg` is what moves it. And a
missing output directory is silent: Godot's PNG/WAV writer fails per frame and keeps rendering, so
check frame zero on disk before walking away from a long render.
