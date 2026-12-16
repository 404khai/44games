// The pulse's leading shell: a thin expanding sphere of emission, cyan through the wall.
//
// Unshaded, additive, and drawn with the depth test off, because the point of the pulse is that it
// goes through geometry: the shockwave is an emission the suit makes, not light on a surface.
shader_type spatial;
// cull_back, not cull_disabled: drawing the far hemisphere as well doubled the additive fill and
// the wave read as a dome sitting on the runner instead of a front travelling away from him.
render_mode unshaded, blend_add, cull_back, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform vec4 colour : source_color = vec4(0.13, 0.88, 0.84, 1.0);
uniform float energy = 2.4;
// 0 at the runner, 1 at the rim of the radius.
uniform float progress = 0.0;
// Whole-wave intensity, so the shell can settle as the travel ends.
uniform float fade = 1.0;
// Degrees of the pulse's own travel, so the shell reads as a wave and not as a bubble.
uniform float bands = 22.0;


void fragment() {
	// A rim-only shell: the sphere is invisible face-on and bright at its edge.
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.6);
	// Concentric travel lines, receding from the runner, over a thin body of light.
	float travel = 0.22 + 0.78 * step(0.45, fract(facing * bands + progress * 6.0));
	ALBEDO = colour.rgb * energy * rim * travel * fade;
}
