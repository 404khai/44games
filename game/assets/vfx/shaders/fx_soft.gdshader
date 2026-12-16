// Smoke and dust card. Unlike the additive cards this one is alpha blended and DOES take the
// engine's fog, so a smoke column sits inside the level's haze instead of being pasted over it.
//
// The shape is still a graphic plane (style-guide §7: never an organic puff): a flat body with a
// slightly harder inner edge, thicker toward the bottom where the source is. `lit` lets the
// nearest practical tint it — smoke near a muzzle flash goes orange for two frames.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.42, 0.44, 0.46, 1.0);
uniform vec4 lit_colour : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float intensity = 1.0;
uniform float edge_softness = 0.55;
uniform float inner_line = 0.0;
uniform float fade_power = 1.0;
// Cards closer than this to the lens fade out, so a dust mote drifting past the camera never
// becomes a full-screen wash.
uniform float near_fade = 0.0;
// 0..1 external light on the card (a flash going off next to the smoke).
uniform float lit = 0.0;
uniform float fog_mix = 0.55;
// Higher builds a denser column toward the bottom of the card.
uniform float densify = 0.0;
// Soft particles: fade a card out as it approaches the geometry behind it instead of slicing it
// with a hard edge, which is the most obvious non-AAA tell a smoke card can have.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soft_distance = 0.7;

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
	vec2 p = abs(UV * 2.0 - 1.0);
	float box = max(p.x, p.y);
	float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, box);
	mask = pow(mask, fade_power);
	mask *= mix(1.0, mix(0.55, 1.0, clamp(1.0 - UV.y, 0.0, 1.0)), clamp(densify, 0.0, 1.0));
	if (near_fade > 0.0) {
		float dist = length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
		mask *= smoothstep(near_fade * 0.2, near_fade, dist);
	}
	// A faint inner square gives the card a hard graphic edge instead of a blob.
	float line = smoothstep(0.02, 0.0, abs(box - 0.42)) * inner_line;
	vec3 col = tint.rgb * v_color.rgb * intensity + vec3(line);
	col += lit_colour.rgb * clamp(lit, 0.0, 1.0) * mask * 1.6;
	col = vfx_fog_tint(col, fog_mix);
	float scene_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	view_pos.xyz /= max(view_pos.w, 0.0001);
	float behind = -view_pos.z;
	float card = -VERTEX.z;
	float soft = clamp((behind - card) / max(soft_distance, 0.01), 0.0, 1.0);
	ALBEDO = col;
	ALPHA = clamp(mask * v_color.a * soft, 0.0, 1.0);
}
