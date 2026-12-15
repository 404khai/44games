# Locomotion measurements

The measured table for every gait of every character, taken from the exported `.glb` (the asset the
game plays, not the catalogue's intent) by `art/scripts/validate_locomotion.py`. Regenerate with:

    python3 art/scripts/validate_locomotion.py --md docs/locomotion-metrics.md

`step` is the ground travel of one foot while it is planted; `slide_L` / `slide_R` is how far that
planted sole corner slips across the floor over one stance; `hip_mm` is the pelvis rise and fall
across the cycle. Thresholds: 25 mm accumulated slip per step, 5 mm in any single frame, implied
speed within 3% of the played speed, pelvis travel 10-115 mm, and the crouch crown under the
character's `crouch_height`.

Sentinel is the reference implementation and the only character currently inside every threshold.
The other characters' remaining failures are listed in the pass report.

| character | gait | dir | speed | frames | duty | contact | step | slide L | slide R | hip |
|---|---|---|---|---|---|---|---|---|---|---|
| sentinel | Walk | F | 2.00 | 20 | 0.70 | 466ms | 0.67 | 0.0 | 0.0 | 46 |
| sentinel | Walk | B | 1.36 | 17 | 0.71 | 400ms | 0.39 | 0.0 | 0.0 | 46 |
| sentinel | Walk | L | 1.64 | 14 | 0.71 | 333ms | 0.38 | 0.0 | 0.0 | 44 |
| sentinel | Walk | R | 1.64 | 14 | 0.71 | 333ms | 0.38 | 0.0 | 0.0 | 44 |
| sentinel | Jog | F | 3.10 | 22 | 0.41 | 300ms | 1.14 | 0.0 | 0.0 | 65 |
| sentinel | Jog | B | 2.11 | 23 | 0.43 | 333ms | 0.81 | 0.0 | 0.0 | 66 |
| sentinel | Jog | L | 2.54 | 19 | 0.42 | 266ms | 0.80 | 0.0 | 0.0 | 66 |
| sentinel | Jog | R | 2.54 | 19 | 0.42 | 266ms | 0.80 | 0.0 | 0.0 | 66 |
| sentinel | Run | F | 4.60 | 19 | 0.42 | 266ms | 1.46 | 0.0 | 0.0 | 92 |
| sentinel | Run | B | 3.13 | 21 | 0.33 | 233ms | 1.09 | 0.0 | 0.0 | 92 |
| sentinel | Run | L | 3.77 | 18 | 0.33 | 200ms | 1.13 | 0.0 | 0.0 | 91 |
| sentinel | Run | R | 3.77 | 18 | 0.33 | 200ms | 1.13 | 0.0 | 0.0 | 91 |
| sentinel | Sprint | F | 7.40 | 16 | 0.37 | 200ms | 1.97 | 0.0 | 0.0 | 99 |
| sentinel | Sprint | B | 5.03 | 17 | 0.24 | 133ms | 1.43 | 0.0 | 0.0 | 98 |
| sentinel | Sprint | L | 6.07 | 14 | 0.36 | 166ms | 1.42 | 1.2 | 0.0 | 96 |
| sentinel | Sprint | R | 6.07 | 14 | 0.21 | 100ms | 1.42 | 0.0 | 1.2 | 96 |
| sentinel | Crouch | F | 2.00 | 15 | 0.73 | 366ms | 0.50 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | B | 1.36 | 20 | 0.75 | 500ms | 0.45 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | L | 1.64 | 16 | 0.62 | 333ms | 0.44 | 0.0 | 0.0 | 20 |
| sentinel | Crouch | R | 1.64 | 16 | 0.75 | 400ms | 0.44 | 0.0 | 0.0 | 20 |
| neuromancer | Walk | F | 2.00 | 18 | 0.67 | 400ms | 0.60 | 0.0 | 0.0 | 29 |
| neuromancer | Walk | B | 1.36 | 17 | 0.71 | 400ms | 0.39 | 0.0 | 0.0 | 30 |
| neuromancer | Walk | L | 1.64 | 14 | 0.71 | 333ms | 0.38 | 0.4 | 0.0 | 29 |
| neuromancer | Walk | R | 1.64 | 14 | 0.71 | 333ms | 0.38 | 0.0 | 0.4 | 29 |
| neuromancer | Jog | F | 3.00 | 20 | 0.45 | 300ms | 1.00 | 0.0 | 0.0 | 41 |
| neuromancer | Jog | B | 2.04 | 21 | 0.43 | 300ms | 0.71 | 0.0 | 0.0 | 43 |
| neuromancer | Jog | L | 2.46 | 18 | 0.44 | 266ms | 0.74 | 0.0 | 0.0 | 42 |
| neuromancer | Jog | R | 2.46 | 18 | 0.44 | 266ms | 0.74 | 0.0 | 0.0 | 42 |
| neuromancer | Run | F | 4.50 | 18 | 0.44 | 266ms | 1.35 | 0.0 | 0.0 | 59 |
| neuromancer | Run | B | 3.06 | 20 | 0.30 | 200ms | 1.02 | 0.0 | 0.0 | 58 |
| neuromancer | Run | L | 3.69 | 16 | 0.31 | 166ms | 0.98 | 0.0 | 0.0 | 60 |
| neuromancer | Run | R | 3.69 | 16 | 0.31 | 166ms | 0.98 | 0.0 | 0.0 | 60 |
| neuromancer | Sprint | F | 7.20 | 15 | 0.33 | 166ms | 1.80 | 0.0 | 0.0 | 64 |
| neuromancer | Sprint | B | 4.90 | 16 | 0.37 | 200ms | 1.31 | 2.5 | 2.5 | 65 |
| neuromancer | Sprint | L | 5.90 | 13 | 0.38 | 166ms | 1.28 | 2.7 | 0.0 | 64 |
| neuromancer | Sprint | R | 5.90 | 13 | 0.38 | 166ms | 1.28 | 0.4 | 0.0 | 64 |
| neuromancer | Crouch | F | 2.10 | 14 | 0.79 | 366ms | 0.49 | 0.0 | 0.0 | 12 |
| neuromancer | Crouch | B | 1.43 | 19 | 0.74 | 466ms | 0.45 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch | L | 1.72 | 15 | 0.60 | 300ms | 0.43 | 0.0 | 0.0 | 13 |
| neuromancer | Crouch | R | 1.72 | 15 | 0.73 | 366ms | 0.43 | 0.0 | 3.7 | 13 |
| killshot | Walk | F | 1.80 | 31 | 0.13 | 133ms | 0.93 | 232.5 | 176.9 | 26 |
| killshot | Walk | B | 1.22 | 31 | 0.13 | 133ms | 0.63 | 232.5 | 76.1 | 26 |
| killshot | Walk | L | 1.48 | 31 | 0.13 | 133ms | 0.76 | 252.5 | 126.7 | 26 |
| killshot | Walk | R | 1.48 | 31 | 0.13 | 133ms | 0.76 | 252.5 | 127.0 | 26 |
| killshot | Jog | F | 3.00 | 25 | 0.08 | 66ms | 1.25 | 0.0 | 0.0 | 30 |
| killshot | Jog | B | 2.04 | 25 | 0.08 | 66ms | 0.85 | 0.0 | 0.0 | 30 |
| killshot | Jog | L | 2.46 | 25 | 0.08 | 66ms | 1.02 | 0.0 | 0.0 | 30 |
| killshot | Jog | R | 2.46 | 25 | 0.08 | 66ms | 1.02 | 0.0 | 0.0 | 30 |
| killshot | Run | F | 4.20 | 21 | 0.05 | 33ms | 1.47 | 0.0 | 370.9 | 33 |
| killshot | Run | B | 2.86 | 21 | 0.05 | 33ms | 1.00 | 0.0 | 135.7 | 33 |
| killshot | Run | L | 3.44 | 21 | 0.05 | 33ms | 1.21 | 0.0 | 257.4 | 33 |
| killshot | Run | R | 3.44 | 21 | 0.05 | 33ms | 1.21 | 0.0 | 258.3 | 33 |
| killshot | Sprint | F | 6.60 | 17 | 0.06 | 33ms | 1.87 | 0.0 | 0.0 | 36 |
| killshot | Sprint | B | 4.49 | 17 | 0.06 | 33ms | 1.27 | 0.0 | 0.0 | 36 |
| killshot | Sprint | L | 5.41 | 17 | 0.06 | 33ms | 1.53 | 0.0 | 0.0 | 36 |
| killshot | Sprint | R | 5.41 | 17 | 0.06 | 33ms | 1.53 | 0.0 | 0.0 | 36 |
| scout | Walk | F | 2.40 | 16 | 0.69 | 366ms | 0.64 | 18.5 | 18.5 | 39 |
| scout | Walk | B | 1.63 | 14 | 0.64 | 300ms | 0.38 | 0.0 | 0.0 | 37 |
| scout | Walk | L | 1.97 | 11 | 0.73 | 266ms | 0.36 | 0.1 | 0.0 | 38 |
| scout | Walk | R | 1.97 | 11 | 0.73 | 266ms | 0.36 | 0.0 | 0.0 | 38 |
| scout | Jog | F | 3.70 | 17 | 0.41 | 233ms | 1.05 | 29.1 | 29.6 | 55 |
| scout | Jog | B | 2.52 | 18 | 0.39 | 233ms | 0.75 | 13.6 | 13.6 | 54 |
| scout | Jog | L | 3.03 | 15 | 0.40 | 200ms | 0.76 | 13.7 | 16.4 | 55 |
| scout | Jog | R | 3.03 | 15 | 0.40 | 200ms | 0.76 | 13.7 | 18.7 | 55 |
| scout | Run | F | 5.00 | 16 | 0.44 | 233ms | 1.33 | 15.0 | 15.0 | 76 |
| scout | Run | B | 3.40 | 18 | 0.33 | 200ms | 1.02 | 0.0 | 0.0 | 76 |
| scout | Run | L | 4.10 | 15 | 0.33 | 166ms | 1.02 | 0.0 | 0.0 | 77 |
| scout | Run | R | 4.10 | 15 | 0.33 | 166ms | 1.02 | 0.0 | 0.0 | 77 |
| scout | Crouch | F | 2.40 | 15 | 0.67 | 333ms | 0.60 | 7.3 | 4.2 | 16 |
| scout | Crouch | B | 1.63 | 19 | 0.63 | 400ms | 0.52 | 0.0 | 23.0 | 16 |
| scout | Crouch | L | 1.97 | 15 | 0.53 | 266ms | 0.49 | 0.0 | 0.0 | 16 |
| scout | Crouch | R | 1.97 | 15 | 0.67 | 333ms | 0.49 | 0.0 | 0.0 | 16 |
| gunner | Walk | F | 2.00 | 21 | 0.62 | 433ms | 0.70 | 27.7 | 56.9 | 56 |
| gunner | Walk | B | 1.36 | 18 | 0.67 | 400ms | 0.41 | 0.0 | 0.0 | 55 |
| gunner | Walk | L | 1.64 | 15 | 0.60 | 300ms | 0.41 | 1.0 | 0.0 | 56 |
| gunner | Walk | R | 1.64 | 15 | 0.73 | 366ms | 0.41 | 0.0 | 0.0 | 56 |
| gunner | Jog | F | 2.90 | 22 | 0.41 | 300ms | 1.06 | 34.6 | 34.6 | 80 |
| gunner | Jog | B | 1.97 | 24 | 0.42 | 333ms | 0.79 | 20.4 | 20.4 | 80 |
| gunner | Jog | L | 2.38 | 20 | 0.40 | 266ms | 0.79 | 19.1 | 21.9 | 80 |
| gunner | Jog | R | 2.38 | 20 | 0.45 | 300ms | 0.79 | 21.9 | 19.1 | 80 |
| gunner | Run | F | 3.80 | 23 | 0.30 | 233ms | 1.46 | 12.7 | 0.0 | 113 |
| gunner | Run | B | 2.58 | 26 | 0.35 | 300ms | 1.12 | 0.0 | 0.0 | 112 |
| gunner | Run | L | 3.12 | 21 | 0.38 | 266ms | 1.09 | 1.6 | 0.0 | 113 |
| gunner | Run | R | 3.12 | 21 | 0.38 | 266ms | 1.09 | 1.6 | 0.0 | 113 |
| gunner | Crouch | F | 2.00 | 18 | 0.67 | 400ms | 0.60 | 11.7 | 11.7 | 24 |
| gunner | Crouch | B | 1.36 | 22 | 0.68 | 500ms | 0.50 | 5.5 | 5.5 | 24 |
| gunner | Crouch | L | 1.64 | 19 | 0.53 | 333ms | 0.52 | 0.0 | 24.7 | 24 |
| gunner | Crouch | R | 1.64 | 19 | 0.68 | 433ms | 0.52 | 0.0 | 2.5 | 24 |
| marksman | Walk | F | 2.20 | 20 | 0.65 | 433ms | 0.73 | 8.7 | 8.7 | 39 |
| marksman | Walk | B | 1.50 | 18 | 0.67 | 400ms | 0.45 | 0.0 | 0.0 | 37 |
| marksman | Walk | L | 1.80 | 15 | 0.67 | 333ms | 0.45 | 1.9 | 0.0 | 38 |
| marksman | Walk | R | 1.80 | 15 | 0.67 | 333ms | 0.45 | 0.0 | 0.0 | 38 |
| marksman | Jog | F | 3.30 | 21 | 0.43 | 300ms | 1.15 | 6.7 | 6.6 | 55 |
| marksman | Jog | B | 2.24 | 22 | 0.41 | 300ms | 0.82 | 0.0 | 0.0 | 54 |
| marksman | Jog | L | 2.71 | 18 | 0.39 | 233ms | 0.81 | 0.0 | 0.0 | 54 |
| marksman | Jog | R | 2.71 | 18 | 0.39 | 233ms | 0.81 | 0.0 | 0.0 | 54 |
| marksman | Run | F | 4.40 | 21 | 0.43 | 300ms | 1.54 | 8.2 | 0.0 | 77 |
| marksman | Run | B | 2.99 | 23 | 0.30 | 233ms | 1.15 | 0.0 | 0.0 | 77 |
| marksman | Run | L | 3.61 | 19 | 0.32 | 200ms | 1.14 | 0.0 | 0.0 | 77 |
| marksman | Run | R | 3.61 | 19 | 0.32 | 200ms | 1.14 | 0.0 | 0.0 | 77 |
| marksman | Crouch | F | 2.20 | 17 | 0.65 | 366ms | 0.62 | 2.8 | 33.2 | 16 |
| marksman | Crouch | B | 1.50 | 21 | 0.62 | 433ms | 0.52 | 0.2 | 24.2 | 16 |
| marksman | Crouch | L | 1.80 | 18 | 0.56 | 333ms | 0.54 | 0.0 | 0.0 | 16 |
| marksman | Crouch | R | 1.80 | 18 | 0.67 | 400ms | 0.54 | 0.0 | 0.0 | 16 |
| id_officer | Walk | F | 2.10 | 20 | 0.55 | 366ms | 0.70 | 29.3 | 29.3 | 45 |
| id_officer | Walk | B | 1.43 | 17 | 0.65 | 366ms | 0.40 | 20.4 | 20.4 | 44 |
| id_officer | Walk | L | 1.72 | 14 | 0.64 | 300ms | 0.40 | 18.2 | 19.1 | 42 |
| id_officer | Walk | R | 1.72 | 14 | 0.64 | 300ms | 0.40 | 19.1 | 18.2 | 42 |
| id_officer | Jog | F | 3.10 | 21 | 0.33 | 233ms | 1.08 | 40.0 | 51.8 | 63 |
| id_officer | Jog | B | 2.11 | 22 | 0.41 | 300ms | 0.77 | 54.4 | 54.4 | 63 |
| id_officer | Jog | L | 2.54 | 18 | 0.39 | 233ms | 0.76 | 49.2 | 49.2 | 62 |
| id_officer | Jog | R | 2.54 | 18 | 0.39 | 233ms | 0.76 | 49.2 | 49.2 | 62 |
| id_officer | Run | F | 4.00 | 20 | 0.25 | 166ms | 1.33 | 60.0 | 60.0 | 86 |
| id_officer | Run | B | 2.72 | 23 | 0.30 | 233ms | 1.04 | 81.6 | 95.2 | 89 |
| id_officer | Run | L | 3.28 | 19 | 0.32 | 200ms | 1.04 | 82.0 | 82.0 | 89 |
| id_officer | Run | R | 3.28 | 19 | 0.32 | 200ms | 1.04 | 82.0 | 82.0 | 89 |
| id_officer | Crouch | F | 2.20 | 18 | 0.67 | 400ms | 0.66 | 10.5 | 10.5 | 19 |
| id_officer | Crouch | B | 1.50 | 22 | 0.55 | 400ms | 0.55 | 0.0 | 0.0 | 19 |
| id_officer | Crouch | L | 1.80 | 18 | 0.56 | 333ms | 0.54 | 0.7 | 0.0 | 19 |
| id_officer | Crouch | R | 1.80 | 18 | 0.67 | 400ms | 0.54 | 0.0 | 0.7 | 19 |
