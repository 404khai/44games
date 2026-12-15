# Hacking layer contracts

The Neuromancer's hacking is a layer on top of everyone else's systems, not a fork of them. This
document is the contract: what the hacking layer **provides**, and what it **requires** from combat,
AI, mission systems, the level kit and the controller. Every binding is duck-typed, and every
optional call has a documented fallback, so a level with no hacking code still runs and a hacking
level runs before the combat thread has landed.

Everything here lives under `game/scripts/hacking/`, `game/scenes/hacking/` and
`game/resources/hacking/`. The lab at `game/scenes/hacking/hacking_lab.tscn` places every
hackable the brief asks for and is the reference for a level thread.

---

## 1. Module map

| File | Role |
|---|---|
| `hack_types.gd` | `Kind`, `NodeState`, `Failure` enums, per-kind time/risk/reach/colour, HUD text |
| `hack_definition.gd` | a hack's tuning as a Resource (`resources/hacking/hacks/`) |
| `hackable_node.gd` | the component: identity, sector, signal, consequence, persistence |
| `hack_network.gd` | the sector graph, links, routing through compromised relays |
| `signal_model.gd` | distance falloff plus three-ray occlusion, with surface tolerance |
| `faraday_zone.gd` | shielded volume that refuses links across its boundary |
| `hacknet.gd` | world state + event bus: compromised set, alerts, trace, grid power, jam window |
| `cyber_sight.gd` | the held optical mode: bandwidth pool, lock-on, quickhack casting |
| `cyber_sight_visuals.gd` | geometry-derived wireframe cages on enemies and hackables |
| `geometry_outline.gd` | builds a cage mesh from an object's real mesh bounds |
| `quickhack_definition.gd` | one quickhack as data (`resources/hacking/quickhacks/`) |
| `quickhack_effects.gd` | applies a quickhack through the combat contract; the public `apply_damage` |
| `cyberdeck.gd` | the two-handed deck: reachable graph, sessions, risk, feeds |
| `cctv_feed.gd` | the camera feed viewport, panning, contact boxes and tagging |
| `tablet_ui.gd` | map / network / intel / log, usable while moving |
| `cloak.gd` | near-invisibility, shared bandwidth, AI-readable visibility |
| `weapons/dagger.gd` | light melee, backstab takedown, draw/stow |
| `tendril_lash.gd` | the signature attack: the travelling wire bundle, its shock, chain and counters |
| `hacker_rig.gd` | owns the devices, routes input, holds the runner to the deck stance and the lash |
| `characters/tendril_bundle.gd` | the wire device: port, strand solver, crackle (with the character layer) |
| `hack_input.gd` | runtime input registration (no `project.godot` edit) |
| `hack_debug_overlay.gd` | F3 debug draw of the whole network |
| `hud/*` | bandwidth bar, quickhack list, target scan panel, network view, deck panel |
| `lab/hacking_lab.gd` | the verification level |
| `world/*` | the world-side actors: camera, door, turret, grid, uplink, drone, WIP WARDEN |

## 2. What the layer provides (read this if you own AI, mission or HUD)

### Groups

| Group | Node kind | Who joins |
|---|---|---|
| `hackable` | `HackableNode` | every hackable component |
| `hack_network` | `HackNetwork` | one per level |
| `enemies` | any actor | **your** enemies (the layer only reads) |
| `security_cameras` | `SecurityCamera` | the layer's cameras |
| `faraday_zones` | `FaradayZone` | the layer's shielded volumes |
| `sector_lights_<SECTOR>` | `Light3D` | level lights a grid cut should kill |
| `objective_markers` | `Node3D` | **your** markers (the tablet draws them if present) |

### `Hacknet` (state + bus)

```gdscript
Hacknet.satellite_jammed() -> bool          # no reinforcements, no alarm escalation
Hacknet.satellite_seconds_left() -> float
Hacknet.sector_powered(sector: StringName) -> bool
Hacknet.dark_sectors() -> Array
Hacknet.alert_level(sector: StringName) -> int      # 0 quiet .. 3 lockdown
Hacknet.pending_alert(sector: StringName) -> int    # steps a jam is holding back
Hacknet.trace(sector: StringName) -> float
Hacknet.compromised_nodes() -> Dictionary           # node_id -> true
Hacknet.is_compromised(node_id: String) -> bool
Hacknet.intel() -> Dictionary                       # tablet enemy intel
```

