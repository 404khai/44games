// Sword swing ribbon. Vertex colour carries age+speed brightness, UV.y runs across the blade
// (0 at the cutting edge, 1 at the inner spine), giving the white core with an acid edge from
// style-guide §7. Additive, unshaded, no depth write so it never occludes the blade.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 core_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.75, 1.0, 0.12, 1.0);
uniform float intensity = 3.0;

varying vec4 v_color;
varying vec2 v_uv;

void vertex() {
	v_color = COLOR;
	v_uv = UV;
}

void fragment() {
	float edge = smoothstep(0.0, 0.55, v_uv.y);
	vec3 col = mix(edge_tint.rgb, core_tint.rgb, edge);
	ALBEDO = col * intensity * v_color.a;
}
