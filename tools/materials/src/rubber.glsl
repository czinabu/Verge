// rubber: matte rubber with fine grain and faint scuffs. Height output is in millimetres.
void ares_rubber(vec2 uv, out float alb, out float rgh, out float ao, out float h) {
	float g1 = ares_fbm(uv, vec2(192.0), 2, 0.5, 41.0);
	float g2 = ares_gn(uv * 512.0, vec2(512.0), 42.0);
	float mott = ares_fbm(uv, vec2(4.0), 4, 0.5, 43.0);
	vec2 sc = ares_scratches(uv, 10.0, 2, 2.5, 0.3, 1.2, 44.0);
	float cluster = smoothstep(-0.05, 0.2, ares_fbm(uv, vec2(5.0), 3, 0.5, 45.0));
	float scuff = sc.x * cluster;
	h = 0.5 + g1 * 0.06 + g2 * 0.025 - scuff * 0.02;
	alb = 0.47 + mott * 0.05 + g1 * 0.02 + scuff * 0.045;
	rgh = clamp(0.9 + g1 * 0.03 + mott * 0.02 - scuff * 0.08, 0.0, 1.0);
	ao = clamp(0.97 + g1 * 0.06, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { float a; float r; float o; float h; ares_rubber(uv, a, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { return 0.0; }
float ares_out_roughness(vec2 uv) { float a; float r; float o; float h; ares_rubber(uv, a, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float r; float o; float h; ares_rubber(uv, a, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float r; float o; float h; ares_rubber(uv, a, r, o, h); return h; }
