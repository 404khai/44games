# CAPY-44 proof set — ammunition economy and the butt-stroke

Everything here was produced by this thread. The props are Cycles/EEVEE stills from
`art/scripts/props/build_magazines.py`; the gameplay frames are from `scenes/levels/ammo_lab.tscn`
run through Godot's Movie Maker (`--write-movie`, 15 fps, `demo=1 fast=1`) with the **Compatibility**
renderer, because Forward+ renders at about 15 s a frame on this machine's software Vulkan.

## Props

| File | What it shows |
|---|---|
| `rifle_mag_3q.png`, `rifle_mag_side.png`, `rifle_mag_front.png`, `rifle_mag_closeup.png` | The QDC 30-round magazine: curved box, grey feed lips and floorplate, white `QDC` panel, `30`, ordnance-orange band, brass top round, witness slot run. |
| `pistol_mag_3q.png`, `pistol_mag_side.png`, `pistol_mag_closeup.png` | The BLANK SLATE 12-round magazine: light shell, graphite grip stripe, lime spine band, `12`, brass top round. |

Neither magazine has a reference image in `references/`, so there is no side-by-side; both are built
to real scale (rifle 0.205 m, pistol 0.118 m) and priced in the style guide's material language
(flat colour, 2–4 materials, function graphics in the weapon's own type).

## The economy, stage by stage (`economy/`)

| File | Stage |
|---|---|
| `01_pouch.png` | 01 — the pouch: rifle 30 loaded + 60 carried, cap 120 |
| `02_magazine_on_the_deck.png` | 02 — a placed magazine on the deck with its glint and the `TAKE // QDC MAG 30 - 30 RDS` prompt |
| `03_gunshot_kill_drop.png` | 03 — a WARDEN killed by gunfire sheds a magazine at the body (orange `+` glint, `18` rounds left in the rifle) |
| `04_take_the_magazine.png` | 04 — taken: `RIFLE RESERVE 60 -> 90`, HUD `x90` |
| `05_f3_ammo_economy.png` | 05 — F3 readout: `SIDEARM 12 + 024/060`, `QDC RIFLE 18 + 090/120`, live drops and placed magazines, the archetype drop table |
| `06_dry_butt_stroke.png` | 06 — dry butt-stroke: mag and reserve empty (`00 x0`), `ARMOUR SOAKS 19 // POSTURE 100 -> 66 // STAGGERED` |

`ammo_economy.mp4` is the whole 11-second sequence at 1280×720.

The lab rigs one thing for repeatability: the far WARDEN's archetype is duplicated with a 100% drop
chance, so the drop stage always shows. The shipped table (scout 30%, gunner 20%, marksman 25%,
officer 50%) is what `docs/ammo-economy.md` documents and what the F3 panel reads.
