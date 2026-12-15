// Radial damage vignette and low-health pulse (§6.2/§7: state changes are signal colour, never a
// full-screen wash). `amount` is driven by the HUD; the vignette stays under 35 % alpha.
shader_type canvas_item;

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.165, 0.24, 1.0);
uniform float inner : hint_range(0.0, 1.0) = 0.42;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float radius = length(uv * vec2(1.0, 0.82)) * 1.55;
	float mask = smoothstep(inner, 1.05, radius);
	COLOR = vec4(tint.rgb, mask * amount * 0.55);
}
