// Square spark / chip card. Billboarded, unshaded and additive so HDR colour blooms rather than
// softening in a blur. The shape is a hard square with a hot core, never a round dot
// (style-guide §7: particles are geometric). Reads the level's fog for its scattered halo.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.72, 0.18, 1.0);
uniform float intensity = 5.0;
uniform float edge_softness = 0.18;
uniform float core = 0.45;
uniform float fog_response = 1.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float box = max(p.x, p.y);
	float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, box);
	float hot = 1.0 - smoothstep(core * 0.5, core, box);
	vec3 base = tint.rgb * v_color.rgb;
	vec3 col = mix(base, vec3(1.0), hot * 0.85) * intensity;
	float weight = mix(1.0, vfx_atmo_weight(VFX_VIEW_DIST), clamp(fog_response, 0.0, 1.0));
	ALBEDO = col * mask * v_color.a * weight;
}
