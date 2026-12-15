// Damage vignette with a directional hit flash. `dir` is the screen-space direction the hit came
// from (x right, y down); `flash` spikes for 120 ms, then decays. Red stays at the frame edge so
// the HUD and the crosshair stay legible (style-guide §2.2: signal_red is danger only).
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec4 tint : source_color = vec4(1.0, 0.165, 0.24, 1.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec2 dir = vec2(0.0, 1.0);
uniform float scanlines = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	float aspect = 1.0;
	vec2 q = vec2(p.x, p.y * 1.1);
	float r = length(q);
	float vignette = smoothstep(0.30, 0.92, r) * amount * 0.72;
	vec2 d = normalize(dir + vec2(0.0001));
	float dir_band = smoothstep(0.05, 0.85, dot(normalize(p + vec2(0.0001)), d));
	float hit = dir_band * smoothstep(0.22, 0.85, r) * flash * 0.65;
	// A short horizontal tear under the flash, the same glitch accent the HUD uses.
	float tear = step(0.995, fract(UV.y * 9.0 + TIME * 3.0)) * flash * 0.25;
	float scan = 1.0 - scanlines * step(0.5, fract(UV.y * 540.0));
	float a = clamp((vignette + hit + tear) * scan, 0.0, 1.0);
	COLOR = vec4(tint.rgb, a);
}
