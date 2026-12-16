## The blend every seam in a runner's animation graph uses, in one table.
##
## A state machine's crossfade is a number nobody can read from the graph, so the four graph builders
## used to hardcode one (`0.16` core to core, `0.08` into a one-shot, `0.18` out). That is a default,
## not a decision: it spends as long folding a walk into a jog as it does dropping a body, and it
## cannot say that a landing has to hit on the impact frame while a stand-to-crouch has to be made of
## weight.
##
## This module is the decision, by *kind of change* rather than by pair, with per-pair overrides where
## a specific seam needs its own timing. Every builder (`build_*_anim_graph.gd`) and the smoothness
## probe reads it, so the graph, the measurement and the published table cannot disagree.
##
## The curve: Godot's `AnimationNodeStateMachineTransition.xfade_curve` and `AnimationNodeSync`'s
## blend curves take a `Curve` in the 0..1 domain, so the shape travels with the transition instead of
## being assumed linear. `SNAP` is a hard cut (a hit, a death, a foot meeting the floor); `EASE_OUT`
## spends most of the fade early and settles late (landings, halts, aim); `EASE_IN_OUT` is a weight
## shift (gaits, stance changes).
class_name AnimTransitionPlan
extends RefCounted

enum Kind {
	LOCO,      ## a moving base state: locomotion, combat_move, tablet, cloak and the AI's move states
	CROUCH,    ## any crouched base state
	AIM,       ## weapon up: an aim stance, a raised guard
	AIR,       ## airborne: jump, freefall
	LAND,      ## a landing one-shot
	TRAVERSAL, ## vault, mantle, dive, slide, climb, hang, thruster
	ACTION,    ## an attack, a parry, a reload, a fire
	REACTION,  ## a hit, a stagger, a flinch
	DEATH,     ## a death
}

## Blend length by (from kind, to kind), milliseconds. Absent pairs fall back to `DEFAULT_MS`.
static var FADE_MS := {
	# Gaits: short. A step is a weight shift, and a long fade between two cycles reads as a skip.
	[Kind.LOCO, Kind.LOCO]: 80,
	# Leaving the ground. A hand hangs by the hip in a walk and is up by the ear in the air: about
	# half a metre, which at 30 fps cannot be crossed in three frames without the arm teleporting.
	# 180 ms is the shortest that keeps a hand under ~0.1 m a frame; the authored air entry clip takes
	# the same beat and puts the hips on the arc the fade cannot.
	[Kind.LOCO, Kind.AIR]: 260,
	[Kind.CROUCH, Kind.AIR]: 260,
	# Touching down: the landing clip's first frame is the impact, so the body is already arriving.
	[Kind.AIR, Kind.LAND]: 120,
	# Stance changes are made of weight.
	[Kind.LOCO, Kind.CROUCH]: 220,
	[Kind.CROUCH, Kind.LOCO]: 240,
	[Kind.LOCO, Kind.AIM]: 260,
	[Kind.AIM, Kind.LOCO]: 280,
	[Kind.CROUCH, Kind.AIM]: 240,
	[Kind.AIM, Kind.CROUCH]: 260,
	# Armed actions read out of the aim. A shot leaves at once, but the *body* still has to travel
	# from the ready pose, so the fade is short rather than instant.
	[Kind.AIM, Kind.ACTION]: 150,
	[Kind.ACTION, Kind.AIM]: 220,
	[Kind.LOCO, Kind.ACTION]: 180,
	[Kind.ACTION, Kind.LOCO]: 200,
	[Kind.CROUCH, Kind.ACTION]: 130,
	[Kind.ACTION, Kind.CROUCH]: 200,
	[Kind.ACTION, Kind.ACTION]: 70,
	# Traversal is scripted by the controller and has to land on its own timing.
	[Kind.LOCO, Kind.TRAVERSAL]: 140,
	[Kind.TRAVERSAL, Kind.LOCO]: 200,
	[Kind.AIR, Kind.TRAVERSAL]: 100,
	[Kind.TRAVERSAL, Kind.AIR]: 120,
	# Reactions are impact: they arrive at once and leave in their own time.
	[Kind.LOCO, Kind.REACTION]: 110,
	[Kind.AIM, Kind.REACTION]: 100,
	[Kind.CROUCH, Kind.REACTION]: 70,
	[Kind.REACTION, Kind.LOCO]: 220,
	[Kind.REACTION, Kind.AIM]: 200,
	[Kind.REACTION, Kind.CROUCH]: 220,
	[Kind.REACTION, Kind.REACTION]: 80,
	# Deaths are final: a cut, not a blend.
	[Kind.LOCO, Kind.DEATH]: 130,
	[Kind.AIM, Kind.DEATH]: 150,
	[Kind.CROUCH, Kind.DEATH]: 70,
	[Kind.REACTION, Kind.DEATH]: 120,
	[Kind.LAND, Kind.DEATH]: 50,
}

