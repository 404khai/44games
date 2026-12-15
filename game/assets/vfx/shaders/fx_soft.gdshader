// Dust, mist and smoke card: a soft-edged square with a flat body, so dust reads as a graphic
// plane rather than an organic puff (style-guide §7). Billboarded, alpha blended.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.42, 0.44, 0.46, 1.0);
uniform float intensity = 1.0;
uniform float edge_softness = 0.55;
uniform float inner_line = 0.0;
uniform float fade_power = 1.0;
// Cards closer than this to the lens fade out, so a dust mote drifting past the camera never
// becomes a full-screen wash.
uniform float near_fade = 0.0;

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
	mask = pow(mask, fade_power);
	if (near_fade > 0.0) {
		float dist = length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz);
		mask *= smoothstep(near_fade * 0.2, near_fade, dist);
	}
	// A faint inner square gives the card a hard graphic edge instead of a blob.
	float line = smoothstep(0.02, 0.0, abs(box - 0.42)) * inner_line;
	vec3 col = tint.rgb * v_color.rgb * intensity + vec3(line);
	ALBEDO = col;
	ALPHA = clamp(mask * v_color.a, 0.0, 1.0);
}
