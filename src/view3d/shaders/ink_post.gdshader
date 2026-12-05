shader_type canvas_item;
// Ink post-process over a whole 3D view (SubViewportContainer material): the picture keeps its
// colours; darker areas get screen-space hatching (crossed in deep shade) that only darkens the
// colour under it, and colour edges get a thin ink contour. UI is drawn outside and stays clean.

uniform float spacing = 6.0;               // px between hatch lines (at 1280x720)
uniform float line_width : hint_range(0.05, 0.6) = 0.22;
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.38;
uniform float shade_start : hint_range(0.0, 1.0) = 0.42;  // luminance below this gets lines
uniform float cross_start : hint_range(0.0, 1.0) = 0.2;   // below this, crossed lines
uniform float edge_strength : hint_range(0.0, 1.0) = 0.38;
uniform float edge_threshold : hint_range(0.0, 1.0) = 0.14;
// Hand-drawn contour: the line wobbles by up to `wobble` px and its ink thins and breaks.
uniform float wobble : hint_range(0.0, 3.0) = 0.9;
uniform float ink_noise : hint_range(0.0, 1.0) = 0.45;
uniform float noise_scale = 0.08;   // per px (at 1280x720); lower = longer strokes
uniform float sharpen : hint_range(0.0, 1.0) = 0.35;  // unsharp mask against MSAA/tonemap softness

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 1 on a line, 0 between lines; `px` along the line normal.
float lines(float px, float width) {
	float d = abs(fract(px / spacing) - 0.5) * 2.0;  // 0 at line centre .. 1 between
	return 1.0 - smoothstep(width, width + 0.25, d);
}

void fragment() {
	vec2 t = TEXTURE_PIXEL_SIZE;
	vec4 c = texture(TEXTURE, UV);
	// Light sharpening: colour minus its 4-neighbour blur.
	vec3 blur = (texture(TEXTURE, UV + vec2(t.x, 0.0)).rgb + texture(TEXTURE, UV - vec2(t.x, 0.0)).rgb
		+ texture(TEXTURE, UV + vec2(0.0, t.y)).rgb + texture(TEXTURE, UV - vec2(0.0, t.y)).rgb) * 0.25;
	c.rgb = clamp(c.rgb + (c.rgb - blur) * sharpen * 2.0, 0.0, 1.0);
	float l = lum(c.rgb);
	// Pixel coords of the view, scaled so line spacing follows the 1280x720 layout.
	vec2 px = UV / TEXTURE_PIXEL_SIZE * (720.0 * TEXTURE_PIXEL_SIZE.y);
	float h1 = lines(px.x + px.y, line_width) * smoothstep(shade_start, shade_start - 0.15, l);
	float h2 = lines(px.x - px.y, line_width * 0.8) * smoothstep(cross_start, cross_start - 0.12, l);
	float hatch = max(h1, h2) * hatch_strength;
	// Sobel on luminance for the contour, sampled around a slightly displaced point so the
	// line wobbles like a pen stroke.
	vec2 np = px * noise_scale;
	vec2 w = (vec2(vnoise(np), vnoise(np + 17.3)) - 0.5) * 2.0 * wobble * t / (720.0 * t.y);
	// Snap to texel centres: sub-pixel sampling would blend neighbours and soften the line.
	vec2 uv = (floor((UV + w) / t) + 0.5) * t;
	float tl = lum(texture(TEXTURE, uv + vec2(-t.x, -t.y)).rgb);
	float tc = lum(texture(TEXTURE, uv + vec2(0.0, -t.y)).rgb);
	float tr = lum(texture(TEXTURE, uv + vec2(t.x, -t.y)).rgb);
	float ml = lum(texture(TEXTURE, uv + vec2(-t.x, 0.0)).rgb);
	float mr = lum(texture(TEXTURE, uv + vec2(t.x, 0.0)).rgb);
	float bl = lum(texture(TEXTURE, uv + vec2(-t.x, t.y)).rgb);
	float bc = lum(texture(TEXTURE, uv + vec2(0.0, t.y)).rgb);
	float br = lum(texture(TEXTURE, uv + vec2(t.x, t.y)).rgb);
	float gx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
	float gy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr);
	// Ink density varies along the stroke: thinner, lighter, sometimes broken.
	float n = vnoise(np * 2.3 + 41.0) * 0.65 + vnoise(px * 0.5) * 0.35;
	float ink = mix(1.0, smoothstep(0.2, 0.75, n), ink_noise);
	float edge = smoothstep(edge_threshold, edge_threshold * 1.4, length(vec2(gx, gy))) * edge_strength * ink;
	float dark = (1.0 - hatch) * (1.0 - edge);
	COLOR = vec4(c.rgb * dark, c.a);
}
