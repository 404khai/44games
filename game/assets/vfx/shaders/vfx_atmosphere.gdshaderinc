// Shared atmosphere response for every VFX card.
//
// The spawner publishes the level's weather into three global uniforms (see
// scripts/vfx/vfx_atmosphere.gd), so an effect reads the same fog the player is standing in:
//   vfx_atmo.x  fog density in the 0..1 range the preset declares (0 clear, 1 pea soup)
//   vfx_atmo.y  wetness: rain/splash standing on every surface (0 dry, 1 downpour)
//   vfx_atmo.z  the fog's own light energy, so scattered light matches the level's haze colour
//   vfx_atmo.w  reserved (spawner writes the elapsed seconds for shaders that need drift)
//
// Additive effects square this against the engine fog on purpose: the engine still does the
// depth-correct volumetric pass for surfaces, while these cards carry their own absorption and
// forward-scatter, which is what makes a tracer bloom in a downpour and a muzzle flash paint a
// wall through mist instead of punching a hole in it.

global uniform vec4 vfx_atmo;

// Fog density, 0 clear .. 1 heavy.
float vfx_fog() { return clamp(vfx_atmo.x, 0.0, 1.0); }

// Surface weather: sparks and embers cool and die faster when everything is wet.
float vfx_wet() { return clamp(vfx_atmo.y, 0.0, 1.0); }

// View distance to the card centre, metres. Shader built-ins are only in scope inside a stage
// function, so the caller computes this and passes it down.
#define VFX_VIEW_DIST length(MODEL_MATRIX[3].xyz - INV_VIEW_MATRIX[3].xyz)

// How much of an emitter's own light reaches the lens through the fog.
float vfx_fog_absorption(float dist) {
	return exp(-vfx_fog() * dist * 0.22);
}

// Light the fog scatters back along the view ray. Grows with density and with path length, which
// is exactly the halo a real flare wears in mist; capped so a mid-screen tracer cannot wash out.
float vfx_fog_scatter(float dist) {
	float d = vfx_fog();
	// Small at the lens (a flash two metres from the camera should not double in brightness) and
	// growing with path length, capped so a mid-screen tracer cannot wash the frame out.
	return clamp(d * (0.12 + dist * 0.030) * (1.0 + vfx_atmo.z * 0.35), 0.0, 1.35);
}

// Combined additive weight for a lit card: direct light attenuated plus the scattered halo.
float vfx_atmo_weight(float dist) {
	return vfx_fog_absorption(dist) + vfx_fog_scatter(dist);
}

// Blends a blended (non-additive) card's colour toward the fog's own colour, so smoke and dust sit
// inside the haze instead of being pasted over it.
vec3 vfx_fog_tint(vec3 colour, float amount) {
	vec3 haze = mix(vec3(0.66, 0.77, 0.83), vec3(0.42, 0.5, 0.54), vfx_wet());
	return mix(colour, haze, clamp(vfx_fog() * amount, 0.0, 0.85));
}
