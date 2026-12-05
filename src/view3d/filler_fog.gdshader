shader_type spatial;
// Background halls under the map: grey, flat-lit and sunk into haze, so they read as far
// lower floors and never compete with the playable tiles. Top faces stay a bit lighter
// than walls to keep the hex pattern readable.
render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 fog_color : source_color = vec4(0.035, 0.03, 0.028, 1.0);
uniform float fog : hint_range(0.0, 1.0) = 0.6;
uniform float saturation : hint_range(0.0, 1.0) = 0.35;
uniform float shade = 0.32;

void fragment() {
	vec3 c = texture(tex, UV).rgb * tint.rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation) * shade;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	c *= 0.55 + 0.45 * clamp(dot(NORMAL, up), 0.0, 1.0);
	ALBEDO = mix(c, fog_color.rgb, fog);
}
