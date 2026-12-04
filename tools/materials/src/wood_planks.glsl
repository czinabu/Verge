// wood_planks: oiled plank flooring for the lounge (assets/textures/WoodPlanks, the "wood" kind; also its
// bar, shelves and table, which are drawn in the same set). The tile covers 2 m: U across the planks,
// twelve of them about 16.7 cm wide, V along them. Each plank column is cut once or twice along its
// length at staggered joints, every board its own shade (+-8 %) and a little warmer or cooler, with
// long grain stretched along V, faint growth rings, a few small dark knots and a 2 mm dark gap between
// boards. Warm mid brown (sRGB mean about 0.42, 0.26, 0.15), satin (roughness about 0.5), the gaps rough.
// Height output is in millimetres (+0.5 offset).
const float WP_TILE = 2.0;
const float WP_ACROSS = 12.0;

void ares_planks(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	// Which board: a column across U, and along V a cut at a staggered joint.
	float col = floor(uv.x * WP_ACROSS);
	float ux = fract(uv.x * WP_ACROSS);
	vec2 cr = ares_h2(vec2(col, 7.0));
	float cut1 = cr.x;
	float cut2 = fract(cr.x + 0.35 + 0.3 * cr.y);
	float v = uv.y;
	// Boards along V: the column is split at cut1 and (half the columns) at cut2 too.
	bool two = cr.y > 0.5;
	float a = min(cut1, cut2);
	float b = max(cut1, cut2);
	float board;
	float vs;
	if (two) {
		if (v >= a && v < b) { board = 1.0; vs = (v - a) / (b - a); }
		else { board = 2.0; vs = fract((v - b) / (1.0 - b + a)); }
	} else {
		board = 1.0;
		vs = fract(v - cut1);
	}
	vec2 br = ares_h2(vec2(col * 3.0 + board, 19.0));
	// Distance to the board's edges, in metres.
	float w = WP_TILE / WP_ACROSS;
	float ex = min(ux, 1.0 - ux) * w;
	float ey1 = abs(v - cut1);
	ey1 = min(ey1, 1.0 - ey1) * WP_TILE;
	float ey = ey1;
	if (two) {
		float ey2 = abs(v - cut2);
		ey = min(ey, min(ey2, 1.0 - ey2) * WP_TILE);
	}
	float edge = min(ex, ey);
	float gap = 1.0 - smoothstep(0.0008, 0.0016, edge);
	float bevel = 1.0 - smoothstep(0.0016, 0.004, edge);
	// Grain: noise stretched along V, offset per board so neighbours differ.
	vec2 g = uv + vec2(0.0, br.x * 3.0);
	float warp = ares_fbm(g, vec2(24.0, 2.0), 3, 0.5, 301.0 + board);
	float grain = ares_fbm(g + vec2(warp * 0.01, 0.0), vec2(96.0, 4.0), 4, 0.6, 302.0);
	float fine = ares_gn(g * vec2(1100.0, 30.0), vec2(1100.0, 30.0), 303.0);
	float rings = sin((ux * 2.0 + warp * 3.0 + br.y * 6.0) * 6.2831853 * (1.5 + br.x)) * 0.5 + 0.5;
	rings = smoothstep(0.55, 0.95, rings);
	// Knots: rare, small, dark, with the grain bending round them.
	float knot = 0.0;
	vec2 kp = vec2(ux, vs * 12.0);
	vec2 kr = ares_h2(vec2(col * 5.0 + board, 41.0));
	if (kr.x < 0.35) {
		vec2 kc = vec2(0.25 + 0.5 * kr.y, 1.0 + 10.0 * fract(kr.x * 7.0));
		float d = length((kp - kc) * vec2(w, WP_TILE / 12.0)) / 0.012;
		knot = 1.0 - smoothstep(0.4, 1.0, d);
	}
	float tone = (br.x - 0.5) * 0.16;
	float warm = (br.y - 0.5) * 0.06;
	vec3 base = vec3(0.43, 0.265, 0.15) * (1.0 + tone);
	base.r *= 1.0 + warm;
	base.b *= 1.0 - warm;
	vec3 c = base * (1.0 + grain * 0.35 + fine * 0.05 - rings * 0.1);
	c = mix(c, vec3(0.16, 0.09, 0.05), knot * 0.85);
	c = mix(c, c * 0.8, bevel * 0.5);
	c = mix(c, vec3(0.05, 0.035, 0.025), gap);
	alb = clamp(c, 0.0, 1.0);
	met = 0.0;
	rgh = clamp(0.5 + grain * 0.08 - rings * 0.04 + knot * 0.05 + gap * 0.35, 0.0, 1.0);
	ao = clamp(1.0 - gap * 0.6 - bevel * 0.1, 0.0, 1.0);
	h = 0.5 + grain * 0.03 + fine * 0.01 - rings * 0.02 - knot * 0.05 - bevel * 0.25 - gap * 0.8;
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_planks(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_planks(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_planks(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_planks(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_planks(uv, a, m, r, o, h); return h; }
