// thin_ice: young black ice over deep water for world surfaces (assets/textures/ThinIce, read by
// ice_sheet.gdshader where the ice will not bear a vehicle). The tile covers 4 m. Clear ice you see the
// dark water through: near black blue-green, deeper in slow patches, glassy, no snow on it. Stacked
// discs of frozen gas a few centimetres across in loose clusters, long white fractures running through
// it, and a few sparse frost flowers. Height output is in millimetres (+0.5 offset).
const float TI_TILE = 4.0;

// Periodic cell edges, as river_ice's: 0 on an edge, rising inside (cell units).
float ti_cells(vec2 uv, float n, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float f1 = 9.0;
	float f2 = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 o = ares_h2(mod(c, vec2(n)) + vec2(salt * 97.0, salt * 41.0));
			float d = length(p - c - (0.1 + o * 0.8));
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return f2 - f1;
}

// Frozen gas: round pale discs in loose clusters, each a stack of two or three. Returns 0..1.
float ti_bubbles(vec2 uv, float n, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float b = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 cw = mod(c, vec2(n));
			vec2 r = ares_h2(cw + vec2(salt * 211.0, salt * 59.0));
			vec2 r2 = ares_h2(cw + vec2(salt * 211.0 + 13.0, salt * 59.0 + 71.0));
			// Clustered: a slow field picks where they gather.
			float gather = ares_fbm(cw / n, vec2(4.0, 4.0), 2, 0.5, salt + 1.0);
			if (r2.x < 0.25 + gather * 0.9) {
				vec2 ctr = c + 0.2 + r * 0.6;
				float rad = mix(0.12, 0.42, r2.y * r2.y);
				float d = length(p - ctr) / rad;
				// A white rim and a paler middle, and a smaller one stacked under it.
				float disc = (1.0 - smoothstep(0.85, 1.0, d)) * (0.45 + 0.55 * smoothstep(0.6, 0.95, d));
				float d2 = length(p - ctr - vec2(0.05, 0.07) * rad) / (rad * 0.7);
				float under = (1.0 - smoothstep(0.85, 1.0, d2)) * 0.35;
				b = max(b, max(disc, under));
			}
		}
	}
	return b;
}

void ares_thin(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	// How deep the water under it looks: slow patches.
	float deep = smoothstep(-0.3, 0.3, ares_fbm(uv, vec2(2.0, 2.0), 4, 0.55, 501.0));
	float tone = ares_fbm(uv, vec2(7.0, 7.0), 3, 0.5, 502.0);
	float bub = ti_bubbles(uv, 40.0, 503.0) * smoothstep(-0.1, 0.25, ares_fbm(uv, vec2(3.0, 3.0), 3, 0.5, 504.0));
	// Fractures: long white lines, a few branching from one another.
	// Fractures: big plates' edges, jagged, only some of each drawn, and finer ones off them.
	vec2 jag = vec2(ares_fbm(uv, vec2(48.0, 48.0), 3, 0.5, 509.0), ares_fbm(uv, vec2(48.0, 48.0), 3, 0.5, 510.0)) * 0.008;
	vec2 bend = vec2(ares_fbm(uv, vec2(4.0, 4.0), 2, 0.5, 511.0), ares_fbm(uv, vec2(4.0, 4.0), 2, 0.5, 512.0)) * 0.08;
	float big = ti_cells(uv + jag + bend, 4.0, 505.0);
	float fine = ti_cells(uv + jag * 1.4 + bend * 0.5, 11.0, 506.0);
	float c1 = (1.0 - smoothstep(0.004, 0.012, big)) * smoothstep(-0.1, 0.1, ares_fbm(uv, vec2(6.0, 6.0), 2, 0.5, 513.0));
	float c2 = (1.0 - smoothstep(0.012, 0.03, fine)) * smoothstep(0.08, 0.22, ares_fbm(uv, vec2(8.0, 8.0), 3, 0.5, 514.0));
	// A milky halo either side of a big crack, where the ice is shattered inside.
	float halo = (1.0 - smoothstep(0.0, 0.05, big)) * smoothstep(-0.1, 0.1, ares_fbm(uv, vec2(6.0, 6.0), 2, 0.5, 513.0)) * 0.35;
	float crack = clamp(c1 + c2 * 0.6 + halo, 0.0, 1.0);
	// Frost flowers: sparse little white crystals.
	float fl = smoothstep(0.46, 0.52, ares_gn(uv * 300.0, vec2(300.0), 507.0))
		* smoothstep(0.1, 0.35, ares_fbm(uv, vec2(6.0, 6.0), 2, 0.5, 508.0));

	vec3 water = mix(vec3(0.09, 0.15, 0.18), vec3(0.04, 0.07, 0.10), deep) * (1.0 + tone * 0.25);
	vec3 col = mix(water, vec3(0.7, 0.79, 0.84), bub * 0.8);
	col = mix(col, vec3(0.82, 0.88, 0.92), crack * 0.85);
	col = mix(col, vec3(0.86, 0.9, 0.93), fl * 0.8);
	alb = clamp(col, 0.0, 1.0);
	met = 0.0;
	rgh = clamp(0.04 + tone * 0.02 + bub * 0.06 + crack * 0.35 + fl * 0.6, 0.0, 1.0);
	h = 0.5 - crack * 0.4 + fl * 0.5 + tone * 0.05;
	ao = 1.0;
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_thin(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_thin(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_thin(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_thin(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_thin(uv, a, m, r, o, h); return h; }
