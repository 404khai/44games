// Muzzle cone: a hard-edged volume of light tapering away from the barrel. Additive, unshaded,
// built on a cylinder whose UV.y runs muzzle (0) to tip (1); brightness falls off with distance
// and along the sides so it reads as a flash rather than a solid cone.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.15, 1.0);
uniform float intensity = 3.5;
uniform float falloff = 1.8;
uniform float rim = 1.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
}

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float body = pow(1.0 - along, falloff);
	float edge = mix(1.0, 0.55, rim * (0.5 + 0.5 * sin(UV.x * TAU * 3.0)));
	ALBEDO = tint.rgb * v_color.rgb * intensity * body * edge * v_color.a;
}
