# The facility map: plan data, the sheet, and the contract

The runner can open a schematic of the ordnance works — the compound, the four works decks and the
two sub-levels — with his own position and facing on it, the objectives he is on, the extraction pad,
the clearance gates and the pickups he has found. Areas he has not walked are hatched out. This
document is the contract between the level (which owns the geometry) and the map (which draws it), and
it is what the map suite asserts.

## 1. Where the plan lives

`game/scripts/level/facility_plan.gd` (`FacilityPlan`) is the one description of the works' plan. It
holds three tables and nothing else:

| Table | What it is |
|---|---|
| `DECKS` | `{id, code, name, y}` for each deck, top to bottom: `ground` (0 m), `l1` (−8), `l2` (−16), `l3` (−24), `u1` (−32), `u2` (−40). `y` is metres from the pad surface (`LevelParts.FACILITY_ORIGIN.y`). |
| `AREAS` | One row per named space: `{id, deck, code, title, kind, cells, sign, shell?}`. |
| `LINKS` | The vertical circulation: `{kind, at, decks, label}` — stair, shaft, tower, lift. |
| `GATES` | `{id, anchor, deck, title}` — the clearance doors the mission hands out. Their *level* is read from the live `SectorDoor` nodes, never from this table. |

Units. Metres, facility-local: `+x` east, `+z` south, `y` up. A point in the world becomes a plan
point with `p - hooks["origin"]`. `cells` are 4 m kit cells (`FacilityKit.MODULE`), so a cell rect
converts as `Rect2(position * 4, size * 4)`.

**The rects are the layouts' own constants.** `l0_hall` is `FacilityLayout.L0_HALL`,
`l1_admin` is `FacilityLayout.L1_ADMIN`, and the core cells come from
`FacilityLayout.STAIR_A_CELL` / `STAIR_B_CELL` / `SHAFT_CELL`. A room that moves in the layout moves
on the sheet the same commit; there is no second copy of the geometry to fall out of step.

