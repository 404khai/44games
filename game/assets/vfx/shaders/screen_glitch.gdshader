// Two-frame digital glitch: horizontal block displacement with an RGB split. Used for takedowns
// and state changes only, never on body text (style-guide §6.3).
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float block = 24.0;
uniform float chroma = 0.006;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	float row = floor(UV.y * block);
	float seed = hash(row + floor(TIME * 18.0) * 7.0);
	float shift = (seed - 0.5) * 0.08 * strength * step(0.62, seed);
	vec2 uv = UV + vec2(shift, 0.0);
	float scan = 1.0 - 0.30 * strength * step(0.5, fract(UV.y * 540.0));
	vec3 col;
	col.r = texture(screen_tex, uv + vec2(chroma * strength, 0.0)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - vec2(chroma * strength, 0.0)).b;
	COLOR = vec4(col * scan, 1.0);
}
