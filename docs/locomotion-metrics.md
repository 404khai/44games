# Measured locomotion (every character, every gait)

Produced by `python3 art/scripts/validate_locomotion.py --md docs/locomotion-metrics.md` on the
merged tree; the same run gates the smoke suite at the standard's **25 mm of foot slide per step**.

Columns: the speed the graph plays the clip at (published cap x the controller's direction share),
the cycle's frame count, the share of the cycle one foot is on the ground, its contact time, the
step, the worst foot slide of the two boots in millimetres per step, how far a boot dents into the
floor, and the pelvis bob range.

`*` marks an armed variant of the gait (the weapon up), `~` a turn in place, played at zero speed.

Every character is inside the standard. The worst clip in the cast is Killshot's crouched turn at
21.5 mm - a pivot that keeps one boot bolted while the other steps round it, and the 21.5 mm is the
stepping boot's sole travelling during the frame it lands on.

| character | gait | dir | speed m/s | frames | duty | contact ms | step m | stride m | foot slide mm/step | penetration mm | hip range mm |
|---|---|---|---|---|---|---|---|---|---|---|---|
| sentinel | Walk | F | 2.00 | 20 | 0.70 | 466 | 0.67 | 1.33 | 0.7 | 0.0 | 46 |
| sentinel | Walk | B | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.72 | 0.4 | 0.0 | 46 |
| sentinel | Walk | L | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.76 | 0.4 | 0.0 | 44 |
| sentinel | Walk | R | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.76 | 0.4 | 0.0 | 44 |
| sentinel | Walk | FL | 2.00 | 12 | 0.75 | 300 | 0.40 | 0.80 | 0.5 | 0.0 | 46 |
| sentinel | Walk | FR | 2.00 | 12 | 0.75 | 300 | 0.40 | 0.80 | 0.5 | 0.0 | 46 |
| sentinel | Walk | BL | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.72 | 0.4 | 0.0 | 46 |
| sentinel | Walk | BR | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.72 | 0.4 | 0.0 | 46 |
| sentinel | Walk (armed) | F | 2.00 | 20 | 0.70 | 466 | 0.67 | 1.33 | 0.7 | 0.0 | 46 |
| sentinel | Walk (armed) | B | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.72 | 0.4 | 0.0 | 46 |
| sentinel | Walk (armed) | L | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.76 | 0.4 | 0.0 | 44 |
| sentinel | Walk (armed) | R | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.76 | 0.4 | 0.0 | 44 |
| sentinel | Jog | F | 3.11 | 22 | 0.45 | 333 | 1.14 | 2.28 | 1.6 | 0.0 | 65 |
| sentinel | Jog | B | 2.11 | 22 | 0.41 | 300 | 0.77 | 1.55 | 1.5 | 0.0 | 65 |
| sentinel | Jog | L | 2.55 | 18 | 0.44 | 266 | 0.76 | 1.53 | 1.5 | 0.0 | 64 |
| sentinel | Jog | R | 2.55 | 18 | 0.44 | 266 | 0.76 | 1.53 | 1.5 | 0.0 | 64 |
| sentinel | Jog | FL | 3.11 | 16 | 0.50 | 266 | 0.83 | 1.66 | 1.6 | 0.0 | 63 |
| sentinel | Jog | FR | 3.11 | 16 | 0.50 | 266 | 0.83 | 1.66 | 1.6 | 0.0 | 63 |
| sentinel | Jog | BL | 2.11 | 22 | 0.41 | 300 | 0.77 | 1.55 | 1.4 | 0.0 | 65 |
| sentinel | Jog | BR | 2.11 | 22 | 0.41 | 300 | 0.77 | 1.55 | 1.4 | 0.0 | 65 |
| sentinel | Jog (armed) | F | 3.11 | 22 | 0.45 | 333 | 1.14 | 2.28 | 1.6 | 0.0 | 65 |
| sentinel | Jog (armed) | B | 2.11 | 22 | 0.41 | 300 | 0.77 | 1.55 | 1.5 | 0.0 | 65 |
| sentinel | Jog (armed) | L | 2.55 | 18 | 0.44 | 266 | 0.76 | 1.53 | 1.5 | 0.0 | 64 |
| sentinel | Jog (armed) | R | 2.55 | 18 | 0.44 | 266 | 0.76 | 1.53 | 1.5 | 0.0 | 64 |
| sentinel | Run | F | 4.59 | 18 | 0.44 | 266 | 1.38 | 2.75 | 1.6 | 0.0 | 91 |
| sentinel | Run | B | 3.12 | 20 | 0.35 | 233 | 1.04 | 2.08 | 1.6 | 0.0 | 88 |
| sentinel | Run | L | 3.76 | 18 | 0.39 | 233 | 1.13 | 2.26 | 1.6 | 0.0 | 91 |
| sentinel | Run | R | 3.76 | 18 | 0.33 | 200 | 1.13 | 2.26 | 1.6 | 0.0 | 91 |
| sentinel | Run | FL | 4.59 | 14 | 0.36 | 166 | 1.07 | 2.14 | 1.2 | 0.0 | 89 |
| sentinel | Run | FR | 4.59 | 14 | 0.36 | 166 | 1.07 | 2.14 | 1.2 | 0.0 | 89 |
| sentinel | Run | BL | 3.12 | 20 | 0.40 | 266 | 1.04 | 2.08 | 1.6 | 0.0 | 88 |
| sentinel | Run | BR | 3.12 | 20 | 0.35 | 233 | 1.04 | 2.08 | 1.6 | 0.0 | 88 |
| sentinel | Run (armed) | F | 4.59 | 18 | 0.44 | 266 | 1.38 | 2.75 | 1.6 | 0.0 | 91 |
| sentinel | Run (armed) | B | 3.12 | 20 | 0.40 | 266 | 1.04 | 2.08 | 1.6 | 0.0 | 88 |
| sentinel | Run (armed) | L | 3.76 | 18 | 0.39 | 233 | 1.13 | 2.26 | 1.6 | 0.0 | 91 |
| sentinel | Run (armed) | R | 3.76 | 18 | 0.33 | 200 | 1.13 | 2.26 | 1.6 | 0.0 | 91 |
| sentinel | Sprint | F | 7.40 | 16 | 0.37 | 200 | 1.97 | 3.95 | 0.0 | 0.0 | 99 |
| sentinel | Sprint | B | 5.03 | 16 | 0.31 | 166 | 1.34 | 2.68 | 0.0 | 0.0 | 99 |
| sentinel | Sprint | L | 6.07 | 14 | 0.36 | 166 | 1.42 | 2.83 | 0.0 | 0.0 | 96 |
| sentinel | Sprint | R | 6.07 | 14 | 0.29 | 133 | 1.42 | 2.83 | 0.0 | 0.0 | 96 |
| sentinel | Sprint | FL | 7.40 | 10 | 0.40 | 133 | 1.23 | 2.47 | 0.0 | 0.0 | 94 |
| sentinel | Sprint | FR | 7.40 | 10 | 0.40 | 133 | 1.23 | 2.47 | 0.0 | 0.0 | 94 |
| sentinel | Sprint | BL | 5.03 | 16 | 0.37 | 200 | 1.34 | 2.68 | 0.0 | 0.0 | 99 |
| sentinel | Sprint | BR | 5.03 | 16 | 0.31 | 166 | 1.34 | 2.68 | 0.0 | 0.0 | 99 |
| sentinel | Crouch | F | 2.00 | 14 | 0.79 | 366 | 0.47 | 0.93 | 0.0 | 0.0 | 19 |
| sentinel | Crouch | B | 1.36 | 20 | 0.80 | 533 | 0.45 | 0.91 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | L | 1.64 | 16 | 0.69 | 366 | 0.44 | 0.87 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | R | 1.64 | 16 | 0.75 | 400 | 0.44 | 0.87 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | FL | 2.00 | 12 | 0.75 | 300 | 0.40 | 0.80 | 1.3 | 0.0 | 20 |
| sentinel | Crouch | FR | 2.00 | 12 | 0.75 | 300 | 0.40 | 0.80 | 1.3 | 0.0 | 20 |
| sentinel | Crouch | BL | 1.36 | 20 | 0.80 | 533 | 0.45 | 0.91 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | BR | 1.36 | 20 | 0.80 | 533 | 0.45 | 0.91 | 0.0 | 0.0 | 20 |
| sentinel | Crouch (armed) | F | 2.00 | 14 | 0.79 | 366 | 0.47 | 0.93 | 0.0 | 0.0 | 19 |
| sentinel | Crouch (armed) | B | 1.36 | 20 | 0.80 | 533 | 0.45 | 0.91 | 3.9 | 0.0 | 20 |
| sentinel | Crouch (armed) | L | 1.64 | 16 | 0.69 | 366 | 0.44 | 0.87 | 0.0 | 0.0 | 20 |
| sentinel | Crouch (armed) | R | 1.64 | 16 | 0.75 | 400 | 0.44 | 0.87 | 0.0 | 0.0 | 20 |
| sentinel | Crouch (turn) | L | 0.00 | 25 | 1.04 | 866 | 0.00 | 0.00 | 1.1 | 0.0 | 32 |
| sentinel | Crouch (turn) | R | 0.00 | 25 | 0.76 | 633 | 0.00 | 0.00 | 0.5 | 0.0 | 32 |
| neuromancer | Walk | F | 2.00 | 18 | 0.67 | 400 | 0.60 | 1.20 | 0.4 | 0.0 | 29 |
| neuromancer | Walk | B | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.73 | 0.3 | 0.0 | 30 |
| neuromancer | Walk | L | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.77 | 0.7 | 0.0 | 29 |
| neuromancer | Walk | R | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.77 | 0.7 | 0.0 | 29 |
| neuromancer | Walk | FL | 2.00 | 10 | 0.80 | 266 | 0.33 | 0.67 | 0.3 | 0.0 | 27 |
| neuromancer | Walk | FR | 2.00 | 10 | 0.80 | 266 | 0.33 | 0.67 | 0.3 | 0.0 | 27 |
| neuromancer | Walk | BL | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.73 | 0.3 | 0.0 | 30 |
| neuromancer | Walk | BR | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.73 | 0.3 | 0.0 | 30 |
| neuromancer | Walk (armed) | F | 2.00 | 18 | 0.67 | 400 | 0.60 | 1.20 | 0.4 | 0.0 | 29 |
| neuromancer | Walk (armed) | F | 2.00 | 18 | 0.67 | 400 | 0.60 | 1.20 | 0.4 | 0.0 | 29 |
| neuromancer | Walk (armed) | B | 1.36 | 16 | 0.69 | 366 | 0.36 | 0.73 | 0.3 | 0.0 | 30 |
| neuromancer | Walk (armed) | L | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.77 | 0.7 | 0.0 | 29 |
| neuromancer | Walk (armed) | R | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.77 | 0.9 | 0.0 | 29 |
| neuromancer | Jog | F | 3.00 | 20 | 0.50 | 333 | 1.00 | 2.00 | 0.5 | 0.0 | 41 |
| neuromancer | Jog | B | 2.04 | 20 | 0.50 | 333 | 0.68 | 1.36 | 0.4 | 0.0 | 41 |
| neuromancer | Jog | L | 2.46 | 18 | 0.44 | 266 | 0.74 | 1.48 | 0.5 | 0.0 | 42 |
| neuromancer | Jog | R | 2.46 | 18 | 0.50 | 300 | 0.74 | 1.48 | 0.5 | 0.0 | 42 |
| neuromancer | Jog | FL | 3.00 | 14 | 0.50 | 233 | 0.70 | 1.40 | 0.4 | 0.0 | 42 |
| neuromancer | Jog | FR | 3.00 | 14 | 0.50 | 233 | 0.70 | 1.40 | 0.4 | 0.0 | 42 |
| neuromancer | Jog | BL | 2.04 | 20 | 0.45 | 300 | 0.68 | 1.36 | 0.4 | 0.0 | 41 |
| neuromancer | Jog | BR | 2.04 | 20 | 0.50 | 333 | 0.68 | 1.36 | 0.4 | 0.0 | 41 |
| neuromancer | Jog (armed) | F | 3.00 | 20 | 0.60 | 400 | 1.00 | 2.00 | 0.5 | 0.0 | 41 |
| neuromancer | Jog (armed) | B | 2.04 | 20 | 0.45 | 300 | 0.68 | 1.36 | 0.4 | 0.0 | 41 |
| neuromancer | Jog (armed) | L | 2.46 | 18 | 0.44 | 266 | 0.74 | 1.48 | 0.5 | 0.0 | 42 |
| neuromancer | Jog (armed) | R | 2.46 | 18 | 0.50 | 300 | 0.74 | 1.48 | 0.5 | 0.0 | 42 |
| neuromancer | Run | F | 4.50 | 18 | 0.44 | 266 | 1.35 | 2.70 | 0.0 | 0.0 | 59 |
| neuromancer | Run | B | 3.06 | 20 | 0.35 | 233 | 1.02 | 2.04 | 0.0 | 0.0 | 58 |
| neuromancer | Run | L | 3.69 | 16 | 0.37 | 200 | 0.98 | 1.97 | 0.0 | 0.0 | 60 |
| neuromancer | Run | R | 3.69 | 16 | 0.37 | 200 | 0.98 | 1.97 | 0.0 | 0.0 | 60 |
| neuromancer | Run | FL | 4.50 | 12 | 0.42 | 166 | 0.90 | 1.80 | 0.0 | 0.0 | 60 |
| neuromancer | Run | FR | 4.50 | 12 | 0.42 | 166 | 0.90 | 1.80 | 0.0 | 0.0 | 60 |
| neuromancer | Run | BL | 3.06 | 20 | 0.40 | 266 | 1.02 | 2.04 | 0.0 | 0.0 | 58 |
| neuromancer | Run | BR | 3.06 | 20 | 0.40 | 266 | 1.02 | 2.04 | 0.0 | 0.0 | 58 |
| neuromancer | Run (armed) | F | 4.50 | 18 | 0.44 | 266 | 1.35 | 2.70 | 0.0 | 0.0 | 59 |
| neuromancer | Sprint | F | 7.20 | 14 | 0.36 | 166 | 1.68 | 3.36 | 0.0 | 0.0 | 63 |
| neuromancer | Sprint | B | 4.90 | 16 | 0.37 | 200 | 1.31 | 2.61 | 0.0 | 0.0 | 65 |
| neuromancer | Sprint | L | 5.90 | 12 | 0.42 | 166 | 1.18 | 2.36 | 0.4 | 0.0 | 58 |
| neuromancer | Sprint | R | 5.90 | 12 | 0.42 | 166 | 1.18 | 2.36 | 0.4 | 0.0 | 58 |
| neuromancer | Sprint | FL | 7.20 | 10 | 0.40 | 133 | 1.20 | 2.40 | 0.0 | 0.0 | 62 |
| neuromancer | Sprint | FR | 7.20 | 10 | 0.40 | 133 | 1.20 | 2.40 | 0.0 | 0.0 | 62 |
| neuromancer | Sprint | BL | 4.90 | 16 | 0.31 | 166 | 1.31 | 2.61 | 0.0 | 0.0 | 65 |
| neuromancer | Sprint | BR | 4.90 | 16 | 0.37 | 200 | 1.31 | 2.61 | 0.0 | 0.0 | 65 |
| neuromancer | Crouch | F | 2.10 | 14 | 0.79 | 366 | 0.49 | 0.98 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch | B | 1.43 | 18 | 0.78 | 466 | 0.43 | 0.86 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch | L | 1.72 | 14 | 0.71 | 333 | 0.40 | 0.80 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch | R | 1.72 | 14 | 0.79 | 366 | 0.40 | 0.80 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch | FL | 2.10 | 12 | 0.75 | 300 | 0.42 | 0.84 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch | FR | 2.10 | 12 | 0.75 | 300 | 0.42 | 0.84 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch | BL | 1.43 | 18 | 0.67 | 400 | 0.43 | 0.86 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch | BR | 1.43 | 18 | 0.78 | 466 | 0.43 | 0.86 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch (armed) | F | 2.10 | 14 | 0.79 | 366 | 0.49 | 0.98 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch (armed) | B | 1.43 | 18 | 0.78 | 466 | 0.43 | 0.86 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch (armed) | L | 1.72 | 14 | 0.71 | 333 | 0.40 | 0.80 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch (armed) | R | 1.72 | 14 | 0.79 | 366 | 0.40 | 0.80 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch (turn) | L | 0.00 | 23 | 1.04 | 800 | 0.00 | 0.00 | 0.8 | 0.0 | 29 |
| neuromancer | Crouch (turn) | R | 0.00 | 23 | 0.74 | 566 | 0.00 | 0.00 | 0.4 | 0.0 | 29 |
| killshot | Walk | F | 1.80 | 21 | 0.67 | 466 | 0.63 | 1.26 | 0.3 | 0.0 | 51 |
| killshot | Walk | F | 1.80 | 21 | 0.67 | 466 | 0.63 | 1.26 | 0.3 | 0.0 | 51 |
| killshot | Walk | B | 1.22 | 19 | 0.68 | 433 | 0.39 | 0.78 | 0.0 | 0.0 | 52 |
| killshot | Walk | L | 1.48 | 15 | 0.67 | 333 | 0.37 | 0.74 | 0.0 | 0.0 | 52 |
| killshot | Walk | R | 1.48 | 15 | 0.67 | 333 | 0.37 | 0.74 | 0.0 | 0.0 | 52 |
| killshot | Walk | FL | 1.80 | 11 | 0.73 | 266 | 0.33 | 0.66 | 0.0 | 0.0 | 52 |
| killshot | Walk | FR | 1.80 | 11 | 0.73 | 266 | 0.33 | 0.66 | 0.0 | 0.0 | 52 |
| killshot | Walk | BL | 1.22 | 19 | 0.68 | 433 | 0.39 | 0.78 | 0.0 | 0.0 | 52 |
| killshot | Walk | BR | 1.22 | 19 | 0.68 | 433 | 0.39 | 0.78 | 0.0 | 0.0 | 52 |
| killshot | Walk (armed) | F | 1.80 | 21 | 0.67 | 466 | 0.63 | 1.26 | 0.3 | 0.0 | 51 |
| killshot | Jog | F | 3.00 | 21 | 0.48 | 333 | 1.05 | 2.10 | 0.2 | 0.1 | 74 |
| killshot | Jog (armed) | F | 3.00 | 21 | 0.48 | 333 | 1.05 | 2.10 | 0.2 | 0.1 | 74 |
| killshot | Run | F | 4.20 | 19 | 0.42 | 266 | 1.33 | 2.66 | 0.2 | 5.3 | 100 |
| killshot | Run | F | 4.20 | 19 | 0.42 | 266 | 1.33 | 2.66 | 0.2 | 5.3 | 100 |
| killshot | Run | B | 2.86 | 23 | 0.39 | 300 | 1.09 | 2.19 | 0.0 | 0.0 | 104 |
| killshot | Run | L | 3.44 | 19 | 0.42 | 266 | 1.09 | 2.18 | 0.0 | 0.0 | 100 |
| killshot | Run | R | 3.44 | 19 | 0.42 | 266 | 1.09 | 2.18 | 0.0 | 0.0 | 100 |
| killshot | Run | FL | 4.20 | 15 | 0.40 | 200 | 1.05 | 2.10 | 0.7 | 0.0 | 104 |
| killshot | Run | FR | 4.20 | 15 | 0.40 | 200 | 1.05 | 2.10 | 0.7 | 0.0 | 104 |
| killshot | Run | BL | 2.86 | 23 | 0.39 | 300 | 1.09 | 2.19 | 0.0 | 0.0 | 104 |
| killshot | Run | BR | 2.86 | 23 | 0.39 | 300 | 1.09 | 2.19 | 0.0 | 0.0 | 104 |
| killshot | Run (armed) | F | 4.20 | 19 | 0.42 | 266 | 1.33 | 2.66 | 0.2 | 5.3 | 100 |
| killshot | Sprint | F | 6.60 | 15 | 0.33 | 166 | 1.65 | 3.30 | 0.2 | 0.1 | 112 |
| killshot | Sprint (armed) | F | 6.60 | 15 | 0.33 | 166 | 1.65 | 3.30 | 0.2 | 0.1 | 112 |
| killshot | Crouch | F | 1.70 | 17 | 0.71 | 400 | 0.48 | 0.96 | 0.1 | 0.0 | 22 |
| killshot | Crouch | F | 1.70 | 17 | 0.71 | 400 | 0.48 | 0.96 | 0.1 | 0.0 | 22 |
| killshot | Crouch | B | 1.16 | 21 | 0.71 | 500 | 0.40 | 0.81 | 0.0 | 0.0 | 22 |
| killshot | Crouch | L | 1.39 | 17 | 0.71 | 400 | 0.39 | 0.79 | 0.0 | 0.0 | 22 |
| killshot | Crouch | R | 1.39 | 17 | 0.71 | 400 | 0.39 | 0.79 | 0.0 | 0.0 | 22 |
| killshot | Crouch | FL | 1.70 | 15 | 0.73 | 366 | 0.42 | 0.85 | 0.0 | 0.0 | 22 |
| killshot | Crouch | FR | 1.70 | 15 | 0.73 | 366 | 0.42 | 0.85 | 0.0 | 0.0 | 22 |
| killshot | Crouch | BL | 1.16 | 21 | 0.71 | 500 | 0.40 | 0.81 | 0.0 | 0.0 | 22 |
| killshot | Crouch | BR | 1.16 | 21 | 0.71 | 500 | 0.40 | 0.81 | 0.0 | 0.0 | 22 |
| killshot | Crouch (armed) | F | 1.70 | 17 | 0.71 | 400 | 0.48 | 0.96 | 0.1 | 0.0 | 22 |
| killshot | Crouch (armed) | B | 1.16 | 21 | 0.71 | 500 | 0.40 | 0.81 | 0.0 | 0.0 | 22 |
| killshot | Crouch (armed) | L | 1.39 | 17 | 0.71 | 400 | 0.39 | 0.79 | 0.0 | 0.0 | 22 |
| killshot | Crouch (armed) | R | 1.39 | 17 | 0.71 | 400 | 0.39 | 0.79 | 0.0 | 0.0 | 22 |
| killshot | Crouch (turn) | L | 0.00 | 25 | 1.04 | 866 | 0.00 | 0.00 | 21.5 | 0.0 | 40 |
| killshot | Crouch (turn) | R | 0.00 | 25 | 0.52 | 433 | 0.00 | 0.00 | 21.5 | 0.0 | 40 |
| scout | Walk | F | 2.40 | 16 | 0.69 | 366 | 0.64 | 1.28 | 0.0 | 0.0 | 39 |
| scout | Walk | B | 1.63 | 14 | 0.64 | 300 | 0.38 | 0.76 | 0.0 | 0.0 | 37 |
| scout | Walk | L | 1.97 | 12 | 0.67 | 266 | 0.39 | 0.79 | 0.0 | 0.0 | 39 |
| scout | Walk | R | 1.97 | 12 | 0.67 | 266 | 0.39 | 0.79 | 0.0 | 0.0 | 39 |
| scout | Walk | FL | 2.40 | 8 | 0.75 | 200 | 0.32 | 0.64 | 0.0 | 0.0 | 39 |
| scout | Walk | FR | 2.40 | 8 | 0.75 | 200 | 0.32 | 0.64 | 0.0 | 0.0 | 39 |
| scout | Walk | BL | 1.63 | 14 | 0.64 | 300 | 0.38 | 0.76 | 0.2 | 0.0 | 37 |
| scout | Walk | BR | 1.63 | 14 | 0.64 | 300 | 0.38 | 0.76 | 0.2 | 0.0 | 37 |
| scout | Jog | F | 3.70 | 16 | 0.50 | 266 | 0.99 | 1.97 | 1.2 | 1.5 | 51 |
| scout | Jog | B | 2.52 | 18 | 0.39 | 233 | 0.75 | 1.51 | 0.0 | 0.0 | 54 |
| scout | Jog | L | 3.03 | 14 | 0.43 | 200 | 0.71 | 1.42 | 0.0 | 0.0 | 53 |
| scout | Jog | R | 3.03 | 14 | 0.50 | 233 | 0.71 | 1.42 | 0.0 | 0.0 | 53 |
| scout | Jog | FL | 3.70 | 12 | 0.42 | 166 | 0.74 | 1.48 | 0.0 | 0.0 | 51 |
| scout | Jog | FR | 3.70 | 12 | 0.50 | 200 | 0.74 | 1.48 | 0.0 | 0.0 | 51 |
| scout | Jog | BL | 2.52 | 18 | 0.39 | 233 | 0.75 | 1.51 | 0.0 | 0.0 | 54 |
| scout | Jog | BR | 2.52 | 18 | 0.44 | 266 | 0.75 | 1.51 | 0.0 | 0.0 | 54 |
| scout | Run | F | 5.00 | 16 | 0.44 | 233 | 1.33 | 2.67 | 1.5 | 3.1 | 76 |
| scout | Run | B | 3.40 | 18 | 0.39 | 233 | 1.02 | 2.04 | 0.0 | 0.0 | 76 |
| scout | Run | L | 4.10 | 14 | 0.29 | 133 | 0.96 | 1.91 | 0.0 | 0.0 | 75 |
| scout | Run | R | 4.10 | 14 | 0.36 | 166 | 0.96 | 1.91 | 0.0 | 0.0 | 75 |
| scout | Run | FL | 5.00 | 12 | 0.42 | 166 | 1.00 | 2.00 | 0.0 | 0.0 | 77 |
| scout | Run | FR | 5.00 | 12 | 0.42 | 166 | 1.00 | 2.00 | 0.0 | 0.0 | 77 |
| scout | Run | BL | 3.40 | 18 | 0.33 | 200 | 1.02 | 2.04 | 0.0 | 0.0 | 76 |
| scout | Run | BR | 3.40 | 18 | 0.39 | 233 | 1.02 | 2.04 | 0.0 | 0.0 | 76 |
| scout | Crouch | F | 2.40 | 14 | 0.64 | 300 | 0.56 | 1.12 | 0.2 | 0.0 | 16 |
| scout | Crouch | B | 1.63 | 18 | 0.72 | 433 | 0.49 | 0.98 | 0.0 | 0.0 | 16 |
| scout | Crouch | L | 1.97 | 14 | 0.57 | 266 | 0.46 | 0.92 | 0.0 | 0.0 | 16 |
| scout | Crouch | R | 1.97 | 14 | 0.71 | 333 | 0.46 | 0.92 | 0.0 | 0.0 | 16 |
| gunner | Walk | F | 2.00 | 20 | 0.70 | 466 | 0.67 | 1.33 | 0.1 | 0.0 | 57 |
| gunner | Walk | B | 1.36 | 18 | 0.67 | 400 | 0.41 | 0.82 | 0.0 | 0.0 | 55 |
| gunner | Walk | L | 1.64 | 14 | 0.64 | 300 | 0.38 | 0.77 | 0.0 | 0.0 | 54 |
| gunner | Walk | R | 1.64 | 14 | 0.71 | 333 | 0.38 | 0.77 | 0.0 | 0.0 | 54 |
| gunner | Walk | FL | 2.00 | 12 | 0.75 | 300 | 0.40 | 0.80 | 0.0 | 0.0 | 57 |
| gunner | Walk | FR | 2.00 | 12 | 0.75 | 300 | 0.40 | 0.80 | 0.0 | 0.0 | 57 |
| gunner | Walk | BL | 1.36 | 18 | 0.61 | 366 | 0.41 | 0.82 | 0.0 | 0.0 | 55 |
| gunner | Walk | BR | 1.36 | 18 | 0.67 | 400 | 0.41 | 0.82 | 0.0 | 0.0 | 55 |
| gunner | Jog | F | 2.90 | 22 | 0.45 | 333 | 1.06 | 2.13 | 0.1 | 0.0 | 80 |
| gunner | Jog | B | 1.97 | 24 | 0.46 | 366 | 0.79 | 1.58 | 0.0 | 0.0 | 80 |
| gunner | Jog | L | 2.38 | 20 | 0.45 | 300 | 0.79 | 1.59 | 0.0 | 0.0 | 80 |
| gunner | Jog | R | 2.38 | 20 | 0.50 | 333 | 0.79 | 1.59 | 0.0 | 0.0 | 80 |
| gunner | Jog | FL | 2.90 | 16 | 0.44 | 233 | 0.77 | 1.55 | 0.0 | 0.0 | 80 |
| gunner | Jog | FR | 2.90 | 16 | 0.50 | 266 | 0.77 | 1.55 | 0.0 | 0.0 | 80 |
| gunner | Jog | BL | 1.97 | 24 | 0.46 | 366 | 0.79 | 1.58 | 0.0 | 0.0 | 80 |
| gunner | Jog | BR | 1.97 | 24 | 0.50 | 400 | 0.79 | 1.58 | 0.0 | 0.0 | 80 |
| gunner | Run | F | 3.80 | 22 | 0.36 | 266 | 1.39 | 2.79 | 0.0 | 0.5 | 112 |
| gunner | Run | B | 2.58 | 24 | 0.37 | 300 | 1.03 | 2.07 | 0.0 | 0.0 | 111 |
| gunner | Run | L | 3.12 | 20 | 0.35 | 233 | 1.04 | 2.08 | 0.0 | 0.0 | 113 |
| gunner | Run | R | 3.12 | 20 | 0.40 | 266 | 1.04 | 2.08 | 0.0 | 0.0 | 113 |
| gunner | Run | FL | 3.80 | 16 | 0.37 | 200 | 1.01 | 2.03 | 0.0 | 0.0 | 114 |
| gunner | Run | FR | 3.80 | 16 | 0.50 | 266 | 1.01 | 2.03 | 0.0 | 0.0 | 114 |
| gunner | Run | BL | 2.58 | 24 | 0.37 | 300 | 1.03 | 2.07 | 0.0 | 0.0 | 111 |
| gunner | Run | BR | 2.58 | 24 | 0.42 | 333 | 1.03 | 2.07 | 0.0 | 0.0 | 111 |
| gunner | Crouch | F | 2.00 | 18 | 0.72 | 433 | 0.60 | 1.20 | 0.0 | 0.0 | 24 |
| gunner | Crouch | B | 1.36 | 22 | 0.73 | 533 | 0.50 | 1.00 | 0.0 | 0.0 | 24 |
| gunner | Crouch | L | 1.64 | 18 | 0.56 | 333 | 0.49 | 0.98 | 0.0 | 0.0 | 24 |
| gunner | Crouch | R | 1.64 | 18 | 0.72 | 433 | 0.49 | 0.98 | 0.0 | 0.0 | 24 |
| marksman | Walk | F | 2.20 | 20 | 0.70 | 466 | 0.73 | 1.47 | 0.4 | 0.0 | 39 |
| marksman | Walk | B | 1.50 | 18 | 0.67 | 400 | 0.45 | 0.90 | 0.0 | 0.0 | 37 |
| marksman | Walk | L | 1.80 | 14 | 0.64 | 300 | 0.42 | 0.84 | 0.0 | 0.0 | 37 |
| marksman | Walk | R | 1.80 | 14 | 0.64 | 300 | 0.42 | 0.84 | 0.0 | 0.0 | 37 |
| marksman | Walk | FL | 2.20 | 12 | 0.67 | 266 | 0.44 | 0.88 | 0.0 | 0.0 | 39 |
| marksman | Walk | FR | 2.20 | 12 | 0.67 | 266 | 0.44 | 0.88 | 0.0 | 0.0 | 39 |
| marksman | Walk | BL | 1.50 | 18 | 0.67 | 400 | 0.45 | 0.90 | 0.0 | 0.0 | 37 |
| marksman | Walk | BR | 1.50 | 18 | 0.67 | 400 | 0.45 | 0.90 | 0.0 | 0.0 | 37 |
| marksman | Jog | F | 3.30 | 20 | 0.45 | 300 | 1.10 | 2.20 | 0.3 | 0.0 | 53 |
| marksman | Jog | B | 2.24 | 22 | 0.41 | 300 | 0.82 | 1.65 | 0.0 | 0.0 | 54 |
| marksman | Jog | L | 2.71 | 18 | 0.39 | 233 | 0.81 | 1.62 | 0.0 | 0.0 | 54 |
| marksman | Jog | R | 2.71 | 18 | 0.44 | 266 | 0.81 | 1.62 | 0.0 | 0.0 | 54 |
| marksman | Jog | FL | 3.30 | 14 | 0.50 | 233 | 0.77 | 1.54 | 0.0 | 0.0 | 53 |
| marksman | Jog | FR | 3.30 | 14 | 0.50 | 233 | 0.77 | 1.54 | 0.0 | 0.0 | 53 |
| marksman | Jog | BL | 2.24 | 22 | 0.41 | 300 | 0.82 | 1.65 | 0.0 | 0.0 | 54 |
| marksman | Jog | BR | 2.24 | 22 | 0.45 | 333 | 0.82 | 1.65 | 0.0 | 0.0 | 54 |
| marksman | Run | F | 4.40 | 20 | 0.40 | 266 | 1.47 | 2.93 | 0.0 | 0.0 | 75 |
| marksman | Run | B | 2.99 | 22 | 0.36 | 266 | 1.10 | 2.19 | 0.0 | 0.0 | 76 |
| marksman | Run | L | 3.61 | 18 | 0.33 | 200 | 1.08 | 2.16 | 0.0 | 0.0 | 75 |
| marksman | Run | R | 3.61 | 18 | 0.39 | 233 | 1.08 | 2.16 | 0.0 | 0.0 | 75 |
| marksman | Run | FL | 4.40 | 14 | 0.36 | 166 | 1.03 | 2.05 | 0.0 | 0.0 | 75 |
| marksman | Run | FR | 4.40 | 14 | 0.36 | 166 | 1.03 | 2.05 | 0.0 | 0.0 | 75 |
| marksman | Run | BL | 2.99 | 22 | 0.36 | 266 | 1.10 | 2.19 | 0.0 | 0.0 | 76 |
| marksman | Run | BR | 2.99 | 22 | 0.36 | 266 | 1.10 | 2.19 | 0.0 | 0.0 | 76 |
| marksman | Crouch | F | 2.20 | 16 | 0.75 | 400 | 0.59 | 1.17 | 0.3 | 0.0 | 17 |
| marksman | Crouch | B | 1.50 | 20 | 0.70 | 466 | 0.50 | 1.00 | 0.0 | 0.0 | 17 |
| marksman | Crouch | L | 1.80 | 18 | 0.61 | 366 | 0.54 | 1.08 | 0.0 | 0.0 | 16 |
| marksman | Crouch | R | 1.80 | 18 | 0.72 | 433 | 0.54 | 1.08 | 0.0 | 0.0 | 16 |
| id_officer | Walk | F | 2.10 | 20 | 0.60 | 400 | 0.70 | 1.40 | 0.2 | 0.0 | 45 |
| id_officer | Walk | B | 1.43 | 18 | 0.67 | 400 | 0.43 | 0.86 | 0.0 | 0.0 | 43 |
| id_officer | Walk | L | 1.72 | 14 | 0.64 | 300 | 0.40 | 0.80 | 0.0 | 0.0 | 42 |
| id_officer | Walk | R | 1.72 | 14 | 0.64 | 300 | 0.40 | 0.80 | 0.0 | 0.0 | 42 |
| id_officer | Walk | FL | 2.10 | 12 | 0.67 | 266 | 0.42 | 0.84 | 0.0 | 0.0 | 45 |
| id_officer | Walk | FR | 2.10 | 12 | 0.67 | 266 | 0.42 | 0.84 | 0.0 | 0.0 | 45 |
| id_officer | Walk | BL | 1.43 | 18 | 0.67 | 400 | 0.43 | 0.86 | 0.0 | 0.0 | 43 |
| id_officer | Walk | BR | 1.43 | 18 | 0.67 | 400 | 0.43 | 0.86 | 0.0 | 0.0 | 43 |
| id_officer | Jog | F | 3.05 | 22 | 0.41 | 300 | 1.12 | 2.24 | 0.0 | 0.0 | 63 |
| id_officer | Jog | B | 2.07 | 24 | 0.42 | 333 | 0.83 | 1.66 | 0.0 | 0.0 | 63 |
| id_officer | Jog | L | 2.50 | 20 | 0.40 | 266 | 0.83 | 1.67 | 0.0 | 0.0 | 62 |
| id_officer | Jog | R | 2.50 | 20 | 0.40 | 266 | 0.83 | 1.67 | 0.0 | 0.0 | 62 |
| id_officer | Jog | FL | 3.05 | 16 | 0.44 | 233 | 0.81 | 1.63 | 0.0 | 0.0 | 59 |
| id_officer | Jog | FR | 3.05 | 16 | 0.50 | 266 | 0.81 | 1.63 | 0.0 | 0.0 | 59 |
| id_officer | Jog | BL | 2.07 | 24 | 0.42 | 333 | 0.83 | 1.66 | 0.0 | 0.0 | 63 |
| id_officer | Jog | BR | 2.07 | 24 | 0.42 | 333 | 0.83 | 1.66 | 0.0 | 0.0 | 63 |
| id_officer | Run | F | 4.00 | 22 | 0.41 | 300 | 1.47 | 2.93 | 0.0 | 0.1 | 88 |
| id_officer | Run | B | 2.72 | 24 | 0.37 | 300 | 1.09 | 2.18 | 0.0 | 0.0 | 89 |
| id_officer | Run | L | 3.28 | 20 | 0.35 | 233 | 1.09 | 2.19 | 0.0 | 0.0 | 86 |
| id_officer | Run | R | 3.28 | 20 | 0.35 | 233 | 1.09 | 2.19 | 0.0 | 0.0 | 86 |
| id_officer | Run | FL | 4.00 | 16 | 0.37 | 200 | 1.07 | 2.13 | 0.0 | 0.0 | 87 |
| id_officer | Run | FR | 4.00 | 16 | 0.37 | 200 | 1.07 | 2.13 | 0.0 | 0.0 | 87 |
| id_officer | Run | BL | 2.72 | 24 | 0.33 | 266 | 1.09 | 2.18 | 0.0 | 0.0 | 89 |
| id_officer | Run | BR | 2.72 | 24 | 0.37 | 300 | 1.09 | 2.18 | 0.0 | 0.0 | 89 |
| id_officer | Crouch | F | 2.10 | 18 | 0.72 | 433 | 0.63 | 1.26 | 0.0 | 0.0 | 19 |
| id_officer | Crouch | B | 1.43 | 22 | 0.68 | 500 | 0.52 | 1.05 | 0.0 | 0.0 | 19 |
| id_officer | Crouch | L | 1.72 | 18 | 0.61 | 366 | 0.52 | 1.03 | 0.0 | 0.0 | 19 |
| id_officer | Crouch | R | 1.72 | 18 | 0.72 | 433 | 0.52 | 1.03 | 0.0 | 0.0 | 19 |

## Known gaps, measured

- **Sprint ground contact is longer than the research band.** The sprint is authored at 7.4 m/s on a
  16-frame cycle, which is 200 ms of contact against elite sprinting's 80-110 ms. Shortening it
  means asking the leg for a step it cannot plant, so it is left as an authored choice rather than
  a defect.
- **The armed sets play at the unarmed speed.** Sentinel's `Combat_*` clips and Killshot's `_Pistol`
  clips are measured against the gait they belong to because the graph's speed parameter is shared;
  a dedicated aim gait would need its own blend points before it could be measured on its own terms.
- **The crouch capsule is not gated.** The validator reports the crouched crown against the capsule
  each character ships; the WARDEN archetypes carry no crouch height of their own, so the figure is
  informational there (see `crouch_capsule_slack`).
