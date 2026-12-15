// Extraction-zone overlay wash: an acid edge pulse, corner brackets and a slow rising scan so the
// zone reads as live while the HUD stays dominant. `progress` drives the bracket fill (0..1).
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec4 tint : source_color = vec4(0.784, 1.0, 0.118, 1.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 1.6;

void fragment() {
	vec2 p = UV - 0.5;
	float pulse = 0.55 + 0.45 * sin(TIME * pulse_speed * TAU);
	float edge = smoothstep(0.36, 0.52, max(abs(p.x), abs(p.y)));
	// Corner brackets: 64 px arms in the 1920x1080 reference.
	vec2 ap = abs(p);
	float arm = step(0.44, max(ap.x, ap.y)) * step(ap.x, 0.47) * step(0.44, ap.y - 0.0);
	float bracket = step(0.40, ap.x) * step(ap.y, 0.47) * step(0.44, ap.x) * step(ap.y, 0.47);
	float brackets = step(0.44, ap.y) * step(ap.y, 0.47) * step(0.38, ap.x) +
			step(0.44, ap.x) * step(ap.x, 0.47) * step(0.38, ap.y);
	float scan = smoothstep(0.02, 0.0, abs(fract(UV.y * 0.5 - TIME * 0.12) - 0.5)) * 0.12;
	float fill = smoothstep(progress + 0.02, progress - 0.02, UV.x) * 0.035 * amount;
	float a = (edge * 0.18 * pulse + brackets * 0.55 * pulse + scan + fill) * amount;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 1.0));
}
