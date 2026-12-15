// DROP sky: the world's own sky, one shader for every level and showcase.
//
// The presets in `environments/env_*.tres` each embed this material with different uniforms, so the
// same body hangs in the same place over the island, the storm and the menu. Nothing here is a
// per-scene skybox: a level asks for the preset's sky, and the preset is the only place the look is
// authored.
//
// Layer order, nearest-occluder-last: gradient + marine haze, star/dust field, the ring and debris
// band behind the planet, the banded planet with its terminator and atmosphere arc, the ring in front
// of the limb, the moon, then the sun's disc and glow. Everything sits behind the fog the environment
// applies (the sky is not `disable_fog`: distance darkens it like everything else).
shader_type sky;

render_mode use_debanding;

// --- atmosphere -----------------------------------------------------------------------------------
uniform vec3 zenith_color : source_color = vec3(0.035, 0.085, 0.115);
uniform vec3 horizon_color : source_color = vec3(0.16, 0.31, 0.35);
uniform vec3 nadir_color : source_color = vec3(0.012, 0.026, 0.032);
// Exponent of the zenith-to-horizon gradient: 0 is flat, 1 is a hard band at the horizon.
uniform float gradient_curve : hint_range(0.05, 2.0) = 0.55;
// A second band of haze hugging the horizon, which is what gives an atmosphere a thickness even
// when the sky is otherwise clear.
uniform vec3 haze_color : source_color = vec3(0.30, 0.51, 0.55);
uniform float haze_strength : hint_range(0.0, 2.0) = 0.55;
uniform float haze_falloff : hint_range(0.5, 24.0) = 7.0;
uniform float sky_energy : hint_range(0.0, 4.0) = 1.0;

// --- giant planet ---------------------------------------------------------------------------------
uniform vec3 planet_direction = vec3(0.42, 0.075, -1.0);
uniform float planet_radius_deg : hint_range(0.0, 40.0) = 15.0;
uniform vec3 planet_band_dark : source_color = vec3(0.16, 0.075, 0.26);
uniform vec3 planet_band_mid : source_color = vec3(0.42, 0.20, 0.50);
uniform vec3 planet_band_light : source_color = vec3(0.62, 0.43, 0.66);
uniform float planet_band_frequency : hint_range(1.0, 40.0) = 11.0;
uniform float planet_band_tilt_deg : hint_range(-90.0, 90.0) = -18.0;
uniform float planet_band_turbulence : hint_range(0.0, 2.0) = 0.65;
// How far past the geometric terminator the dark side reaches (0 = a hard terminator, 1 = a deep
// soft falloff), plus how dark the unlit side goes.
uniform float planet_terminator_softness : hint_range(0.02, 1.0) = 0.25;
uniform vec3 planet_night_color : source_color = vec3(0.025, 0.020, 0.055);
uniform float planet_atmosphere : hint_range(0.0, 4.0) = 1.3;
uniform vec3 planet_atmosphere_color : source_color = vec3(0.55, 0.72, 0.86);
uniform float planet_atmosphere_width : hint_range(0.005, 0.30) = 0.055;
// How much of the sky's own haze sits in front of the planet. A body at 300,000 km still looks
// painted on if it is the most saturated thing in the frame.
uniform float planet_haze : hint_range(0.0, 1.0) = 0.35;

// --- ring / debris band ---------------------------------------------------------------------------
uniform float ring_inner : hint_range(0.0, 6.0) = 1.55;
uniform float ring_outer : hint_range(0.0, 8.0) = 2.85;
uniform float ring_flatten : hint_range(0.02, 1.0) = 0.20;
uniform float ring_gap_frequency : hint_range(0.0, 120.0) = 34.0;
uniform vec3 ring_color : source_color = vec3(0.46, 0.38, 0.48);
uniform float ring_strength : hint_range(0.0, 2.0) = 0.55;

// --- moon -----------------------------------------------------------------------------------------
uniform vec3 moon_direction = vec3(-0.62, 0.30, -0.72);
uniform float moon_radius_deg : hint_range(0.0, 8.0) = 1.45;
uniform vec3 moon_color : source_color = vec3(0.42, 0.45, 0.46);
uniform float moon_terminator_softness : hint_range(0.02, 1.0) = 0.45;

