// The thermal surface: what a body writes into the heat pass.
//
// The heat pass is a second camera that renders only the layer the vision rig puts its thermal
// bodies on (see scripts/vision/thermal_view.gd). This material rides on those bodies as a
// `material_overlay`, so the body's own PBR material still draws in the eye camera while the heat
// pass sees this instead: an unshaded write of the surface's own temperature.
//
// The value written is the temperature normalised to the imager's band, in the red channel, so the
// composite can read it back as a number rather than as a photograph (vision_thermal.gdshader).
// Green is written as a flat 1.0: it is the coverage mask, the difference between "this surface is
// at ambient" and "there is nothing here", which the imager needs to keep an unlit room legible.
// Surface warmth varies across a body the way it really does: sky-facing surfaces run warmer under a
// key light, the underside runs colder, and a surface that has just been worked (a fired barrel)
// carries its own hotter value.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_back, depth_draw_opaque;

uniform float temperature_c : hint_range(-40.0, 400.0) = 36.0;
// The band the imager maps: everything at or below `ambient_c` is the cold floor of the picture.
uniform float ambient_c : hint_range(-40.0, 60.0) = 20.0;
uniform float hot_c : hint_range(0.0, 400.0) = 60.0;
// Upward faces in an open scene radiate toward the sky and read cooler than walls at body height;
// `sky_bias` is how much of that gradient the surface shows.
uniform float sky_bias : hint_range(0.0, 0.4) = 0.12;
// Working surfaces (a barrel, an exhaust) run hotter than the body around them.
uniform float work_heat : hint_range(0.0, 1.0) = 0.0;
// Air between surface and lens: fog and smoke eat contrast with distance, as they do for a real
// microbolometer. Set per body from the active preset's fog at enable time.
uniform float air_density = 0.0;

varying vec3 world_position;
varying vec3 world_normal;


void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}


void fragment() {
	float band = max(1.0, hot_c - ambient_c);
	float value = (temperature_c - ambient_c) / band;
	// Sky-facing surfaces lose a little heat, downward faces gain ground warmth... both small.
	value -= world_normal.y * sky_bias;
	value += work_heat * 0.35;
	value = clamp(value, 0.0, 1.0);
	float distance = length(world_position - CAMERA_POSITION_WORLD);
	value *= exp(-air_density * distance);
	ALBEDO = vec3(value, 1.0, 0.0);
}
