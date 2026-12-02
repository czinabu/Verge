// rustpaint: weathered painted metal for war-zone props (barrels, containers, wrecks, crates).
// Mostly clean, faded paint (neutral grey, so the game colour multiplies over it, mottled only about
// +-3 %). A low-frequency mask picks a few larger weathered zones per tile; only inside them does the
// paint break down: ragged flaking at the zone cores, clusters of small rust pits, scratches worn
// through to rust and short rust runs and stains washing down along V (rows, top to bottom). Rust is
// the only coloured part (a dark, dull brown) and covers about 8-10 % of the tile. The tile covers
// about 0.6 m (about 0.6 mm per pixel at 1024). Height output is in millimetres (+0.5 offset).
const float ARES_FLAKE_T = 0.27;
// Weathered zones: large, soft, domain-warped. Signed field, about -0.4..0.4.
float ares_zone_field(vec2 uv) {
	vec2 w = vec2(ares_fbm(uv, vec2(4.0), 2, 0.5, 91.0), ares_fbm(uv, vec2(4.0), 2, 0.5, 92.0));
	return ares_fbm(uv + w * 0.06, vec2(2.0), 3, 0.5, 93.0);
}
// Flaking: ragged high-frequency breakup, only where the zone field is strong.
float ares_flake_field(vec2 uv, float zf) {
	return zf * 1.2 + ares_fbm(uv, vec2(12.0), 5, 0.6, 94.0) * 0.7;
}
void ares_rustpaint(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	float zf = ares_zone_field(uv);
	float zone = smoothstep(0.0, 0.2, zf);
	float flake = smoothstep(ARES_FLAKE_T, ARES_FLAKE_T + 0.012, ares_flake_field(uv, zf));
	// Flaking rim: a thin band of lifted, broken paint around each flake.
	float rim = clamp(smoothstep(ARES_FLAKE_T - 0.025, ARES_FLAKE_T, ares_flake_field(uv, zf)) - flake, 0.0, 1.0);
	// Pitting: clusters of tiny rust pits (about 1-3 mm), denser towards the zone cores.
	float pd = ares_dents(uv, 128.0, 0.9, 100.0);
	float pcl = ares_fbm(uv, vec2(24.0), 3, 0.5, 105.0);
	float pits = smoothstep(0.08, 0.25, -pd) * smoothstep(0.25, 0.6, zone + pcl * 0.8);
	// Scratches worn through to rust inside the zones (a few cm long); fainter paint scuffs elsewhere.
	vec2 sc = ares_scratches(uv, 20.0, 1, 1.6, 0.3, 1.0, 106.0);
	float sz = smoothstep(0.15, 0.55, zone);
	float scr = sc.x * sz;
	float scuff = sc.x * (1.0 - sz) * 0.5;
	// Short rust runs: rust washed down from flakes and scratches above (smaller v), broken into thin
	// vertical runs by noise stretched along V, fading with distance.
	float run = ares_fbm(uv, vec2(64.0, 3.0), 3, 0.55, 95.0);
	float src = 0.0;
	for (int k = 1; k <= 8; k++) {
		float dv = float(k) * 0.006;
		vec2 uk = uv - vec2(0.0, dv);
		float zk = ares_zone_field(uk);
		float above = smoothstep(ARES_FLAKE_T - 0.03, ARES_FLAKE_T + 0.02, ares_flake_field(uk, zk));
		src = max(src, above * (1.0 - float(k) / 9.0));
	}
	float runs = clamp(src * smoothstep(0.02, 0.16, run), 0.0, 1.0);
	// Stains: faint vertical tide marks through the zones and a little below them.
	float zabove = smoothstep(0.0, 0.2, ares_zone_field(uv - vec2(0.0, 0.05)));
	float stain = clamp(max(zone, zabove) * smoothstep(0.0, 0.2, run) * 0.6 + runs, 0.0, 1.0);
	float rust = clamp(max(max(flake, pits), scr * 1.3), 0.0, 1.0);
	stain *= 1.0 - rust;
	// Paint: faded, chalky, only faintly mottled.
	float mott = ares_fbm(uv, vec2(3.0), 4, 0.5, 96.0);
	float fade = ares_fbm(uv, vec2(2.0, 1.0), 2, 0.5, 97.0);
	float grain = ares_gn(uv * 320.0, vec2(320.0), 98.0);
	// Rust: blotchy, pitted, coarse.
	float rmott = ares_fbm(uv, vec2(32.0), 4, 0.55, 99.0);
	float rpit = ares_dents(uv, 200.0, 0.5, 101.0);
	float rgrain = ares_gn(uv * 512.0, vec2(512.0), 102.0);
	// Height: paint sits about 0.12 mm above the rust; pits go a little deeper.
	h = 0.5 + grain * 0.003 + mott * 0.006 + rim * 0.025 - scuff * 0.004
		- rust * (0.12 - rmott * 0.04 - rgrain * 0.015) + rust * rpit * 0.06 + pits * pd * 0.08;
	// Grime: only in the weathered zones, darkest in the rust's low spots.
	float low = clamp(-rpit * rust + rust * 0.3 + rim * 0.3 + runs * 0.3, 0.0, 1.0);
	float grime = clamp(low * 0.6 + zone * 0.25, 0.0, 1.0);

	float paint_a = 0.52 + mott * 0.035 + fade * 0.025 + grain * 0.008;
	vec3 paint = vec3(paint_a);
	paint = mix(paint, vec3(0.56), rim * 0.35 + scuff * 0.3);
	vec3 rust_c = mix(vec3(0.21, 0.15, 0.115), vec3(0.32, 0.225, 0.165), clamp(0.5 + rmott * 1.4 + rgrain * 0.3, 0.0, 1.0));
	rust_c = mix(rust_c, vec3(0.15, 0.115, 0.095), clamp(-rpit, 0.0, 1.0) * 0.6);
	vec3 stain_c = vec3(0.38, 0.30, 0.24);
	vec3 c = mix(paint, stain_c, stain * 0.45);
	c = mix(c, rust_c, rust);
	c *= 1.0 - grime * 0.12;
	alb = c;
	met = mix(0.1, 0.2, rust);
	rgh = clamp(mix(0.64 + mott * 0.03 + grain * 0.02 + stain * 0.05 + grime * 0.04 + scuff * 0.08, 0.86 + rgrain * 0.04 + rmott * 0.04, rust), 0.0, 1.0);
	ao = clamp(1.0 - rust * 0.05 + rpit * rust * 0.2 + pits * pd * 0.2 - rim * 0.03, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_rustpaint(uv, a, m, r, o, h); return h; }
