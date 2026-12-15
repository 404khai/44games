// Expanding shockwave ring for the bomb blast. Drawn as a billboard card; radius and thickness
// are uniforms the explosion script animates, so the ring accelerates out and thins as it goes.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.4, 1.0);
uniform float intensity = 3.0;
uniform float radius = 0.35;
uniform float thickness = 0.05;
uniform float softness = 0.04;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = 1.0 - smoothstep(thickness, thickness + softness, abs(r - radius));
	ALBEDO = tint.rgb * intensity * ring;
}
