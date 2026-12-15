# Structure kits

Four modular environment kits for SECTOR 44, built in Blender and assembled in Godot. They exist so the
island's facility is not the only architecture in the game: the oil platform, the derelict towers,
the Wardens' facility towers and the futuristic skyline pieces all follow the same graphic-realism
language as [style-guide.md](style-guide.md) and all assemble into real interiors — rooms you can
walk into, corridors, rooftops and vertical routes — rather than solid shells.

## Grids

Each kit is authored on a strict grid, in metres, with the piece origin at the bottom of the piece
and centred on its footprint. Blender is Z-up and the glTF export is +Y up, so a piece that runs
along Blender +Y runs along Godot −Z.

| Kit | id | Module | Level height | Piece count | Traversal |
|---|---|---|---|---|---|
| Oil platform | `oil` | 4.0 m deck | 3.6 m | 35 | deck, cabins, topside mezzanine, catwalk |
| Abandoned towers | `derelict` | 6.0 m bay | 3.6 m | 31 | floors on a stair core, drops, balcony |
| Facility towers | `facility` | 6.0 m bay | 4.5 m | 34 | hall, control room, roof deck, gantry |
| Future structures | `future` | 8.0 m span | 4.5 m | 26 | uplink interior, bridges, tower deck |
| Electric props | `electric` | 2.0 m | — | 6 | placeable sparking hardware |

Doorways are 2.6–3.6 m wide and 2.5–3.5 m tall, stairs are 0.25 m rise over 0.30–0.40 m run (the
controller's 0.46 rad slope limit and 1.7 m mantle ceiling are respected), and every kit ships a
mantle-height ledge so a route can be threaded without stairs.

## Conventions the engine depends on

* **`door_leaf_*`** — a leaf hinged at its own origin, extending along +X, thickness in Z. The
  builder parents it to a node named `Door_Pivot`, so rotating that node about Y swings the door.
  `StructureDoor` is the stock logic (proximity + `interact`); another thread's door logic can
  replace it without touching the mesh.
* **`light_*`** — a luminaire. Kept out of the merged geometry, instanced as a `StructureLight`
  with a real `OmniLight3D`/`SpotLight3D`, so lighting can be dimmed, flickered or killed at
  runtime. The electricity feature stutters the fixtures nearest an arc.
* **`reader_*`, `beacon_*`** — powered panels and signal lights, also kept as their own nodes.
* Everything else is static and is merged per material by `StructureBuilder`, so a whole level is
  a dozen draw calls plus its dynamic props.

## Files

| What | Where |
|---|---|
| Kit authoring library | `art/blender/environment/structures/kitlib.py` |
| Kit build scripts | `art/blender/environment/structures/build_*_kit.py`, `build_electric_props.py` |
| Blender sources | `art/blender/environment/structures/*.blend` |
| World graphics (decals) | `art/scripts/environment/make_structure_decals.py` → `game/assets/environment/structures/decals/` |
| Runtime kits | `game/assets/environment/structures/<kit>/<kit>_kit.glb` |
| Kit tables (colliders, dynamic prefixes) | `game/scripts/structures/structure_kit.gd` |
| Assembly | `game/scripts/structures/structure_builder.gd` |
| Doors / lights | `game/scripts/structures/structure_door.gd`, `structure_light.gd` |
| Electricity | `game/scripts/vfx/spark_arc.gd`, `spark_emitter.gd`, `spark_prop.gd`; `game/scenes/vfx/spark_*.tscn`; `game/scripts/structures/spark_spawner.gd` |
| Showcase levels | `game/levels/structures/*.tscn` (+ `*_level.gd`) |
| Kit boards and contact sheets | `art/blender/environment/structures/render_structures.py`, `art/scripts/environment/make_structure_sheets.py` |
| Tests | `game/levels/tests/structures_smoke.gd` |
| Bench and captures | `game/tools/structures_bench.tscn`, `game/tools/structures_capture.tscn` |

## Rebuilding

```bash
python3 art/scripts/environment/make_structure_decals.py                    # world graphics
blender -b --factory-startup -P art/blender/environment/structures/build_oil_platform_kit.py
blender -b --factory-startup -P art/blender/environment/structures/build_derelict_tower_kit.py
blender -b --factory-startup -P art/blender/environment/structures/build_facility_tower_kit.py
blender -b --factory-startup -P art/blender/environment/structures/build_future_structures_kit.py
blender -b --factory-startup -P art/blender/environment/structures/build_electric_props.py
Godot --headless --path game --import
Godot --headless --path game res://levels/tests/structures_smoke.tscn
```

On a machine without a GPU, render the kit boards with Cycles on the CPU and capture in engine with
software Vulkan:

```bash
blender -b --factory-startup -P art/blender/environment/structures/render_structures.py -- \
    kit=oil out=/tmp/boards views=rows per_row=5 res=1400x600 samples=24
Godot --path game --resolution 1600x900 res://tools/structures_capture.tscn -- \
    scene=res://levels/structures/oil_platform.tscn out=/tmp/views views=all
Godot --path game --resolution 1280x720 res://tools/structures_bench.tscn -- \
    scene=res://levels/structures/oil_platform.tscn frames=120
```

## Traversal metrics

Every showcase is a 100 m-ish loop designed to be walked in 60–120 s: the deck route
(`oil_platform`, 102 m), the tower floors (`derelict_tower`, 112 m), the hall and roof deck
(`facility_tower`, 106 m) and the station-to-tower bridge route (`future_structures`, 101 m). Ladder
climbing is not in the shared controller, so ladders are composition and the walkable route is
stairs, ramps and mantles; every kit still ships caged ladders because every real platform has them.
