// Muzzle-flash card: white-hot core inside a hard-edged star of 4-6 spikes, drawn procedurally
// (style-guide §7: "2-3 frames ... hard-edged star of 4-6 spikes ... no smoke puff").
// Additive and billboarded; the scene scales and spins the quad per shot.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.42, 0.1, 1.0);
uniform float intensity = 6.0;
uniform float spikes = 4.0;
uniform float spike_sharpness = 3.0;
uniform float core_radius = 0.34;
uniform float reach = 0.95;
uniform vec2 stretch = vec2(1.0, 1.0);

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) / stretch;
	float r = length(p);
	float a = atan(p.y, p.x);
	// Cosine lobes land on the axes for an even spike count.
	float lobes = pow(abs(cos(a * spikes * 0.5)), spike_sharpness);
	float limit = mix(core_radius, reach, lobes);
	float star = 1.0 - smoothstep(limit * 0.82, limit, r);
	float core = 1.0 - smoothstep(core_radius * 0.25, core_radius, r);
	float mask = max(star, core);
	vec3 col = mix(tint.rgb * v_color.rgb, vec3(1.0), core * 0.95);
	ALBEDO = col * intensity * mask * v_color.a;
}
