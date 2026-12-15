// Sky bodies: a banded gas giant, its moon and a debris ring. Unshaded and fog-exempt — these are
// painted into the sky the way Marathon's world paints its enormous neighbours, so they must not be
// dimmed by the haze that gives the island its scale.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

uniform vec3 band_dark : source_color = vec3(0.106, 0.043, 0.243);
uniform vec3 band_mid : source_color = vec3(0.325, 0.145, 0.545);
uniform vec3 band_light : source_color = vec3(0.435, 0.318, 0.647);
uniform vec3 limb_color : source_color = vec3(0.298, 0.478, 0.573);
uniform float band_count = 9.0;
uniform float band_warp = 0.06;
uniform float turbulence = 0.8;
uniform float limb_strength = 0.45;
uniform float brightness = 0.88;
uniform float crater_scale = 0.0;

varying vec3 local_dir;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p *= 2.07;
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	local_dir = normalize(VERTEX);
}

void fragment() {
	float lat = local_dir.y;
	float flow = fbm(vec2(lat * 6.0, local_dir.x * 2.4) + local_dir.z * 1.3);
	float bands = sin((lat + flow * band_warp) * band_count * 3.14159);
	float t = bands * 0.5 + 0.5;
	vec3 col = mix(band_dark, band_mid, smoothstep(0.05, 0.55, t));
	col = mix(col, band_light, smoothstep(0.62, 0.98, t));
	// Storm streaks along the bands, the way a gas giant's zones bleed into each other.
	float streak = fbm(vec2(lat * 24.0, local_dir.z * 3.0 + local_dir.x * 1.1));
	col *= 0.86 + streak * 0.30 * turbulence;
	// A few hard-edged dark bands: the graphic note the brief asks for, not a soft gradient.
	float hard = step(0.72, fract(lat * band_count * 0.5 + flow * 0.05));
	col = mix(col, band_dark * 0.7, hard * 0.18);
	// Cratered moon: only used when crater_scale > 0.
	if (crater_scale > 0.0) {
		float c = fbm(local_dir.xz * 26.0 + local_dir.y * 12.0);
		col *= mix(1.0, 0.55 + step(0.55, c) * 0.55, crater_scale);
	}
	float limb = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	col += limb_color * limb * limb_strength;
	ALBEDO = col * brightness;
}
