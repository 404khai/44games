shader_type spatial;
// The cyber sight's wireframe: geometry-derived edge lines, additive so it reads over dark
// facility paint and keeps the world visible, with a scan band that sweeps up the target while
// the sight resolves a lock.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.12, 0.62, 1.0);
uniform float energy = 2.6;
uniform float alpha = 1.0;
// Local-space height of the scanning band, in metres. -999 parks it off the mesh.
uniform float scan_y = -999.0;
uniform float scan_width = 0.07;
// Broken-line rhythm so the cage reads as data, not as a 3D wireframe model.
uniform float dash = 0.55;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	float band = smoothstep(scan_width, 0.0, abs(local_position.y - scan_y)) * 2.2;
	float rhythm = 1.0;
	if (dash < 0.999) {
		float period = fract((local_position.y + local_position.x) * 6.0);
		rhythm = mix(1.0, step(dash, period), 0.65);
	}
	ALBEDO = colour.rgb * (energy + band) * alpha * rhythm;
}
