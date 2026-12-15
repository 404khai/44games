// The thermal composite: turns the heat pass plus the eye frame into a heat picture.
//
// Two inputs. The heat buffer (a second camera, scripts/vision/thermal_view.gd) holds a *number* per
// pixel: the surface temperature normalised to the imager's band, 0 at ambient and 1 at the top of
// the band, on black. The eye frame holds the world as the player sees it, which is what the cold
// half of the picture is built from: a thermal imager shows masonry, deck and fog as a flat cold
// body at ambient, and that structure is the graded frame's own luminance compressed into a narrow
// cold band. Hot pixels come from the heat buffer and from nothing else, so a bright lamp cannot
// read as a hot body and a body always reads at its own temperature.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D heat_tex : repeat_disable, filter_linear;

// The imager's palette, cold floor to white-hot. Ironbow: near-black violet, deep blue, magenta-red,
// orange, then pale yellow-white, which is how a real microbolometer's display ramp reads.
uniform vec3 ramp0 : source_color = vec3(0.030, 0.036, 0.090);
uniform vec3 ramp1 : source_color = vec3(0.070, 0.115, 0.380);
uniform vec3 ramp2 : source_color = vec3(0.420, 0.090, 0.360);
uniform vec3 ramp3 : source_color = vec3(0.950, 0.330, 0.090);
uniform vec3 ramp4 : source_color = vec3(1.000, 0.870, 0.520);

// The cold body's own read: the frame's luminance stretched over the imager's cold band. A dark
// interior sits near the floor and its structure still reads; a bright one saturates the band.
// The coldest thing the imager sees is still a body: masonry, deck and fog all sit at ambient and
// all of it emits. `ambient_floor` is where an ambient surface lands on the ramp whatever the room's
// lighting is, so an unlit corridor reads as structure in cold violet rather than as a black void —
// the eye frame's luminance then only adds the detail on top of it.
uniform float ambient_floor : hint_range(0.0, 0.6) = 0.44;
uniform float cold_reach : hint_range(0.05, 1.0) = 0.55;
uniform float cold_curve : hint_range(0.3, 2.0) = 0.55;
// A hot pixel has to beat this much before it counts, so a cold lit wall cannot leak into the ramp.
uniform float hot_threshold : hint_range(0.0, 0.5) = 0.025;
uniform float hot_gain : hint_range(0.5, 3.0) = 1.25;
// Emissive sources are hot in life as well as in fiction: a practical reads warm on a real imager.
uniform float emissive_warmth : hint_range(0.0, 1.0) = 0.18;
uniform float emissive_from : hint_range(0.2, 0.95) = 0.72;
// Between the two: an isotherm band, the tone step a real imager's display puts in the middle.
uniform float isotherm : hint_range(0.0, 0.2) = 0.04;
uniform float isotherm_center : hint_range(0.0, 1.0) = 0.45;
// Vignette and grain of the lens and the sensor.
uniform float vignette : hint_range(0.0, 1.0) = 0.34;
uniform float grain : hint_range(0.0, 0.1) = 0.022;
uniform float gain : hint_range(0.2, 3.0) = 1.0;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);


vec3 ironbow(float t) {
	t = clamp(t, 0.0, 1.0);
	if (t < 0.28) {
		return mix(ramp0, ramp1, t / 0.28);
	}
	if (t < 0.52) {
		return mix(ramp1, ramp2, (t - 0.28) / 0.24);
	}
	if (t < 0.76) {
		return mix(ramp2, ramp3, (t - 0.52) / 0.24);
	}
	return mix(ramp3, ramp4, (t - 0.76) / 0.24);
}


float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}


void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 eye = texture(screen_tex, uv).rgb;
	float eye_luma = dot(eye, LUMA);

	// The cold body: the world's own structure, stretched over the bottom of the ramp. Everything
	// that is not a thermal source lives here, which is what makes the picture read as a place.
	float cold = pow(clamp(eye_luma / max(0.02, cold_reach), 0.0, 1.0), cold_curve);
	// The hot body: the heat pass, on its own, never inferred from the eye frame. The pass writes the
	// temperature in red and a flat 1.0 in green wherever it saw a tagged surface, so green is the
	// coverage mask and the clear background is (0, 0, 0).
	vec4 heat = texture(heat_tex, uv);
	cold = max(cold, heat.g * ambient_floor);
	vec3 picture = mix(ramp0, ramp1, clamp(cold, 0.0, 1.0));

	float hot = heat.r;
	hot = max(0.0, hot - hot_threshold) / max(0.001, 1.0 - hot_threshold);
	hot = clamp(hot * hot_gain, 0.0, 1.0);
	// A practical is heat too: a lamp core or a lit strip reads warm even though it is not a source.
	float lit = smoothstep(emissive_from, 0.98, eye_luma) * emissive_warmth;
	hot = max(hot, lit);
	// The isotherm band: a stepped tone around the mid band, as an imager's display shows.
	if (hot > isotherm_center - isotherm && hot < isotherm_center + isotherm) {
		hot += isotherm * 0.45;
	}
	if (hot > 0.001) {
		picture = mix(picture, ironbow(0.30 + hot * 0.70), smoothstep(0.0, 0.05, hot));
	}

	vec2 centred = uv - vec2(0.5);
	float radius = length(centred) * 1.41421356;
	picture *= mix(1.0, 1.0 - vignette, pow(clamp(radius, 0.0, 1.0), 1.8)) * gain;
	picture += (hash12(uv * 1024.0 + TIME * 7.0) - 0.5) * grain * 2.0;
	COLOR = vec4(clamp(picture, vec3(0.0), vec3(1.0)), 1.0);
}
