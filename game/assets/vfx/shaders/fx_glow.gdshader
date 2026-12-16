// Soft additive glow card: the armour-impact halo, the bomb's ambient pulse and the blast core.
// Billboards always, with an exponent that keeps the falloff tight so it reads as light, not fog.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.25, 1.0);
uniform float intensity = 1.0;
uniform float falloff = 2.5;
uniform float pulse_speed = 0.0;
uniform float pulse_depth = 0.0;
uniform float fog_response = 0.8;
// Pushes the middle of the card past white, for the frame or two a blast core is saturated.
uniform float hot = 0.0;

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
	float pulse = 1.0 - pulse_depth + pulse_depth * (0.5 + 0.5 * sin(TIME * pulse_speed));
	vec3 col = mix(tint.rgb * v_color.rgb, vec3(1.0), clamp(hot * glow, 0.0, 1.0));
	float weight = mix(1.0, vfx_atmo_weight(VFX_VIEW_DIST), clamp(fog_response, 0.0, 1.0));
	ALBEDO = col * intensity * glow * pulse * v_color.a * weight;
}
