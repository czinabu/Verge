// webbing: woven nylon strap (MOLLE webbing). Fine ribs run along U (constant along U, repeating along V).
// 256 ribs across the tile (~2 mm pitch at 0.5 m). Height output is in millimetres.
void ares_webbing(vec2 uv, out float alb, out float rgh, out float ao, out float h) {
	float R = 256.0;
	float pv = uv.y * R;
	float rid = floor(pv);
	float fv = pv - rid;
	float prof = sqrt(max(1.0 - pow(abs(fv * 2.0 - 1.0), 2.2), 0.0));
	float W = 256.0;
	float pu = uv.x * W + 0.5 * mod(rid, 2.0);
	float crossing = 0.5 + 0.5 * cos(6.2831853 * pu);
	float hn = prof * (0.82 + 0.18 * crossing);
	float fib = ares_gn(vec2(uv.x * 32.0, uv.y * 512.0), vec2(32.0, 512.0), 31.0);
	float rv = ares_h1(vec2(mod(rid, R), 5.0)) - 0.5;
	float mott = ares_fbm(uv, vec2(4.0), 4, 0.5, 32.0);
	h = 0.2 + hn * 0.40 + fib * 0.03;
	alb = 0.50 + 0.06 * (hn - 0.6) + fib * 0.04 + rv * 0.025 + mott * 0.05;
	rgh = clamp(0.85 + fib * 0.04 - 0.02 * (hn - 0.5) + mott * 0.02, 0.0, 1.0);
	ao = mix(0.6, 1.0, smoothstep(0.0, 0.75, hn));
}
vec3 ares_out_albedo(vec2 uv) { float a; float r; float o; float h; ares_webbing(uv, a, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { return 0.0; }
float ares_out_roughness(vec2 uv) { float a; float r; float o; float h; ares_webbing(uv, a, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float r; float o; float h; ares_webbing(uv, a, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float r; float o; float h; ares_webbing(uv, a, r, o, h); return h; }
