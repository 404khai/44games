# The works: compound, perimeter fence and sub-levels

The facility is not one building with a yard: it is a walled ordnance works, 96 × 56 m of compound
around the four-storey block, with two service decks under it. Everything is assembled from the same
4 m facility kit as the block, and everything the mission and the parkour need is published as an
anchor hook.

| Area | Extent (metres, from `LevelParts.FACILITY_ORIGIN`) | Height |
|---|---|---|
| Compound | x −32 … 64, z −16 … 40 | ground, y 0 |
| Works (the original block) | x 0 … 36, z 0 … 32 | y 0 to −24 (L0–L3) |
| Motor pool annex | x −32 … −12, z 0 … 20 | y 0, 4 m |
| Boiler-house annex | x 44 … 64, z 0 … 20 | y 0, 4 m plus 18 m stacks |
| Lift headframe | x 40 … 44, z 32 … 36 | y 0 … 14 |
| **U1 service deck** | x 36 … 64, z 16 … 36 | y −32 |
| **U2 secure deck** | x 36 … 68, z 16 … 32 | y −40 |

Cell (i, j) of the grid covers x ∈ [4i, 4i+4], z ∈ [4j, 4j+4]; `LevelParts.FACILITY_ORIGIN` is
(100, 18, 122), so a local point is `origin + local`.

## The compound

* **Perimeter**: poured wall (`perimeter_wall_4x4`, 5 m with a coping and hazard band) on the west,
  east and south edges and the flanks of the north edge; fence on the north edge where the guards
  need to see the approach. Service gate (`fence_gate_4m`) at x 8–12, a guard post on each side,
  stencilled `GATE 02 // SERVICE` and the unit `L96`.
* **Roads**: a north avenue across the gate, an east avenue past the boiler house and a south
  service avenue to the motor pool, laid as `road_4x4` tiles with hazard centre lines over the
  poured paving.
* **Services**: `cable_trench_4m` runs along the north wall and down the east yard, `gantry_4m`
  frames carry `conveyor_4m` and `pipe_bundle_4m` runs overhead at 5.4–6 m, two 18 m stacks over the
  boiler house, a fuel farm in the south-west corner.
* **Light**: five `floodlight_mast` masts with real spots aimed into the yard, plus wall lamps along
  the north face. The compound is lit like a working site at night, not a flat wash.
* **Insertion apron**: the drop lands on a poured plate outside the north fence at compound level
  (`hooks["drop"]`, `hooks["insertion"]`), 9 m clear of the wire, in reed clumps and umbrella pines,
  with the gate 12 m west and the burst crate stack 9 m east — so the first thing the runner does is
  look up at the wall and pick a way over it. Two courses of footing carry the plate down to the
  ground that falls away north of the pad.
* **Anchors**: `compound_gate`, `gate_line`, `fence_ladder`, `fence_climb`, `fence_burst`,
  `fence_walk`, `drop`, `insertion`, `yard`, `south_yard`, `motor_pool`, `motor_door`, `plant`,
  `lift_head`, `lift_shaft`, `west_link`.

## The fence, and the three ways over it

One bay is 4 m of fence at 4.3 m with 18 bars and four wire courses, an angled outrigger top
(`fence_arm_4m`, +0.9 m at 38°, leaning away from the compound), and an interior guard walkway
(`fence_walk_4m`, 2 m deep at 4.05 m on gantry feet with a handrail). The walkway is where a Warden
is posted (`fence_walk` encounter). `FenceLine` lays runs of bays and returns an anchor per bay, so a
level can build more fence without touching the kit.

| Route | How | Published stat it uses | Asserted |
|---|---|---|---|
| Ladder | `fence_ladder_4m` on the outside face, `ClimbSurface` of kind LADDER, 4.55 m | `ladder_speed` 1.9 m/s, `climb_max_height` 3.4 m, `mantle_max_height` 2.35 m | `facility_smoke.gd`: `climbed("ladder")`, lands on the walkway at 4.05 m |
| Free climb | the mesh bay itself is a WALL `ClimbSurface` 3.4 m tall | `climb_speed` 1.45 m/s, `climb_max_height` 3.4 m | `climbed("wall")`, mantle onto the walkway |
| Thruster burst | 1.2 m crate stack outside an arm bay, sprint jump plus one charge | `jump_velocity` 5.0 (apex 1.27), `thruster_up` 7.2 × 1.18 sprint, `thruster_coast_gravity` 0.85 | charge spent, apex 8.79 m, lands 11 m inside |

