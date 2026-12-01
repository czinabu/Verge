// fabric_weave: 500D Cordura-style 2x2 basket weave. 256 yarns across the tile (~2 mm yarns at 0.5 m).
// Height output is in millimetres.
void ares_fabric(vec2 uv, out float alb, out float rgh, out float ao, out float h) {
	float N = 256.0;
	vec2 p = uv * N;
	vec2 c = floor(p);
	vec2 f = p - c;
	float b = mod(floor(c.x * 0.5) + floor(c.y * 0.5), 2.0); // 0: warp (vertical) on top, 1: weft on top
	float across = mix(f.x, f.y, b);
	float along = mix((mod(c.y, 2.0) + f.y) * 0.5, (mod(c.x, 2.0) + f.x) * 0.5, b);
	float yarn_id = mix(c.x, c.y, b);
	float prof = sqrt(max(1.0 - pow(abs(across * 2.0 - 1.0), 2.4), 0.0));
	float arch = 0.5 + 0.5 * sin(3.14159265 * along);
	float hn = prof * arch;
	float fib_v = ares_gn(vec2(uv.x * 512.0, uv.y * 32.0), vec2(512.0, 32.0), 21.0);
	float fib_h = ares_gn(vec2(uv.x * 32.0, uv.y * 512.0), vec2(32.0, 512.0), 22.0);
	float fib = mix(fib_v, fib_h, b);
	float yv = ares_h1(vec2(mod(yarn_id, N), b * 7.0 + 3.0)) - 0.5;
	float mott = ares_fbm(uv, vec2(4.0), 4, 0.5, 23.0);
	h = 0.2 + hn * 0.45 + fib * 0.03;
	alb = 0.505 + 0.06 * (hn - 0.6) + fib * 0.04 + yv * 0.025 + mott * 0.05;
	rgh = clamp(0.9 + fib * 0.04 - 0.02 * (hn - 0.5) + mott * 0.02, 0.0, 1.0);
	ao = mix(0.55, 1.0, smoothstep(0.0, 0.75, hn));
}
vec3 ares_out_albedo(vec2 uv) { float a; float r; float o; float h; ares_fabric(uv, a, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { return 0.0; }
float ares_out_roughness(vec2 uv) { float a; float r; float o; float h; ares_fabric(uv, a, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float r; float o; float h; ares_fabric(uv, a, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float r; float o; float h; ares_fabric(uv, a, r, o, h); return h; }
