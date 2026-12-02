// carpaint: a race car's clear-coated metal-flake paint. Mostly smooth: a very faint orange peel,
// a few fine swirl scratches in the clear coat, light road dust settling in random patches (lighter,
// rougher, less metallic) and rare small stone chips down to grey primer. The tile covers about 1.0 m
// (about 1 mm per pixel at 1024). Height output is in millimetres (+0.5 offset).

// Fine circular-arc scratches (buffer swirls) on an n x n periodic cell grid. Returns 0..1.
float ares_swirls(vec2 uv, float n, float prob, float width_px, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float px = n / 1024.0;
	float m = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 cw = mod(c, vec2(n));
			vec2 r0 = ares_h2(cw + vec2(salt * 977.0, salt * 613.0));
			vec2 r1 = ares_h2(cw + vec2(salt * 977.0 + 53.0, salt * 613.0 + 17.0));
			vec2 r2 = ares_h2(cw + vec2(salt * 977.0 + 7.0, salt * 613.0 + 91.0));
			if (r2.y > prob) { continue; }
			vec2 ctr = c + r0;
			float rad = mix(0.25, 0.8, r1.x);
			vec2 d = p - ctr;
			float ang = atan(d.y, d.x);
			float a0 = r1.y * 6.2831853;
			float span = mix(0.5, 1.6, r2.x);
			// Position along the arc 0..1 (angle measured from a0, wrapped).
			float t = mod(ang - a0, 6.2831853) / span;
			if (t > 1.0) { continue; }
			float taper = sqrt(max(sin(3.14159265 * t), 0.0));
			float dist = abs(length(d) - rad);
			float w = width_px * px * taper;
			float s = (1.0 - smoothstep(w * 0.5, w * 0.5 + px * 0.9, dist)) * taper * mix(0.35, 1.0, fract(r2.x * 13.0));
			m = max(m, s);
		}
	}
	return m;
}

// Small irregular stone chips on an n x n periodic grid. Returns (chip 0..1, rim 0..1).
vec2 ares_stonechips(vec2 uv, float n, float prob, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float px = n / 1024.0;
	float best = 1e3;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 cw = mod(c, vec2(n));
			vec2 r = ares_h2(cw + vec2(salt * 311.0, salt * 173.0));
			vec2 r2 = ares_h2(cw + vec2(salt * 311.0 + 31.0, salt * 173.0 + 7.0));
			if (r2.x < prob) {
				vec2 ctr = c + r * 0.6 + 0.2;
				// 1.5 .. 5 mm across at 1 mm per pixel (n = 64 cells of 16 px).
				float rad = mix(0.05, 0.16, r2.y);
				vec2 d = p - ctr;
				float ang = atan(d.y, d.x);
				float wob = 1.0 + 0.25 * sin(ang * 3.0 + r.x * 6.28) + 0.15 * sin(ang * 5.0 + r.y * 6.28);
				best = min(best, length(d) / (rad * wob));
			}
		}
	}
	float e = px * 0.8 / 0.1;
	float chip = 1.0 - smoothstep(1.0 - e, 1.0 + e, best);
	float rim = clamp((1.0 - smoothstep(1.0, 1.35, best)) - chip, 0.0, 1.0);
	return vec2(chip, rim);
}

void ares_carpaint(vec2 uv, out float alb, out float met, out float rgh, out float ao, out float h) {
	// Orange peel: soft bumps a few millimetres across, very shallow.
	float peel = ares_fbm(uv, vec2(160.0), 2, 0.5, 81.0);
	// Metal flake: per-pixel sparkle in the base coat (tiny albedo and roughness jitter).
	float flake = ares_gn(uv * 512.0, vec2(512.0), 82.0);
	// Swirl scratches in the clear coat: a light and a fainter set.
	float sw = max(ares_swirls(uv, 12.0, 0.55, 1.0, 83.0), 0.6 * ares_swirls(uv, 20.0, 0.4, 0.8, 84.0));
	// Road dust: random patches with soft edges, fine speckle inside.
	float df = ares_fbm(uv, vec2(3.0), 4, 0.55, 85.0) + 0.35 * ares_fbm(uv, vec2(24.0), 3, 0.5, 86.0);
	float speck = ares_gn(uv * 256.0, vec2(256.0), 87.0);
	float dust = smoothstep(0.02, 0.24, df) * clamp(0.75 + speck * 0.6, 0.0, 1.0);
	// Rare stone chips down to grey primer.
	vec2 sc = ares_stonechips(uv, 64.0, 0.05, 88.0);
	float chip = sc.x;
	float rim = sc.y;
	float mott = ares_fbm(uv, vec2(2.0), 3, 0.5, 89.0);

	float paint_a = 0.575 + mott * 0.012 + flake * 0.012 + sw * 0.035 + dust * 0.06;
	float primer_a = 0.66 + speck * 0.02;
	alb = mix(paint_a, primer_a, chip);
	met = mix(clamp(0.36 - dust * 0.12 + flake * 0.03 - sw * 0.05, 0.0, 1.0), 0.0, chip);
	rgh = mix(clamp(0.265 + flake * 0.02 + peel * 0.02 + sw * 0.15 + dust * 0.32, 0.0, 1.0), 0.72, chip);
	h = 0.5 + peel * 0.03 - sw * 0.002 + dust * 0.0015 - chip * 0.12 + rim * 0.004;
	ao = clamp(1.0 - chip * 0.08, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { float a; float m; float r; float o; float h; ares_carpaint(uv, a, m, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { float a; float m; float r; float o; float h; ares_carpaint(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { float a; float m; float r; float o; float h; ares_carpaint(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float m; float r; float o; float h; ares_carpaint(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float m; float r; float o; float h; ares_carpaint(uv, a, m, r, o, h); return h; }