// --- star / dust field ----------------------------------------------------------------------------
uniform float star_brightness : hint_range(0.0, 8.0) = 0.0;
uniform float star_density : hint_range(20.0, 900.0) = 260.0;
uniform float star_size : hint_range(0.01, 0.5) = 0.11;
uniform vec3 star_color : source_color = vec3(0.80, 0.88, 1.0);
// The galactic band: a great circle of dust the stars thin out of. `dust_band_direction` is the
// band's pole, so the band lies in the plane perpendicular to it.
uniform float dust_strength : hint_range(0.0, 2.0) = 0.0;
uniform vec3 dust_color : source_color = vec3(0.30, 0.34, 0.48);
uniform vec3 dust_band_direction = vec3(0.25, 0.86, 0.44);
uniform float dust_width : hint_range(1.0, 24.0) = 5.0;

// --- sun ------------------------------------------------------------------------------------------
uniform float sun_disc_scale : hint_range(0.0, 40.0) = 8.0;
uniform float sun_glow_scale : hint_range(0.0, 4.0) = 0.55;

const float PI_SKY = 3.14159265359;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int octaves) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < octaves; i++) {
		sum += value_noise(p) * amp;
		p *= 2.03;
		amp *= 0.5;
	}
	return sum;
}

// Tangent frame around a world direction, stable at the poles because the reference axis is X.
void frame_from(vec3 dir, out vec3 tangent, out vec3 bitangent) {
	vec3 reference = abs(dir.y) > 0.98 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	tangent = normalize(cross(reference, dir));
	bitangent = cross(dir, tangent);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 centre = normalize(planet_direction);
	vec3 tangent;
	vec3 bitangent;
	frame_from(centre, tangent, bitangent);

	// Gnomonic coordinates on the plane tangent to the planet, measured in planet radii.
	float radius_rad = max(radians(planet_radius_deg), 0.001);
	float half_extent = tan(radius_rad);
	float facing = max(dot(dir, centre), 1e-4);
	vec2 plane = vec2(dot(dir, tangent), dot(dir, bitangent)) / facing / half_extent;
	// Equivalent for the moon, which is its own little disc with its own frame.
	vec3 moon_dir = normalize(moon_direction);
	vec3 moon_tangent;
	vec3 moon_bitangent;
	frame_from(moon_dir, moon_tangent, moon_bitangent);
	float moon_radius_rad = max(radians(moon_radius_deg), 0.0005);
	float moon_half = tan(moon_radius_rad);
	float moon_facing = max(dot(dir, moon_dir), 1e-4);
	vec2 moon_plane = vec2(dot(dir, moon_tangent), dot(dir, moon_bitangent)) / moon_facing / moon_half;

	// --- atmosphere gradient ----------------------------------------------------------------------
	float altitude = clamp(dir.y, -1.0, 1.0);
	float up = clamp(altitude, 0.0, 1.0);
	float down = clamp(-altitude, 0.0, 1.0);
	vec3 sky = mix(horizon_color, zenith_color, pow(up, gradient_curve));
	sky = mix(sky, nadir_color, pow(down, 0.45));
	// Haze band: thick at the horizon, gone by 25 degrees up, and thicker toward the sun.
	float sun_side = pow(clamp(dot(dir, LIGHT0_DIRECTION) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	float haze = exp(-abs(altitude) * haze_falloff);
	sky = mix(sky, haze_color, clamp(haze * haze_strength * (0.80 + 0.4 * sun_side), 0.0, 1.0));

	// --- star and dust field ----------------------------------------------------------------------
	if (star_brightness > 0.001 || dust_strength > 0.001) {
		vec2 sphere = vec2(atan(dir.x, dir.z), asin(clamp(dir.y, -1.0, 1.0)));
		if (star_brightness > 0.001) {
			vec2 cell = sphere * star_density;
			vec2 id = floor(cell);
			vec2 local = fract(cell) - 0.5;
			float present = hash12(id);
			vec2 offset = vec2(hash12(id + 7.13), hash12(id + 19.71)) - 0.5;
			float falloff = smoothstep(star_size, 0.0, length(local - offset * 0.8));
			// Only a minority of cells carry a star, and their magnitude is a steep power of the hash
			// so the field has a few bright points over a lot of faint ones.
			float magnitude = pow(present, 5.0) * 6.0;
			float twinkle = 0.82 + 0.18 * sin(TIME * 2.1 + present * 61.0);
			vec3 tint = mix(star_color, vec3(1.0, 0.86, 0.72), hash12(id + 3.7) * 0.55);
			sky += tint * falloff * magnitude * star_brightness * twinkle * step(0.55, present);
		}
		if (dust_strength > 0.001) {
			float band = abs(dot(dir, normalize(dust_band_direction)));
			float glow_band = pow(1.0 - clamp(band, 0.0, 1.0), dust_width);
			float texture = fbm(sphere * vec2(3.5, 3.5) + vec2(11.0, 4.0), 3);
			float knots = fbm(sphere * vec2(1.1, 1.1) + vec2(2.0, 9.0), 2);
			float dust = glow_band * (0.35 + 0.9 * texture) * smoothstep(0.25, 0.85, knots + glow_band * 0.5);
			sky += dust_color * dust * dust_strength * 0.35;
		}
	}

	// --- ring and debris band ---------------------------------------------------------------------
	vec2 ring_plane = vec2(plane.x, plane.y / max(ring_flatten, 0.02));
	float ring_radius = length(ring_plane);
	float ring_mask = smoothstep(ring_inner, ring_inner + 0.06, ring_radius)
			* (1.0 - smoothstep(ring_outer - 0.06, ring_outer, ring_radius));
	if (ring_mask > 0.001) {
		// Gaps: a slow radial striation plus a couple of clean divisions, so the band reads as a ring
		// rather than a painted ellipse.
		float striation = 0.55 + 0.45 * sin(ring_radius * ring_gap_frequency);
		striation *= 0.6 + 0.4 * fbm(vec2(ring_radius * 22.0, 3.0), 2);
		float division = smoothstep(0.02, 0.06, abs(ring_radius - mix(ring_inner, ring_outer, 0.42)));
		float disc = 1.0 - smoothstep(0.94, 1.0, length(plane));
		// The ring crossing the planet's disc is hidden; the near half is not modelled, which at this
		// distance reads as the planet's shadow falling across the ring.
		float visible = max(1.0 - disc, 0.55);
		float lit = clamp(dot(normalize(tangent * plane.x + bitangent * plane.y + centre), LIGHT0_DIRECTION) * 0.5 + 0.5, 0.0, 1.0);
		sky = mix(sky, ring_color * (0.35 + 0.9 * lit), ring_mask * striation * division * visible * ring_strength);
	}

	// --- the planet -------------------------------------------------------------------------------
	float planet_radius = length(plane);
	if (planet_radius < 1.12) {
		// Sphere normal for the disc: the tangential part grows with the disc radius and the axial part
		// shrinks, so the limb turns away from the viewer and the bands curve with it.
		float coverage = clamp(planet_radius, 0.0, 1.0);
		vec3 normal = normalize(tangent * plane.x + bitangent * plane.y
				+ centre * sqrt(max(1.0 - coverage * coverage, 0.0)));
		// Bands run along the planet's own latitude, so its pole has to lie in the disc's plane and only
		// lean out of it by the tilt: a pole near the view axis gets contours concentric with the disc,
		// which reads as a soap bubble, not a gas giant.
		float tilt = radians(planet_band_tilt_deg);
		vec3 pole = normalize(bitangent * cos(tilt) + centre * sin(tilt));
		float latitude = dot(normal, pole);
		float longitude = atan(dot(normal, cross(pole, bitangent)), dot(normal, cross(pole, tangent)));
		float turbulence = fbm(vec2(latitude * 6.0, longitude * 1.6), 3) - 0.5;
		float bands = sin(latitude * planet_band_frequency * PI_SKY
				+ turbulence * planet_band_turbulence * 6.0);
		// A second, slower set of bands breaks the regularity up at the scale of a whole hemisphere.
		float broad = sin(latitude * 2.3 + 1.7 + turbulence * 1.4);
		float fine_bands = sin(latitude * planet_band_frequency * 4.1 * PI_SKY + turbulence * 3.0);
		vec3 surface = mix(planet_band_dark, planet_band_mid, smoothstep(-0.95, 0.55, bands));
		surface = mix(surface, planet_band_light, smoothstep(0.15, 1.0, broad * 0.5 + bands * 0.5));
		surface *= 0.90 + 0.10 * fine_bands;
		// Limb darkening: the sphere falls off toward the edge, which is what makes it read as a body.
		float cover = clamp(planet_radius, 0.0, 1.0);
		float sphere_shade = sqrt(max(1.0 - cover * cover, 0.0));
		surface *= 0.32 + 0.68 * sphere_shade;

		// Terminator: the sun is the world's own key light, so the planet's phase always matches it.
		float lambert = dot(normal, LIGHT0_DIRECTION);
		float lit = smoothstep(-planet_terminator_softness, planet_terminator_softness + 0.15, lambert);
		vec3 night = planet_night_color * (0.75 + 0.5 * sphere_shade);
		vec3 day = surface * (0.55 + 0.75 * clamp(lambert, 0.0, 1.0));
		vec3 body = mix(night, day, lit);

		// Atmosphere: a whisper of scatter on the lit limb only. A ring all the way round reads as a
		// bubble, which is the one thing a planet in these skies must not look like.
		float limb = 1.0 - smoothstep(0.88, 1.0, cover);
		float sunward = pow(clamp(lambert, 0.0, 1.0), 2.0);
		body += planet_atmosphere_color * pow(limb, 8.0) * planet_atmosphere * sunward * 0.22;

		// Haze in front of the body, thickest at the limb where the air column is longest.
		float veil = planet_haze * (0.55 + 0.45 * smoothstep(0.45, 1.0, cover));
		body = mix(body, haze_color * 0.85, veil);
		float disc = 1.0 - smoothstep(1.0 - planet_atmosphere_width, 1.0 + planet_atmosphere_width, planet_radius);
		sky = mix(sky, body, disc);

		// The arc itself lives just outside the limb, so it can be seen against the sky.
		float outside = smoothstep(1.0, 1.0 + planet_atmosphere_width * 0.7, planet_radius)
				* (1.0 - smoothstep(1.0 + planet_atmosphere_width * 0.7, 1.0 + planet_atmosphere_width * 2.4, planet_radius));
		float sun_lit = clamp(dot(normalize(dir), normalize(LIGHT0_DIRECTION)) * 0.5 + 0.5, 0.0, 1.0);
		sky += planet_atmosphere_color * outside * planet_atmosphere * sun_lit * 0.055;
	}

	// --- the moon ---------------------------------------------------------------------------------
	float moon_radius = length(moon_plane);
	if (moon_radius < 1.20) {
		vec3 normal = normalize(moon_tangent * moon_plane.x + moon_bitangent * moon_plane.y
				+ moon_dir * sqrt(max(1.0 - clamp(moon_radius, 0.0, 1.0) * clamp(moon_radius, 0.0, 1.0), 0.0)));
		float cover = clamp(moon_radius, 0.0, 1.0);
		float sphere_shade = sqrt(max(1.0 - cover * cover, 0.0));
		vec2 craters = vec2(atan(normal.x, normal.z), normal.y) * 9.0;
		float maria = fbm(craters, 3);
		vec3 surface = moon_color * (0.55 + 0.75 * maria) * (0.45 + 0.55 * sphere_shade);
		float lambert = dot(normal, LIGHT0_DIRECTION);
		float lit = smoothstep(-moon_terminator_softness, moon_terminator_softness + 0.1, lambert);
		float disc = 1.0 - smoothstep(0.94, 1.0, moon_radius);
		// A moon on the far side of the key is a dark limb, never a hole punched in the sky.
		sky = mix(sky, surface * (0.10 + 0.90 * lit), disc);
	}

	// --- the sun ----------------------------------------------------------------------------------
	if (LIGHT0_ENABLED) {
		float alignment = dot(dir, normalize(LIGHT0_DIRECTION));
		// A tight disc with the light's own colour and a wide glow around it: the disc is what bloom
		// picks up, the glow is what sells the atmosphere.
		float angular = radians(max(0.05, LIGHT0_SIZE));
		float disc = smoothstep(1.0 - angular, 1.0, alignment);
		float glow = pow(clamp(alignment, 0.0, 1.0), 220.0) * 0.6
				+ pow(clamp(alignment, 0.0, 1.0), 18.0) * 0.18;
		sky += LIGHT0_COLOR * LIGHT0_ENERGY * sun_glow_scale * glow;
		sky += LIGHT0_COLOR * disc * sun_disc_scale * LIGHT0_ENERGY;
	}

	COLOR = sky * sky_energy;
}
