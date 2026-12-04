// leather: worn upholstery leather for the lounge's sofa and stools (assets/textures/Leather, the
// "leather" kind). The tile covers 1 m. A fine pebble grain (cells about 4.5 mm), soft creases a hand
// long in a few places, and smooth burnished patches where it is sat on and rubbed, a little lighter
// and glossier. Deep brown (sRGB mean about 0.3, 0.16, 0.1), roughness about 0.55 on the grain and
// 0.35 burnished. Height output is in millimetres (+0.5 offset).
const float LE_TILE = 1.0;

// Pebble grain: distance to the nearest of a jittered n x n grid of points, periodic.
float le_pebble(vec2 uv, float n, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 r = ares_h2(mod(c, vec2(n)) + vec2(salt * 37.0, salt * 11.0));
			float d = length(p - c - r);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	// 0 in a cell's middle, 1 on the crease between cells.
	return 1.0 - smoothstep(0.0, 0.35, d2 - d1);
}

void ares_leather(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	float peb = le_pebble(uv, 220.0, 401.0);
	float peb2 = le_pebble(uv, 70.0, 402.0);
	float mott = ares_fbm(uv, vec2(5.0), 4, 0.55, 403.0);
	float mott2 = ares_fbm(uv, vec2(22.0), 3, 0.5, 404.0);
	// Burnished patches: soft blobs where it is worn smooth.
	float bf = ares_fbm(uv, vec2(3.0), 3, 0.55, 405.0) + ares_fbm(uv, vec2(9.0), 2, 0.5, 406.0) * 0.4;
	float burn = smoothstep(0.08, 0.28, bf);
	// Creases: a few soft lines a hand long.
	vec2 cr = ares_scratches(uv, 6.0, 1, 16.0, 0.5, 0.9, 407.0);
	vec2 cr2 = ares_scratches(uv, 12.0, 1, 10.0, 0.4, 0.8, 408.0) * step(0.05, ares_fbm(uv, vec2(4.0), 2, 0.5, 409.0));
	float crease = max(cr.x, cr2.x * 0.7) * 0.45;
	vec3 base = vec3(0.3, 0.158, 0.098) * (1.0 + mott * 0.3 + mott2 * 0.12);
	vec3 c = base * (1.0 - peb * 0.18 * (1.0 - burn * 0.7) - peb2 * 0.05);
	c = mix(c, c * 1.22, burn * 0.6);
	c = mix(c, c * 0.72, crease * 0.7);
	alb = clamp(c, 0.0, 1.0);
	met = 0.0;
	rgh = clamp(mix(0.58 + peb * 0.08 + mott2 * 0.05, 0.36 + mott2 * 0.04, burn) + crease * 0.06, 0.0, 1.0);
	ao = clamp(1.0 - peb * 0.08 - crease * 0.25, 0.0, 1.0);
	h = 0.5 - peb * 0.06 * (1.0 - burn * 0.6) - peb2 * 0.03 - crease * 0.35 + mott2 * 0.02;
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_leather(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_leather(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_leather(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_leather(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_leather(uv, a, m, r, o, h); return h; }
