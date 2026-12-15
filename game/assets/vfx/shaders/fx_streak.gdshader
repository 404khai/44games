// Elongated additive streak: tracers, splash droplets, wind lines and ember tails.
// The particle is aligned along its velocity (GPUParticles3D.transform_align), so UV.y runs
// head to tail. A hot head and a fast tail falloff keep it a line, not a smear.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float intensity = 4.0;
uniform float head_falloff = 3.0;
uniform float width_softness = 0.7;
uniform float flicker = 0.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float width = 1.0 - smoothstep(1.0 - width_softness, 1.0, across);
	float head = pow(clamp(UV.y, 0.0, 1.0), head_falloff);
	float tail = smoothstep(0.0, 0.08, UV.y);
	float pulse = 1.0;
	if (flicker > 0.0) {
		pulse = 1.0 - flicker * 0.5 * (0.5 + 0.5 * sin(TIME * 40.0 + UV.y * 30.0));
	}
	float a = width * head * tail * pulse;
	ALBEDO = tint.rgb * v_color.rgb * intensity * a * v_color.a;
}
