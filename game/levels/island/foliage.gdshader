// Island foliage: two-sided, alpha-free geometry with wind sway driven by the instance origin, so
// every clump moves on its own phase. Per-instance tint comes through MultiMesh custom data, which
// keeps one species reading as many without extra materials.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.18, 0.29, 0.24, 1.0);
uniform vec4 tip_color : source_color = vec4(0.32, 0.42, 0.31, 1.0);
uniform float height_hint = 1.0;
uniform float sway_strength = 0.10;
uniform float sway_speed = 1.4;
uniform vec2 wind_dir = vec2(0.75, 0.66);
uniform float tint_strength = 0.35;
uniform float roughness_value = 0.86;
uniform float translucency = 0.18;

varying float v_height;
varying vec3 v_instance_tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.17 + origin.z * 0.23;
	float t = TIME * sway_speed + phase;
	float bend = clamp(VERTEX.y / height_hint, 0.0, 1.0);
	bend = bend * bend;
	float gust = 0.65 + 0.35 * sin(TIME * 0.27 + origin.x * 0.01);
	float amp = sway_strength * bend * gust;
	VERTEX.x += (sin(t) * 0.8 + sin(t * 2.7 + 1.3) * 0.2) * amp * wind_dir.x;
	VERTEX.z += (sin(t * 0.9 + 0.7) * 0.8 + cos(t * 3.1) * 0.2) * amp * wind_dir.y;
	VERTEX.y -= amp * 0.25 * bend;
	v_height = clamp(VERTEX.y / height_hint, 0.0, 1.0);
	v_instance_tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb, tint_strength);
}

void fragment() {
	vec3 col = mix(base_color.rgb, tip_color.rgb, smoothstep(0.15, 1.0, v_height));
	// A touch of darkening at grazing angles keeps dense clumps reading as volume, not paper.
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	col *= v_instance_tint;
	col = mix(col, col * 0.74, fresnel * 0.55);
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.22;
	METALLIC = 0.0;
	BACKLIGHT = vec3(translucency);
}
