// Sword swing ribbon: the cutting edge brightens and the wake deepens as the blade speeds up.
//
// UV.x is the age across the ribbon (0 = where the blade is now), UV.y runs from the cutting edge
// (0) to the inner spine (1). Vertex colour carries the sampled speed. The edge is a clipped white
// line that grows with speed; the body underneath is acid, and the whole ribbon thins and drains
// once the blade slows, so a lazy swing leaves almost nothing.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 core_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.75, 1.0, 0.12, 1.0);
uniform float intensity = 3.0;
// 0..1 swing speed, written by the trail each frame.
uniform float speed = 0.0;
// Width of the hot cutting edge inside the ribbon.
uniform float edge_width = 0.22;

varying vec4 v_color;
varying vec2 v_uv;

void vertex() {
	v_color = COLOR;
	v_uv = UV;
}

void fragment() {
	// v_uv.y is 0 at the cutting edge and 1 at the inner spine, so depth counts the other way: the
	// core is white at the edge and the wake behind it is acid.
	float across = clamp(v_uv.y, 0.0, 1.0);
	float depth = 1.0 - smoothstep(0.0, 0.75, across);
	vec3 body = mix(edge_tint.rgb, core_tint.rgb, depth);
	// The cutting edge: a thin white line whose weight and reach both grow with swing speed.
	float edge = 1.0 - smoothstep(edge_width * (0.35 + 0.65 * speed), edge_width * 2.0, across);
	vec3 col = body * (0.55 + 0.45 * depth) + core_tint.rgb * edge * (0.6 + 1.4 * speed);
	// Deeper (more opaque) wake at speed; the tail of each sample dims via vertex alpha.
	float weight = mix(1.0, vfx_atmo_weight(VFX_VIEW_DIST), 0.5);
	ALBEDO = col * intensity * v_color.a * (0.35 + 0.65 * speed) * weight;
}
