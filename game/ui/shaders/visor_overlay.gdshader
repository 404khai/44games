// Visor glass for the intro HUD: tinted edge falloff, fine scanlines, a dusting of sensor grain
// and a chromatic fringe where the lens curves away. Sits over the 3D view, under the readouts.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.55, 0.76, 0.93, 1.0);
uniform float vignette = 0.5;
uniform float scan_strength = 0.12;
uniform float fringe_energy = 0.16;
uniform float grain = 0.03;
uniform float lens_curve = 0.82;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float flicker = 0.015;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p * vec2(1.0, lens_curve));
	float edge = smoothstep(0.42, 1.05, r);
	float lines = 0.5 + 0.5 * sin(FRAGCOORD.y * 1.5708);
	float dust = fract(sin(dot(FRAGCOORD.xy + vec2(TIME * 9.0, TIME * 3.0), vec2(12.9898, 78.233))) * 43758.5453);
	float chroma = smoothstep(0.78, 1.0, r);
	vec3 col = tint.rgb * edge;
	col += vec3(0.9, 0.12, 0.55) * chroma * fringe_energy;
	col += vec3(0.05, 0.9, 0.85) * chroma * fringe_energy * 0.6;
	float alpha = edge * vignette;
	alpha += lines * scan_strength * (0.25 + edge);
	alpha += dust * grain;
	alpha *= strength * (1.0 - flicker + flicker * sin(TIME * 61.0));
	COLOR = vec4(col * strength, clamp(alpha, 0.0, 1.0));
}
