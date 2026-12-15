## The colour script for every lighting preset: which hue owns shadow, midtone and highlight, and the
## numbers the shared post chain (`environments/post/grade.gdshader`) runs with.
##
## This table is the single source of truth for the grade. `tools/build_grades.gd` bakes it into one
## ShaderMaterial per preset (`environments/grade/grade_<preset>.tres`), the presets load those
## materials, and `tests/lighting_smoke.gd` fails if a shipped material drifts from this table. Change
## a value here, re-run the tool, and the look moves everywhere at once.
##
## Field meanings, in the order the shader applies them:
##   exposure      linear multiply before the grade, on the display-encoded frame.
##   black_point   the black toe, and the reason a shadow cannot go milky: [black_point, 1] is remapped
##                 to [0, 1], so everything below the toe is *cut to black* and nothing the grade emits
##                 above it is ever lifted. The style guide's floor (darkest 2% of the frame) is what the
##                 toe is tuned against: ≤ 0.05 exterior day, ≤ 0.03 interior and night.
##   lift          shadow offset, added most strongly to blacks (ASC CDL lift).
##   gamma         per-channel power with 1/gamma applied: > 1 opens the midtones, < 1 closes them.
##   gain          per-channel multiply: the highlight balance.
##   shadow_tint / mid_tint / high_tint   hue multipliers for the three zones of the frame's luma.
##                 1.0 on a channel is neutral; the tint is where the colour script is stated.
##   shadow_zone   luma below this is fully shadow (0-1); highlight_zone is where highlight begins.
##   saturation / contrast   around luma 0.18 and mid grey 0.5, so contrast never re-lifts blacks.
##   shoulder      filmic knee above 0.75. 1.0 pulls a 1.0 pixel down to about 0.87, which is what
##                 keeps a practical's core visible instead of a white hole.
##   ca / vignette / grain   the lens and film: chromatic aberration at the edges only, a vignette that
##                 sinks the corners, and grain weighted into the shadows.
class_name ColourScript
extends RefCounted

const PRESETS := ["exterior_haze", "drop_storm", "interior_facility", "menu"]

## Words first, numbers second: this is the script a lighting artist reads, and the table below is the
## same statement in numbers.
const SCRIPTS := {
	"exterior_haze": {
		"shadow": "deep marine teal-navy, the colour of the water under the pines",
		"midtone": "saturated sea cyan, wet and cold",
		"highlight": "warm haze bone, the sun burning through spray",
	},
	"drop_storm": {
		"shadow": "storm navy-black, the inside of a cloud at night",
		"midtone": "cold steel teal with the lamps of the island coming up through it",
		"highlight": "a thin cyan-white of lightning seen through rain",
	},
	"interior_facility": {
		"shadow": "graphite-violet, the paint in a room with the power off",
		"midtone": "cobalt-teal, the colour of the practicals on every wall",
		"highlight": "a cyan-white that is still tinted, never paper",
	},
	"menu": {
		"shadow": "void navy with a violet edge, the screen the shell is standing in",
		"midtone": "cold graphite with the runner's own colour coming through",
		"highlight": "bone-white on the key, acid on the rim",
	},
}