Two details make the climbs work and are load-bearing:

* the fence **panel collider stops at 3.9 m** while the posts and rails run to 4.3 m, so a climb
  that tops out at 3.4–3.8 m can mantle the 4.05 m walkway *over* the panel it just climbed;
* the **outrigger has no collider**. It is three wires and a spike comb in the air; a mid-air
  collider there caught a burst that had already cleared the fence, and caught ledge grabs on nothing.

## The sub-levels

The descent runs on three connectors:

* **the existing vertical shaft** (L0 ↔ L2), continued as the service drop from the core deck to the
  service deck: four 2 m catwalk steps, two crates for feet, and a pipe run flagged as a PIPE
  `ClimbSurface` (3.4 m per attach);
* **the stair tower** (`x 28…36, z 24…32`): switchback flights of 0.25/0.40, from the core deck down
  to the service deck and on to the secure deck, with a depth stencil at each landing;
* **the lift**: a shaft from the yard down to the core deck, a working car with call volumes at each
  stop (`ServiceLift`), and the headframe that makes the way down readable from anywhere in the
  compound.

`U1 service` is water, power and cable: a pump hall with a standing pool and four pump skids, a power
room with the transformer bank and ceiling sparks, a 16 m gallery under cable trays and ducts, a sump
room with the shaft landing. Ceilings are 3.0 m, walls are `wall_4x4_low`, the light is strips and
practicals, and the deck is wet: pools, drips and spark emitters.

`U2 secure` is containment: a vault anteroom with the disc door standing open behind the sector
airlock, a records room, a containment hall with three cell fronts, and the bomb chamber — the charge
now sits at −40 m, in a 3.6 m chamber with one warm light and hazard everywhere. Ceilings are 3.0 m
(3.6 in the chamber).

## Objectives and clearance

The charge's hooks (`bomb`, `chamber`) moved from the old L3 chamber to the secure deck, so the
mission graph's `bomb_chamber` trigger, marker and carry all land there without changing the graph.
`descend_levels` now counts three decks on real landings: SEC-02 (−8), the industrial hall (−16) and
the service deck (−32). The secure deck's airlock is a `SectorDoor` with `required_clearance = 2`, so
**the chip WD-00 carries is what opens the way to the charge**; it refuses a runner without it and
accepts T2 (`facility_smoke.gd` asserts both). Checkpoints: APRON, SEC-02, SERVICE DECK, SECURE DECK.

## Cost

Measured headless (triangle counts summed over the merged geometry and lights counted as nodes) and
in engine with lavapipe (software Vulkan, so frame times say nothing about a GPU; see the report).

| Area | Triangles | Lights | Merged meshes |
|---|---|---|---|
| Works (L0–L3) | 672,896 | 87 | 105 |
| Compound | 261,080 | 20 | 20 |
| Sub-levels | 123,628 | 36 | 70 |
| **Total** | **1,057,604** | **143** | **195** |

The sub-levels are the cheap area on purpose: they are enclosed, so their cost is triangles and
lights with no distance geometry, and their lighting is strips plus a handful of shadowed spots.

## Rebuilding and checking

```bash
blender -b --factory-startup -P art/blender/environment/facility/build_facility_kit.py
godot --headless --path game --import
godot --headless --path game res://levels/tests/facility_smoke.tscn
godot --headless --path game res://levels/tests/level_smoke.tscn
xvfb-run -a godot --path game --resolution 1600x900 res://scenes/levels/facility_capture.tscn \
    -- --capture --out /tmp/facility_shots
xvfb-run -a godot --path game --resolution 1600x900 res://scenes/levels/facility_capture.tscn \
    -- --playthrough --out /tmp/facility_route --seconds 40
```
