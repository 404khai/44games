## Shared vocabulary for the VFX layer: surface kinds, weapon kinds, ambient fields and the
## signal colours from docs/style-guide.md §2. Every effect scene and the spawner speak these.
##
## Gameplay code only needs this file plus a VFXSpawner node in the level (see vfx_spawner.gd).
class_name VFX
extends RefCounted

## What a bullet hit. Drives spawn_impact()'s choice of debris, colour and decal.
enum Surface {
	METAL,     ## painted steel, rails, weapons, thin plating
	CONCRETE,  ## facility walls and floors, poured composite
	PUDDLE,    ## standing water, algae channels
	FOLIAGE,   ## canopy, fronds, brush
	ARMOR,     ## enemy hard-shell (WARDEN plate)
	DIRT,      ## mud, gravel, dry ground
	GLASS,     ## windows, light panels, cockpit glazing
	FLESH,     ## unarmoured body: the only surface that throws fluid instead of sparks
}

## Ballistic weapon identity. Pistol is the acid-star flash, rifle is the larger orange star with
## sustained-fire heat haze.
enum Weapon { PISTOL, RIFLE }

## Long-lived world fields. Each is one ambient_field scene instance.
enum Ambient { FOG_MOTES, ASH, EMBERS, CEILING_DUST, RAIN, SPRAY }

const ACID := Color("#C8FF1E")
const SIGNAL_RED := Color("#FF2A3D")
const SAFETY_ORANGE := Color("#FF6A1A")
const HAZARD_YELLOW := Color("#FFD21F")
const MAGENTA := Color("#FF1E9E")
const CYAN := Color("#22E0D6")
const VIOLET := Color("#7A2CFF")
const WHITE_HOT := Color("#FFFFFF")
const STEEL := Color("#8E9499")
const CONCRETE := Color("#6B7177")
const HULL_WHITE := Color("#D9DCD6")
const GRAPHITE := Color("#1C1E21")
const FOLIAGE := Color("#2F4A3F")
const MARSH_TEAL := Color("#35D5D1")
const FOG_HAZE := Color("#A9C4D3")
const STORM_TEAL := Color("#3E5C66")
const BONE := Color("#E6E8E3")

## Surface -> the paint colour its debris carries (style guide §7 "the surface's paint colour").
const SURFACE_DEBRIS := {
	Surface.METAL: STEEL,
	Surface.CONCRETE: CONCRETE,
	Surface.PUDDLE: MARSH_TEAL,
	Surface.FOLIAGE: FOLIAGE,
	Surface.ARMOR: SIGNAL_RED,
	Surface.DIRT: Color("#5B5245"),
	Surface.GLASS: Color("#CFE9EA"),
	Surface.FLESH: Color("#7A0E14"),
}

## True for surfaces that throw a scorch decal as well as particles.
const SURFACE_DECAL := {
	Surface.METAL: true,
	Surface.CONCRETE: true,
	Surface.ARMOR: true,
	Surface.PUDDLE: false,
	Surface.FOLIAGE: false,
	Surface.DIRT: false,
	Surface.GLASS: true,
	Surface.FLESH: false,
}

## Surfaces whose mark is a fracture rather than a scorch.
const SURFACE_CRACK := {
	Surface.GLASS: true,
}
