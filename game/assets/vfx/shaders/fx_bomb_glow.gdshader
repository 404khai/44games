// Ambient bomb glow: a soft halo whose brightness breathes, plus a faint inner ring so the pulse
// reads as a machine cycling rather than a lamp. Billboarded, additive.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.25, 0.78, 1.0, 1.0);
uniform float intensity = 1.4;
uniform float pulse_speed = 3.2;
uniform float pulse_depth = 0.45;
uniform float falloff = 2.2;
uniform float ring = 0.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
	// Billboard, keeping the node's scale: the camera basis is unit length, so a plain
	// INV_VIEW_MATRIX copy silently throws away any scale the effect script animates (the fireball
	// swell, the collapsing muzzle core).
	vec3 billboard_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz),
			length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0] * billboard_scale.x, INV_VIEW_MATRIX[1] * billboard_scale.y,
			INV_VIEW_MATRIX[2] * billboard_scale.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float glow = pow(max(1.0 - r, 0.0), falloff);
	float pulse = (1.0 - pulse_depth) + pulse_depth * (0.5 + 0.5 * sin(TIME * pulse_speed));
	float band = smoothstep(0.02, 0.0, abs(r - 0.42)) * ring;
	ALBEDO = tint.rgb * v_color.rgb * intensity * (glow + band) * pulse * v_color.a;
}
