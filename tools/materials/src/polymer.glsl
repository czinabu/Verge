// polymer: injection-moulded gun polymer with a fine stipple (like a pistol grip), faint mould
// mottling and a few light scuffs. The tile covers about 0.15 m. Height output is in millimetres.
void ares_polymer(vec2 uv, out float alb, out float rgh, out float ao, out float h) {
	// Stipple: dense round bumps on two offset grids (about 0.8 mm and 1.1 mm apart) plus fine grain.
	float b1 = -ares_dents(uv, 180.0, 0.85, 71.0);
	float b2 = -ares_dents(uv + vec2(0.37 / 128.0, 0.61 / 128.0), 128.0, 0.55, 72.0);
	float bump = clamp(max(b1, b2 * 0.8), 0.0, 1.0);
	float grain = ares_gn(uv * 384.0, vec2(384.0), 73.0);
	// Mould mottling: slow swirls in the resin.
	vec2 w = vec2(ares_fbm(uv, vec2(3.0), 3, 0.5, 74.0), ares_fbm(uv, vec2(3.0), 3, 0.5, 75.0));
	float mott = ares_fbm(uv + w * 0.08, vec2(4.0), 4, 0.5, 76.0);
	// Scuffs: light, a little smoother, in a few clusters; they flatten the stipple tops.
	vec2 sc = ares_scratches(uv, 8.0, 2, 2.0, 0.2, 0.8, 77.0);
	float cluster = smoothstep(0.0, 0.22, ares_fbm(uv, vec2(4.0), 3, 0.5, 78.0));
	float scuff = sc.x * cluster;
	float tops = scuff * bump;
	h = 0.5 + bump * 0.07 + grain * 0.006 - tops * 0.02;
	alb = 0.49 + mott * 0.035 + bump * 0.012 + grain * 0.008 + scuff * 0.03 + tops * 0.03;
	rgh = clamp(0.77 + grain * 0.03 + mott * 0.02 - bump * 0.04 - scuff * 0.06 - tops * 0.08, 0.0, 1.0);
	ao = clamp(0.93 + bump * 0.07 + grain * 0.02, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { float a; float r; float o; float h; ares_polymer(uv, a, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { return 0.0; }
float ares_out_roughness(vec2 uv) { float a; float r; float o; float h; ares_polymer(uv, a, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float r; float o; float h; ares_polymer(uv, a, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float r; float o; float h; ares_polymer(uv, a, r, o, h); return h; }
