## UI-side facts about each runner that are not gameplay data: what their kit is called, what the
## shell says about them, and how the HUD presents their resource. Keyed by CharacterDefinition.id.
class_name RosterMeta
extends RefCounted

const NOTES := {
	&"killshot": "Killshot takes the ID carrier with volume: rifle first, sidearm to finish.",
	&"sentinel": "Sentinel takes it with silence: the longsword clears the sector gate without a callout.",
	&"neuromancer": "Neuromancer never fires a shot: Cyber Sight drops a warden, the deck opens the gate.",
}

const KIT_TITLES := {
	&"neuromancer": "KIT",
}

const RESOURCE_WORDS := {
	&"neuromancer": "BANDWIDTH",
}


static func count_word(count: int) -> String:
	match count:
		1:
			return "ONE FRAME"
		2:
			return "TWO FRAMES"
		3:
			return "THREE FRAMES"
		_:
			return "%d FRAMES" % count


const ATTACHMENTS := {
	&"killshot": ["OPTIC  //  NONE FITTED", "BARREL  //  FACTORY", "BELT  //  MED x2  -  CHIP x1"],
	&"sentinel": ["SHEATH  //  BACK MOUNT", "CAPE  //  CLOTH CHAIN", "BELT  //  MED x2  -  CHIP x1"],
	&"neuromancer": ["DECK  //  MKI CYBERDECK", "OPTIC  //  CYBER SIGHT", "TABLET  //  REMOTE LINK", "BLADE  //  SHORT DAGGER (SHEATHED)"],
}


static func attachments(definition: CharacterDefinition) -> Array:
	if definition == null:
		return []
	return ATTACHMENTS.get(definition.id, ["OPTIC  //  NONE FITTED", "BELT  //  MED x2  -  CHIP x1"])


static func kit_title(definition: CharacterDefinition) -> String:
	if definition == null:
		return "WEAPONS"
	return String(KIT_TITLES.get(definition.id, "WEAPONS"))


static func note(definition: CharacterDefinition) -> String:
	if definition == null:
		return ""
	return String(NOTES.get(definition.id, ""))


static func count_label(definition: CharacterDefinition) -> String:
	if definition == null:
		return "0 GEAR"
	var count := definition.weapons.size()
	var word := "TOOLS" if definition.role == "NETRUNNER" else "WEAPONS"
	if count == 1:
		word = "TOOL" if definition.role == "NETRUNNER" else "WEAPON"
	return "%d %s" % [count, word]


## Netrunners carry tools, not guns, so the HUD swaps the magazine block for bandwidth.
static func is_netrunner(definition: CharacterDefinition) -> bool:
	return definition != null and definition.role == "NETRUNNER"
