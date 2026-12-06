shader_type spatial;
// The ink outline of the 3D fighters: the back faces of each mesh, pushed out along the normal by a fixed
// width in view space (so a squashed or tiny part gets the same line as a big one).
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 color : source_color = vec4(0.118, 0.094, 0.125, 1.0);
uniform float width = 0.5;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	v.xyz += n * width;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = color.rgb;
}
