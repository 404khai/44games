// Spark body: the physics of a hot fragment, done on the GPU.
//
// ParticleProcessMaterial can throw particles in an arc but it cannot bounce them, cool them
// through the blackbody ramp, or keep them streaking along their own velocity while they do it.
// This does all three: gravity and drag integrate the flight, the sparks strike the plane at
// local y = 0 (the wall they were struck off, or the floor a blade hit), lose most of their
// energy, and cool from white through their signal colour to dead embers.
//
// Every uniform is set from build_vfx.gd; the numbers there are the reference-timed ones.
shader_type particles;
render_mode disable_force, disable_velocity;

uniform vec3 gravity = vec3(0.0, -9.8, 0.0);
uniform float drag = 1.6;
// Local plane the sparks strike: 0 is the surface they were struck off.
uniform float ground = 0.0;
uniform float restitution = 0.34;
uniform float floor_friction = 0.55;
uniform float speed_min = 3.0;
uniform float speed_max = 9.0;
// Cone half-angle around local +Y that sparks leave in, degrees.
uniform float spread_deg = 55.0;
uniform float emission_radius = 0.02;
uniform float scale_min = 0.6;
uniform float scale_max = 1.4;
// Fraction of life spent cooling from white to the tint, then dying.
uniform float cool_fraction = 0.55;
uniform vec4 tint : source_color = vec4(1.0, 0.72, 0.18, 1.0);
uniform vec3 hot_colour : source_color = vec3(1.0, 1.0, 1.0);
// Wet sparks quench: higher means rain kills them sooner.
uniform float wet_quench = 0.45;

uint pcg_hash(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float rnd(inout uint s) {
	s = pcg_hash(s);
	return float(s) / 4294967295.0;
}

void start() {
	uint seed = uint(INDEX) * 2654435761u + uint(NUMBER) * 1973u;
	// Unused, but keeps the RNG stream stable if NUMBER changes between frames.
	float jitter = rnd(seed);
	float theta = rnd(seed) * 6.2831853;
	float cos_spread = cos(radians(clamp(spread_deg, 0.0, 179.0)));
	float z = mix(cos_spread, 1.0, rnd(seed));
	float sin_spread = sqrt(max(1.0 - z * z, 0.0));
	vec3 dir = normalize(vec3(sin_spread * cos(theta), z, sin_spread * sin(theta)));
	float speed = mix(speed_min, speed_max, rnd(seed));
	// A spark leaving a surface starts almost flat: bias the first instant's flight to the arc.
	VELOCITY = dir * speed;
	float radius = emission_radius * sqrt(rnd(seed));
	float phi = rnd(seed) * 6.2831853;
	vec3 offset = vec3(cos(phi) * radius, 0.004, sin(phi) * radius);
	TRANSFORM[3].xyz = (EMISSION_TRANSFORM * vec4(offset, 1.0)).xyz;
	float s = mix(scale_min, scale_max, rnd(seed));
	CUSTOM = vec4(0.0, 0.0, 0.0, (s - scale_min) / max(scale_max - scale_min, 0.001));
	COLOR = vec4(1.0);
	// Keep the streak's own length axis, sized per particle.
	TRANSFORM[0].xyz = vec3(s, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, s, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, s);
	// jitter is consumed so the seed advance above cannot silently shift the emission pattern.
	jitter = fract(jitter);
}

void process() {
	CUSTOM.x += DELTA / max(LIFETIME, 0.001);
	float age = clamp(CUSTOM.x, 0.0, 1.0);

	VELOCITY += gravity * DELTA;
	VELOCITY *= max(1.0 - drag * DELTA, 0.0);
	TRANSFORM[3].xyz += VELOCITY * DELTA;

	// Strike the plane: kill most of the speed, keep the streak pointing along the new heading.
	if (TRANSFORM[3].y < ground) {
		TRANSFORM[3].y = ground;
		if (VELOCITY.y < 0.0) {
			VELOCITY.y = -VELOCITY.y * restitution;
			VELOCITY.x *= floor_friction;
			VELOCITY.z *= floor_friction;
			CUSTOM.y += 1.0;
		}
	}

	// Rebuild the basis so the streak always points where the spark is going.
	vec3 heading = length(VELOCITY) > 0.001 ? normalize(VELOCITY) : vec3(0.0, 1.0, 0.0);
	vec3 up_ref = abs(heading.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 xa = normalize(cross(up_ref, heading));
	vec3 za = cross(xa, heading);
	float s = mix(scale_min, scale_max, CUSTOM.w) * (1.0 - 0.35 * age);
	TRANSFORM = mat4(vec4(xa * s, 0.0), vec4(heading * s, 0.0), vec4(za * s, 0.0), TRANSFORM[3]);

	// Cooling: white -> signal colour -> ember -> out. Rain speeds the whole ramp up.
	float ramp = clamp(age / max(cool_fraction * (1.0 - wet_quench * 0.5), 0.02), 0.0, 1.0);
	vec3 col = mix(hot_colour, tint.rgb, smoothstep(0.0, 0.55, ramp));
	col *= 1.0 - smoothstep(0.62, 1.0, ramp);
	float alpha = 1.0 - smoothstep(0.8, 1.0, age);
	COLOR = vec4(col, alpha);
}
