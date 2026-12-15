// The scan's through-geometry outline: a contact the pulse has resolved, drawn over the wall it is
// standing behind.
//
// Built from the target's real mesh bounds by GeometryOutline.build_mesh(), so a scout and a gunner
// get different cages; drawn with the depth test off, because the pulse's whole value is that you
// now know what is on the other side of the wall.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled,
		shadows_disabled;

uniform vec4 colour : source_color = vec4(0.13, 0.88, 0.84, 1.0);
uniform float energy = 2.0;
// The lock sweep, in the target's own local height: -999 parks it off the cage.
uniform float scan_y = -999.0;
uniform float scan_width = 0.09;
uniform float dash = 0.55;
uniform float alpha = 1.0;

varying vec3 local_position;


void vertex() {
	local_position = VERTEX;
}


void fragment() {
	float band = smoothstep(scan_width, 0.0, abs(local_position.y - scan_y)) * 2.0;
	float rhythm = 1.0;
	if (dash < 0.999) {
		float period = fract((local_position.y + local_position.x) * 6.0);
		rhythm = mix(1.0, step(dash, period), 0.65);
	}
	ALBEDO = colour.rgb * (energy + band) * alpha * rhythm;
}
