// Debris body: chunks with mass, thrown on a ballistic arc and tumbling.
//
// Same integrator as fx_spark_body, but each piece carries its own spin axis and angle, so a
// concrete spall turns over in flight and lands on a different face. The plane at local y = 0 is
// the surface the chunk came out of.
shader_type particles;
render_mode disable_force, disable_velocity;

uniform vec3 gravity = vec3(0.0, -9.8, 0.0);
uniform float drag = 0.35;
uniform float ground = 0.0;
uniform float restitution = 0.18;
uniform float floor_friction = 0.42;
uniform float speed_min = 2.0;
uniform float speed_max = 7.0;
uniform float spread_deg = 55.0;
uniform float emission_radius = 0.02;
uniform float scale_min = 0.6;
uniform float scale_max = 1.3;
uniform float spin_min = -420.0;
uniform float spin_max = 420.0;
// How long the chunk stays visible before it is culled (fraction of life).
uniform float hold_fraction = 0.82;

uint pcg_hash(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float rnd(inout uint s) {
	s = pcg_hash(s);
	return float(s) / 4294967295.0;
}

mat3 axis_angle(vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	float t = 1.0 - c;
	return mat3(
		vec3(t * axis.x * axis.x + c, t * axis.x * axis.y + s * axis.z, t * axis.x * axis.z - s * axis.y),
		vec3(t * axis.x * axis.y - s * axis.z, t * axis.y * axis.y + c, t * axis.y * axis.z + s * axis.x),
		vec3(t * axis.x * axis.z + s * axis.y, t * axis.y * axis.z - s * axis.x, t * axis.z * axis.z + c));
}

void start() {
	uint seed = uint(INDEX) * 2654435761u + uint(NUMBER) * 7919u;
	float theta = rnd(seed) * 6.2831853;
	float cos_spread = cos(radians(clamp(spread_deg, 0.0, 179.0)));
	float z = mix(cos_spread, 1.0, rnd(seed));
	float sin_spread = sqrt(max(1.0 - z * z, 0.0));
	vec3 dir = normalize(vec3(sin_spread * cos(theta), z, sin_spread * sin(theta)));
	VELOCITY = dir * mix(speed_min, speed_max, rnd(seed));
	float radius = emission_radius * sqrt(rnd(seed));
	float phi = rnd(seed) * 6.2831853;
	TRANSFORM[3].xyz = (EMISSION_TRANSFORM * vec4(cos(phi) * radius, 0.004, sin(phi) * radius, 1.0)).xyz;
	float s = mix(scale_min, scale_max, rnd(seed));
	// CUSTOM.x = age, CUSTOM.y = spin rate, CUSTOM.z = spin angle, CUSTOM.w = normalised size.
	// Every chunk starts at its own angle, or the whole burst reads as one object turning.
	float spin = mix(spin_min, spin_max, rnd(seed));
	float angle = rnd(seed) * 6.2831853;
	CUSTOM = vec4(0.0, spin, angle, (s - scale_min) / max(scale_max - scale_min, 0.001));
	COLOR = vec4(1.0);
}

void process() {
	CUSTOM.x += DELTA / max(LIFETIME, 0.001);
	float age = clamp(CUSTOM.x, 0.0, 1.0);
	float spin = CUSTOM.y;
	float angle = CUSTOM.z + spin * DELTA;
	CUSTOM.z = angle;
	CUSTOM.y = spin;

	VELOCITY += gravity * DELTA;
	VELOCITY *= max(1.0 - drag * DELTA, 0.0);
	TRANSFORM[3].xyz += VELOCITY * DELTA;
	if (TRANSFORM[3].y < ground) {
		TRANSFORM[3].y = ground;
		if (VELOCITY.y < 0.0) {
			VELOCITY.y = -VELOCITY.y * restitution;
			VELOCITY.x *= floor_friction;
			VELOCITY.z *= floor_friction;
			CUSTOM.y = spin * 0.42;
		}
	}

	// Spin axis is a stable hash of the particle index, so a chunk keeps turning about one axis.
	float h = float(pcg_hash(uint(INDEX) * 17u + 3u)) / 4294967295.0;
	vec3 axis = normalize(vec3(sin(h * 11.7) + 0.001, cos(h * 6.3) - 0.5, sin(h * 19.1 + 2.0)));
	mat3 rot = axis_angle(axis, angle);
	// The draw pass is an opaque StandardMaterial3D, so alpha never reaches the screen: the chunk
	// shrinks out over its last frames instead of popping.
	float s = mix(scale_min, scale_max, CUSTOM.w) * (1.0 - smoothstep(hold_fraction, 1.0, age));
	TRANSFORM = mat4(
		vec4(rot[0] * s, 0.0), vec4(rot[1] * s, 0.0), vec4(rot[2] * s, 0.0), TRANSFORM[3]);
	COLOR = vec4(1.0);
}
