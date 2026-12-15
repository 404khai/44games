## One hack as data: what it is, how long it takes, how loud it is and how far it reaches. Level
## threads author these under game/resources/hacking/ and drop them on a HackableNode, so tuning a
## hack never touches code.
class_name HackDefinition
extends Resource

## HackTypes.Kind.
@export var kind: int = HackTypes.Kind.DOOR
## Uppercase name the deck lists, e.g. "CCTV".
@export var label := ""
## Two-to-four letter mono code printed beside the node, e.g. "CAM".
@export var code := ""
## HackTypes category: visual, access, power or denial.
@export var category: StringName = HackTypes.CATEGORY_ACCESS
## Seconds the deck needs on this node at full signal. Weak signal and a hot sector stretch it.
@export var seconds := 0.0
## Base chance (0..1) the attempt trips the sector's counter-intrusion when it lands.
@export var risk := 0.0
## Metres at which this node reads at full signal. Beyond twice this, no link at all.
@export var reach := 0.0
## Bandwidth the deck holds while the hack runs (the cyber sight and the deck share one pool).
@export var bandwidth := 6.0
## UI accent for this hack.
@export var colour := Color("#C8FF1E")
## Short line under the node name in the deck, e.g. "take the feed".
@export var detail := ""
## Optional scene spawned by the receiver on compromise (a feed camera, a spark burst).
@export var effect_scene: PackedScene


## A definition with every field filled from HackTypes, so a node is never half-configured.
static func for_kind(hack_kind: int) -> HackDefinition:
	var info := HackTypes.info(hack_kind)
	var def := HackDefinition.new()
	def.kind = hack_kind
	def.label = String(info.name)
	def.code = String(info.code)
	def.category = info.category
	def.seconds = float(info.seconds)
	def.risk = float(info.risk)
	def.reach = float(info.reach)
	def.bandwidth = float(info.signal)
	def.colour = info.colour
	def.detail = String(info.detail)
	return def
