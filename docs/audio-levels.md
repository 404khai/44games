# SECTOR 44 audio levels

Measured with ffmpeg ebur128/astats on the committed files. 282 files, 28.33 MB, 10.5 min of audio.

Peak columns are true peak (dBTP); `ceiling` is the family limit enforced by the build. One-shots are peak-normalised, so LUFS is reported rather than held to a window; loops are loudness-normalised to their target.

| family | files | MB | peak (min/max dBTP) | ceiling | RMS (avg dBFS) | LUFS-I (min/max) | target |
|---|---|---|---|---|---|---|---|
| Weapon shots | 17 | 3.67 | -1.9 / -1.4 | -1.0 | -21.6 | -21.0 / -17.0 | -1.0 dBTP |
| Weapon foley | 38 | 1.58 | -3.9 / -3.4 | -3.0 | -24.6 | -70.0 / -14.9 | -3.0 dBTP |
| Casing tinkles | 10 | 0.52 | -6.0 / -5.4 | -5.0 | -29.1 | -28.6 / -23.3 | -5.0 dBTP |
| Sword impacts | 10 | 0.87 | -2.9 / -2.3 | -2.0 | -20.4 | -70.0 / -12.0 | -2.0 dBTP |
| Bullet impacts | 16 | 1.00 | -3.0 / -2.1 | -2.0 | -22.5 | -25.7 / -17.9 | -2.0 dBTP |
| Ricochets | 3 | 0.27 | -3.4 / -3.1 | -2.5 | -15.8 | -11.8 / -11.5 | -2.5 dBTP |
| Near-miss whizzbys | 3 | 0.12 | -2.9 / -2.8 | -2.0 | -21.1 | -19.5 / -18.2 | -2.0 dBTP |
| Player footsteps | 48 | 1.76 | -6.9 / -6.6 | -6.0 | -24.2 | -70.0 / -18.0 | -6.0 dBTP |
| Enemy footsteps | 48 | 1.75 | -8.9 / -8.5 | -8.0 | -25.4 | -70.0 / -21.7 | -8.0 dBTP |
| Jumps and landings | 15 | 0.81 | -3.9 / -3.8 | -3.0 | -21.7 | -24.1 / -17.6 | -3.0 dBTP |
| Takedowns | 4 | 0.38 | -2.9 / -2.9 | -2.0 | -20.4 | -25.5 / -19.6 | -2.0 dBTP |
| Vegetation contact | 14 | 0.91 | -8.9 / -8.2 | -8.0 | -27.8 | -70.0 / -23.6 | -8.0 dBTP |
| Ambience beds | 8 | 4.67 | -23.8 / -7.0 | -6.0 | -31.3 | -28.3 / -28.0 | -28.0 LUFS |
| Ambience one-shots | 18 | 4.05 | -6.9 / -6.4 | -6.0 | -22.8 | -70.0 / -17.0 | -6.0 dBTP |
| UI and cinematics | 17 | 1.80 | -4.9 / -4.1 | -4.0 | -19.1 | -70.0 / -13.9 | -4.0 dBTP |
| Music beds | 3 | 3.61 | -8.5 / -2.1 | -1.0 | -18.7 | -16.2 / -16.1 | -16.0 LUFS |
| Tech devices | 10 | 0.55 | -3.9 / -3.7 | -3.0 | -20.5 | -26.9 / -15.0 | -3.0 dBTP |