const GRADES := {
	"exterior_haze": {
		"exposure": 1.0,
		"black_point": 0.034,
		"lift": Color(0.006, 0.013, 0.018),
		"gamma": Color(1.03, 1.00, 0.96),
		"gain": Color(1.04, 1.00, 0.94),
		"shadow_tint": Color(0.66, 0.90, 1.14),
		"mid_tint": Color(0.84, 1.08, 1.05),
		"high_tint": Color(1.10, 1.00, 0.86),
		"shadow_zone": 0.22,
		"highlight_zone": 0.62,
		"saturation": 1.24,
		"contrast": 1.14,
		"shoulder": 0.60,
		"ca": 0.0016,
		"ca_power": 2.2,
		"vignette": 0.34,
		"vignette_softness": 0.42,
		"grain": 0.014,
		"grain_size": 900.0,
	},
	"drop_storm": {
		"exposure": 1.06,
		"black_point": 0.004,
		"lift": Color(0.004, 0.009, 0.014),
		"gamma": Color(1.05, 1.02, 0.99),
		"gain": Color(0.92, 1.00, 1.06),
		"shadow_tint": Color(0.62, 0.84, 1.12),
		"mid_tint": Color(0.86, 1.06, 1.10),
		"high_tint": Color(0.98, 1.04, 1.10),
		"shadow_zone": 0.20,
		"highlight_zone": 0.58,
		"saturation": 1.16,
		"contrast": 1.12,
		"shoulder": 0.75,
		"ca": 0.0012,
		"ca_power": 2.4,
		"vignette": 0.44,
		"vignette_softness": 0.38,
		"grain": 0.020,
		"grain_size": 780.0,
	},
	"interior_facility": {
		"exposure": 1.0,
		"black_point": 0.012,
		"lift": Color(0.005, 0.008, 0.012),
		"gamma": Color(1.02, 1.00, 0.99),
		"gain": Color(0.98, 1.00, 1.03),
		"shadow_tint": Color(0.52, 0.74, 1.24),
		"mid_tint": Color(0.80, 0.97, 1.20),
		"high_tint": Color(0.99, 1.04, 1.11),
		"shadow_zone": 0.20,
		"highlight_zone": 0.62,
		"saturation": 1.22,
		"contrast": 1.14,
		"shoulder": 0.90,
		"ca": 0.0018,
		"ca_power": 2.3,
		"vignette": 0.46,
		"vignette_softness": 0.36,
		"grain": 0.018,
		"grain_size": 840.0,
	},
	"menu": {
		"exposure": 0.96,
		"black_point": 0.0,
		"lift": Color(0.002, 0.003, 0.005),
		"gamma": Color(1.0, 1.0, 1.0),
		"gain": Color(1.0, 1.0, 1.0),
		"shadow_tint": Color(0.72, 0.82, 1.12),
		"mid_tint": Color(0.98, 0.99, 1.04),
		"high_tint": Color(1.08, 1.01, 0.90),
		"shadow_zone": 0.16,
		"highlight_zone": 0.55,
		"saturation": 1.14,
		"contrast": 1.10,
		"shoulder": 0.85,
		"ca": 0.0020,
		"ca_power": 2.0,
		"vignette": 0.42,
		"vignette_softness": 0.34,
		"grain": 0.016,
		"grain_size": 860.0,
	},
}


static func grade(preset: String) -> Dictionary:
	return GRADES.get(preset, GRADES["exterior_haze"])


static func material_path(preset: String) -> String:
	return "res://environments/grade/grade_%s.tres" % preset


## Every uniform the post shader reads, as the shader names them. The shader's own defaults are all
## neutral, so a missing key in the table is a neutral grade rather than a broken one.
static func uniforms(preset: String) -> Dictionary:
	var g := grade(preset)
	return {
		"exposure": float(g["exposure"]),
		"black_point": float(g["black_point"]),
		"lift": g["lift"],
		"gamma": g["gamma"],
		"gain": g["gain"],
		"shadow_tint": g["shadow_tint"],
		"mid_tint": g["mid_tint"],
		"high_tint": g["high_tint"],
		"shadow_zone": float(g["shadow_zone"]),
		"highlight_zone": float(g["highlight_zone"]),
		"saturation": float(g["saturation"]),
		"contrast": float(g["contrast"]),
		"shoulder": float(g["shoulder"]),
		"ca": float(g["ca"]),
		"ca_power": float(g["ca_power"]),
		"vignette": float(g["vignette"]),
		"vignette_softness": float(g["vignette_softness"]),
		"grain": float(g["grain"]),
		"grain_size": float(g["grain_size"]),
	}
