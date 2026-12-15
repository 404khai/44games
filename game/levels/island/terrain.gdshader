// Island ground: flat graphic bands keyed to height and slope, with the boundaries broken up by
// noise so they read as geology and not as contour lines. No textures: the style guide's
// "few materials, flat colour" rule, with wear carried by bevel-free slope shading.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float sea_level = 1.15;
uniform vec3 sand_color : source_color = vec3(0.40, 0.36, 0.29);
uniform vec3 wet_sand_color : source_color = vec3(0.13, 0.13, 0.12);
uniform vec3 grass_color : source_color = vec3(0.13, 0.26, 0.19);
uniform vec3 moss_color : source_color = vec3(0.05, 0.13, 0.11);
uniform vec3 rock_color : source_color = vec3(0.19, 0.21, 0.24);
uniform vec3 rock_dark_color : source_color = vec3(0.035, 0.045, 0.06);
uniform vec3 algae_color : source_color = vec3(0.02, 0.29, 0.27);
uniform float band_softness = 0.22;
uniform float noise_scale = 0.05;
uniform float detail_strength = 0.09;

varying vec3 world_pos;
varying vec3 world_normal;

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
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = world_pos.y;
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float grain = fbm(world_pos.xz * noise_scale) - 0.5;
	float fine = fbm(world_pos.xz * noise_scale * 9.0) - 0.5;
	float wobble = grain * 3.4 + fine * 0.5;

	// Rock takes over on slopes and on the highest ground, with a noisy border.
	float rock = smoothstep(0.26 + wobble * 0.03, 0.46 + wobble * 0.03, slope);
	rock = max(rock, smoothstep(30.0 + wobble * 4.0, 44.0 + wobble * 4.0, h) * 0.85);
	rock = max(rock, smoothstep(34.0, 52.0, h + wobble * 2.0) * step(10.0, h));

	vec3 grass = mix(grass_color, moss_color, smoothstep(12.0 + wobble, 34.0 + wobble, h));
	vec3 ground = mix(sand_color, grass, smoothstep(sea_level + 0.9 + wobble * 0.5, sea_level + 3.6 + wobble * 0.6, h));
	ground = mix(wet_sand_color, ground, smoothstep(sea_level - 0.6, sea_level + 0.8 + wobble * 0.3, h));

	// Algae mats where the ground is barely under the water: Dire Marsh's teal soupy edges.
	float algae = smoothstep(sea_level + 0.9, sea_level - 0.3, h) * smoothstep(sea_level - 3.6, sea_level - 0.4, h);
	algae *= smoothstep(0.24, 0.52, fbm(world_pos.xz * 0.018));

	vec3 rock_mix = mix(rock_dark_color, rock_color, smoothstep(0.35, 0.85, world_normal.y));
	vec3 albedo = mix(ground, rock_mix, rock);
	albedo = mix(albedo, algae_color, algae * 0.85);

	// Panel-scale value variation, restrained so the fog and the props stay dominant.
	albedo *= 1.0 + (grain * 2.0 + fine) * detail_strength;
	ALBEDO = albedo;
	ROUGHNESS = mix(mix(0.94, 0.30, algae), 0.66, rock);
	SPECULAR = mix(mix(0.22, 0.62, algae), 0.42, rock);
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
}
