// Marsh surface. Depth-graded and lit rather than flat: colour runs from a bright shallow teal at
// the shore to near-black in the channels, the fresnel picks up the sky at grazing angles, a foam
// line breaks against every shore, and two slow ripple trains move the specular so the water reads
// as standing water rather than a painted plane. Depth comes from the scene depth buffer, so it is
// correct from any camera and needs no precomputed mask.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, diffuse_burley;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

uniform vec3 shallow_color : source_color = vec3(0.129, 0.804, 0.780);
uniform vec3 deep_color : source_color = vec3(0.010, 0.043, 0.063);
uniform vec3 sky_tint : source_color = vec3(0.408, 0.596, 0.690);
uniform vec3 foam_color : source_color = vec3(0.878, 0.949, 0.937);
uniform float max_depth = 4.5;
uniform float base_alpha = 0.34;
uniform float rim_alpha = 0.96;
uniform float surface_roughness = 0.06;
uniform float ripple_strength = 0.045;
uniform float ripple_scale = 0.42;
uniform float foam_width = 0.7;
uniform float time_scale = 1.0;

varying vec3 world_pos;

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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * time_scale;
	// Two offset wave trains: slow swell plus a shorter chop. Gradients give the normal without
	// a texture, and the specular does the rest.
	vec2 p = world_pos.xz * ripple_scale;
	float h1 = vnoise(p + vec2(t * 0.06, t * 0.04));
	float h2 = vnoise(p * 2.3 - vec2(t * 0.09, t * 0.05));
	float h3 = vnoise(p * 5.1 + vec2(t * 0.13, -t * 0.11));
	float e = 0.35;
	float dx = (vnoise(p + vec2(e, 0.0) + vec2(t * 0.06, t * 0.04)) - h1)
			+ (vnoise(p * 2.3 + vec2(e * 2.3, 0.0) - vec2(t * 0.09, t * 0.05)) - h2) * 0.5
			+ (vnoise(p * 5.1 + vec2(e * 5.1, 0.0) + vec2(t * 0.13, -t * 0.11)) - h3) * 0.22;
	float dz = (vnoise(p + vec2(0.0, e) + vec2(t * 0.06, t * 0.04)) - h1)
			+ (vnoise(p * 2.3 + vec2(0.0, e * 2.3) - vec2(t * 0.09, t * 0.05)) - h2) * 0.5
			+ (vnoise(p * 5.1 + vec2(0.0, e * 5.1) + vec2(t * 0.13, -t * 0.11)) - h3) * 0.22;
	vec3 wave_normal = normalize(vec3(-dx * ripple_strength, 1.0, -dz * ripple_strength));

	// Depth from the scene buffer: how much water is between this fragment and the ground behind it.
	float scene_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	view_pos.xyz /= view_pos.w;
	float thickness = max(0.0, (-view_pos.z) - (-VERTEX.z));
	float depth_t = clamp(thickness / max_depth, 0.0, 1.0);

	float fresnel = pow(1.0 - clamp(dot(wave_normal, VIEW), 0.0, 1.0), 3.2);
	vec3 body = mix(shallow_color, deep_color, smoothstep(0.18, 1.0, depth_t));
	body = mix(body, sky_tint, fresnel * 0.55);

	// Foam: a broken line where the water meets the ground, plus a thin secondary wash.
	float edge = 1.0 - smoothstep(0.0, foam_width, thickness);
	float break_up = smoothstep(0.32, 0.78, vnoise(world_pos.xz * 0.9 + vec2(t * 0.15, 0.0)));
	float foam = edge * (0.45 + 0.55 * break_up);

	ALBEDO = mix(body, foam_color, foam * 0.85);
	ALPHA = mix(base_alpha, rim_alpha, fresnel);
	ALPHA = max(ALPHA, foam * 0.9);
	ROUGHNESS = mix(surface_roughness + depth_t * 0.05, 0.45, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.65, 0.3, foam);
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_normal, 0.0)).xyz);
}