const DEFAULT_MS := 140.0

## Pairs that need something other than their kind's default. Keys are `"from->to"` state names.
const OVERRIDES_MS := {
	# the long reward seams: coming out of a corpse, drawing a sword, sheathing one
	"get_up->locomotion": 220,
	"knockdown->get_up": 90,
	"draw->combat_move": 200,
	"sheathe->locomotion": 200,
	"sheathe->combat_move": 200,
	# air to ground on the hard landing: the body has to be flat before the settle starts
	"air->land_hard": 90,
	"air->land_soft": 130,
	# slide is a one-shot whose first frame is already low: a long fade lifts the rig back up
	"crouch->slide": 200,
	"locomotion->slide": 170,
	"slide->locomotion": 180,
	"slide->crouch": 180,
	"locomotion->crouch": 220,
	"crouch->locomotion": 240,
	"jump->air": 90,
	"air->jump": 60,
	# combat: the combo has to be tight or it reads as separate swings
	"attack_l1->attack_l2": 60,
	"attack_l2->attack_l3": 60,
	"attack_l3->attack_l1": 60,
	"combat_move->attack_l1": 80,
	"combat_move->find_parry": 60,
	"combat_move->parry": 60,
	# the intro hands the body from the bay to the dive: the freefall blend is authored, the state
	# handover only has to not lift the rig
	"freefall->air": 120,
	# warden aim
	"locomotion->aim": 260,
	"aim->locomotion": 280,
	"aim->fire": 150,
	"fire->aim": 200,
	"aim->raise": 120,
	"aim->lower": 160,
	"locomotion->raise": 130,
	"lower->aim": 130,
	"aim->reload": 90,
	"reload->aim": 120,
	"aim->reload_empty": 90,
	"reload_empty->aim": 120,
	"crouch->aim": 140,
	"aim->crouch": 160,
}

## Transition curves. Any pair not listed takes its kind's curve.
static var CURVE := {
	[Kind.LOCO, Kind.LOCO]: &"ease_in_out",
	[Kind.LOCO, Kind.CROUCH]: &"ease_in_out",
	[Kind.CROUCH, Kind.LOCO]: &"ease_out",
	[Kind.LOCO, Kind.AIM]: &"ease_out",
	[Kind.AIM, Kind.LOCO]: &"ease_in_out",
	[Kind.AIR, Kind.LAND]: &"ease_out",
	[Kind.LOCO, Kind.AIR]: &"ease_out",
	[Kind.AIR, Kind.DEATH]: &"snap",
	[Kind.REACTION, Kind.DEATH]: &"snap",
	[Kind.LOCO, Kind.DEATH]: &"ease_out",
	[Kind.AIM, Kind.DEATH]: &"ease_out",
	[Kind.CROUCH, Kind.DEATH]: &"ease_out",
	[Kind.AIM, Kind.ACTION]: &"ease_out",
	[Kind.ACTION, Kind.AIM]: &"ease_out",
	[Kind.LOCO, Kind.REACTION]: &"ease_out",
	[Kind.REACTION, Kind.LOCO]: &"ease_in_out",
	[Kind.REACTION, Kind.ACTION]: &"ease_out",
	[Kind.ACTION, Kind.LOCO]: &"ease_in_out",
}