**`sign` is the board the layout hangs on that space** (`RoomBuilder.sign()`). `shell: true` marks a
container that is drawn as an outline around its rooms (the compound's perimeter, the works block)
rather than as a room of its own.

## 2. What the level adds at runtime

`CampaignLevel._sync_map()` hands the HUD map everything the plan cannot know:

```gdscript
map.set_world({
    "origin": hooks["origin"],          # Vector3: the plan's world origin
    "gates": [{id, position, clearance, title}],   # from the live SectorDoor nodes
    "amenities": [{id, position, kind}],           # every pickup the level placed
    "extraction": Vector3,                          # the extraction pad
    "waypoints": [{position, kind, label}],         # the mission's active objectives
})
```

It is called when the level wires the mission, whenever the objective graph changes, and after a
checkpoint restores. The player pose is not passed: the HUD reads the runner's own transform every
frame, so the marker is the real body, not a copy of it.

## 3. Fog of war

`game/scripts/ui/map_reveal.gd` (`MapReveal`) is the explored state: `visited` (area ids) and `found`
(amenity ids). Walking reveals — `HudMap._process` calls `reveal_at_player()` whether or not the sheet
is open — and an area is revealed when the runner comes within 6 m of it (`REVEAL_RADIUS`); an amenity
when he comes within 5 m (`AMENITY_RANGE`).

`MapReveal.reset()` runs once per mission entry. The checkpoint carries the state:

```json
"map": {"areas": ["l0_hall", "gate"], "amenities": ["Medkit_3"]}
```

`MissionDirector.save_checkpoint()` writes it and `apply_checkpoint()` restores it, so a continue puts
the explored sheets back exactly as the checkpoint left them. The suite proves that round trip.

## 4. The two presentations

One system, `HudMap`, opened on `facility_map` (`M` / right stick click) and closed with the same key
or `ESC`:

| Runner | `mode` | Frame |
|---|---|---|
| Neuromancer | `tablet` | A slab in the hand: a bezel with a chin, deck-uplink strip, scanlines, cyan ink. |
| Killshot, Sentinel | `suit` | A visor aperture: chamfered plate, corner brackets, acid ink. |

Both draw the same plan, the same directory (all six decks with how much of each is mapped), the same
section A–A (the deck stack, so "two sub-levels" reads as depth) and the same legend.

## 5. Drawing rules (the style guide's language, not a satellite photo)

- **Each deck is fitted to its own extent.** One shared scale left L3, U1 and U2 as a stamp in the
  corner of the sheet, and the secure deck is the one a player opens the map for. The footer states
  the deck's extent and the scale (`32 × 48 M  //  1:400`), so a sheet still says how big the place is.
- Areas are chamfered outlines with one cut corner; fill is graphite, borders take the kind's colour,
  and the clearance-controlled spaces carry a state rail down their left edge.
- `secure` areas are `safety_orange` with a dark warm fill, `chambers` are `signal_red` on the guide's
  `#140A0B` UNLEASHED fill, and every other room is steel: a sheet of acid-bordered rooms would spend
  the whole frame's signal-colour budget on the plan. The room the runner is standing in takes a
  wash of the presentation's accent, and the marker keeps the full accent.
- Objectives are acid diamonds with the objective's own words; the extraction pad is a boxed square
  labelled `EXTRACT`; gates are barred lines with a `T2`-style clearance chip; amenities are a `+`
  (medkit), a magenta diamond (sector log) and an orange cartridge (magazine).
- Discovered areas are drawn solid and labelled with their deck-local room number (`01`…`08`, so a
  sheet's numbers identify one room each) and name; unknown areas are a dashed footprint with a comb
  running the full height of the room, over a void fill.
- Text is Saira ExtraCondensed for room names, Space Mono for codes and states, all caps, two-digit
  numbers — the same type rules as the rest of the interface. Nothing is set below 10 px at the
  STANDARD scale, which is the floor the guide states.

## 6. Exporting the plan

```sh
game/tools/run_tool.sh export_facility_plan
```

writes `game/resources/mission/facility_plan.json`:

```json
{
  "format": "sector44.facility-plan", "version": 1, "cell": 4.0,
  "axis": {"x": "east", "z": "south", "y": "up"},
  "origin": "facility-local, relative to LevelParts.FACILITY_ORIGIN",
  "decks": [{"id": "ground", "code": "00", "name": "GROUND", "y": 0.0,
             "areas": [{"id": "l0_hall", "code": "01", "title": "ENTRY HALL",
                        "kind": "room", "sign": "SEAL // 01",
                        "cells": [0, 0, 7, 4], "metres": [0.0, 0.0, 28.0, 16.0]}]}],
  "links": [{"kind": "stair", "at": [30.0, 6.0], "decks": ["ground", "l1"], "label": "STAIR A"}],
  "gates": [{"id": "sector_gate", "anchor": "gate_door", "deck": "l1", "title": "STAIR B LOCK"}]
}
```

`cells` are `[x, z, w, h]` in 4 m cells; `metres` is the same rect in metres. Any tool that reads
this file can draw the works without opening the level.

## 7. What the suite checks

`godot --headless --path game res://tests/facility_map_test.tscn` (47 checks):

- **Every named room and sector is on the plan, both ways.** Each plan area with a `sign` matches a
  board the level actually hangs, no two areas claim the same board, and every board in the level is
  either a plan area, a bare room number that exists as a plan `code`, or one of the documented
  stencils in the suite's `DECOR` list. A new room in the level that misses the map fails the build.
- **Every plan area lands inside the sheet's own drawing area** at 1920×1080.
- **The player marker tracks the real transform**: the deck of three real anchors on three decks, the
  marker reading the runner's body position, the projection through the plan's own transform, the
  facing in degrees, and the pixel delta between two places equal to the world delta at the sheet's
  scale.
- **A gated door shows its clearance**: the map's vault gate carries the `SectorDoor`'s own
  `required_clearance` and `clearance_label`.
- **The reveal survives a checkpoint**: explored areas and found amenities round-trip through
  `save_checkpoint` / `load_checkpoint`.

The HUD's layout — every cluster's rect, at 1920×1080 and 1280×720, at all five UI scales — is
asserted by `res://tests/hud_layout_test.tscn` (3027 checks); see `game/ui/README.md`.
