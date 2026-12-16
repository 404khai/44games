## The weather bridge between the level and every effect.
##
## The style guide promises effects that live in the same air as the player: a tracer blooms in
## heavy fog, a spark struck in the rain dies sooner. That means an effect has to know two numbers
## the level already owns — how thick the fog is, and how wet the world is — and it has to know them
## on the GPU, because a card receiving fog per-pixel is what makes the halo sit on the tracer
## instead of around the whole event.
##
## So this samples the active WorldEnvironment once (and again whenever the level swaps preset),
## normalises its two fog systems into 0..1, and publishes them as the `vfx_atmo` global uniform the
## cards read (assets/vfx/shaders/vfx_atmosphere.gdshaderinc). CPU-side effects ask the same object
## for their lifetime scale, so particles cool and die in the same weather the shaders draw.
##
##	Density, measured on this project's presets:
##	  interior_facility 0.14 · exterior_haze 0.28 · drop_storm 1.00
##
## Levels that are wet for reasons the fog does not explain (a rain squall over dry ground) call
## set_wetness() once; the spawner re-publishes every half second.
class_name VFXAtmosphere
extends RefCounted

## Normalised fog thickness, 0 clear .. 1 pea soup. Read by every VFX shader.
static var density := 0.0
## 0 dry .. 1 standing water on every surface.
static var wetness := 0.0
## The fog's own light energy, so the scattered halo matches the haze colour's brightness.
static var fog_energy := 1.0
## Set by a level when it wants to override the weather inference.
static var wetness_override := -1.0

const GLOBAL := &"vfx_atmo"
const WET_SPARK_SCALE := 0.55


## Reads a WorldEnvironment's Environment. `environment` may be null (clears to clear air).
static func sample(environment: Environment) -> void:
	if environment == null:
		density = 0.0
		fog_energy = 1.0
	else:
		var fog := environment.fog_density * 55.0 if environment.fog_enabled else 0.0
		var volumetric := environment.volumetric_fog_density * 22.0 \
				if environment.volumetric_fog_enabled else 0.0
		density = clampf(fog + volumetric, 0.0, 1.0)
		fog_energy = maxf(environment.fog_light_energy, 0.15)
	wetness = wetness_override if wetness_override >= 0.0 else clampf((density - 0.35) * 1.9, 0.0, 1.0)
	publish()


## Publishes the current weather to the global uniform every VFX card reads.
static func publish() -> void:
	RenderingServer.global_shader_parameter_set(
			GLOBAL, Vector4(density, wetness, fog_energy, 0.0))


## Forces the weather directly (a level under a squall, the showcase's rigs). Passing a negative
## number goes back to inferring it from the fog.
static func set_wetness(value: float) -> void:
	wetness_override = clampf(value, -1.0, 1.0)
	if wetness_override >= 0.0:
		wetness = wetness_override
	publish()


## How much longer a spark lives in this weather: dry air lets it fly, rain quenches it.
static func spark_life_scale() -> float:
	return lerpf(1.0, WET_SPARK_SCALE, clampf(wetness, 0.0, 1.0))


## Energy multiplier for a light pulse: thick fog scatters a flash into a wider, dimmer glow, so the
## lamp has to work harder to reach the wall it is meant to tint.
static func light_gain() -> float:
	return 1.0 + density * 0.7
