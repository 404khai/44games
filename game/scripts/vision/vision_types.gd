## The visor's vocabulary: what a temperature *is* in the heat picture, what a scan contact is worth,
## and the words the HUD uses for both.
##
## Everything here is pure data so the headless suite can check the band model without a renderer:
## a living runner reads HOT, a wall at ambient reads COLD, and a corpse crosses from HOT to WARM to
## COLD as it cools (docs/vision-modes.md §2).
class_name VisionTypes
extends RefCounted

enum Mode { NONE, THERMAL, NIGHT }
enum Source { LIVING, WEAPON, MACHINE, STRUCTURE }

## What the imager maps its band from and to, in °C. A microbolometer is calibrated to a range and
## shows everything in it as a ramp; ours is calibrated to a body-heat facility interior.
const AMBIENT_C := 20.0
const HOT_C := 60.0
## A human runner / WARDEN core.
const BODY_C := 37.0
## A motor housing, a pump, a lit fixture's body.
const MACHINE_C := 46.0
## A barrel just after a burst: hot enough to sit at the top of the band, and only briefly.
const BARREL_C := 120.0
## An emissive sign or a lamp core, warm but not alive.
const SIGNAL_C := 34.0
## Band edges. Everything under COLD_LIMIT_C is the cold body of the picture; above WARM_LIMIT_C is
## a hot target. Between them is "warm", which is what the ramp's magenta-red reads as.
const COLD_LIMIT_C := 30.0
const WARM_LIMIT_C := 34.0
## How long a corpse takes to fall to 1/e of its excess over ambient. Skin and suit insulation over a
## WARDEN shell, indoors: a body is still warm a minute after it drops and cold in five.
const COOL_TAU := 55.0

## Scan confidence bands. A firm contact is drawn bright, a partial one dimmer, a faint one as a
## guess the HUD is honest about.
const FIRM := 0.66
const PARTIAL := 0.34


static func band(temperature_c: float) -> StringName:
	if temperature_c >= WARM_LIMIT_C:
		return &"hot"
	if temperature_c >= COLD_LIMIT_C:
		return &"warm"
	return &"cold"


static func band_label(band_name: StringName) -> String:
	match band_name:
		&"hot":
			return "HOT"
		&"warm":
			return "WARM"
	return "COLD"


## Where a temperature sits in the imager's band, 0 at ambient and 1 at the top. The heat shader
## writes this number and the composite reads it back (vision_heat.gdshader).
static func normalised(temperature_c: float) -> float:
	return clampf((temperature_c - AMBIENT_C) / maxf(1.0, HOT_C - AMBIENT_C), 0.0, 1.0)


static func mode_id(mode: int) -> StringName:
	match mode:
		Mode.THERMAL:
			return &"thermal"
		Mode.NIGHT:
			return &"night"
	return &"none"


static func mode_from_id(id: StringName) -> int:
	match id:
		&"thermal":
			return Mode.THERMAL
		&"night":
			return Mode.NIGHT
	return Mode.NONE


static func mode_label(id: StringName) -> String:
	match id:
		&"thermal":
			return "THERMAL"
		&"night":
			return "NIGHT"
	return "VISOR"


## The mono descriptor under a mode toggle in the HUD: what the sensor does, in the guide's language.
static func mode_note(id: StringName) -> String:
	match id:
		&"thermal":
			return "IR BAND 20-60 C"
		&"night":
			return "GAIN 1-9x  P43"
	return ""


static func contact_band(confidence: float) -> StringName:
	if confidence >= FIRM:
		return &"firm"
	if confidence >= PARTIAL:
		return &"partial"
	return &"faint"


static func contact_label(band_name: StringName) -> String:
	match band_name:
		&"firm":
			return "FIRM"
		&"partial":
			return "PARTIAL"
	return "FAINT"
