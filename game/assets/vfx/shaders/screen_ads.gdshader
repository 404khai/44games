// Aim-down-sights lens. A restrained centre bloom plus a whisper of barrel distortion (sampling
// the copied frame) and two corner ticks, so aiming reads as the optic engaging without touching
// camera FOV or dulling the HUD.
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.62, 0.86, 0.95, 1.0);

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float warp = amount * 0.010 * smoothstep(0.1, 0.75, r);
	vec2 uv = 0.5 + p * (1.0 - warp);
	vec3 col = texture(screen_tex, uv).rgb;
	float centre = pow(max(1.0 - r * 2.2, 0.0), 2.0);
	vec3 bloom = col * tint.rgb * centre * amount * 0.30;
	float edge = smoothstep(0.55, 0.98, r);
	COLOR = vec4(col + bloom - vec3(edge * amount * 0.10), amount);
}
