// Barrel heat haze: a billboarded card that re-samples the frame with a sine-warped offset, so the
// world behind a hot rifle barrel shimmers. Additive-free (it replaces the pixel, not adds light).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.006;
uniform float speed = 7.0;
uniform float density = 1.0;
uniform float alpha = 0.85;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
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
	vec2 uv = v_uv;
	float edge = smoothstep(0.0, 0.3, uv.x) * smoothstep(1.0, 0.7, uv.x);
	float rise = smoothstep(0.0, 0.25, uv.y) * smoothstep(1.0, 0.6, uv.y);
	float n = sin(uv.y * 26.0 - TIME * speed) * cos(uv.x * 16.0 + TIME * speed * 0.6);
	vec2 off = vec2(n, n * 0.35) * strength * edge * rise * density;
	ALBEDO = texture(screen_tex, SCREEN_UV + off).rgb;
	ALPHA = alpha * edge * rise * min(density, 1.0);
}
