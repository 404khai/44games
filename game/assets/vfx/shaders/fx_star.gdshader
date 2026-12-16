// Hot core: the two-frame punch that opens every flash (muzzle, blade clash, impact, blast).
//
// Layered the way a real flare photographs: a saturated white core that clips well past 1.0 so
// tone mapping blooms it, a hard-edged star of 4-6 signal-coloured spikes, and a soft outer
// corona. Additive and billboarded, so its brightness is a property of the card, not the light.
// Reads the level's fog so the corona picks up scattered light in mist.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/vfx/shaders/vfx_atmosphere.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.42, 0.1, 1.0);
// Peak HDR value at the core. Anything above the glow threshold blooms; 6-12 is a flash.
uniform float intensity = 6.0;
uniform float spikes = 4.0;
uniform float spike_sharpness = 3.0;
uniform float core_radius = 0.34;
uniform float reach = 0.95;
uniform vec2 stretch = vec2(1.0, 1.0);
// How much of the core is pushed past white. 1.0 = the middle is pure #FFFFFF.
uniform float hot = 0.95;
uniform float corona = 1.6;
uniform float fog_response = 1.0;

varying vec4 v_color;

void vertex() {
	v_color = COLOR;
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
	vec2 p = (UV * 2.0 - 1.0) / stretch;
	float r = length(p);
	float a = atan(p.y, p.x);
	// Cosine lobes land on the axes for an even spike count; sharpness keeps their edges hard.
	float lobes = pow(abs(cos(a * spikes * 0.5)), spike_sharpness);
	float limit = mix(core_radius, reach, lobes);
	float star = 1.0 - smoothstep(limit * 0.78, limit, r);
	float core = 1.0 - smoothstep(core_radius * 0.22, core_radius, r);
	// Corona: a wide, dim halo that gives the flash physical size against the wall behind it.
	float halo = pow(max(1.0 - r / max(reach * 1.05, 0.001), 0.0), 2.6) * corona * 0.55;
	float mask = max(max(star, core), halo);
	vec3 col = tint.rgb * v_color.rgb;
	// The core is white-hot, the spikes carry the weapon's signal colour.
	col = mix(col, vec3(1.0), core * hot);
	float weight = mix(1.0, vfx_atmo_weight(VFX_VIEW_DIST), clamp(fog_response, 0.0, 1.0));
	ALBEDO = col * intensity * mask * v_color.a * weight;
}
