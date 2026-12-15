## One quickhack, as data. The library is a folder of these under
## game/resources/hacking/quickhacks/, loaded in filename order, so a new hack is a new file.
##
## Every quickhack is paid for out of the cyber sight's bandwidth pool, takes a cast time while the
## runner keeps the target locked, and carries a trace weight: traceable hacks raise the sector's
## counter-intrusion when they land. `cooldown` is what stops the cheap ones being spammed.
class_name QuickhackDefinition
extends Resource

@export var id: StringName = &"short_circuit"
@export var hack_name := "SHORT CIRCUIT"
@export var code := "QH-01"
## Two-digit index printed outside the list row.
@export var index := 1
## One glyph for the list icon: geometric, mono, no artwork needed.
@export var icon := "\u03df"
@export var description := ""
## Bandwidth taken from the pool when the cast starts.
@export var bandwidth := 18.0
## Seconds the target must stay locked for the cast to land.
@export var cast_seconds := 0.6
## Counter-intrusion weight added on landing (0 = silent).
@export var trace := 0.15
## Seconds before this hack can be aimed again.
@export var cooldown := 4.0
## Metres. The lock breaks outside this.
@export var reach := 16.0
@export var damage := 65.0
## Seconds the target is stunned / staggered.
@export var stun := 3.5
## Seconds the target's sensors are blinded (it loses the runner). 0 = none.
@export var blind := 0.0
## Seconds the visual effect lingers on the target.
@export var duration := 1.2
## Contagion-style spread: radius and payload for nearby enemies.
@export var spread_radius := 0.0
@export var spread_damage := 0.0
@export var spread_stun := 0.0
## Accent for the row, the beam and the burst.
@export var colour := Color("#FF1E9E")
## Damage type handed to the combat system. "shock" stuns; "thermal" and "viral" are flavour.
@export var damage_type: StringName = &"shock"


func is_traceable() -> bool:
	return trace > 0.0


func is_contagion() -> bool:
	return spread_radius > 0.0


static func load_all() -> Array[QuickhackDefinition]:
	var out: Array[QuickhackDefinition] = []
	var dir := DirAccess.open(QuickhackDefinition.library_path())
	if dir == null:
		return out
	var files := Array(dir.get_files())
	files.sort()
	for file in files:
		if not String(file).ends_with(".tres"):
			continue
		var resource := load(QuickhackDefinition.library_path() + "/" + String(file))
		if resource is QuickhackDefinition:
			out.append(resource)
	out.sort_custom(func(a, b): return a.index < b.index)
	return out


static func library_path() -> String:
	return "res://resources/hacking/quickhacks"


## Every quickhack as a fresh copy, for tests that mutate one.
static func instances() -> Array[QuickhackDefinition]:
	return load_all()
