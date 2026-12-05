// Shared procedural noise for the style shaders (no textures, object space).
float st_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 st_hash3(vec3 p) {
	return vec3(st_hash(p), st_hash(p + 31.7), st_hash(p + 73.1));
}

float st_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(st_hash(i), st_hash(i + vec3(1, 0, 0)), f.x),
			mix(st_hash(i + vec3(0, 1, 0)), st_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(st_hash(i + vec3(0, 0, 1)), st_hash(i + vec3(1, 0, 1)), f.x),
			mix(st_hash(i + vec3(0, 1, 1)), st_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float st_fbm(vec3 x) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * st_noise(x);
		x = x * 2.03 + 7.1;
		a *= 0.5;
	}
	return v;
}

// Voronoi: xy = F1, F2 distances, returns the nearest cell id in `cell`.
vec2 st_voronoi(vec3 x, float randomness, out vec3 cell) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	cell = i;
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int k = -1; k <= 1; k++) {
		vec3 g = vec3(float(k), float(y), float(z));
		vec3 o = st_hash3(i + g) * randomness;
		float d = length(g + o - f);
		if (d < d1) {
			d2 = d1;
			d1 = d;
			cell = i + g;
		} else if (d < d2) {
			d2 = d;
		}
	}
	return vec2(d1, d2);
}
