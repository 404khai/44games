// Elongated additive streak: tracers, spark trails, splash droplets, ember tails, blast shards.
//
// UV.y runs tail (0) to head (1). Three things make it read as a round in flight rather than a
// smear: a clipped white head cap, a body that falls off along its own length, and a soft edge
// across the width. In fog the streak keeps its clipped head but gains a scattered halo, which is
// why a tracer blooms in a downpour.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float intensity = 4.0;
// How fast the body dims from the head (higher = shorter bright core).
uniform float head_falloff = 3.0;
uniform float width_softness = 0.7;
uniform float flicker = 0.0;
// Size of the saturated white head cap as a fraction of the streak.
uniform float head_cap = 0.16;
uniform float hot_head = 1.0;
// Extra width the fog scatter wraps around the line.
uniform float fog_halo = 1.0;
uniform float fog_response = 1.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float dist = VFX_VIEW_DIST;
	// The halo widens the card where the fog is thick, the body keeps its thin profile.
	float halo_w = 1.0 + vfx_fog() * 2.4 * fog_halo;
	float width = 1.0 - smoothstep(1.0 - width_softness, 1.0, across / halo_w);
	float body = pow(clamp(UV.y, 0.0, 1.0), head_falloff);
	float tail = smoothstep(0.0, 0.06, UV.y);
	float cap = smoothstep(1.0 - head_cap, 1.0, UV.y);
	float pulse = 1.0;
	if (flicker > 0.0) {
		pulse = 1.0 - flicker * 0.5 * (0.5 + 0.5 * sin(TIME * 40.0 + UV.y * 30.0));
	}
	float a = (width * body * tail + cap * width) * pulse;
	vec3 col = mix(tint.rgb * v_color.rgb, vec3(1.0), clamp(cap * hot_head, 0.0, 1.0));
	float weight = mix(1.0, vfx_atmo_weight(dist), clamp(fog_response, 0.0, 1.0));
	ALBEDO = col * intensity * a * v_color.a * weight;
}
