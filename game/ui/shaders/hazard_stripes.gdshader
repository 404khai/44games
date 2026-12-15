// Diagonal hazard stripes in screen space; scrolls slowly. Used for UI bands and dividers.
shader_type canvas_item;

uniform vec4 color_a : source_color = vec4(0.784, 1.0, 0.118, 1.0);
uniform vec4 color_b : source_color = vec4(0.039, 0.043, 0.051, 1.0);
uniform float period = 28.0;
uniform float speed = 18.0;

void fragment() {
	float ui_scale = (1.0 / SCREEN_PIXEL_SIZE.y) / 1080.0;
	vec2 px = FRAGCOORD.xy / ui_scale;
	float t = fract((px.x + px.y - TIME * speed) / period);
	COLOR = mix(color_b, color_a, step(0.5, t));
}
