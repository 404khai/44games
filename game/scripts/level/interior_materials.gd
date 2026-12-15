## The facility kit's materials, as interiors actually use them.
##
## `facility_kit.glb` carries paint and light-strip values authored for a bright studio turntable: hull
## white at 86% luminance, light strips at 3.1-3.9 emission energy. Dropped into a dark room under the
## interior preset, that is exactly the white hole the lighting brief calls out. Interiors therefore
## take a darkened, capped copy of each kit material at assembly time:
##
##   * structural albedo comes down by `ALBEDO_SCALE`, so hull white reads as painted metal under a
##     practical instead of as a light source of its own;
##   * every emissive is clamped to `EMISSION_CAP`, which is above the glow threshold (so a strip still
##     blooms) and below the point where AgX thins a colour to white.
##
## The rule is stated once here and enforced by `tools/audit_lighting.gd` and `tests/lighting_smoke.gd`.
class_name InteriorMaterials
extends RefCounted

const ALBEDO_SCALE := 0.62
const EMISSION_CAP := 1.9

## Structure kits carry their own paint in their GLBs. The Wardens' clean hull-white tower is the one
## that reads as paper under a practical, so it takes a gentler version of the same treatment; the
## oil platform and the derelict tower are already dark and stay untouched.
const KIT_SCALE := {"facility": 0.72, "derelict": 1.0, "oil": 1.0, "future": 1.0}

static var _cache: Dictionary = {}


static func kit_scale(kit: String) -> float:
	return float(KIT_SCALE.get(kit, 1.0))


## A darkened, capped copy of a kit material. Cached per source material, because the builder merges
## geometry by material identity and a fresh copy per surface would defeat that.
static func for_kit(source: Material, scale := ALBEDO_SCALE) -> Material:
	var standard := source as StandardMaterial3D
	if standard == null:
		return source
	if scale >= 1.0:
		return source
	var key := "%d:%.3f" % [standard.get_instance_id(), scale]
	if _cache.has(key):
		return _cache[key]
	var copy := standard.duplicate() as StandardMaterial3D
	copy.resource_name = "%s_interior" % standard.resource_name
	var albedo := copy.albedo_color
	copy.albedo_color = Color(albedo.r * scale, albedo.g * scale, albedo.b * scale, albedo.a)
	copy.emission_enabled = standard.emission_enabled
	if copy.emission_enabled:
		copy.emission_energy_multiplier = minf(copy.emission_energy_multiplier, EMISSION_CAP)
	_cache[key] = copy
	return copy


## The values an interior surface will ship with, for the audit to report against the same caps the
## runtime enforces.
static func effective_albedo(albedo: Color) -> float:
	return albedo.get_luminance() * ALBEDO_SCALE


static func effective_emission(energy: float) -> float:
	return minf(energy, EMISSION_CAP)
