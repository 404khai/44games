// Visor glass for the intro HUD: a helmet aperture mask, tinted edge falloff with a lit inner
// rim, scanlines on a fixed virtual grid, sensor grain and a chromatic fringe where the lens
// curves away. Sits under the HUD's frame and readouts.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.55, 0.76, 0.93, 1.0);
uniform float vignette = 0.62;
uniform float scan_strength = 0.08;
uniform float fringe_energy = 0.14;
uniform float grain = 0.03;
uniform float aperture : hint_range(0.4, 1.0) = 0.86;
uniform float aperture_softness = 0.05;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float flicker = 0.012;
// Airspeed, 0..1. The lens streaks and the chromatic fringe build with it, so a fast fall reads on
// the glass itself and not only in the world.
uniform float speed : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Rounded-box aperture: the shape of a helmet opening, not the screen rectangle.
	vec2 half_size = vec2(aperture, aperture * 0.88);
	vec2 q = abs(p) - half_size;
	float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float inside = 1.0 - smoothstep(-aperture_softness, aperture_softness, dist);
	float rim = smoothstep(-aperture_softness * 2.5, -aperture_softness * 0.2, dist)
			* (1.0 - smoothstep(-aperture_softness * 0.2, aperture_softness, dist));
	float edge = smoothstep(0.35, 1.0, length(p * vec2(1.0, 0.88)));
	// 2 px scanlines on a fixed virtual height, so the pattern does not halve at 4K.
	float lines = 0.5 + 0.5 * sin(SCREEN_UV.y * 1080.0 * 3.14159);
	float dust = fract(sin(dot(floor(SCREEN_UV * vec2(1920.0, 1080.0)) + vec2(TIME * 9.0, TIME * 3.0),
			vec2(12.9898, 78.233))) * 43758.5453);
	float chroma = smoothstep(0.72 - speed * 0.25, 1.0, length(p));
	// Radial slipstream streaks on the lens: angular noise pinched to the edges, so the centre of
	// the visor stays readable while the periphery tears.
	float angle = atan(p.y, p.x);
	float streak = 0.5 + 0.5 * sin(angle * 46.0 + sin(angle * 7.0 + TIME * 3.0) * 2.0);
	streak = pow(streak, 6.0) * smoothstep(0.2, 1.0, length(p * vec2(0.8, 1.0)));
	vec3 col = tint.rgb * (edge * 0.45 + rim * 0.55);
	col += vec3(0.9, 0.12, 0.55) * chroma * fringe_energy * (1.0 + speed * 1.6);
	col += vec3(0.05, 0.9, 0.85) * chroma * fringe_energy * 0.55;
	float alpha = inside * (edge * vignette + rim * 0.2);
	alpha += streak * speed * 0.16 * inside;
	alpha += lines * scan_strength * inside * (0.2 + edge);
	alpha += dust * grain * inside * (1.0 + speed * 0.8);
	alpha *= strength * (1.0 - flicker + flicker * sin(TIME * 61.0));
	COLOR = vec4(col * strength, clamp(alpha, 0.0, 1.0));
}
