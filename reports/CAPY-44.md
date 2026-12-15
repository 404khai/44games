# CAPY-44 — Ammunition economy and Killshot's butt-stroke

## Outcome

The gunner can feed his guns again, and a dry one can still fight. Release-QA defect **N1** (CAPY-42)
is closed: magazines are placed through the facility on the medkit pickup system, WARDENs shed a
compatible magazine when gunfire kills them, the rifle butt / pistol whip is wired to the melee clips
Killshot's animation set already carries, and the F3 panel shows the whole economy live.

| | |
|---|---|
| Thread | CAPY-44 |
| Landed on | `main` — `e349b04` (graft `ammo-economy`, base `14b2a70`), merged with `b2600fd` at `90ac3fa` and pushed |
| New suite | `game/tests/ammo_economy_test.tscn` (34 checks), wired into `run_smoke_tests.sh` |
| Suites | `run_smoke_tests.sh` **ALL GREEN**, exit 0 — ammo 33, shipping 104, mission 80, flow 129, killshot 262, audio 1117, vegetation 68, plus every other step at 0 failures, run again on the merged tree |
| Assets | `game/assets/props/rifle_mag/rifle_mag.glb`, `game/assets/props/pistol_mag/pistol_mag.glb` (+ `.blend` sources and `art/scripts/props/build_magazines.py`) |
| Proof | `renders/CAPY-44/` (prop turnarounds, the economy stages, a recorded loop) |

### What shipped

1. **Magazine pickups.** A `MagazinePickup` (a `PickupItem` of the new `Kind.MAGAZINE`) places eight
   magazines through the level from `resources/mission/ammo_plan.tres` — insertion apron, service
   gate, SEC-02 atrium, SEC-02 corridor, industrial hall, U1 service deck, the bomb chamber and the
   extraction pad. A level thread moves one by editing the plan's anchor and offset; the campaign
   builds them in `CampaignLevel._build_ammo_pickups()` and never hard-codes a position. The pickup
   carries a modelled magazine (QDC 30-round curved box, BLANK SLATE 12-round box), an orange
   ordnance glint and the `TAKE // QDC MAG 30 - 30 RDS` prompt, and the reserve readout moves the
   frame it lands.
