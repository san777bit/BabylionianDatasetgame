shader_type spatial;
// Hammered / faceted surface: every Voronoi cell gets its own flat tilted normal
// (Blender: Voronoi -> Power -> Bump -> Glossy). Metal, porcelain, carved stone.
render_mode cull_back;
#include "res://src/view3d/shaders/noise.gdshaderinc"

uniform vec4 albedo : source_color = vec4(0.85, 0.82, 0.76, 1.0);
uniform float scale = 4.0;
uniform float tilt : hint_range(0.0, 1.5) = 0.55;
uniform float edge_dark : hint_range(0.0, 1.0) = 0.25;
uniform float metallic : hint_range(0.0, 1.0) = 0.85;
uniform float roughness : hint_range(0.0, 1.0) = 0.3;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

void fragment() {
	vec3 cell;
	vec2 d = st_voronoi(obj_pos * scale, 1.0, cell);
	vec3 j = (st_hash3(cell * 1.31) - 0.5) * 2.0 * tilt;
	vec3 jv = (VIEW_MATRIX * MODEL_MATRIX * vec4(j, 0.0)).xyz;
	NORMAL = normalize(NORMAL + jv);
	float edge = 1.0 - smoothstep(0.0, 0.08, d.y - d.x);
	ALBEDO = albedo.rgb * (1.0 - edge * edge_dark);
	METALLIC = metallic;
	ROUGHNESS = roughness;
}