Signals (connect with `Hacknet.ensure().<signal>.connect(...)`):

| Signal | Fires when |
|---|---|
| `hack_completed(node, seconds)` | a deck hack landed |
| `hack_started(node, seconds)` | a session began |
| `hack_failed(reason, node)` | an attempt or session failed (`HackTypes.Failure`) |
| `node_compromised(node)` / `node_restored(node)` | a node changed hands |
| `alert_changed(sector, level)` | counter-intrusion escalated or was cleared |
| `satellite_jam_changed(jammed, seconds_left)` | the uplink window opened or closed |
| `sector_power_changed(sector, powered)` | a grid cut or restore |
| `enemy_overloaded(enemy)` | a quickhack or the dagger landed |
| `intel_added(intel)` | a contact was scanned or tagged |

Two rules the layer guarantees:

1. **A jammed uplink blocks alarm escalation.** `Hacknet.raise_alert()` called while
   `satellite_jammed()` is true queues the steps in `pending_alert()` and releases them when the
   uplink returns. Mission systems get one `alert_changed` per step when it lands, so the mission
   chain does not have to special-case the jam.
2. **A grid cut is the sector's power.** Nodes with `power_required` go `NodeState.OFFLINE`, turrets,
   readers and drones on that sector stop, doors fail open, and `sector_power_changed` is emitted for
   the level to darken through its lighting preset.

## 3. What the layer requires (contracts it calls into)

### 3.1 Enemies (`group: enemies`)

```gdscript
# required (one of these names)
apply_damage(amount: float, type: StringName, source: Node, at: Vector3) | take_damage | damage
# optional, used when present
stun(seconds: float)                 # stun to at least `seconds`, never stacks below it
blind(seconds: float)                # drops the sensor lock, the AI handles what "blind" means
hack_intel() -> Dictionary           # {name, archetype, affiliation, abilities[], threat, hp, max_hp, state}
get_hack_target_position() -> Vector3# where the beam, cage and dagger attach
hack_effect(id: StringName, seconds: float, colour: Color)  # optional reaction hook
is_alive                             # property or method
suspicion: float                     # optional, read by the dagger's backstab gate
alerted: bool                        # optional, read by the dagger's backstab gate
```

Damage types the hacking layer sends: **`shock`** (quickhacks, the short circuit and the tendril
lash — by contract shock stuns, and enough of it destroys), **`blade`** (the dagger), `optical`
(sensor blind's token damage), `viral` (contagion's payload).

An actor may also refuse the lash's current outright, which is the readable "this target is
shielded" counter:

```gdscript
is_shock_shielded() -> bool     # optional: true makes the wires flare and do nothing
shock_shielded: bool            # or the same as a property
```

The layer never deletes or hides an enemy; it only applies damage, stun and blind. It also reads
`centre`/`get_hack_target_position()` for aiming, and tolerates an enemy with no collider (the sight
targets by angle and line of sight, not by physics query).

`world/lab_enemy.gd` is a complete reference implementation of this contract, including the
suspicion model the cloak relies on. Replace it with the combat actor and nothing in the layer
changes.

### 3.2 The runner (`group: player`)

| Requirement | Used for |
|---|---|
| `camera_rig.camera` (`Camera3D`) | aim cone, reticle, sight ray origin, feed panning target |
| `camera_rig.snap_to(yaw, pitch)` | only in tests and captures |
| `action_triggered(action)` signal | `fire` breaks the cloak and executes; `melee` swings the dagger; `weapon_swap` stows it |
| `velocity: Vector3` | the deck stance clamps it; the cloak reads speed |
| `is_aiming` | melee picks stab over slash |
| `model_root` | device mounts, cloak shells, dagger hand |
| `animation_tree` (optional) | `parameters/conditions/melee`, `parameters/melee/variant` (0 slash, 1 stab, 2 takedown) |

No player script changes are needed. Speeds are clamped from outside in `HackerRig._physics_process`
while the deck is out, so the controller stays character-agnostic.

### 3.3 Level and world

```gdscript
# optional on the level root, used for sector lookups (defaults to "A")
sector_at(point: Vector3) -> StringName
```

| Actor | Required methods the layer calls | Notes |
|---|---|---|
| Door / blast door | `open()`, `set_locked(false)`, `unlock()` | `ClearanceGate.open()` already satisfies this |
| Turret | `set_powered(false)`, `disarm()` | or implement `hack_compromise(node)` |
| Camera | `take_feed()`, `set_powered(false)` | the layer's own cameras implement `hack_compromise` |
| Anything | `hack_compromise(node)` / `hack_restore(node)` | highest priority, used by the layer's actors |

