// Graybox surface: world-space triplanar 1 m / 4 m grid so scale reads at any distance.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.49, 0.514, 0.537, 1.0);
uniform vec4 line_color : source_color = vec4(0.25, 0.27, 0.29, 1.0);
uniform vec4 major_color : source_color = vec4(0.12, 0.13, 0.14, 1.0);
uniform float minor_size = 1.0;
uniform float major_every = 4.0;
uniform float line_width = 0.012;
uniform float line_fade_distance = 70.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.72;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid(vec2 p, float size, float width) {
	vec2 cellp = abs(fract(p / size - 0.5) - 0.5) * size;
	vec2 aa = fwidth(p) * 0.75;
	vec2 l = 1.0 - smoothstep(vec2(width) - aa, vec2(width) + aa, cellp);
	return max(l.x, l.y);
}

float triplanar_grid(float size, float width, vec3 w) {
	return grid(world_pos.zy, size, width) * w.x
			+ grid(world_pos.xz, size, width) * w.y
			+ grid(world_pos.xy, size, width) * w.z;
}

void fragment() {
	vec3 n = pow(abs(world_normal), vec3(8.0));
	n /= (n.x + n.y + n.z);
	float fade = 1.0 - smoothstep(line_fade_distance * 0.4, line_fade_distance, length(world_pos - CAMERA_POSITION_WORLD));
	float minor = triplanar_grid(minor_size, line_width, n) * fade;
	float major = triplanar_grid(minor_size * major_every, line_width * 1.8, n) * fade;
	vec3 c = mix(base_color.rgb, line_color.rgb, minor * 0.55);
	c = mix(c, major_color.rgb, major * 0.75);
	ALBEDO = c;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
}
