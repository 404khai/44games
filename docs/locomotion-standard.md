# The locomotion standard

Every character in Sector 44 walks, jogs, runs, sprints and crouches from one shared description of
what a step is: `art/scripts/locomotion_standard.py`. The four catalogues
(`sentinel_anim_catalogue.py`, `neuromancer_anim_catalogue.py`, `warden_anim_catalogue.py`,
`killshot/ks_anim_build.py`) turn its output into their own body state; none of them invents its own
gait any more.

That matters because the old arrangement was four copies of the same three-line walk. Each was
internally consistent, so nothing obviously skated on flat ground, but the poses were not poses: the
same `cos(4*pi*t)` pelvis bob in every gait, a foot on a linear ramp with no heel or toe, and a
shoulder swing that happened to run opposite the hips. This pass replaced it with the mechanics
animators actually use, measured against research saved in
[animation-references/](animation-references/locomotion-breakdown.md).

## What a cycle is made of

| Part | What the standard does | Where the number comes from |
|---|---|---|
| **Contact and roll** | The foot is driven from its ground contact corner, not from its ankle. Heel at a walk and a jog, ball at a run and a sprint, ball-first for the Neuromancer. The corner is pinned to one point on the ground for its phase and the ankle rolls over it. | The four walk poses (contact, down, passing, up) and the foot-roll table in the breakdown; ankle 0-5° plantarflexed at contact, 10° dorsiflexed at heel-off, 15-20° plantarflexed at toe-off |
| **Sole depth** | The roll, the pinning and the ankle heights are solved for the boot the character actually stands on: `GaitSpec(sole_depth=...)` takes the rig's own stack under the ankle - 0.192 m on Killshot, 0.223 / 0.239 / 0.235 / 0.244 m on the four WARDENs, 0.230 m on the three who share the standard body. | Measured off each rest skeleton; with the shared constant a short boot is planted correctly only flat and skates by `(0.23 - depth) * sin(pitch)` through every roll |
| **Stride and cadence** | The step is the longest the leg can actually plant at the contact instant, given the pelvis height, the socket offset and the boot's own lateral gap; the frame count is then derived from the published speed. Nothing is picked by eye. | [movement-tuning.md](movement-tuning.md) for the speeds; the reach is measured off each rig's rest skeleton |
| **Duty factor** | Stance share of the cycle: 0.60 walk, 0.45 jog, 0.35 run, 0.26 sprint, 0.66 crouch. Measured off the exported Sentinel clips (what the validator reports, including the roll at either end of the stance) that is 466 / 300 / 266 / 200 / 366 ms of ground contact. | Research table; elite sprint ground contact is 80-110 ms and ours measures 200 ms because the sprint is authored at 7.4 m/s with a 16-frame cycle - a 20% longer stance than the band, left as a known gap rather than shortening the cadence past what the leg can plant |
| **Pelvis path** | Lowest at double support and highest over the stance leg in a walk, **inverted** in a run (lowest at mid-stance, highest in the float). Lateral shift over the stance foot, 5-11° list, 7-11° rotation with the forward leg. | The walk/run bob phase flip and the pelvic determinants |
| **Thorax** | The shoulder girdle counter-rotates 7-11° against the pelvis, with two frames of lag, and the head cancels the sum so the sight line holds down the line of travel. | Counter-rotation section of the breakdown |
| **Arms and weapons** | A free arm swings against its leg with the elbow closing as speed rises. A two-handed weapon kills that swing and replaces it with a *pump* that lags the chest - which is what reads as mass in a carry. | Weapon-carry section, anchored on Infinity Ward's note that a carried gun "travels behind" the body |

## Where the numbers come from now

Every one of those quantities is read from the shipped resources at build time, so a catalogue
cannot hold an opinion of its own about them:

