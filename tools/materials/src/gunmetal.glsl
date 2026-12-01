// gunmetal: machined steel/aluminium receiver. Fine directional brushing along U, a few tiny tool
// marks and slight wear spots (lighter, glossier), no rust. The tile covers about 0.25 m.
// Height output is in millimetres (+0.5 offset).
void ares_gunmetal(vec2 uv, out float alb, out float met, out float rgh, out float ao, out float h) {
	// Brushing: noise stretched along U (few cells across U, hundreds across V) gives streaks along U.
	float brush = ares_fbm(uv, vec2(3.0, 320.0), 2, 0.6, 61.0);
	float hair = ares_gn(uv * vec2(6.0, 900.0), vec2(6.0, 900.0), 62.0);
	// Patches where the brushing is a little stronger or weaker.
	float zone = ares_fbm(uv, vec2(4.0, 6.0), 3, 0.5, 63.0);
	float streak = clamp(brush * 1.6 + hair * 0.5, -1.0, 1.0) * (0.75 + zone * 0.6);
	// Tool marks: short, thin, sparse.
	vec2 tm = ares_scratches(uv, 6.0, 1, 0.9, 0.08, 0.3, 64.0);
	float keep = step(0.45, ares_h1(floor(uv * 6.0) + vec2(64.0 * 37.0, 5.0)));
	float tool = tm.x * keep;
	// Wear spots: sparse patches where the surface is burnished (lighter, glossier).
	float wf = ares_fbm(uv, vec2(5.0), 4, 0.55, 65.0) + 0.25 * ares_fbm(uv, vec2(40.0), 2, 0.5, 66.0);
	float wear = smoothstep(0.17, 0.27, wf);
	float mott = ares_fbm(uv, vec2(3.0), 3, 0.5, 67.0);
	alb = 0.545 + streak * 0.025 + mott * 0.03 + wear * 0.08 + tool * 0.03;
	met = clamp(0.85 + wear * 0.06 - tool * 0.05, 0.0, 1.0);
	rgh = clamp(0.425 + streak * 0.14 + mott * 0.02 - wear * 0.13 + tool * 0.06, 0.0, 1.0);
	h = 0.5 + streak * 0.006 - tool * 0.012 - wear * 0.003;
	ao = clamp(1.0 - tool * 0.05 + streak * 0.004, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { float a; float m; float r; float o; float h; ares_gunmetal(uv, a, m, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { float a; float m; float r; float o; float h; ares_gunmetal(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { float a; float m; float r; float o; float h; ares_gunmetal(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float m; float r; float o; float h; ares_gunmetal(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float m; float r; float o; float h; ares_gunmetal(uv, a, m, r, o, h); return h; }