Any receiver may instead connect to `sector_power_changed`, `node_compromised` or `alert_changed`
and do whatever it likes; the layer's actors do both.

### 3.4 Other threads' hooks the layer uses when present

| Present | The layer does |
|---|---|
| `VFXSpawner.instance` with `spawn_sword_trail` | the dagger plays the sword trail on a swing |
| `VFXSpawner.instance` | nothing else — the layer's electrical effects are its own (`hack_vfx.gd`) |
| `ShadowGate`-style lighting preset | the lab darkens by hiding `sector_lights_<SECTOR>` and scaling the environment |
| `ObjectiveMarker` in `objective_markers` | the tablet's map draws objective rings |
| AnimationTree with the weapon parameter names | the dagger sets them; missing ones are skipped silently |

## 4. Level-thread workflow

1. **Place actors.** `SecurityCamera`, `SecurityDoor` (`heavy = true` for a blast door),
   `SecurityTurret`, `SecurityDrone`, `PowerGrid`, `SatelliteUplink` each register their own
   `HackableNode`. Set `sector` and the label; the rest is tuned by the kind table.
2. **Or place a bare `HackableNode`** beside anything else (a level-thread door, a lift, a fan) and
   point `receiver_path` at it. The per-kind fallback names in §3.3 are tried in order.
3. **Add one `HackNetwork`** node to the level. `auto_link_radius` (default 28 m) meshes nodes; set
   `require_los_for_links` if the mesh must respect walls.
4. **Add a `FaradayZone`** anywhere a room must refuse the deck. It is an `Area3D` with a box shape;
   nothing else to configure.
5. **Tag the lights** a grid cut should kill with `sector_lights_<sector>`.
6. **Check it in play:** F3 draws the graph — nodes, mesh links, live signal per node, sectors,
   alert and trace. A missing link shows as a gap in the graph, and `HackTypes.signal_text()` on the
   label shows why.
7. **Drop `HackerRig`** under the player (or set `player_path`). It brings the sight, deck, tablets,
   HUD, cloak, dagger and debug draw with it. Nothing else is needed.

Tuning lives in resources so it never needs a code change:
`resources/hacking/quickhacks/*.tres` (bandwidth, cast time, trace weight, cooldown, damage, stun,
blind, contagion spread) and `HackDefinition.for_kind()` (per-kind time, risk, reach) assignable per
node in the inspector.

## 5. Input

Registered at runtime by `HackInput.ensure()`; an action already in `project.godot` wins, so the
controller thread can move any of these whenever it likes.

| Action | Default | Meaning |
|---|---|---|
| `cyber_sight` | hold **X** | quickhack layer |
| `tendril_lash` | tap **H** (pad dpad-right) | the tendril lash (the runner's signature attack) |
| `cyberdeck` | hold **V** | deck network + hacks + CCTV feed |
| `tablet` | hold **T** | tablet |
| `hack_cloak` | tap **Z** | cloak on/off |
| `fire` | LMB | execute quickhack / run hack / tag in the feed |
| `interact` | E | tag target / add waypoint / tag contact |
| `reload` | R | help on the sight / cycle feed camera / clear waypoints |
| `melee` | F | dagger |
| `weapon_swap` | 1 | stow the dagger |
| `hack_select_1..5`, `hack_next/prev` | `F5`-`F9`, `[` `]` | quickhack and node selection |
| `hack_debug` | F3 | network debug draw |

## 6. Failure states

`HackTypes.Failure` is the single vocabulary for every refusal, and every one has a HUD line and a
mono diagnosis (`failure_text()`, `failure_code()`): `NO_TARGET`, `OUT_OF_RANGE`, `BLOCKED`
(occluded, no relay), `FARADAY`, `NO_BANDWIDTH`, `TRIPPED`, `COOLING`, `INTERRUPTED`,
`ALREADY_DONE`. The sight, the deck and the feed all report through it instead of silently doing
nothing.

## 7. Persistence

A node's identity is `HackableNode.node_id`, defaulting to its scene path. `Hacknet` keeps the
compromised set, so a node stays ours across a `HackNetwork.refresh()`, a door that re-links, or a
level that re-instantiates the same nodes. `Hacknet.reset()` clears the world for a new run.
