// World-space diagonal hazard stripes for graybox trims and danger edges.
shader_type spatial;
render_mode cull_back;

uniform vec4 color_a : source_color = vec4(1.0, 0.824, 0.122, 1.0);
uniform vec4 color_b : source_color = vec4(0.04, 0.043, 0.05, 1.0);
uniform float period = 0.4;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.55;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = fract((world_pos.x + world_pos.y + world_pos.z) / period);
	ALBEDO = mix(color_b.rgb, color_a.rgb, step(0.5, t));
	ROUGHNESS = roughness_value;
}
