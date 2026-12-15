// Motion blur for the SECTOR 44 camera: the frame is smeared along the screen-space velocity of the
// camera's forward axis, so quick pans and the freefall streak and a slow walk does not. Strength is
// driven by scripts/vfx/motion_blur.gd from the camera's own angular velocity; at strength 0 the pass
// is hidden entirely rather than sampling, so the graphics toggle costs nothing when it is off.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 direction = vec2(0.0);
// Taps along the smear. Six stars read as motion; more just cost fill rate on a small machine.
uniform int taps = 6;
// The centre of the frame stays sharper than the edges, so aiming is never smeared.
uniform float edge_bias : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	vec2 uv = SCREEN_UV;
	if (strength <= 0.0005) {
		COLOR = texture(screen_tex, uv);
	} else {
		vec2 delta = normalize(direction + vec2(0.00001)) * strength * 0.022;
		float radial = smoothstep(0.12, 0.75, length(uv - vec2(0.5)));
		float weight = mix(1.0 - edge_bias, 1.0, radial);
		vec3 sum = vec3(0.0);
		float total = 0.0;
		for (int i = 0; i < taps; i++) {
			float t = (float(i) / float(taps - 1)) - 0.5;
			float w = 1.0 - abs(t) * 0.75;
			sum += texture(screen_tex, uv + delta * t * weight).rgb * w;
			total += w;
		}
		COLOR = vec4(sum / max(total, 0.0001), 1.0);
	}
}
