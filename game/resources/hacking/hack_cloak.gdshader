shader_type spatial;
// The cloak's rim: a refractive-looking fresnel shell over the runner's own meshes. It reads as
// empty air at distance and as a bent outline up close, which is the "never perfectly invisible"
// rule: the closer you stand, the more of him you can resolve.
render_mode unshaded, blend_add, cull_back, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.55, 0.25, 0.95, 1.0);
uniform float rim_power = 2.6;
uniform float base_alpha = 0.10;
uniform float visibility = 0.15; // 0 = unnoticeable, 1 = plainly there
uniform float thickness = 0.045;

void vertex() {
	// Grow the shell slightly so it sits outside the surface it is hiding.
	VERTEX += NORMAL * thickness * (0.4 + visibility);
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	// A slow vertical shimmer so the shimmer reads as movement, not as a flat overlay.
	float shimmer = 0.75 + 0.25 * sin(UV.y * 90.0 - TIME * 5.0);
	float alpha = (base_alpha + fresnel * 0.85) * (0.25 + visibility * 1.6) * shimmer;
	ALBEDO = tint.rgb * (1.4 + fresnel * 2.2);
	ALPHA = clamp(alpha, 0.0, 0.9);
}
