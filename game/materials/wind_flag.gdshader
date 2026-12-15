shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Slipstream cloth: a travelling wave that grows from the pinned edge (UV.x = 0 at the pole) to
// the fly end, plus a hard snap that builds with airspeed. The geometry is a subdivided plane in
// the local YZ plane, so the wave moves in X (across the bay) and Z (aft).
uniform vec4 cloth_color : source_color = vec4(0.85, 0.86, 0.84, 1.0);
uniform vec4 stripe_color : source_color = vec4(0.90, 0.33, 0.11, 1.0);
uniform vec4 wave_color : source_color = vec4(0.78, 1.0, 0.12, 1.0);
uniform float wind_speed = 9.0;
uniform float clock = 0.0;
uniform float roughness_hint = 0.72;

void vertex() {
	float fly = clamp(UV.x, 0.0, 1.0);
	float load = clamp(wind_speed / 34.0, 0.0, 1.0);
	float travel = fly * 6.3 - clock * (5.0 + load * 7.5);
	float wave = sin(travel) * (0.045 + 0.16 * load);
	float ripple = sin(UV.y * 7.0 - clock * (3.0 + load * 4.0)) * (0.02 + 0.05 * load);
	float snap = sin(travel * 2.3 + 1.1) * 0.09 * load;
	// The free end trails aft (local +Z) more as the speed rises, and the cloth lifts.
	VERTEX.z += fly * (0.16 + 0.30 * load);
	VERTEX.x += (wave + ripple + snap) * fly * fly;
	VERTEX.y += -fly * fly * (0.05 + 0.02 * load) + ripple * 0.4 * fly;
	NORMAL = normalize(vec3(1.0, 0.0, sin(travel) * 0.55 * fly));
}

void fragment() {
	// Livery: hull white with the ship's orange band and an acid service stripe at the hoist.
	float bands = step(0.30, UV.y) * step(UV.y, 0.42) + step(0.86, UV.y);
	float hoist = step(UV.x, 0.07);
	vec3 colour = mix(cloth_color.rgb, stripe_color.rgb, clamp(bands, 0.0, 1.0));
	colour = mix(colour, wave_color.rgb, hoist);
	ALBEDO = colour;
	ROUGHNESS = roughness_hint;
	METALLIC = 0.0;
	BACKLIGHT = colour * 0.35;
}
