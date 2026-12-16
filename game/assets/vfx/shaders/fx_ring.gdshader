// Shockwave ring: the pressure front of a blast, seen as a hard-edged annulus.
//
// radius and thickness are uniforms the effect animates, so the ring accelerates outward and
// thins as it goes; `pressure` puts a faint secondary band just behind the leading edge (the
// double front you see in real high-speed blast footage) and `distort` bends the annulus so it
// reads as air rather than a decal.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.4, 1.0);
uniform float intensity = 3.0;
uniform float radius = 0.35;
uniform float thickness = 0.05;
uniform float softness = 0.04;
uniform float pressure = 0.0;
uniform float distort = 0.02;
uniform float fog_response = 0.4;

void vertex() {
	vec2 uv = UV * 2.0 - 1.0;
	float wob = sin(atan(uv.y, uv.x) * 7.0 + TIME * 3.0) * distort;
	VERTEX.x += uv.x * wob;
	VERTEX.y += uv.y * wob;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float front = 1.0 - smoothstep(thickness, thickness + softness, abs(r - radius));
	float band = pressure * (1.0 - smoothstep(thickness * 0.5, thickness * 0.5 + softness * 2.0,
			abs(r - radius * 0.72)));
	float weight = mix(1.0, vfx_atmo_weight(VFX_VIEW_DIST), clamp(fog_response, 0.0, 1.0));
	ALBEDO = tint.rgb * intensity * (front + band) * weight;
}