2. **A reserve that is a resource.** The pouch is capped at **120 rifle / 60 pistol** rounds
   (`WeaponInventory.add_reserve` clamps to the weapon's `reserve_max`); a full pouch refuses the
   pickup and leaves it in the world, a partially filled one takes only the room left.
3. **Enemy drops.** A WARDEN killed **by gunfire** drops a magazine of the player's calibre at a
   per-archetype rate (scout 30 rounds @30%, gunner 40 @20%, marksman 12 @25%, officer 30 @50%),
   grounded by a floor raycast, tagged `NN RDS` for three seconds, and gone after 45 s. Blade,
   butt-stroke, takedown and blast kills drop nothing.
4. **Butt-stroke.** `GunMelee` runs a short cone strike on the existing `melee` action: 27 damage /
   34 stagger / 1.85 m / 55° with the rifle, 19 / 24 / 1.6 m / 65° with the pistol, resolving on the
   animation hit frame with the sword's 45 ms hitstop and recoil. It plays Killshot's own
   `KS_Rifle_Melee` / `KS_Pistol_Melee` clips, costs no round, and works with an empty magazine.
5. **Readout.** F3 has an `AMMO ECONOMY` block: loaded + pouch / cap per calibre, live drops and
   placed magazines, and the drop table read from the archetype resources.

### The numbers, and why

| | Rifle | Pistol |
|---|---|---|
| Magazine | 30 | 12 |
| Reserve at drop | 60 | 24 |
| Reserve cap | 120 (4 mags) | 60 (5 mags) |
| Placed in the level | 5 × 30 = 150 | 3 × 12 = 36 |

`docs/ammo-economy.md` carries the derivation. The load-bearing claim: a torso round is 17, the
mission's WARDENs hold ≈4,465 health-and-plate points (15 scouts counting the 7 pressure units, 5
gunners, 4 marksmen, the officer), so a competent run needs **≈350 rifle rounds at a 75% hit rate**.
Placed magazines plus the starting pouch are 240 — deliberately short, so the run must collect
drops (expected ≈190) to finish at ≈430. Drops are frequent enough to reward the walk-over and thin
enough that a runner who ignores them runs dry in the extraction wave. The butt-stroke is worth less
than a burst (27 in 0.83 s against a burst's 51 in 0.3 s), so it buys a stagger and a way out, never
a damage rotation.

### Decisions I took (Khai's brief left them open)

- **Rifle and pistol calibres, not WARDEN calibres.** Every drop is one the runner can use; the
  archetype's own `warden` ammo never enters the pouch.
- **Drop by weapon class, not by archetype id.** Scout and officer (rifle) drop rifle magazines,
  gunner drops the 40-round heavy variant, marksman drops sidearm ammunition.
- **No drop on melee.** Otherwise the butt-stroke would be a farming loop.
- **A pickup is consumed even when it only partly fits.** It reports the rounds it actually added
  (`MAGAZINE STOWED // QDC RIFLE +10  120/120`) rather than leaving a remainder in the world.
- **The pouch is part of a checkpoint.** `ammo_state()` rides in the checkpoint dictionary, so a
  continue puts the runner back with the ammunition they had, like the belt.
- **`CombatAnimation.visual_clips`** — the player's Killshot model plays Sentinel's animation library
  on its tree (an earlier export overwrote `killshot_animation_library.tres`), so the butt-stroke
  clip is played on the model's own `AnimationPlayer` while the tree is held and handed back. This is
  documented in `docs/combat-animation.md`; the underlying library/state-machine mismatch is a
  separate pre-existing problem and is listed under gaps.

## PR

No pull request (crew rule: land on `main` through Graft). Commits:

- Graft `ammo-economy` integrated into `main` — the economy, the butt-stroke, the suite, the docs and
  the two prop assets.
- A follow-up docs commit with this report.

Files: 21 modified, 24 added (2 `.blend`, 2 `.glb` + `.import`, 6 scripts, 2 scenes, 1 resource,
1 doc, 1 test scene + suite, 1 Blender build script).

## Needs

Nothing blocking. Two things for the record:

- The proof renders in `renders/CAPY-44/` were captured with the Compatibility renderer
  (software Vulkan renders Forward+ at ≈15 s/frame on this machine, so a full-length loop in
  Forward+ was not affordable). The mechanics are unaffected; the stills are for reading the
  economy, not the lighting.
- The Opus re-review of the fixes is noted below; no open high-severity finding.

## Cost

About 3 h of one cloud machine, one Graft, and one independent Opus review. No GPU: Godot and
Blender both ran on lavapipe/CPU.

## Lesson

- A release sweep can write a test that only passes because of the bug next to it: the shipping
  suite's live-shot check had been leaning on weapon swaps minting a full magazine. Fixing the
  economy turned it red and the honest fix was to load the gun in the test and say why.
- The interesting defects were in the seams: an interrupted one-shot that left the AnimationTree
  disabled for the rest of the run, and a checkpoint that restored the belt but not the pouch.
- "Data-driven" is only real when the numbers behind it are recomputed from the combat tables; my
  first pass at the balance prose was off by a whole magazine and by the seven pressure units.

## Remaining gaps

- **The melee ignores `MissionDirector.blocks_weapon_use()`.** Carrying the charge does not stop a
  butt-stroke; the fire path does not check it either, so gating only melee would be inconsistent.
  Worth one decision for both paths at once.
- **Killshot's player model animates off Sentinel's library.** `scenes/characters/killshot.tscn`
  binds `killshot_animation_library.tres`, which currently holds Sentinel's 100 clips; the 82 `KS_*`
  clips exist only inside `killshot.glb`'s own `AnimationPlayer`. The butt-stroke works because it
  plays from that player, but locomotion and stance clips on the player are Sentinel's. That is an
  animation-export regression outside this brief and needs its own thread.
- **Drops do not respect the pouch cap when they spawn** (only when collected) and can still be
  unreachable on a ledge; the floor raycast fixes the common case.
- **No test drives the real `melee` input through an interrupted strike**; the fix is covered by
  reading, not by a suite check.

## Graft feedback

What I loved: `graft new` / `graft path` / `graft integrate` is a clean mental model, and `graft
status` telling me the delta without a branch dance is exactly right for a crew that must not leave
branches behind.

Pain points, with the commands:

- On this cloud machine the Root was not registered, so every command failed until
  `graft init` — worth detecting in `scripts/setup-cloud-toolchain.sh` (`graft root >/dev/null || graft init`).
- `graft integrate ammo-economy` refuses to land while Root has `main` checked out: `main is checked
  out in Root, so its working tree would fall behind; land elsewhere with --onto, or pass
  --update-checkout`. The error names the flag but reads as a refusal; `--update-checkout` is the
  normal path for a crew that never keeps a separate landing tree.
- `graft new ammo-economy` printed `warning: copied 1652 files instead of reflinking them: ext4 does
  not support reflinks (Operation not supported (os error: 95))` and copied the whole tree (~1 GB).
  On ext4 that is the normal path, so it reads as an error when it is not.
- The graft lives at `~/.local/share/graft/roots/<hash>/mounts/<name>`, which is not inside the
  machine's workspace root, so an agent whose editing tools are rooted at `/workspace` cannot write
  into its own graft. I had to build in the Root checkout and copy the delta into the graft before
  `graft integrate`. A `graft path --relative` or a documented "work in the graft" mount point under
  the workspace would remove that whole class of mistake.
- I would like `graft integrate --dry-run` (or `graft radar --json`) to see the merge and test plan
  before it runs, and `graft new --model` to say up front which paths it will copy.
