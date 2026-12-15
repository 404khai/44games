// The pulse's ground ring: the wave as it crosses the deck under the runner.
//
// A flat card under the runner, additive, depth test off so it draws across floor seams, railings
// and the walls it has already passed. The bright band rides the card's outer edge, cut into
// segments like the rest of the interface's scan furniture.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled,
		shadows_disabled;

uniform vec4 colour : source_color = vec4(0.13, 0.88, 0.84, 1.0);
uniform float energy = 1.8;
uniform float progress = 0.0;
uniform float fade = 1.0;
uniform float segments = 28.0;


void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	// A band on the outer 12% of the card, fading inward so the deck is not washed.
	float band = smoothstep(0.86, 0.97, radius) * (1.0 - smoothstep(0.985, 1.0, radius));
	float inner = smoothstep(0.55, 0.95, radius) * 0.14;
	// Angular dashes: the wave is a device reading, not a smoke ring.
	float angle = atan(p.y, p.x) / 6.2831853 + 0.5;
	float dash = mix(1.0, step(0.35, fract(angle * segments - progress * 3.0)), 0.7);
	ALBEDO = colour.rgb * energy * (band + inner) * dash * fade;
}
