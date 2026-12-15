// The shared post chain. One shader, applied to every preset and to the character stage, so the whole
// project is graded the same way: filmic knee, per-preset colour script, lens aberration at the frame
// edges, vignette, grain.
//
// It runs on a full-screen ColorRect in a CanvasLayer below the UI layers, so it grades the world and
// leaves the HUD clean. The AgX tonemap happens earlier, in the Environment; this is the creative
// grade on top of it, and it is where the black floor and the highlight knee are enforced, because a
// display-referred grade can state them exactly and a scene-referred exposure cannot.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

// --- structure ------------------------------------------------------------------------------------
uniform float exposure : hint_range(0.2, 3.0) = 1.0;
// Black floor: [black_point, 1] is remapped to [0, 1]. Nothing gets out below black_point.
uniform float black_point : hint_range(0.0, 0.12) = 0.0;
uniform vec3 lift : source_color = vec3(0.0);
uniform vec3 gamma : source_color = vec3(1.0);
uniform vec3 gain : source_color = vec3(1.0);
uniform float saturation : hint_range(0.0, 2.5) = 1.0;
uniform float contrast : hint_range(0.5, 2.0) = 1.0;
// Filmic knee above 0.75: 1.0 pulls a 1.0 pixel down to about 0.87, so a practical keeps its colour.
uniform float shoulder : hint_range(0.0, 2.0) = 0.0;

// --- colour script --------------------------------------------------------------------------------
uniform vec3 shadow_tint : source_color = vec3(1.0);
uniform vec3 mid_tint : source_color = vec3(1.0);
uniform vec3 high_tint : source_color = vec3(1.0);
uniform float shadow_zone : hint_range(0.0, 0.6) = 0.0;
uniform float highlight_zone : hint_range(0.2, 1.0) = 1.0;
uniform float tint_strength : hint_range(0.0, 1.0) = 0.85;

// --- lens and film --------------------------------------------------------------------------------
uniform float ca : hint_range(0.0, 0.02) = 0.0;
uniform float ca_power : hint_range(1.0, 6.0) = 2.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_softness : hint_range(0.0, 1.0) = 0.4;
uniform float grain : hint_range(0.0, 0.1) = 0.0;
uniform float grain_size : hint_range(100.0, 3000.0) = 900.0;
// 1.0 animates the grain per frame (film), 0.0 freezes it (a still that must match another still).
uniform float grain_time_scale : hint_range(0.0, 1.0) = 1.0;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centred = uv - vec2(0.5);
	float radius = length(centred) * 1.41421356;

	// Chromatic aberration grows with the radius: dead centre, a pixel of colour split at the corners.
	float split = ca * pow(clamp(radius, 0.0, 1.0), ca_power);
	vec3 colour;
	colour.r = texture(screen_tex, uv + centred * split).r;
	colour.g = texture(screen_tex, uv).g;
	colour.b = texture(screen_tex, uv - centred * split).b;

	// Grain goes on before the toe: the toe is what guarantees the black floor, so nothing may be added
	// to the frame after it. Weighted into the shadows, where film grain actually lives.
	float noise = hash12(uv * grain_size + vec2(TIME * 61.7, TIME * 37.3) * grain_time_scale) - 0.5;
	colour += noise * grain * (1.0 - 0.65 * clamp(dot(colour, LUMA), 0.0, 1.0));

	// Structure: exposure, then ASC-style lift/gamma/gain, then the black toe.
	colour = max(colour, vec3(0.0)) * exposure;
	colour = colour * gain + lift * (1.0 - clamp(colour, vec3(0.0), vec3(1.0)));
	colour = pow(max(colour, vec3(0.0)), vec3(1.0) / max(gamma, vec3(0.05)));
	colour = max(colour - vec3(black_point), vec3(0.0)) / max(1.0 - black_point, 0.001);

	// Contrast around mid grey, luminance-based so black stays black.
	float luma = dot(colour, LUMA);
	colour = max(mix(vec3(luma), colour, contrast), vec3(0.0));

	// Saturation around the pixel's own luminance: the palette's colour statements saturate hard in the
	// midtones without a channel being allowed to go negative.
	luma = dot(colour, LUMA);
	colour = max(mix(vec3(luma), colour, saturation), vec3(0.0));

	// The colour script: three luma zones, each pulling toward the hue that owns it.
	luma = dot(colour, LUMA);
	float shadowness = 1.0 - smoothstep(0.0, max(shadow_zone, 0.001), luma);
	float highlightness = smoothstep(highlight_zone, 1.0, luma);
	float middleness = clamp(1.0 - shadowness - highlightness, 0.0, 1.0);
	vec3 tint = shadow_tint * shadowness + mid_tint * middleness + high_tint * highlightness;
	// The tints are multipliers around 1.0; `tint_strength` decides how far the script is allowed to go.
	colour *= mix(vec3(1.0), tint, tint_strength);
	colour = max(colour, vec3(0.0));

	// Filmic knee, per channel, so a bloom core rolls off to its own colour instead of to white.
	vec3 knee = max(colour - vec3(0.75), vec3(0.0));
	colour = min(colour, vec3(0.75)) + knee / (1.0 + shoulder * 4.0 * knee);

	// Vignette: the corners of the frame fall away, which is what gives the references their weight.
	float falloff = smoothstep(vignette_softness, 1.18, radius);
	colour *= 1.0 - vignette * pow(falloff, 1.5);

	COLOR = vec4(clamp(colour, vec3(0.0), vec3(1.0)), 1.0);
}
