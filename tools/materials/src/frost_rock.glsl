// frost_rock: Frostline's cliff rock (assets/textures/FrostRock, the glacier's rock layer).
// The tile covers 6 m. Dark, cold slate broken into facets and crags (ridged noise at two scales),
// with a few long fractures and a faint grain. White rime fills the creases, the hollows and the
// fractures, patchily, so the rock reads cold close up. Isotropic (the game samples it biplanar on walls and ledges alike). Height
// output is in millimetres (+0.5 offset).
const float FR_TILE = 6.0;

// Ridged fBm: sharp crests and creases, like broken rock.
float fr_ridged(vec2 uv, vec2 freq, int oct, float salt) {
	float s = 0.0;
	float a = 1.0;
	float n = 0.0;
	vec2 f = freq;
	for (int k = 0; k < oct; k++) {
		s += a * pow(clamp(1.0 - abs(ares_gn(uv * f, f, salt + float(k) * 5.0)) * 3.2, 0.0, 1.0), 2.0);
		n += a;
		a *= 0.5;
		f *= 2.0;
	}
	return s / n;
}

void ares_frost_rock(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	vec2 warp = vec2(ares_fbm(uv, vec2(3.0), 3, 0.5, 401.0), ares_fbm(uv, vec2(3.0), 3, 0.5, 402.0)) * 0.06;
	// Broken rock: big facets, then smaller crags on them.
	float facet = fr_ridged(uv + warp, vec2(3.0), 3, 403.0);
	float crag = fr_ridged(uv + warp * 2.0, vec2(11.0), 4, 404.0);
	float lump = ares_fbm(uv, vec2(7.0), 5, 0.55, 405.0);
	float grain = ares_gn(uv * 300.0, vec2(300.0), 406.0);
	float speck = ares_gn(uv * 90.0, vec2(90.0), 410.0);
	// A few long fractures.
	vec2 cr = ares_scratches(uv + warp, 4.0, 1, 1.6, 0.5, 1.4, 407.0);
	h = 0.5 + (facet - 0.4) * 1.6 + (crag - 0.4) * 0.6 + lump * 0.5 + grain * 0.04 - cr.x * 0.5;
	// Rime: in the creases and hollows, patchy.
	float hollow = smoothstep(0.26, 0.1, facet * 0.5 + crag * 0.5);
	float rime = clamp(hollow * 0.7 + cr.x * 0.6, 0.0, 1.0);
	rime *= smoothstep(-0.15, 0.25, ares_fbm(uv, vec2(5.0), 3, 0.5, 408.0) + 0.1);
	float tone = smoothstep(-0.3, 0.3, ares_fbm(uv, vec2(2.0), 3, 0.5, 409.0));
	vec3 slate = mix(vec3(0.19, 0.20, 0.22), vec3(0.33, 0.34, 0.36), tone);
	slate *= 0.62 + facet * 0.4 + crag * 0.3 + lump * 0.3 + grain * 0.06 + speck * 0.1;
	vec3 frost = vec3(0.82, 0.87, 0.92) * (1.0 + grain * 0.05);
	alb = clamp(mix(slate, frost, rime), 0.0, 1.0);
	met = 0.0;
	rgh = clamp(mix(0.88 + grain * 0.03, 0.7, rime), 0.0, 1.0);
	ao = clamp(0.65 + facet * 0.35 - cr.x * 0.3, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_frost_rock(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_frost_rock(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_frost_rock(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_frost_rock(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_frost_rock(uv, a, m, r, o, h); return h; }
