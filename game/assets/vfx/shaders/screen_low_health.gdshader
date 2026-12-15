// Low-health pulse. Pulses a deeper red vignette at heartbeat rate and adds a faint scanline
// shimmer at the very edge. `severity` rises as health falls, so 0 is clean and 1 is near death.
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec4 tint : source_color = vec4(0.86, 0.10, 0.14, 1.0);
uniform float severity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 2.1;

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(vec2(p.x, p.y * 1.08));
	float beat = pow(0.5 + 0.5 * sin(TIME * pulse_speed * TAU), 2.0);
	float edge = smoothstep(0.46, 0.98, r);
	float a = edge * severity * (0.22 + 0.34 * beat);
	float lines = 0.0;
	if (severity > 0.55) {
		lines = step(0.97, fract(UV.y * 140.0 - TIME * 2.0)) * smoothstep(0.70, 0.98, r) * 0.10;
	}
	COLOR = vec4(tint.rgb, clamp(a + lines * severity, 0.0, 1.0));
}
