// rustpaint: heavily weathered painted metal for war-zone props (barrels, containers, wrecks, crates).
// Faded paint (neutral grey, so the game colour multiplies over it) with larger flaking patches that
// show rust, rust streaks running down along V (rows, top to bottom), pitting in the rust and grime
// in the low spots. Rust is the only coloured part (warm orange-brown, darker). About 20-25 % of the
// tile is rust. The tile covers about 1.5 m. Height output is in millimetres (+0.5 offset).
const float ARES_RUST_T = 0.075;
float ares_rust_field(vec2 uv) {
	vec2 w = vec2(ares_fbm(uv, vec2(5.0), 3, 0.5, 91.0), ares_fbm(uv, vec2(5.0), 3, 0.5, 92.0));
	vec2 q = uv + w * 0.04;
	float lo = ares_fbm(q, vec2(3.0), 3, 0.5, 93.0);
	float hi = ares_fbm(q, vec2(18.0), 4, 0.55, 94.0);
	return lo * 0.7 + hi * 0.6;
}
void ares_rustpaint(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	float rf = ares_rust_field(uv);
	float rust = smoothstep(ARES_RUST_T, ARES_RUST_T + 0.01, rf);
	// Flaking rim: a thin band of lifted, broken paint around each rust patch.
	float rim = clamp(smoothstep(ARES_RUST_T - 0.035, ARES_RUST_T, rf) - rust, 0.0, 1.0);
	// Streaks: rust washed down from patches above (smaller v), fading with distance, broken up
	// by thin vertical runs (noise stretched along V).
	float run = ares_fbm(uv, vec2(48.0, 2.0), 3, 0.55, 95.0);
	float src = 0.0;
	for (int k = 1; k <= 10; k++) {
		float dv = float(k) * 0.012;
		float above = smoothstep(ARES_RUST_T - 0.01, ARES_RUST_T + 0.03, ares_rust_field(uv - vec2(0.0, dv)));
		src = max(src, above * (1.0 - float(k) / 11.0));
	}
	float streak = clamp(src * smoothstep(-0.12, 0.18, run) * (1.0 - rust), 0.0, 1.0);
	// Paint: faded, chalky mottling and fine grain.
	float mott = ares_fbm(uv, vec2(4.0), 4, 0.5, 96.0);
	float fade = ares_fbm(uv, vec2(2.0, 1.0), 2, 0.5, 97.0);
	float grain = ares_gn(uv * 320.0, vec2(320.0), 98.0);
	// Rust: blotchy, pitted, coarse.
	float rmott = ares_fbm(uv, vec2(24.0), 4, 0.55, 99.0);
	float pit = ares_dents(uv, 96.0, 0.55, 100.0) + 0.6 * ares_dents(uv, 200.0, 0.4, 101.0);
	float rgrain = ares_gn(uv * 512.0, vec2(512.0), 102.0);
	// A few pits in the paint too, where it has blistered.
	float ppit = ares_dents(uv, 60.0, 0.12, 103.0);
	// Height: paint sits about 0.15 mm above the rust; rust is rough and pitted.
	h = 0.5 + grain * 0.004 + mott * 0.01 + rim * 0.03 + ppit * 0.05
		- rust * (0.15 - rmott * 0.06 - rgrain * 0.02) + rust * pit * 0.12;
	// Grime gathers in low spots: rust pits, paint edges, blisters, and large dirty zones.
	float zone = smoothstep(-0.05, 0.3, ares_fbm(uv, vec2(3.0), 3, 0.5, 104.0));
	float low = clamp(-pit * rust * 1.2 - ppit * 1.5 + rust * 0.25 + rim * 0.2, 0.0, 1.0);
	float grime = clamp(low * 0.7 + zone * 0.35, 0.0, 1.0);

	float paint_a = 0.52 + mott * 0.08 + fade * 0.06 + grain * 0.015;
	vec3 paint = vec3(paint_a);
	paint = mix(paint, vec3(0.6), rim * 0.4);
	vec3 rust_c = mix(vec3(0.30, 0.165, 0.10), vec3(0.47, 0.27, 0.15), clamp(0.5 + rmott * 1.4 + rgrain * 0.3, 0.0, 1.0));
	rust_c = mix(rust_c, vec3(0.20, 0.13, 0.09), clamp(-pit, 0.0, 1.0) * 0.6);
	vec3 stain = vec3(0.40, 0.26, 0.17);
	vec3 c = mix(paint, stain, streak * 0.55);
	c = mix(c, rust_c, rust);
	c *= 1.0 - grime * 0.22;
	alb = c;
	met = mix(0.1, 0.2, rust);
	rgh = clamp(mix(0.64 + mott * 0.05 + grain * 0.03 + streak * 0.06 + grime * 0.05, 0.85 + rgrain * 0.04 + rmott * 0.04, rust), 0.0, 1.0);
	ao = clamp(1.0 - rust * 0.06 + pit * rust * 0.25 + ppit * 0.2 - rim * 0.03, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return h; }
