shader_type canvas_item;
// The cyber sight's view treatment: a cold magenta-cyan cast, scanlines, a drifting scan band, a
// vignette and the occasional block tear. Deliberately light — the wireframe cages in the world
// carry the read; this only has to say "the runner's optics are up".
render_mode unshaded;

uniform vec4 tint : source_color = vec4(0.86, 0.62, 0.94, 1.0);
uniform float strength = 1.0;
uniform float scanlines = 380.0;

void fragment() {
	// Keep the world visible: colour-cast the frame rather than covering it.
	vec3 cast = mix(vec3(0.5, 0.8, 0.9), tint.rgb, 0.55);
	float lines = 0.90 + 0.10 * sin(UV.y * scanlines * 3.14159);
	float band = 1.0 - smoothstep(0.0, 0.035, abs(fract(UV.y - TIME * 0.09) - 0.5));
	float vignette = smoothstep(0.95, 0.30, distance(UV, vec2(0.5)));
	// Horizontal tear: a thin slice that slips sideways at a steady, slightly irregular rate.
	float tear_row = step(0.972, fract(TIME * 0.11 + floor(UV.y * 26.0) * 0.37));
	float tear = tear_row * step(0.5, fract(UV.y * 26.0));
	float edge = smoothstep(0.86, 0.55, distance(UV, vec2(0.5)));
	vec3 rgb = cast * (0.85 + 0.25 * band);
	float alpha = (0.20 + 0.10 * band + 0.05 * tear) * (0.55 + 0.45 * vignette) * strength;
	COLOR = vec4(rgb * (1.0 + 0.25 * tear), alpha + 0.05 * lines * edge);
}
