// Marsh surface. Flat and graphic like the rest of the level: no wave normals, no textures. The
// point of it is contrast — the seabed stays readable from above so the algae flats and the
// channels show through, and the surface turns solid teal at grazing angles so the shoreline reads
// as a hard bright edge against the dark banks, the way the marsh references do.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, diffuse_burley;

uniform vec3 shallow_color : source_color = vec3(0.129, 0.804, 0.780);
uniform vec3 deep_color : source_color = vec3(0.020, 0.200, 0.280);
uniform float base_alpha = 0.28;
uniform float rim_alpha = 0.88;
uniform float surface_roughness = 0.07;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep_color, shallow_color, mix(0.25, 0.85, fresnel));
	ALPHA = mix(base_alpha, rim_alpha, fresnel);
	ROUGHNESS = surface_roughness;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
