## One node of the mission graph: display copy, dependencies, completion conditions and the
## world marker that points at it. Authored in a MissionDefinition resource, never in code.
class_name ObjectiveDefinition
extends Resource

enum Kind { REACH, CLEARANCE, DESCEND, TAKEDOWN, RETRIEVE, CARRY, EXTRACT, COLLECT, SIDE }

@export var id: StringName = &""
## ALL CAPS log line, e.g. "RECOVER THE ID CHIP".
@export var title := ""
## Lowercase mono line under the title, Marathon lore register.
@export var detail := ""
@export var kind: Kind = Kind.REACH
## Objectives that must be COMPLETE before this one leaves LOCKED.
@export var depends_on: Array[StringName] = []
## Items the runner must be holding for a completion report to be accepted.
@export var required_items: Array[StringName] = []
## Units of progress needed. 1 completes on the first report.
@export var required_count := 1
@export var optional := false
## Clearance level the runner gains when this objective completes (CLEARANCE objectives).
@export var clearance_level := 0
## Group tag the level uses to point a marker at this objective.
@export var marker: StringName = &""
## Shown in the HUD when the objective needs a second attempt.
@export var retry_hint := ""
## Shown in the HUD if the objective fails.
@export var fail_message := ""
## Fails when the runner dies while it is active (chip left on a body, charge abandoned).
@export var volatile := false


## Two-digit log index in the style guide's language, e.g. "03".
func code(index: int) -> String:
	return "%02d" % index


func kind_label() -> String:
	match kind:
		Kind.REACH:
			return "MOVE"
		Kind.CLEARANCE:
			return "ACCESS"
		Kind.DESCEND:
			return "DESCEND"
		Kind.TAKEDOWN:
			return "TAKEDOWN"
		Kind.RETRIEVE:
			return "RETRIEVE"
		Kind.CARRY:
			return "CARRY"
		Kind.EXTRACT:
			return "EXFIL"
		Kind.COLLECT:
			return "COLLECT"
		_:
			return "SIDE"