| Number | Read from | Why it matters |
|---|---|---|
| **Play speed per gait** | `walk_speed` / `run_speed` / `sprint_speed` / `crouch_speed` on the character or archetype `.tres`, multiplied by that gait's own blend point in `*_animation_tree.tres` | The graph's speed parameter is the body's speed *over its cap*, so a blend point at 0.525 is only 2.1 m/s once it is multiplied by 4.0. The WARDEN profiles carried their own jog and run numbers and had drifted from the archetypes: id_officer was authored at 4.6 m/s and played at 4.0, which is 82-95 mm of skate on every backpedal step |
| **Leg, hip socket, boot, foot spacing** | The exported rig's rest skeleton (`rig_of` in the validator, `rig_spec` in the catalogues) | `leg` is thigh + shin, `hip` the hip joint the IK actually hangs the leg from (0.960 on the runners, 1.031 on Killshot, whose Hips bone sits 107 mm above his sockets), `ankle` the boot's own stack, `hip_x` and `side_x` the socket's and the boot's lateral offsets |
| **Boot yaw** | The character's own stance | `GaitSpec(yaw=...)`. The stance is pinned over one sole corner, and that pinning is only on the line of travel if the boot is rolled about the axis it actually stands on: solved at a shared 4 deg and placed at 13, the corner swings across the floor as the ankle pitches - 15-35 mm a step on a boot that never moved |
| **Sole depth** | The rig's own ankle height, passed as `sole_depth` | A boot 0.192 m deep planted with the shared 0.23 m stack floats flat and skates `(0.23 - 0.192) * sin(pitch)` through every roll |
| **Cycle length** | Derived from the speed, the duty and the reach budget, then rounded **down to an even frame count** | The two feet are half a cycle apart, so an odd cycle gives one boot a frame more ground contact than the other. The gunner's crouch strafe measured 433 ms on one foot against 333 ms on the other and read as a limp |

## Why the cadence is derived rather than authored

The first version of this pass shipped a defect worth naming: Sentinel's boot floated **12 cm** above
the floor at heel strike. The stride was 0.87 m, which is a perfectly reasonable-looking number and
0.06 m past what a 0.73 m leg can reach with the pelvis at 0.86 m. The IK clamped, the knee locked and
the boot hung in the air - and nothing in the pipeline noticed, because the clip was internally
consistent.

`GaitSpec.max_step()` now answers the question from the rig:

```
reach    = leg * 0.985                      # the IK clamps a shade inside the leg
vertical = hip_rest - (drop + bob) - ankle_at_contact
lateral  = |foot_socket_x - hip_x| + 0.01   # the boot is not directly under its socket
forward  = sqrt(reach² - vertical² - lateral² - socket²)
step     = 2 * forward * 0.98 * personality_stride
```

`socket` is the pelvic rotation: at the contact instant the pelvis has turned, which moves that hip
socket ~`hip_x * sin(pelvis_yaw)` fore-and-aft and costs that leg nearly two centimetres of reach.

The stance travel is the step *plus* what the foot's roll adds along the line of travel, and the
frame count follows from the speed the graph plays the clip at:

```
stride = step + roll_span * projection     # a strafe rolls sideways and gains nothing
frames = floor(FPS * stride / (speed * direction_factor * duty))
```

The direction factor is the controller's own: `ThirdPersonCharacter._ground_target` gives a pure
strafe 0.82 of the cap and a backpedal 0.68. The old cycles used the full speed for every direction,
so a walk strafe slid by 18% of its own stride - about 13 cm a step.

## Personality

The standard carries the mechanics; `PERSONALITY` in the same module carries the body. Each entry
scales the shared profile, so two characters on the same walk still read differently:

| | step | pelvis drop | bob | lean | list | arm swing |
|---|---|---|---|---|---|---|
| **Sentinel** | full reach, long and quiet | 1.05× | 1.10× | 1.0× | 1.0× | 1.0× |
| **Killshot** | 0.93×, shorter and planted | 1.15× | 1.25× | 1.05× | 1.12× | 0.85× |
| **Neuromancer** | full reach at a quick cadence | 0.90× | 0.72× | 1.35× | 0.85× | 0.80×, toe-first contact |
| **WARDEN** (per archetype) | 0.93-1.0× | 0.95-1.2× | 0.9-1.3× | 0.9-1.1× | 0.95-1.15× | none: both hands on the gun |

## Crouch

