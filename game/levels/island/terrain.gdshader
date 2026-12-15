// Island ground: flat graphic bands keyed to height and slope, with the boundaries broken up by
// noise so they read as geology and not as contour lines. No textures: the style guide's
// "few materials, flat colour" rule, with wear carried by bevel-free slope shading.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float sea_level = 1.15;
uniform vec3 sand_color : source_color = vec3(0.45, 0.37, 0.25);
uniform vec3 wet_sand_color : source_color = vec3(0.13, 0.13, 0.12);
uniform vec3 grass_color : source_color = vec3(0.10, 0.28, 0.20);
uniform vec3 moss_color : source_color = vec3(0.04, 0.14, 0.12);
uniform vec3 rock_color : source_color = vec3(0.17, 0.19, 0.23);
uniform vec3 rock_dark_color : source_color = vec3(0.035, 0.045, 0.06);
uniform vec3 algae_color : source_color = vec3(0.01, 0.33, 0.30);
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

	// Stratified rock: hard stepped bands keyed to height, tilted by the grain so a cliff reads as
	// sedimentary beds rather than a grey slope. This is the graphics, not a texture.
	float band_h = h * 1.35 + wobble * 0.9;
	float strata = floor(band_h * 2.0) * 0.5 + step(0.62, fract(band_h * 2.0)) * 0.5;
	float ledge = smoothstep(0.55, 0.72, fract(band_h * 3.0)) * smoothstep(0.30, 0.55, slope);
	vec3 rock_mix = mix(rock_dark_color, rock_color, clamp(strata * 0.75 + 0.25, 0.0, 1.0));
	rock_mix = mix(rock_mix, rock_dark_color * 0.6, ledge * 0.55);
	rock_mix *= 0.88 + grain * 0.35;
	// Gravel: a fine, high-frequency break-up over flat ground so no large surface sits at one value.
	float gravel = smoothstep(0.42, 0.72, fbm(world_pos.xz * 0.9)) * smoothstep(0.55, 0.15, slope);
	vec3 albedo = mix(ground, rock_mix, rock);
	albedo = mix(albedo, albedo * 1.22, gravel * 0.45);
	albedo = mix(albedo, algae_color, algae * 0.85);

	// Shoreline: a dark wet band with a hard upper edge, then a thin foam-bright line where the
	// terrain meets the marsh. The hard edge is what makes the waterline read at 100 m.
	float wet = smoothstep(sea_level + 1.35, sea_level + 0.25, h);
	albedo = mix(albedo, wet_sand_color * 0.55, wet * 0.85);
	float shore = smoothstep(sea_level + 0.62, sea_level + 0.42, h) * smoothstep(sea_level + 0.12, sea_level + 0.30, h);
	albedo = mix(albedo, vec3(0.42, 0.52, 0.53), shore * 0.55);

	// Panel-scale value variation, restrained so the fog and the props stay dominant.
	albedo *= 1.0 + (grain * 2.0 + fine) * detail_strength;
	ALBEDO = albedo;
	ROUGHNESS = mix(mix(0.94, 0.30, algae), 0.66, rock);
	SPECULAR = mix(mix(0.22, 0.62, algae), 0.42, rock);
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
}
