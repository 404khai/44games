## Shared vocabulary for the hacking layer: what can be hacked, what state it is in, and why a hack
## or a short circuit failed. Every hacking script, the deck HUD, the network debug draw and the
## lab speak these constants, and docs/hacking-contracts.md publishes them to the other threads.
class_name HackTypes
extends RefCounted

## What a HackableNode is. The kind decides the time cost, the risk band, the colour, and which
## receiver method the consequence is applied through (see docs/hacking-contracts.md).
enum Kind {
	CCTV,       ## security camera: take the feed and pan it
	SATELLITE,  ## uplink dish: jam it for a window
	GRID,       ## sector power: cut lights, readers, turrets and maglocks
	DOOR,       ## standard door leaf
	BLAST_DOOR, ## heavy sector door, slower and noisier to force
	TURRET,     ## automated gun: power it down
	DRONE,      ## hovering security drone: ground it
}

## A node's place in the network.
enum NodeState {
	SECURE,      ## unknown to the deck, red
	COMPROMISED, ## ours: a hop for everything downstream
	OFFLINE,     ## physically dead (grid cut, destroyed)
	LOCKED_OUT,  ## the sector noticed us here and refuses this node
}

## Why a hack attempt did not start or did not finish. Every one reads as a line of HUD text.
enum Failure {
	NONE,
	NO_TARGET,
	OUT_OF_RANGE,
	BLOCKED,      ## no line of sight and no compromised hop
	FARADAY,      ## a shielded zone sits between the deck and the node
	NO_BANDWIDTH, ## a short circuit ran the pool dry
	TRIPPED,      ## counter-intrusion caught the attempt
	COOLING,      ## the short circuit is recharging
	INTERRUPTED,  ## the runner moved, got hit, or stowed the deck
	ALREADY_DONE,
}

## Categories group hacks in the deck list and pick the accent each one uses in the UI.
const CATEGORY_VISUAL := &"visual"
const CATEGORY_ACCESS := &"access"
const CATEGORY_POWER := &"power"
const CATEGORY_DENIAL := &"denial"

## Per-kind defaults. A HackableNode may override any of them through its HackDefinition resource,
## but every node works out of the box because this table is the fallback.
const KIND_TABLE := {
	Kind.CCTV: {
		"name": "CCTV", "code": "CAM", "category": CATEGORY_VISUAL, "colour": Color("#22E0D6"),
		"seconds": 3.0, "risk": 0.16, "reach": 26.0, "detail": "take the feed", "signal": 6.0,
	},
	Kind.SATELLITE: {
		"name": "SATELLITE UPLINK", "code": "SAT", "category": CATEGORY_DENIAL, "colour": Color("#7A2CFF"),
		"seconds": 6.5, "risk": 0.45, "reach": 34.0, "detail": "jam reinforcement calls", "signal": 9.0,
	},
	Kind.GRID: {
		"name": "POWER GRID", "code": "PWR", "category": CATEGORY_POWER, "colour": Color("#FF6A1A"),
		"seconds": 5.0, "risk": 0.38, "reach": 22.0, "detail": "cut the sector", "signal": 8.0,
	},
	Kind.DOOR: {
		"name": "DOOR", "code": "DR", "category": CATEGORY_ACCESS, "colour": Color("#C8FF1E"),
		"seconds": 2.0, "risk": 0.10, "reach": 18.0, "detail": "unlock and open", "signal": 4.0,
	},
	Kind.BLAST_DOOR: {
		"name": "BLAST DOOR", "code": "BLST", "category": CATEGORY_ACCESS, "colour": Color("#C8FF1E"),
		"seconds": 3.6, "risk": 0.22, "reach": 18.0, "detail": "force the sector door", "signal": 6.0,
	},
	Kind.TURRET: {
		"name": "TURRET", "code": "TRT", "category": CATEGORY_DENIAL, "colour": Color("#FF2A3D"),
		"seconds": 3.4, "risk": 0.30, "reach": 20.0, "detail": "power it down", "signal": 7.0,
	},
	Kind.DRONE: {
		"name": "DRONE", "code": "DRN", "category": CATEGORY_DENIAL, "colour": Color("#FF2A3D"),
		"seconds": 3.0, "risk": 0.26, "reach": 24.0, "detail": "ground the drone", "signal": 7.0,
	},
}

## How many alarm steps a sector has before counter-intrusion is total.
const ALERT_LEVELS := 3
const ALERT_NAMES: Array[String] = ["QUIET", "PROBING", "TRACING", "LOCKDOWN"]

