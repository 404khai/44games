## Stealth states and how they read: unaware (no mark), suspicious (amber CONTAINED panel) and
## alerted (red UNLEASHED panel), matching the HUD state language in docs/style-guide.md §2.5.
class_name StealthState
extends RefCounted

enum State { UNAWARE, SUSPICIOUS, ALERTED }

const COLORS := {
	State.UNAWARE: Color("#8e9499"),
	State.SUSPICIOUS: Color("#eddd5c"),
	State.ALERTED: Color("#ff3b2f"),
}

const GLYPHS := {
	State.UNAWARE: "",
	State.SUSPICIOUS: "?",
	State.ALERTED: "!",
}

const LABELS := {
	State.UNAWARE: "CONTAINED",
	State.SUSPICIOUS: "SUSPICION",
	State.ALERTED: "UNLEASHED",
}


static func color(state: int) -> Color:
	return COLORS.get(state, Color("#8e9499"))


static func glyph(state: int) -> String:
	return GLYPHS.get(state, "")


static func label(state: int) -> String:
	return LABELS.get(state, "CONTAINED")
