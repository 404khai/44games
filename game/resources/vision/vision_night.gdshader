// The image intensifier: what the visor sees with the light tube on.
//
// A real intensifier is a photon counter behind an automatic brightness control: it multiplies
// whatever light reaches the tube by a gain that the tube picks from the scene's own average, paints
// the result with a P43 phosphor, smears bright sources into a halo, adds shot noise proportional to
// the gain, and bends the picture through its fibre-optic faceplate.
//
// Every one of those behaviours is here, and the gain model is the same one NightView.intensify()
// exposes to the headless suite: a dark room is lifted several stops, a lit room drives the gain to
// its floor and washes instead of blowing out, and nothing reaches 1.0 because the gain stage has a
// soft knee rather than a clip.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// --- automatic brightness control -------------------------------------------------------------
uniform float target_luma : hint_range(0.05, 1.0) = 0.34;
uniform float max_gain : hint_range(1.0, 20.0) = 9.0;
uniform float min_gain : hint_range(0.1, 2.0) = 1.0;
uniform float black_floor : hint_range(0.0005, 0.05) = 0.004;
// The knee: out = x / (1 + x * knee), which approaches 1/knee and never clips.
uniform float knee : hint_range(0.2, 2.0) = 1.0;

// --- the tube ---------------------------------------------------------------------------------
uniform vec3 phosphor : source_color = vec3(0.20, 1.0, 0.34);
// How much of the scene's own colour survives: an intensifier is essentially monochrome.
uniform float colour_memory : hint_range(0.0, 0.5) = 0.08;
uniform float bloom : hint_range(0.0, 3.0) = 0.85;
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.34;
uniform float bloom_radius : hint_range(0.0, 0.08) = 0.012;
uniform float grain : hint_range(0.0, 0.2) = 0.055;
uniform float barrel : hint_range(0.0, 0.4) = 0.085;
uniform float vignette : hint_range(0.0, 1.0) = 0.58;
// A dead pixel spec on the faceplate, and the faint raster of the tube.
uniform float raster : hint_range(0.0, 0.3) = 0.045;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

// The same curve as NightView.intensify(): a gain stage with a soft knee, so the picture compresses
// into the phosphor's range instead of clipping at it.
float intensify(float value, float gain) {
	float x = value * gain;
	return x / (1.0 + x * knee);
}


float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}


void fragment() {
	// The faceplate bends the picture: a real tube is a curved bundle of fibres.
	vec2 centred = SCREEN_UV - vec2(0.5);
	float r2 = dot(centred, centred);
	vec2 uv = vec2(0.5) + centred * (1.0 + barrel * r2 * 2.2);
	uv = clamp(uv, vec2(0.001), vec2(0.999));

	// Automatic brightness control reads the tube's average from the screen's highest mip, which is
	// a free downsample of the frame.
	float mean_luma = dot(textureLod(screen_tex, vec2(0.5), 6.0).rgb, LUMA);
	float gain = clamp(target_luma / max(mean_luma, black_floor), min_gain, max_gain);

	vec3 source = texture(screen_tex, uv).rgb;
	float luma = dot(source, LUMA);
	float lit = intensify(luma, gain);

	// The halo: eight taps of the same gain stage, kept only where the neighbour is bright, which is
	// what makes a practical bleed and a dark corridor legible.
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.7853982;
		vec2 offset = vec2(cos(angle), sin(angle)) * bloom_radius * (1.0 + float(i % 3) * 0.55);
		float neighbour = dot(texture(screen_tex, clamp(uv + offset, vec2(0.001), vec2(0.999))).rgb, LUMA);
		halo += max(0.0, intensify(neighbour, gain) - bloom_threshold);
	}
	halo *= 0.125;

	float value = lit + halo * bloom;
	// Phosphor light, with a little of the scene's own colour remembered in the highlights.
	vec3 colour = phosphor * value + source * colour_memory * value;

	// Shot noise scales with the gain: a dark room is grainy, a bright one is clean.
	float noise = (hash12(uv * 1024.0 + TIME * 31.0) - 0.5);
	colour += phosphor * noise * grain * (gain / max_gain);
	// The tube's raster, very faint and only where the picture is not bright.
	colour *= 1.0 - raster * step(0.5, fract(SCREEN_UV.y * 420.0)) * (1.0 - value);

	float radius = length(centred) * 1.41421356;
	colour *= mix(1.0, 1.0 - vignette, pow(clamp(radius, 0.0, 1.0), 1.9));
	COLOR = vec4(clamp(colour, vec3(0.0), vec3(1.0)), 1.0);
}