const CURVE_OVERRIDES := {
	"air->land_hard": &"snap",
	"locomotion->slide": &"ease_in_out",
	"slide->locomotion": &"ease_out",
	"locomotion->crouch": &"ease_in_out",
	"crouch->locomotion": &"ease_out",
	"aim->fire": &"snap",
	"fire->aim": &"ease_out",
	"knockdown->get_up": &"ease_out",
	"get_up->locomotion": &"ease_out",
}

## States whose name alone does not say what kind of change they are.
const KIND_BY_STATE := {
	&"locomotion": Kind.LOCO, &"combat_move": Kind.LOCO, &"tablet": Kind.LOCO,
	&"dagger_move": Kind.LOCO, &"cloak": Kind.LOCO, &"deck": Kind.LOCO, &"sight": Kind.LOCO,
	&"crouch": Kind.CROUCH, &"crouch_combat": Kind.CROUCH, &"crouch_dagger": Kind.CROUCH,
	&"aim": Kind.AIM, &"block": Kind.AIM, &"dagger_block": Kind.AIM, &"guard": Kind.AIM,
	&"air": Kind.AIR, &"jump": Kind.AIR, &"freefall": Kind.AIR,
	&"land_soft": Kind.LAND, &"land_hard": Kind.LAND,
	&"slide": Kind.TRAVERSAL, &"vault": Kind.TRAVERSAL, &"mantle": Kind.TRAVERSAL,
	&"hang": Kind.TRAVERSAL, &"climb": Kind.TRAVERSAL, &"thruster": Kind.TRAVERSAL,
	&"stand_to_crouch": Kind.TRAVERSAL, &"crouch_to_stand": Kind.TRAVERSAL,
	&"crouch_turn_l": Kind.TRAVERSAL, &"crouch_turn_r": Kind.TRAVERSAL,
	&"sprint_flank": Kind.LOCO, &"brace_advance": Kind.LOCO, &"suppress": Kind.AIM,
}

const SNAP_CURVE := [
	Vector2(0.0, 0.0), Vector2(1.0, 1.0),
]
const EASE_OUT_CURVE := [
	Vector2(0.0, 0.0), Vector2(0.22, 0.55), Vector2(0.5, 0.84), Vector2(1.0, 1.0),
]
const EASE_IN_OUT_CURVE := [
	Vector2(0.0, 0.0), Vector2(0.3, 0.18), Vector2(0.5, 0.5), Vector2(0.7, 0.82), Vector2(1.0, 1.0),
]


## What kind of change a state is, by name. A name this table does not know is classified by its
## substrings, so a new state in any of the four grafts lands somewhere sensible instead of on the
## default.
static func kind_of(state: StringName) -> Kind:
	if KIND_BY_STATE.has(state):
		return KIND_BY_STATE[state]
	var s := String(state)
	if s.begins_with("death") or s.contains("_death"):
		return Kind.DEATH
	if s.begins_with("hit") or s.contains("stagger") or s.contains("flinch") or s.begins_with("knockdown"):
		return Kind.REACTION
	if s.contains("crouch"):
		return Kind.CROUCH
	if s.begins_with("aim"):
		return Kind.AIM
	if s.begins_with("land") or s.contains("_land"):
		return Kind.LAND
	if s.contains("air") or s.contains("jump") or s.contains("freefall"):
		return Kind.AIR
	if s.contains("vault") or s.contains("mantle") or s.contains("slide") or s.contains("climb") \
			or s.contains("hang") or s.contains("thruster"):
		return Kind.TRAVERSAL
	if s.contains("attack") or s.contains("parry") or s.contains("riposte") or s.contains("block") \
			or s.contains("takedown") or s.contains("slash") or s.contains("stab") or s.contains("draw") \
			or s.contains("sheathe") or s.contains("stow") or s.contains("fire") or s.contains("reload") \
			or s.contains("raise") or s.contains("lower") or s.contains("melee") or s.contains("swap") \
			or s.contains("backstep") or s.contains("dodge"):
		return Kind.ACTION
	return Kind.LOCO


