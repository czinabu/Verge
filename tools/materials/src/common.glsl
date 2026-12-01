// ---- Ares common helpers (all noise is periodic over UV 0..1, so every output tiles) ----
uint ares_pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}
float ares_h1(vec2 p) {
	ivec2 q = ivec2(floor(p)) + ivec2(65536);
	return float(ares_pcg(uint(q.x) + ares_pcg(uint(q.y)))) / 4294967295.0;
}
vec2 ares_h2(vec2 p) {
	ivec2 q = ivec2(floor(p)) + ivec2(65536);
	uint a = ares_pcg(uint(q.x) + ares_pcg(uint(q.y)));
	uint b = ares_pcg(a ^ 0x9E3779B9u);
	return vec2(float(a), float(b)) / 4294967295.0;
}
// Periodic gradient noise. p in cell units, per = period in cells (integers). Output roughly -0.7..0.7.
float ares_gn(vec2 p, vec2 per, float salt) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 s = vec2(salt * 4099.0, salt * 1031.0);
	vec2 g00 = ares_h2(mod(i, per) + s) * 2.0 - 1.0;
	vec2 g10 = ares_h2(mod(i + vec2(1.0, 0.0), per) + s) * 2.0 - 1.0;
	vec2 g01 = ares_h2(mod(i + vec2(0.0, 1.0), per) + s) * 2.0 - 1.0;
	vec2 g11 = ares_h2(mod(i + vec2(1.0, 1.0), per) + s) * 2.0 - 1.0;
	float n00 = dot(g00, f);
	float n10 = dot(g10, f - vec2(1.0, 0.0));
	float n01 = dot(g01, f - vec2(0.0, 1.0));
	float n11 = dot(g11, f - vec2(1.0, 1.0));
	return mix(mix(n00, n10, u.x), mix(n01, n11, u.x), u.y);
}
// Periodic fBm over uv 0..1. freq must be integers. Signed, roughly -0.5..0.5.
float ares_fbm(vec2 uv, vec2 freq, int oct, float gain, float salt) {
	float s = 0.0;
	float a = 1.0;
	float n = 0.0;
	vec2 f = freq;
	for (int k = 0; k < oct; k++) {
		s += a * ares_gn(uv * f, f, salt + float(k) * 3.0);
		n += a;
		a *= gain;
		f *= 2.0;
	}
	return s / n;
}
float ares_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}
// Thin random line marks on an n x n periodic cell grid (n integer). Returns (mask, deep mask).
// tex_px = output resolution, used to keep line width in pixels and anti-alias.
vec2 ares_scratches(vec2 uv, float n, int per_cell, float width_px, float min_len, float max_len, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float px = n / 1024.0;
	float m = 0.0;
	float deep = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 cw = mod(c, vec2(n));
			for (int k = 0; k < per_cell; k++) {
				vec2 sk = vec2(salt * 977.0 + float(k) * 131.0, salt * 613.0 + float(k) * 29.0);
				vec2 r0 = ares_h2(cw + sk);
				vec2 r1 = ares_h2(cw + sk + vec2(53.0, 17.0));
				vec2 r2 = ares_h2(cw + sk + vec2(7.0, 91.0));
				vec2 ctr = c + r0;
				float ang = r1.x * 6.2831853;
				float len = mix(min_len, max_len, r1.y);
				vec2 d = vec2(cos(ang), sin(ang)) * len * 0.5;
				vec2 a = ctr - d;
				vec2 ab = 2.0 * d;
				float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
				float dist = length(p - a - ab * t);
				float taper = sqrt(max(sin(3.14159265 * t), 0.0));
				float w = width_px * px * mix(0.6, 1.2, r2.x) * taper;
				float s = (1.0 - smoothstep(w * 0.5, w * 0.5 + px * 0.9, dist)) * mix(0.25, 1.0, r2.y) * taper;
				m = max(m, s);
				deep = max(deep, s * step(0.88, r2.y));
			}
		}
	}
	return vec2(m, deep);
}
// Sparse round dents on an n x n periodic grid. Returns 0 (flat) .. about -1 (deepest).
float ares_dents(vec2 uv, float n, float prob, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float h = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 cw = mod(c, vec2(n));
			vec2 r = ares_h2(cw + vec2(salt * 311.0, salt * 173.0));
			vec2 r2 = ares_h2(cw + vec2(salt * 311.0 + 31.0, salt * 173.0 + 7.0));
			if (r2.x < prob) {
				vec2 ctr = c + r;
				float rad = mix(0.12, 0.35, r2.y);
				float d = length(p - ctr) / rad;
				float k = max(0.0, 1.0 - d * d);
				h = min(h, -k * k * mix(0.4, 1.0, fract(r2.x * 17.0)));
			}
		}
	}
	return h;
}
