## The one place an effect's phases are counted in frames.
##
## Everything that makes an effect land is timing, and timing written as seconds drifts: a "0.09 s"
## flash is five frames at 30 fps, three at 60 and two at 144. So every phase below is counted in
## frames at the game's reference rate (60), and scenes take their lifetimes from here. A capture
## pass at fixed 60 fps (tools/vfx_timing_capture.gd) measures the frames back out of rendered
## pixels; tests/vfx_timing_test.tscn re-derives the same counts headless so a regression in either
## direction fails the suite.
##
## Frame counts come from the reference pass in docs/vfx-references/:
##  - muzzle flash: visible 1-2 ms (Burke & Bratlie 2011); a game flash needs 2 frames to register
##    at 60 fps, and every reference title holds the light one frame longer than the card.
##  - blast: impact F0, detonation F0-F3, expansion F3-F20, dissipation F20+ (Pavel Zosim's
##    breakdown off 122 mm HE footage).
##  - sparks: cool to ember inside ~18 frames, dead by 24 (high-speed spark footage).
##  - sword: a full swing's trail is 8 frames of history, no more.
class_name VFXTiming
extends RefCounted

## The frame rate every count in this file is expressed at.
const REFERENCE_FPS := 60

## One frame, seconds at the reference rate.
const FRAME := 1.0 / REFERENCE_FPS


static func frames(n: int) -> float:
	return float(n) * FRAME


# --- Muzzle flash -----------------------------------------------------------------------------

## The saturated card: enough to register, short enough to never look like a lamp.
const FLASH_CORE_FRAMES := 2
## The star keeps its spikes one frame past the core, while the core collapses.
const FLASH_SPIKES_FRAMES := 3
## The light pulse. Deliberately the same 2 frames as the core: the wall it lights must go dark
## again before the eye can follow it, or the effect reads as a muzzle-mounted lamp.
const FLASH_LIGHT_FRAMES := 2
## Barrel cone fade, one frame behind the star.
const FLASH_CONE_FRAMES := 4
## Smoke starts once the light is out, so the flash is a flash and not a puff.
const MUZZLE_SMOKE_DELAY_FRAMES := 2
const MUZZLE_SMOKE_FRAMES := 45


# --- Tracer -----------------------------------------------------------------------------------

## How long the bright head stays visible. At 60 fps a rifle round crosses 30 m in ~1.5 frames, so
## 3 frames is already a generous, readable streak.
const TRACER_HEAD_FRAMES := 3
## Tail history behind the head, i.e. how much of the round's travel hangs behind it. Two frames is
## 0.033 s, about 15 m at 460 m/s: long enough to read as a streak, short enough that the tail is not
## simply the whole muzzle-to-target line.
const TRACER_TAIL_FRAMES := 2
## Energy weapons keep the head a frame longer (they are meant to be seen).
const TRACER_ENERGY_HEAD_FRAMES := 5


# --- Impact -----------------------------------------------------------------------------------

## The contact flash: exactly one frame, which is what sells the hit as instantaneous.
const IMPACT_FLASH_FRAMES := 1
## Spark flight, cooling to ember and bouncing. Wet surfaces cut this to WET_SPARK_SCALE.
const IMPACT_SPARK_FRAMES := 24
const WET_SPARK_SCALE := 0.55
## Debris chunks: still in the air, still turning.
const IMPACT_DEBRIS_FRAMES := 40
## Dust / smoke sheet off the hit, which is what makes a wall hit linger.
const IMPACT_DUST_FRAMES := 48
## Scorch mark on the surface.
const DECAL_FRAMES := 480
## Blade-on-blade: a hard, bright, very short burst.
const CLASH_SPARK_FRAMES := 30
const CLASH_FLASH_FRAMES := 2


# --- Sword ------------------------------------------------------------------------------------

## History the ribbon keeps: about an eighth of a second, i.e. one crisp arc.
const SWORD_TRAIL_FRAMES := 8
const SWORD_TRAIL_MIN_FRAMES := 4


# --- Blast ------------------------------------------------------------------------------------

## Frame one: the flash card and the light at full.
const BLAST_FLASH_FRAMES := 2
## The light: full for the flash, then a short hot decay. Ten frames is a sixth of a second, which is
## what stops a blast reading as a muzzle flash scaled up -- and also what makes it a lamp in the
## lighting audit rather than a flash, unless it stays under the transient ceiling.
const BLAST_LIGHT_FRAMES := 10
## The fireball core is saturated then collapses into the rising column.
const BLAST_CORE_FRAMES := 10
## The shockwave front accelerates out and thins. 12 frames to full reach is what the reference
## footage reads as before the ring stops being visible.
const BLAST_RING_FRAMES := 12
## Debris in the air.
const BLAST_DEBRIS_FRAMES := 100
## Embers and shards.
const BLAST_EMBERS_FRAMES := 72
## The smoke column: the part the player remembers, and the part that must linger.
const BLAST_SMOKE_FRAMES := 150
## Whole effect stays alive this long, then recycles.
const BLAST_TOTAL_FRAMES := 160


# --- World contact ----------------------------------------------------------------------------

const DUST_FRAMES := 42
const SLAM_DUST_FRAMES := 60
const SLAM_RING_FRAMES := 16
const SPLASH_FRAMES := 48


## Convert a frame count into a lifetime, scaled for a surface that is wet.
static func wet(current: float, wetness: float) -> float:
	return current * lerpf(1.0, WET_SPARK_SCALE, clampf(wetness, 0.0, 1.0))