## The signal scale the deck shows as four bars.
const SIGNAL_BARS := 4


static func info(kind: int) -> Dictionary:
	return KIND_TABLE.get(kind, KIND_TABLE[Kind.DOOR])


static func kind_name(kind: int) -> String:
	return String(info(kind).name)


static func kind_code(kind: int) -> String:
	return String(info(kind).code)


static func kind_colour(kind: int) -> Color:
	return info(kind).colour


static func kind_category(kind: int) -> StringName:
	return info(kind).category


## Default hack time in seconds, before signal strength and sector alert scale it.
static func base_seconds(kind: int) -> float:
	return float(info(kind).seconds)


## Default chance (0..1) that finishing the hack trips the sector's counter-intrusion.
static func base_risk(kind: int) -> float:
	return float(info(kind).risk)


## Default link range in metres: the distance at which the node reads at full signal.
static func base_reach(kind: int) -> float:
	return float(info(kind).reach)


static func category_name(category: StringName) -> String:
	match category:
		CATEGORY_VISUAL:
			return "VISUAL"
		CATEGORY_ACCESS:
			return "ACCESS"
		CATEGORY_POWER:
			return "POWER"
		CATEGORY_DENIAL:
			return "DENIAL"
	return "OTHER"


## The four-tick signal meter the deck prints next to a node. `strength` is 0..1.
static func signal_bars(strength: float) -> String:
	if strength <= 0.02:
		return "...."
	var bars := clampi(ceili(strength * SIGNAL_BARS), 1, SIGNAL_BARS)
	return "\u2588".repeat(bars) + "\u00b7".repeat(SIGNAL_BARS - bars)


static func signal_text(strength: float) -> String:
	if strength <= 0.02:
		return "NO LINK"
	return "%s  %02d%%" % [signal_bars(strength), roundi(strength * 100.0)]


static func alert_name(level: int) -> String:
	return ALERT_NAMES[clampi(level, 0, ALERT_LEVELS)]


## Colour of a node in the network view: compromised acid, locked-out red, secure steel.
static func state_colour(state: int) -> Color:
	match state:
		NodeState.COMPROMISED:
			return Color("#C8FF1E")
		NodeState.LOCKED_OUT:
			return Color("#FF2A3D")
		NodeState.OFFLINE:
			return Color("#34383D")
	return Color("#8E9499")


static func state_name(state: int) -> String:
	match state:
		NodeState.COMPROMISED:
			return "COMPROMISED"
		NodeState.LOCKED_OUT:
			return "LOCKED OUT"
		NodeState.OFFLINE:
			return "OFFLINE"
	return "SECURE"


## HUD text for a failed attempt. Reads as a diagnosis, not an error code.
static func failure_text(failure: int) -> String:
	match failure:
		Failure.NO_TARGET:
			return "NO TARGET"
		Failure.OUT_OF_RANGE:
			return "TARGET OUT OF RANGE"
		Failure.BLOCKED:
			return "SIGNAL BLOCKED"
		Failure.FARADAY:
			return "FARADAY SHIELD"
		Failure.NO_BANDWIDTH:
			return "BANDWIDTH DEPLETED"
		Failure.TRIPPED:
			return "COUNTER-INTRUSION"
		Failure.COOLING:
			return "OVERLOAD COOLING"
		Failure.INTERRUPTED:
			return "LINK INTERRUPTED"
		Failure.ALREADY_DONE:
			return "ALREADY COMPROMISED"
	return ""


## The mono suffix the HUD puts under a failure line.
static func failure_code(failure: int) -> String:
	match failure:
		Failure.NO_TARGET:
			return "ERR 0x01 // no node in the deck's field"
		Failure.OUT_OF_RANGE:
			return "ERR 0x02 // move closer or hop a compromised node"
		Failure.BLOCKED:
			return "ERR 0x03 // occluded, no relay in range"
		Failure.FARADAY:
			return "ERR 0x04 // shielded volume, deck link refused"
		Failure.NO_BANDWIDTH:
			return "ERR 0x05 // cyber sight drained the pool"
		Failure.TRIPPED:
			return "ERR 0x06 // sector counter-intrusion tripped"
		Failure.COOLING:
			return "ERR 0x07 // arc capacitor recharging"
		Failure.INTERRUPTED:
			return "ERR 0x08 // link dropped mid-hack"
		Failure.ALREADY_DONE:
			return "ERR 0x09 // node already owned"
	return ""
