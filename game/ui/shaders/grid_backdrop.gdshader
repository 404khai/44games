// Menu backdrop: void black, acid "+" registration marks on a grid, faint scanlines, vignette.
shader_type canvas_item;

uniform vec4 base_color : source_color = vec4(0.039, 0.043, 0.051, 1.0);
uniform vec4 mark_color : source_color = vec4(0.784, 1.0, 0.118, 0.2);
uniform float cell = 64.0;
uniform float mark_size = 5.0;
uniform float scanline_strength = 0.035;
uniform float vignette = 0.55;

void fragment() {
	float ui_scale = (1.0 / SCREEN_PIXEL_SIZE.y) / 1080.0;
	vec2 px = FRAGCOORD.xy / ui_scale;
	vec2 g = mod(px, cell) - cell * 0.5;
	float plus = step(abs(g.x), 0.7) * step(abs(g.y), mark_size)
			+ step(abs(g.y), 0.7) * step(abs(g.x), mark_size);
	vec3 c = mix(base_color.rgb, mark_color.rgb, clamp(plus, 0.0, 1.0) * mark_color.a);
	c *= 1.0 - scanline_strength * step(0.5, fract(px.y * 0.5));
	vec2 v = UV - 0.5;
	c *= 1.0 - dot(v, v) * vignette;
	COLOR = vec4(c, 1.0);
}