## Fade length in seconds for a transition between two states.
static func fade(from: StringName, to: StringName) -> float:
	var key := "%s->%s" % [from, to]
	if OVERRIDES_MS.has(key):
		return float(OVERRIDES_MS[key]) / 1000.0
	return fade_for_kinds(kind_of(from), kind_of(to))


## Fade length in seconds for a pair of change kinds (used when there is no state name, e.g. the
## blend-amount seams in Killshot's tree).
static func fade_for_kinds(a: Kind, b: Kind) -> float:
	if FADE_MS.has([a, b]):
		return float(FADE_MS[[a, b]]) / 1000.0
	return DEFAULT_MS / 1000.0


## The curve name for a transition, as one of `snap`, `ease_out`, `ease_in_out`.
static func curve_name(from: StringName, to: StringName) -> StringName:
	var key := "%s->%s" % [from, to]
	if CURVE_OVERRIDES.has(key):
		return CURVE_OVERRIDES[key]
	var pair := [kind_of(from), kind_of(to)]
	if CURVE.has(pair):
		return CURVE[pair]
	if kind_of(to) == Kind.DEATH or kind_of(from) == Kind.DEATH:
		return &"ease_out"
	if kind_of(to) == Kind.LAND:
		return &"ease_out"
	if kind_of(from) == Kind.LOCO and kind_of(to) == Kind.LOCO:
		return &"ease_in_out"
	return &"ease_in_out"


## A fresh `Curve` for an `xfade_curve` on a transition or a sync blend. Cached per name so a graph of
## 977 transitions holds three curve resources, not 977.
static var _curves := {}


static func curve(named: StringName) -> Curve:
	if _curves.has(named):
		return _curves[named]
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = 1.0
	var points: Array = EASE_IN_OUT_CURVE
	if named == &"snap":
		points = SNAP_CURVE
	elif named == &"ease_out":
		points = EASE_OUT_CURVE
	for p: Vector2 in points:
		c.add_point(p)
	_curves[named] = c
	return c


## The curve resource for a transition.
static func curve_for(from: StringName, to: StringName) -> Curve:
	return curve(curve_name(from, to))


## True for the destinations that play once and hand control back: their clock has to start at zero
## every time they are entered.
static func is_one_shot(kind: Kind) -> bool:
	return kind == Kind.LAND or kind == Kind.ACTION or kind == Kind.REACTION \
			or kind == Kind.DEATH or kind == Kind.TRAVERSAL


## True when the two states are variations of the same cycle, where the graph should hand over at the
## same point of the cycle rather than at the same instant.
static func is_synced(from: StringName, to: StringName) -> bool:
	return kind_of(from) == Kind.LOCO and kind_of(to) == Kind.LOCO


## Write a state-machine transition from the plan: its length, its curve, and whether it hands over at
## the same point of the cycle or on the same instant.
static func apply(t: AnimationNodeStateMachineTransition, from: StringName, to: StringName) -> void:
	t.xfade_time = fade(from, to)
	t.xfade_curve = curve_for(from, to)
	# "snap" is a cut, and a cut has no length: an impact that fades is not an impact
	if curve_name(from, to) == &"snap":
		t.xfade_time = 0.0
	# A transition into a base state keeps the incoming state's clock running through the fade, so a
	# gait change does not restart the cycle. A transition into a *one-shot* resets it: a second
	# landing, attack or death has to start on its own impact frame, not at whatever time the last
	# one left on the node.
	t.reset = is_one_shot(kind_of(to))
	# Always an immediate switch: SWITCH_MODE_SYNC matches the two states' playback positions instead
	# of crossfading them, which is right for two variants of one clip and wrong here, where the two
	# ends are different cycles. The gait handover is phase-aligned inside the blend spaces (their
	# `sync` flag), not by the transition.
	t.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE


## The published table, for the docs and the report.
static func table() -> Array:
	var rows: Array = []
	for pair: Array in FADE_MS:
		rows.append({"from": pair[0], "to": pair[1], "ms": FADE_MS[pair],
				"curve": String(CURVE.get(pair, &"ease_in_out"))})
	return rows
