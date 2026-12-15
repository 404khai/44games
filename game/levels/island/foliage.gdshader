// Island foliage: two-sided, alpha-free geometry with wind sway driven by the instance origin, so
// every clump moves on its own phase. Per-instance tint comes through MultiMesh custom data, which
// keeps one species reading as many without extra materials.
//
// On top of the wind, an interaction pass bends blades away from whatever is moving through them.
// The data comes from one shared buffer owned by the `Vegetation` autoload (see
// docs/vegetation-interaction.md): `mover_pos[i]` is (world x, world z, radius_m, strength_m) and
// `mover_wake[i]` is (travel dir x, travel dir z, age_s, reach). Heads are the mover as it is now,
// wakes are where it was a moment ago and are aged, which is what gives the settling spring-back:
// a head sample bends the blade fully, a wake sample bends it less and oscillates as it dies.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.18, 0.29, 0.24, 1.0);
uniform vec4 tip_color : source_color = vec4(0.32, 0.42, 0.31, 1.0);
uniform float height_hint = 1.0;
uniform float sway_strength = 0.10;
uniform float sway_speed = 1.4;
uniform vec2 wind_dir = vec2(0.75, 0.66);
uniform float tint_strength = 0.35;
uniform float roughness_value = 0.86;
uniform float translucency = 0.18;

// Interaction: 12 samples (6 movers, each with a wake), uploaded once a frame by Vegetation.
uniform int mover_count = 0;
uniform vec4 mover_pos[12];
uniform vec4 mover_wake[12];
uniform float interact_response = 1.0;
// How much of the tip travel is spent downwards: grass lies over instead of leaning.
uniform float interact_flatten = 0.30;

varying float v_height;
varying vec3 v_instance_tint;
varying float v_parted;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.17 + origin.z * 0.23;
	float t = TIME * sway_speed + phase;
	float bend = clamp(VERTEX.y / height_hint, 0.0, 1.0);
	float u = bend;              // 0 at the root, 1 at the tip, before the wind squares it
	bend = bend * bend;
	float gust = 0.65 + 0.35 * sin(TIME * 0.27 + origin.x * 0.01);
	float amp = sway_strength * bend * gust;
	VERTEX.x += (sin(t) * 0.8 + sin(t * 2.7 + 1.3) * 0.2) * amp * wind_dir.x;
	VERTEX.z += (sin(t * 0.9 + 0.7) * 0.8 + cos(t * 3.1) * 0.2) * amp * wind_dir.y;
	VERTEX.y -= amp * 0.25 * bend;
	v_parted = 0.0;

	if (mover_count > 0 && u > 0.02) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 push = vec2(0.0);
		for (int i = 0; i < 12; i++) {
			if (i >= mover_count) {
				break;
			}
			vec4 p = mover_pos[i];
			vec4 w = mover_wake[i];
			vec2 delta = world.xz - p.xy;
			float distance = length(delta);
			float fall = 1.0 - smoothstep(p.z * 0.45, p.z, distance);
			if (fall <= 0.001) {
				continue;
			}
			vec2 away = delta / max(distance, 0.001);
			vec2 travel = w.xy;
			// The body parts blades outward; the wake also carries them the way it went.
			vec2 side = normalize(away * 0.85 + travel * 0.55 + vec2(1e-4));
			float age = w.z;
			float settle = exp(-age * 1.7);
			float wobble = sin(age * 13.0 + origin.x * 0.9 + origin.z * 1.3) * exp(-age * 2.2);
			float strength = p.w * fall * w.w * (settle + 0.35 * wobble);
			push += side * strength;
			v_parted = max(v_parted, fall * w.w * interact_response);
		}
		float length_push = length(push);
		if (length_push > 0.001) {
			push *= min(1.0, 1.2 / length_push) * interact_response;   // a blade cannot fold in half
			vec3 world_push = vec3(push.x, 0.0, push.y);
			// A world vector goes back to instance space through the transpose of a rotation, not
			// through the rotation itself: MODEL_MATRIX is scale * rotation, so R^T * w / s. Applying
			// MODEL_MATRIX here instead would rotate the push a second time when the vertex is
			// transformed, and every clump (each with a random yaw) would bend its own way.
			float scale = length(MODEL_MATRIX[0].xyz);
			vec3 local_push = transpose(mat3(MODEL_MATRIX)) * world_push / max(scale * scale, 1e-4);
			VERTEX += local_push * u;
			VERTEX.y -= length(local_push) * interact_flatten * u;
		}
	}

	v_height = clamp(VERTEX.y / height_hint, 0.0, 1.0);
	v_instance_tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb, tint_strength);
}

void fragment() {
	vec3 col = mix(base_color.rgb, tip_color.rgb, smoothstep(0.15, 1.0, v_height));
	// A touch of darkening at grazing angles keeps dense clumps reading as volume, not paper.
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	col *= v_instance_tint;
	col = mix(col, col * 0.74, fresnel * 0.55);
	// Blades that are being pushed over sit in their own shadow: a subtle roll-off, not a highlight,
	// so a parted stand reads as a darker gap from gameplay distance.
	col = mix(col, col * 0.84, clamp(v_parted, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.22;
	METALLIC = 0.0;
	BACKLIGHT = vec3(translucency);
}
