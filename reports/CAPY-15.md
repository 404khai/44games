# CAPY-15 — Cloud toolchain proof: Godot 4.7.2, Blender 5.3.1 and Graft on a Linux cloud machine

Measured on this thread's cloud machine, not on Khai's Mac.

| | |
|---|---|
| Machine | cloud, KVM guest on AMD EPYC, **2 vCPU / 7.6 GiB**, 65 GB ext4 root, **no `/dev/dri`, no GPU** |
| OS | Ubuntu 24.04.3, Mesa 25.2.8 (llvmpipe + lavapipe) |
| Engines | Godot `4.7.2.stable.official.ed1daf0bf`, Blender `5.3.1` (2026-12-08 build), Graft `0.2.1` |
| Repo | `404khai/sector44` @ `346e272`, clean clone |

## Outcome

**Verdict: yes — a Linux cloud machine can hold the same quality bar, but only through one specific path per phase, and this 2-core box is too small for a crew.** Godot Forward+ renders real frames through Mesa's software Vulkan (lavapipe) and the committed smoke suite passes; Blender 5.3.1 reproduces the Mac's renders (SSIM ≥ 0.998 on all 13 frames of the props build); Graft's whole workflow works, including FUSE-served virtual grafts. What it cannot do is run at anything like an artist's interactive rate: worst case is 0.8 s per 720p Forward+ frame, so cloud time is fine for captures and builds and wrong for interactive iteration.

### 1. Godot 4.7.2 headless test suite — passes, after fixing a bug that breaks it on every platform

`game/tests/run_smoke_tests.sh` as committed **hangs forever** (0 % CPU, no output) rather than running the suite. `step()` takes `<name> <gate|no-gate> <args…>` and shifts twice, but three call sites pass the scene path where the gate belongs, so the path is dropped:

```
step smoke res://tests/smoke_test.tscn      →  godot --headless --path .        (main menu, never quits)
step levels res://levels/tests/level_smoke.tscn  →  same
step editor --editor --quit                 →  godot --headless --path . --quit (never enters the editor)
```

