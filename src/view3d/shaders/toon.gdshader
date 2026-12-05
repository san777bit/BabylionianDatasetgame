shader_type spatial;
// One toon shader, several looks (see `mode`):
//   0 soft cartoon  - two tones with a soft terminator, round highlight, rim;
//   1 soft pattern  - the terminator broken by a blotchy noise pattern (painted cel);
//   2 painterly     - long brush strokes in light and colour, ragged band edges;
//   3 ink hatch     - flat paper colour, shadows drawn with ink lines (fits the Library).
// Shadow and light tints colour the bands; add outline.gdshader as next_pass for a contour.
render_mode cull_back, specular_disabled;
#include "res://src/view3d/shaders/noise.gdshaderinc"

uniform int mode : hint_range(0, 3) = 0;
uniform vec4 albedo : source_color = vec4(0.2, 0.55, 0.95, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.25, 0.22, 0.55, 1.0);
uniform vec4 light_tint : source_color = vec4(0.95, 0.92, 0.86, 1.0);
uniform float threshold : hint_range(-1.0, 1.0) = 0.05;
uniform float softness : hint_range(0.001, 0.5) = 0.08;
uniform float pattern_scale = 6.0;
uniform float pattern_amount : hint_range(0.0, 1.0) = 0.35;
uniform float highlight : hint_range(0.0, 2.0) = 0.45;
uniform float highlight_size : hint_range(0.0, 1.0) = 0.12;
uniform vec4 rim_color : source_color = vec4(0.6, 0.85, 1.0, 1.0);
uniform float rim : hint_range(0.0, 2.0) = 0.35;
uniform float hatch_density = 60.0;
uniform vec4 ink : source_color = vec4(0.05, 0.05, 0.1, 1.0);

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

// Pattern value 0..1 that shifts the band edge.
float pattern(vec3 p) {
	if (mode == 1) {
		return st_fbm(p * pattern_scale);
	}
	if (mode == 2) {
		// Strokes: noise squashed across one direction, warped a little.
		vec3 q = p * pattern_scale;
		q += 0.6 * vec3(st_noise(q * 0.5), st_noise(q * 0.5 + 9.0), 0.0);
		return st_noise(vec3(q.x * 0.35, q.y * 3.0, q.z * 0.35));
	}
	return 0.5;
}

void fragment() {
	vec3 a = albedo.rgb;
	if (mode == 2) {
		// Paint: strokes lighten / darken the colour itself.
		float s = pattern(obj_pos + 3.0);
		a *= 0.7 + 0.6 * s;
	}
	if (mode == 3) {
		a = mix(a, vec3(0.93, 0.88, 0.78), 0.55);  // ink drawing on paper
	}
	ALBEDO = a;
	float r = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = rim_color.rgb * r * rim * (mode == 3 ? 0.0 : 1.0);
	if (mode == 3) {
		// Contour line from the silhouette.
		ALBEDO = mix(ALBEDO, ink.rgb, smoothstep(0.55, 0.75, r * 2.2));
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float p = pattern(obj_pos) - 0.5;
	float t = threshold + p * pattern_amount * (mode == 0 || mode == 3 ? 0.0 : 1.0);
	float band = smoothstep(t - softness, t + softness, ndl) * ATTENUATION;
	vec3 tint = mix(shadow_tint.rgb, light_tint.rgb, band);
	if (mode == 3) {
		// Ink hatching where the light falls off: lines in object space, crossed in deep shade.
		float l1 = abs(fract((obj_pos.x + obj_pos.y) * hatch_density * 0.1) - 0.5);
		float l2 = abs(fract((obj_pos.x - obj_pos.y + obj_pos.z) * hatch_density * 0.1) - 0.5);
		float shade = 1.0 - clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * ATTENUATION;
		float h = step(l1, shade * 0.55) * step(0.3, shade);
		h = max(h, step(l2, shade * 0.5) * step(0.55, shade));
		tint = mix(vec3(1.0), ink.rgb * 2.0, h);
	}
	DIFFUSE_LIGHT += tint * LIGHT_COLOR / PI;
	if (highlight > 0.0 && mode != 3) {
		vec3 hv = normalize(LIGHT + VIEW);
		float spec = smoothstep(1.0 - highlight_size, 1.0 - highlight_size * 0.6, dot(NORMAL, hv));
		if (mode == 1 || mode == 2) {
			spec *= step(0.35, pattern(obj_pos * 2.0));
		}
		SPECULAR_LIGHT += spec * highlight * LIGHT_COLOR / PI * ATTENUATION;
	}
}