A crouch is a pose, not a scaled idle. `crouch_stance()` puts the pelvis `CROUCH_DROP` (0.50 m, times
the character's own `drop` personality) down and 55 mm back, folds the spine 62 % of its lean plus the
chest 30 % over it, splays the knees so the thighs clear the chest plate, staggers the feet (one
forward, one back, both weight-bearing) and pitches the neck and head back up so the sight line lands
about 5° below the horizon - Sentinel's and the Neuromancer's crouches both measure there. Over that
base every character gets, from its own catalogue:

- crouch idle with breathing, weight shift and a head scan;
- crouch walk in **eight directions** (runners) or four (the WARDENs, whose crouched state is the AI's
  cover move and moves at walk speed);
- a crouched combat idle with the weapon up, plus four directions of armed crouch walk;
- crouched turns left and right, pivoting on the ball of the foot while the head leads;
- stand-to-crouch and crouch-to-stand, with the pelvis leading and the hands following.

The capsule height in the character definition has to contain that pose - see
[locomotion-metrics.md](locomotion-metrics.md) for the measured head height of each crouch.

## Foot plant on real ground

The cycles lock the planted foot on flat ground by construction, which
`validate_locomotion.py` proves to the millimetre. On a slope, a stair or a catwalk the floor under
each boot stops being level, so `game/scripts/characters/foot_plant.gd` takes over at runtime: it rays
under the ball and the heel of each boot, drops or lifts the pelvis so the lower foot can reach, and
solves each leg with two-bone IK onto the surface it found, keeping the clip's foot pitch so heel
strikes and toe-offs still read. Feet that are genuinely in the air - a flight phase, a jump, a vault -
are left alone.

## Turning in place

A turn is a pivot, not a scaled step: one boot stays bolted to the floor and the other steps round
it while the pelvis turns and the head leads. The pivot foot's yaw and pitch are held constant for
the whole clip - a foot that changes either under load drags its sole, which measured 638-668 mm on
the crouched turns before this rule - and the stepping foot leaves the floor before it changes
anything and lands back where it started, because the turn the player sees is the controller's yaw
and the clip is the shuffle underneath it.

## Measuring it

`art/scripts/validate_locomotion.py` reads the shipped `.glb` back and reports stride against the
speed the graph plays the clip at, contact time, foot slide in millimetres per step, how far a boot
dents into the floor and the hip height range, and fails the build past the standard's 25 mm per
step. It runs in the smoke suite for **every** character over the **whole** matrix - walk, jog, run
and sprint in eight directions, the crouch walk, the armed variants and the **standing** as well as
the crouched turn in place - so a regression in any of them fails the build. The clip set is
discovered from the shipped clip names, not listed, so a character that grows a strafe or a turn is
measured instead of quietly skipped; the standing turns used to be skipped exactly that way, because
their names carry no gait word. The current table is in
[locomotion-metrics.md](locomotion-metrics.md).

It measures against each boot's own floor level (the 10th percentile of that boot's lowest corner
per frame, not the minimum: one 6 mm dent used to drag a shared reference down and declare every
real contact of that foot to be in the air, and one boot planting 3 mm above the other's deepest dip
read as a boot that never landed at all - an empty slip trace and a 0.0 mm verdict on a foot that
skated). It skips the touchdown frame the foot is still arriving on, and reads the rig, the speeds
and the capsule out of the shipped resources rather than a table in the script.

A turn in place is gated on its **pivot** boot - the one carrying the weight - because the other
boot is supposed to travel: it is stepping round the planted one. Counting that arc as slip measured
the shape of the turn rather than its hold, and put a turn at the top of the worst-offenders table
on every character that turned well.

```sh
python3 art/scripts/validate_locomotion.py                    # every character, table + exit code
python3 art/scripts/validate_locomotion.py --derive           # the rig and speed table it measures against
python3 art/scripts/validate_locomotion.py --character gunner --md /tmp/gunner.md
```

`art/scripts/render_foot_contact.py` draws the measurement: one SVG per clip with each boot's
clearance over the cycle, the planted corner's slip frame by frame against the line it should hold,
and the verdict.

```sh
python3 art/scripts/render_foot_contact.py --out renders/CAPY-99 \
    --clip gunner:Gunner_Walk_F:Walk:F
```