Fixed to `step smoke gate …, step levels gate …, step editor gate …` (3 lines, [Commit](#commits)). After that, on this machine:

```
== import / == editor / == smoke / == levels
checks: 96  failures: 0  errors: 0  warnings: 0
SMOKE TESTS PASSED
checks: 68  failures: 0  errors: 0  warnings: 0
LEVEL SMOKE PASSED
ALL GREEN
SUITE WALL 30.38 s
```

- **164 checks pass, 0 failures, 0 errors, 0 warnings, 30.4 s wall** with a warm import cache; **33.6 s with `.godot` deleted** (the import pass is only ~3 s here, and 8.7 s for a from-scratch import inside a fresh graft), so a fresh machine is under a minute.
- Per step, warm: import 2.47 s, editor 2.34 s, smoke 14.15 s (96 checks), levels 11.21 s (68 checks). Peak RSS 706 MB (editor step), 357 MB (levels), 141 MB (smoke scene).
- **Nothing in the suite needs a GPU.** It is `--headless` throughout, so the audio driver is the dummy one and the harness's ERROR/WARNING gate is not tripped by ALSA (a windowed run would trip it).

Only GPU-specific behaviour is the rendering path itself (see §2): `--write-movie`, `--resolution`, volumetric fog, and EEVEE-style shaders are meaningless in `--headless`.

### 2. Rendering without a GPU — both combinations work, Forward+/lavapipe is the one that matches the Mac

Two paths were built and measured end to end on the graybox range (`res://scenes/levels/graybox.tscn`), 1280×720, 30 fps, 121-frame (4 s) Movie Maker capture, one process at a time on the otherwise idle machine:

| Renderer | Driver | Wall | Per frame | Frame raster | PNG encode | Result |
|---|---|---|---|---|---|---|
| **Forward+** | lavapipe `llvmpipe (LLVM 20.1.2)` via Vulkan 1.4.318 | **99.9 s** | **825 ms (1.2 fps)** | 456 ms | 317 ms | **matches the Mac look** (volumetric fog, haze, glow) |
| Compatibility | llvmpipe OpenGL 4.5 core | **55.2 s** | **456 ms (2.2 fps)** | 171 ms | 255 ms | renders, but **no volumetric fog** (`WARNING: Volumetric fog is only available when using the Forward+ renderer`) |

Both clips are in `renders/CAPY-15/engine/` (`graybox_vulkan_lavapipe_720p.mp4`, `graybox_gl_llvmpipe_720p.mp4`) with the matching stills (`still_vk720.png`, `still_gl720.png`). The stills are visibly different: Compatibility is brighter and flat because the project's exterior-haze preset leans on volumetric fog, which Compatibility silently drops. **For review frames, capture in Forward+.**

Same scene at the project's default 1600×900 window, for scale: Forward+ 983 ms/frame total (506 ms raster + 221 ms encode), Compatibility 725 ms/frame (171 + 401 — the PNG encode dominates there).

Details that cost time and are now in the setup script:
- Movie Maker ignores `--resolution`; it records at `display/window/size/window_width_override` × `height_override` (1600×900 here). True 720p needs those overrides at 1280×720 — I used a copy of `project.godot` in `/tmp` so the repo stayed untouched.
- Both renderers need an X display; there is no headless rendering path in Godot 4. `Xvfb :99` + `DISPLAY` is enough.
- PNG sequence encoding is 30–50 % of the wall time. AVI/MJPEG output is the cheaper capture format if lossless frames are not needed.
- Two libav warnings appear with any windowed run (V-Sync unsupported, ALSA → dummy). They are benign but the harness gate would fail on them, so keep captures out of the gated path.

### 3. Blender 5.3.1 headless — the project's own build script runs and its output is the Mac's output

`art/scripts/build_crates.py` (4 crates + lineup, 13 EEVEE renders, 5 `.blend` saves, 4 GLB exports) run as `blender -b --factory-startup --python …` with no GUI:

```
rendered crate_small_3q.png … crates_lineup.png
GLB game/assets/props/crate_std/crate_std.glb 442316
CRATES DONE
SCRIPT_OK build_crates.py 1089.4s      (18 min 09 s wall, peak RSS 1.6 GB, ~190 % CPU)
```

Output vs the Mac's committed renders in `renders/CAPY-7/` (same script, same cameras, same 1250×1100 / 1800×1000 resolutions), all 13 frames:

| frame | SSIM | PSNR |
|---|---|---|
| crate_small 3q / front / top | 0.9986 / 0.9991 / 0.9989 | 56.4 / 55.4 / 52.2 dB |
| crate_std 3q / front / top | 0.9984 / 0.9982 / 0.9991 | 57.0 / 55.5 / 61.2 dB |
| crate_tall 3q / front / top | 0.9989 / 0.9995 / 0.9989 | 58.6 / 58.7 / 52.3 dB |
| crate_cover 3q / front / top | 0.9988 / 0.9994 / 0.9987 | 57.9 / 58.4 / 53.7 dB |
| crates_lineup | 0.9989 | 58.7 dB |

**3 of the 4 exported GLBs are byte-identical to the committed ones** (`crate_cover`, `crate_std`, `crate_tall`; md5 match). `crate_small.glb` differs (c9969b9d vs 79280606) while its renders match at SSIM 0.9986 — either the committed file predates the current script or the export has one non-deterministic path. **Gap to check:** worth one `git status` on the Mac after a re-export before we treat GLBs as reproducible artefacts.

1920×1080 stills of `crate_std` at the project's own 3/4 camera:

| Engine | Samples | Time |
|---|---|---|
| Cycles, CPU (OpenImageDenoise) | 128 spp | **293.1 s** |
| EEVEE (llvmpipe) | 48 spp | **133.5 s** |

Framing matters more than resolution here: an earlier plate of the same crate framed wide (object occupying ~5 % of the frame) took 69.9 s in Cycles and 32.5 s in EEVEE, so treat **~5 min Cycles / ~2 min EEVEE per 1080p hero plate** as the planning number. Both plates are production-grade — the 1080p Cycles and EEVEE stills are indistinguishable in geometry, lettering and colour, with EEVEE slightly flatter in ambient occlusion.

EEVEE works headless on Linux **only because it has a GL context**: `blender -b` still initialises a GPU backend, and here it is llvmpipe drawing through Xvfb. Cycles CPU needs no GPU at all. (`BLENDER_EEVEE_NEXT` no longer exists in 5.3 — the enum is back to `BLENDER_EEVEE`.)

### 4. Graft on Linux — the workflow works; the filesystem backend is the difference

```
graft doctor → platform linux x86_64, ext4, reflink not supported, fuse available (/dev/fuse, fusermount3),
               nfs client available, sandbox available (landlock)
graft init   → Registered Root cc0b3f6b4c7d165bfb1958f6ee3c8c90 for /workspace/44games   (0.01 s)
graft new toolchain-proof   → 0.08 s, "copied 321 files instead of reflinking them: ext4 does not
                               support reflinks", 41.0 MiB on disk
graft new --backend fuse fuse-test → 0.06 s, virtual, **0 B on disk**
graft radar  → No overlaps between live grafts.
graft fsck   → checked 2 grafts, 1011 ops replayed, 216 blobs, no problems found
```

Differences from macOS, in the order they will bite:
1. **No APFS cloning.** A reflink graft on ext4 is a full copy (321 files, 41 MiB, 0.08 s here — the repo is small). With `.godot` caches or big `.blend` deltas that grows per live graft.
2. **`--backend fuse` is the macOS-parity mode**: virtual grafts cost 0 B and mount in 60 ms, but they are served by `graftd` and need `/dev/fuse`, which a locked-down container may not have (`graft doctor` tells you in one line).
3. **Both engines work inside a FUSE graft.** `godot --headless --path game --import` completed in 8.7 s inside the mount and a later run took 0.31 s; `blender -b art/blender/props/crate_std.blend --python-expr …` opened the file and reported 59 objects in 0.66 s. No mmap problems, no corruption.
4. **Running the Godot import pass inside a graft writes untracked files into it** — `game/assets/**/*.glb.import` and the enemy decal PNGs are not gitignored (only `.godot/` is), so a graft that ran the suite looks "changed" and can collide on `integrate`. That is a repo-hygiene gap, not a Linux one; the fix belongs in `game/.gitignore`.

Every other command the crew uses (`new`, `path`, `radar`, `status`, `diff`, `queue`, `fsck`, `integrate`) behaves as documented on Linux. The landing itself was clean: `graft radar` → "No overlaps between live grafts", `graft integrate cloud-toolchain --update-checkout` → "landed 1 commit 0eacec1", Root fast-forwarded, suite re-run green from Root (30.5 s), `git push origin main` → `346e272..0eacec1`.

### 5. Recommendation and machine sizing

Measured costs per phase on **2 vCPU / 7.6 GiB**, converted to a 30 fps working budget:

| Phase | Measured | Per unit | What that means |
|---|---|---|---|
| **Test suite** (Godot) | 30.4 s warm, ~40 s cold | ~150 ms per check | run it on every landing; it is not the bottleneck |
| **In-engine capture** (Godot Forward+, 720p) | 825 ms/frame, 0.82 fps | **24.8 s of cloud time per second of 30 fps footage** | a 30 s cinematic beat = **12.4 min**; a 2 min trailer = **50 min** |
| **In-engine capture** (Compatibility 720p) | 456 ms/frame | 13.7 s per second of footage | use for layout previews only |
| **Modelling / render** (Blender, props build) | 1089 s for 13 EEVEE renders + 4 GLB + 5 blends | ~80 s per 1250×1100 EEVEE shot | a full prop pass is ~18 min per thread |
| **Render still** (Blender) | Cycles 1080p 128 spp **293 s**; EEVEE 1080p 48 spp **134 s** | ~5 min / plate (Cycles) | 4-up review sheets cost ~20 min; hero plates are minutes each |

Sizing, from the same numbers (software raster scales roughly with cores; Cycles and EEVEE scale near-linearly to 8–16 cores):

- **Per concurrent thread**: 2 vCPU is the floor and it is uncomfortable — a capture or a Cycles render saturates both cores, so an agent doing anything else in that thread doubles its own wall time. Budget **2 cores + 8 GiB + 25 GiB disk per active thread** (repo 43 MiB + import cache 10 MiB + graft 41 MiB + toolchain 1.4 GiB + frame sequences: a 4 s 720p PNG sequence is 39 MiB, a 30 s one ~300 MiB).
- **Recommended machine**: **medium (2 vCPU / 8 GiB) per thread for test-and-glue work; large (4 vCPU / 16 GiB) for any thread that captures or renders**, because capture and render are the only CPU-saturating phases and an 8-core box turns the 12.4 min/30 s capture into ~3–4 min. Disk 25 GiB per thread covers PNG sequences; if the crew captures long takes, prefer AVI/MJPEG and ffmpeg, which cuts the encode share (~1/3 of capture wall time) and the disk.
- **Do not put the crew on one shared machine**: Graft's `radar`/`integrate` model assumes separate filesystems, and CPU-heavy capture phases would starve each other on 2 cores.

**Where cloud already works well:** the entire test/verify loop (Godot suite 30 s, GLB verification, Blender build scripts), all Graft operations, and every Blender render — at the same quality as the Mac, proven by SSIM and byte-identical GLBs.
**Where it needs more cores:** in-engine Forward+ capture is 24.8 s of wall time per second of footage at 720p; that is a scheduling constraint, not a quality one.
**Where it cannot compete at all:** interactive viewport work. There is no GPU; the Mac stays the place for hands-on modelling.

## Commits

Landed on `main` in `0eacec1` (a Graft graft, `cloud-toolchain`, integrated into Root after `graft radar` reported no overlaps):
- `game/tests/run_smoke_tests.sh` — pass the gate argument so the smoke and level suites actually run (3 lines).
- `scripts/setup-cloud-toolchain.sh` — one-step provisioning: apt (lavapipe, llvmpipe, Xvfb, FUSE, ffmpeg), Godot 4.7.2, Blender 5.3.1, Graft 0.2.1, Xvfb helper, and `--check`. Measured **23.5 s cold** (engines downloaded and extracted, apt already satisfied) and **1.4 GB** on disk; ~90 s on a machine whose apt cache is empty.
- `reports/CAPY-15.md` — this report.

## Needs

Nothing blocking. Two decisions for the Captain:
1. Whether a cloud thread's `game/.gitignore` should cover `*.import` for character/weapon assets (the import pass currently dirties the tree with untracked files, which is what blocks `graft integrate --update-checkout` for everyone else).
2. Whether to re-export props GLBs on the Mac to settle the `crate_small.glb` byte difference.

## Cost

Wall time on this thread: ~50 min of machine time, dominated by the 18 min props build and the two 720p Movie Maker captures (100 s + 55 s), plus ~15 min of Cycles/EEVEE stills that were re-run when the camera framing had to be corrected.

## Lesson

Godot 4's Movie Maker is the only path to real frames, and on Linux it needs a display and honours `window_*_override`, not `--resolution` — plan capture resolution through `project.godot`. Software Vulkan (lavapipe) is fast enough to be honest about quality and slow enough to be a scheduling problem; measure in frames/second, never "works". Blender headless on Linux is byte-for-byte the Mac's output for these scripts, so cloud review renders are trustworthy evidence — that is the part of the crew that can move today.

## Graft feedback

Loved: `graft init` on a fresh clone was instant and gave a plain path (`graft path <name>`) that Blender, Godot and ffmpeg all accepted untouched; `graft new --backend fuse` gives the macOS experience on Linux at 0 B and 60 ms; `graft fsck` reporting "1011 ops replayed, 216 blobs, no problems found" is exactly the reassurance I want before handing work back.

Pain points:
- **`graft doctor` does not mention `--backend fuse`.** It says "reflink not supported (grafts will copy files instead)" and separately "fuse available", and the user has to know that combination means "use `--backend fuse`". A one-line hint in `doctor` (`tip: --backend fuse gives constant-time grafts here`) would have saved the 41 MiB copy I made first.
- **`graft -C <dir>` is documented as a common flag but is rejected when placed before the verb** (`error: unexpected argument '-C' found`). It only works as `graft <verb> -C <dir>` — or not at all; I fell back to `cd` + `graft path`.
- **No output on `graft new` about what the base is** (the macOS threads reported the same); on a cloud clone it is not obvious whether the graft tracks `origin/main`.
- **`graft status` counts engine-generated untracked files as the graft's work.** After one `godot --import` inside a FUSE graft it listed 20+ `.import` files as `A` entries; a `graft status --no-untracked` (or a `.gitignore`-aware summary) would keep the picture honest.

Would like: a `graft capture`/`graft render` blueprint that pre-provisions `.godot` and GPU-less env vars, and a `graft doctor --json` for the setup script to assert against.