Peak of the whole set: -1.40 dBTP (weapon.enemy_marksman.fire#2). Nothing reaches 0 dBFS, so nothing clips.

## Per-event spread

Variants of one event must be interchangeable. One-shots are peak-normalised, so the gate is their true-peak spread (1.5 dB); the RMS and loudness spreads are reported for information.

| event | variants | peak spread | RMS spread | LUFS-I spread |
|---|---|---|---|---|
| weapon.pistol.fire | 3 | 0.10 dB | 1.16 dB | 1.10 LU |
| weapon.pistol.bolt | 2 | 0.20 dB | 0.63 dB | 0.80 LU |
| weapon.pistol.shell | 2 | 0.00 dB | 1.03 dB | 1.40 LU |
| weapon.rifle.fire | 3 | 0.20 dB | 0.79 dB | 0.70 LU |
| weapon.rifle.bolt | 2 | 0.00 dB | 1.25 dB | 1.10 LU |
| weapon.rifle.shell | 2 | 0.20 dB | 2.12 dB | 2.10 LU |
| weapon.enemy_rifle.fire | 2 | 0.00 dB | 0.03 dB | 0.10 LU |
| weapon.enemy_rifle.bolt | 2 | 0.10 dB | 0.29 dB | 0.20 LU |
| weapon.enemy_rifle.shell | 2 | 0.40 dB | 0.07 dB | 0.10 LU |
| weapon.enemy_heavy.fire | 2 | 0.00 dB | 0.15 dB | 0.10 LU |
| weapon.enemy_heavy.bolt | 2 | 0.10 dB | 0.40 dB | 0.10 LU |
| weapon.enemy_heavy.shell | 2 | 0.60 dB | 0.92 dB | 4.30 LU |
| weapon.enemy_marksman.fire | 2 | 0.50 dB | 0.57 dB | 0.30 LU |
| weapon.enemy_marksman.bolt | 2 | 0.20 dB | 0.80 dB | 0.50 LU |
| weapon.enemy_marksman.shell | 2 | 0.20 dB | 0.78 dB | 3.70 LU |
| weapon.sword.draw | 2 | 0.20 dB | 1.27 dB | 1.20 LU |
| weapon.sword.swoosh | 3 | 0.00 dB | 0.47 dB | 0.00 LU |
| impact.metal | 3 | 0.10 dB | 1.37 dB | 1.20 LU |
| impact.concrete | 3 | 0.20 dB | 2.14 dB | 4.00 LU |
| impact.glass | 3 | 0.90 dB | 2.19 dB | 2.90 LU |
| impact.water | 2 | 0.00 dB | 1.38 dB | 1.30 LU |
| impact.foliage | 2 | 0.00 dB | 0.81 dB | 0.30 LU |
| impact.body | 3 | 0.00 dB | 0.29 dB | 0.60 LU |
| impact.ricochet | 3 | 0.30 dB | 0.15 dB | 0.30 LU |
| impact.whizzby | 3 | 0.10 dB | 1.46 dB | 1.30 LU |
| sword.armour | 2 | 0.10 dB | 2.06 dB | 1.90 LU |
| sword.concrete | 2 | 0.20 dB | 0.38 dB | 1.60 LU |
| sword.parry | 2 | 0.20 dB | 4.62 dB | 4.90 LU |
| footstep.killshot.concrete | 3 | 0.00 dB | 0.49 dB | 0.00 LU |
| footstep.killshot.metal | 3 | 0.00 dB | 1.27 dB | 1.20 LU |
| footstep.killshot.soil | 3 | 0.00 dB | 0.09 dB | 0.00 LU |
| footstep.killshot.grass | 3 | 0.00 dB | 0.50 dB | 1.20 LU |
| footstep.killshot.leaf | 3 | 0.20 dB | 0.67 dB | 0.70 LU |
| footstep.killshot.gravel | 3 | 0.00 dB | 1.17 dB | 46.60 LU |
| footstep.killshot.water | 3 | 0.00 dB | 1.93 dB | 46.90 LU |
| footstep.killshot.mud | 3 | 0.00 dB | 0.65 dB | 0.70 LU |
| footstep.sentinel.concrete | 3 | 0.00 dB | 3.53 dB | 0.00 LU |
| footstep.sentinel.metal | 3 | 0.00 dB | 3.86 dB | 4.00 LU |
| footstep.sentinel.soil | 3 | 0.00 dB | 1.23 dB | 0.00 LU |
| footstep.sentinel.grass | 3 | 0.00 dB | 1.13 dB | 2.10 LU |
| footstep.sentinel.leaf | 3 | 0.00 dB | 1.68 dB | 2.40 LU |
| footstep.sentinel.gravel | 3 | 0.00 dB | 1.38 dB | 0.00 LU |
| footstep.sentinel.water | 3 | 0.00 dB | 3.24 dB | 4.00 LU |
| footstep.sentinel.mud | 3 | 0.00 dB | 2.37 dB | 2.70 LU |
| footstep.scout.concrete | 2 | 0.10 dB | 0.00 dB | 0.00 LU |
| footstep.scout.metal | 2 | 0.00 dB | 0.08 dB | 0.40 LU |
| footstep.scout.soil | 2 | 0.00 dB | 0.17 dB | 0.00 LU |
| footstep.scout.grass | 2 | 0.10 dB | 2.14 dB | 2.50 LU |
| footstep.scout.leaf | 2 | 0.20 dB | 2.60 dB | 2.60 LU |
| footstep.scout.mud | 2 | 0.00 dB | 0.99 dB | 1.00 LU |
| footstep.gunner.concrete | 2 | 0.10 dB | 0.75 dB | 0.00 LU |
| footstep.gunner.metal | 2 | 0.00 dB | 0.09 dB | 0.20 LU |
| footstep.gunner.soil | 2 | 0.00 dB | 0.00 dB | 0.00 LU |
| footstep.gunner.grass | 2 | 0.00 dB | 0.66 dB | 1.60 LU |
| footstep.gunner.leaf | 2 | 0.00 dB | 0.89 dB | 1.40 LU |
| footstep.gunner.mud | 2 | 0.00 dB | 0.47 dB | 0.50 LU |
| footstep.marksman.concrete | 2 | 0.10 dB | 2.15 dB | 0.00 LU |
| footstep.marksman.metal | 2 | 0.00 dB | 1.19 dB | 1.00 LU |
| footstep.marksman.soil | 2 | 0.00 dB | 1.48 dB | 0.00 LU |
| footstep.marksman.grass | 2 | 0.00 dB | 0.59 dB | 0.30 LU |
| footstep.marksman.leaf | 2 | 0.20 dB | 2.41 dB | 2.50 LU |
| footstep.marksman.mud | 2 | 0.00 dB | 0.31 dB | 0.40 LU |
| footstep.officer.concrete | 2 | 0.00 dB | 0.65 dB | 0.00 LU |
| footstep.officer.metal | 2 | 0.00 dB | 1.80 dB | 1.90 LU |
| footstep.officer.soil | 2 | 0.00 dB | 0.13 dB | 0.00 LU |
| footstep.officer.grass | 2 | 0.00 dB | 0.73 dB | 0.60 LU |
| footstep.officer.leaf | 2 | 0.30 dB | 1.09 dB | 45.50 LU |
| footstep.officer.mud | 2 | 0.00 dB | 0.17 dB | 0.20 LU |
| movement.killshot.land | 2 | 0.00 dB | 0.74 dB | 0.70 LU |
| movement.sentinel.land | 2 | 0.10 dB | 1.19 dB | 1.20 LU |
| movement.player.land_hard | 2 | 0.00 dB | 2.63 dB | 2.70 LU |
| takedown.drop | 2 | 0.00 dB | 0.68 dB | 1.60 LU |
| takedown.impact | 2 | 0.00 dB | 0.20 dB | 0.70 LU |
| contact.grass_brush | 3 | 0.00 dB | 0.84 dB | 0.70 LU |
| contact.bush_light | 3 | 0.30 dB | 1.40 dB | 1.30 LU |
| contact.bush_heavy | 3 | 0.20 dB | 1.41 dB | 1.10 LU |
| contact.branch | 2 | 0.00 dB | 1.03 dB | 0.30 LU |
| contact.twig_snap | 3 | 0.40 dB | 2.20 dB | 0.00 LU |
| movement.land_vegetation | 3 | 0.00 dB | 1.27 dB | 1.60 LU |
| ui.move | 2 | 0.00 dB | 0.00 dB | 0.00 LU |
| ui.damage | 2 | 0.00 dB | 0.50 dB | 3.00 LU |
| tech.tendril.fire | 2 | 0.00 dB | 1.77 dB | 1.90 LU |
| tech.tendril.crackle | 3 | 0.00 dB | 0.76 dB | 1.00 LU |
| tech.tendril.ground | 2 | 0.00 dB | 1.05 dB | 1.20 LU |
