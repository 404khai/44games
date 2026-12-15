// Soft additive glow card: the armour-impact halo, the bomb's ambient pulse and explosion core.
// Billboards always, with an exponent that keeps the falloff tight so it reads as light, not fog.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.25, 1.0);
uniform float intensity = 1.0;
uniform float falloff = 2.5;
uniform float pulse_speed = 0.0;
uniform float pulse_depth = 0.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float glow = pow(max(1.0 - r, 0.0), falloff);
	float pulse = 1.0 - pulse_depth + pulse_depth * (0.5 + 0.5 * sin(TIME * pulse_speed));
	ALBEDO = tint.rgb * v_color.rgb * intensity * glow * pulse * v_color.a;
}
