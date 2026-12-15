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
	// Corner brackets: a short arm along each edge of the frame, 64 px at the 1920x1080 reference.
	vec2 ap = abs(p);
	float near_edge = step(0.455, max(ap.x, ap.y));
	float vertical_arm = step(0.415, ap.x) * step(ap.x, 0.432) * step(0.432, ap.y);
	float horizontal_arm = step(0.415, ap.y) * step(ap.y, 0.432) * step(0.432, ap.x);
	float brackets = (vertical_arm + horizontal_arm) * near_edge;
	float scan = smoothstep(0.02, 0.0, abs(fract(UV.y * 0.5 - TIME * 0.12) - 0.5)) * 0.12;
	float fill = smoothstep(progress + 0.02, progress - 0.02, UV.x) * 0.035 * amount;
	float a = (edge * 0.18 * pulse + brackets * 0.55 * pulse + scan + fill) * amount;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 1.0));
}
