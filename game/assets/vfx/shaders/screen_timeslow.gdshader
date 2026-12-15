// Takedown time-slow smear. Radial motion blur toward the centre with a chromatic split and two
// glitch bands, keyed to `strength` (0..1). Reads as the world dragging past while time drops.
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float chroma = 0.0035;
uniform float vignette = 0.55;

void fragment() {
	vec2 p = UV - 0.5;
	vec2 step_vec = -p * strength * 0.055;
	vec3 col = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 7; i++) {
		float w = 1.0 - float(i) / 7.0;
		vec2 uv = UV + step_vec * (float(i) / 7.0);
		col += texture(screen_tex, uv).rgb * w;
		total += w;
	}
	col /= total;
	vec2 dir = normalize(p + vec2(0.0001));
	float sep = chroma * strength * (0.4 + length(p));
	col.r = mix(col.r, texture(screen_tex, UV + dir * sep).r, 0.85);
	col.b = mix(col.b, texture(screen_tex, UV - dir * sep).b, 0.85);
	// Two slow horizontal bands, the same diagonal-cut language as the HUD state panels.
	float band = step(0.012, abs(fract(UV.y * 7.0 - TIME * 0.6) - 0.5)) ;
	col *= mix(1.0, 0.82, (1.0 - band) * strength * 0.6);
	float edge = smoothstep(0.35, 0.92, length(p));
	col *= 1.0 - edge * vignette * strength;
	COLOR = vec4(col, 1.0);
}
