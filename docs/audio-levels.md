# DROP audio levels

Measured with ffmpeg ebur128/astats on the committed files. 193 files, 24.29 MB, 9.7 min of audio.

Peak columns are true peak (dBTP); `ceiling` is the family limit enforced by the build. One-shots are peak-normalised, so LUFS is reported rather than held to a window; loops are loudness-normalised to their target.

| family | files | MB | peak (min/max dBTP) | ceiling | RMS (avg dBFS) | LUFS-I (min/max) | target |
|---|---|---|---|---|---|---|---|
| Weapon shots | 17 | 3.67 | -2.6 / -1.4 | -1.0 | -20.2 | -21.9 / -17.9 | -1.0 dBTP |
| Weapon foley | 38 | 1.58 | -6.9 / -3.0 | -3.0 | -24.9 | -70.0 / -15.4 | -3.0 dBTP |
| Casing tinkles | 10 | 0.52 | -11.0 / -5.3 | -5.0 | -30.2 | -28.1 / -26.3 | -5.0 dBTP |
| Sword impacts | 10 | 0.87 | -7.3 / -2.3 | -2.0 | -21.4 | -70.0 / -12.0 | -2.0 dBTP |
| Bullet impacts | 16 | 1.00 | -6.7 / -2.0 | -2.0 | -23.3 | -25.7 / -19.3 | -2.0 dBTP |
| Ricochets | 3 | 0.27 | -3.6 / -3.1 | -2.5 | -16.0 | -12.0 / -11.8 | -2.5 dBTP |
| Near-miss whizzbys | 3 | 0.12 | -4.2 / -2.9 | -2.0 | -21.6 | -19.5 / -19.5 | -2.0 dBTP |
| Player footsteps | 18 | 0.64 | -8.7 / -6.9 | -6.0 | -26.6 | -70.0 / -24.7 | -6.0 dBTP |
| Enemy footsteps | 16 | 0.58 | -10.7 / -8.8 | -8.0 | -27.2 | -70.0 / -26.9 | -8.0 dBTP |
| Jumps and landings | 12 | 0.51 | -6.6 / -3.9 | -3.0 | -22.3 | -24.1 / -17.6 | -3.0 dBTP |
| Takedowns | 4 | 0.38 | -3.9 / -2.9 | -2.0 | -20.8 | -25.5 / -20.3 | -2.0 dBTP |
| Ambience beds | 8 | 4.67 | -18.8 / -6.6 | -6.0 | -31.0 | -28.2 / -27.8 | -28.0 LUFS |
| Ambience one-shots | 18 | 4.05 | -6.9 / -6.4 | -6.0 | -22.8 | -70.0 / -17.0 | -6.0 dBTP |
| UI and cinematics | 17 | 1.80 | -7.9 / -4.0 | -4.0 | -19.2 | -70.0 / -13.9 | -4.0 dBTP |
| Music beds | 3 | 3.62 | -6.4 / -2.0 | -1.0 | -18.4 | -16.0 / -16.0 | -16.0 LUFS |

Peak of the whole set: -1.40 dBTP (weapon.pistol.fire#3). Nothing reaches 0 dBFS, so nothing clips.

## Per-event spread

Variants of one event must be interchangeable, so their integrated loudness has to stay inside 2.5 LU.

| event | variants | LUFS-I spread |
|---|---|---|
| weapon.pistol.fire | 3 | 0.10 dB |
| weapon.pistol.bolt | 2 | 0.42 dB |
| weapon.pistol.shell | 2 | 0.10 dB |
| weapon.rifle.fire | 3 | 0.90 dB |
| weapon.rifle.bolt | 2 | 0.11 dB |
| weapon.rifle.shell | 2 | 0.00 dB |
| weapon.enemy_rifle.fire | 2 | 0.00 dB |
| weapon.enemy_rifle.bolt | 2 | 0.23 dB |
| weapon.enemy_rifle.shell | 2 | 0.00 dB |
| weapon.enemy_heavy.fire | 2 | 0.00 dB |
| weapon.enemy_heavy.bolt | 2 | 0.41 dB |
| weapon.enemy_heavy.shell | 2 | 0.00 dB |
| weapon.enemy_marksman.fire | 2 | 0.00 dB |
| weapon.enemy_marksman.bolt | 2 | 0.10 dB |
| weapon.enemy_marksman.shell | 2 | 1.51 dB |
| weapon.sword.draw | 2 | 0.00 dB |
| weapon.sword.swoosh | 3 | 0.06 dB |
| impact.metal | 3 | 0.00 dB |
| impact.concrete | 3 | 0.00 dB |
| impact.glass | 3 | 0.10 dB |
| impact.water | 2 | 0.10 dB |
| impact.foliage | 2 | 0.00 dB |
| impact.body | 3 | 0.10 dB |
| impact.ricochet | 3 | 0.20 dB |
| impact.whizzby | 3 | 0.20 dB |
| sword.armour | 2 | 0.00 dB |
| sword.concrete | 2 | 0.00 dB |
| sword.parry | 2 | 0.10 dB |
| footstep.killshot.concrete | 3 | 0.62 dB |
| footstep.killshot.metal | 3 | 0.14 dB |
| footstep.killshot.soil | 3 | 0.95 dB |
| footstep.sentinel.concrete | 3 | 0.46 dB |
| footstep.sentinel.metal | 3 | 0.17 dB |
| footstep.sentinel.soil | 3 | 0.76 dB |
| footstep.scout.concrete | 2 | 0.30 dB |
| footstep.scout.metal | 2 | 0.32 dB |
| footstep.gunner.concrete | 2 | 0.06 dB |
| footstep.gunner.metal | 2 | 0.10 dB |
| footstep.marksman.concrete | 2 | 0.69 dB |
| footstep.marksman.metal | 2 | 0.21 dB |
| footstep.officer.concrete | 2 | 0.33 dB |
| footstep.officer.metal | 2 | 0.05 dB |
| movement.killshot.land | 2 | 0.09 dB |
| movement.sentinel.land | 2 | 0.02 dB |
| movement.player.land_hard | 2 | 0.00 dB |
| takedown.drop | 2 | 0.60 dB |
| takedown.impact | 2 | 0.00 dB |
| ui.move | 2 | 0.00 dB |
| ui.damage | 2 | 2.47 dB |
