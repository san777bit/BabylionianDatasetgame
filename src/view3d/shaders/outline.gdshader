shader_type spatial;
// Inverted-hull contour: use as next_pass of a toon material. Width in object units.
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 color : source_color = vec4(0.04, 0.04, 0.07, 1.0);
uniform float width = 0.02;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = color.rgb;
}
