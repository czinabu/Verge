// glacial_ice: frozen-waterfall and glacier ice for world surfaces (assets/textures/GlacialIce, the "ice" kind).
// The tile covers 3 m. Mostly a matte white-blue rime of frost and old snow, worn through in long vertical
// runs (down the face is towards smaller V) to glassy blue ice beneath, deeper and bluer where it is thick:
// fluted along U like water that froze as it ran, with trapped bubbles, fine hoar crystals on the rime and
// a few pale fracture lines. Height output is in millimetres (+0.5 offset).
const float GI_TILE = 3.0;

void ares_ice(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	// Flutes: the ice ran down in ropes, a few to a metre, wandering a little.
	float wander = ares_fbm(uv, vec2(2.0, 1.0), 3, 0.5, 301.0);
	float fl = sin((uv.x + wander * 0.08) * 6.2831853 * 11.0);
	float fl2 = sin((uv.x + wander * 0.05 + 0.13) * 6.2831853 * 27.0);
	float flute = fl * 0.65 + fl2 * 0.35;
	// Long runs where the rime is worn through to clear ice: stretched along V.
	float run = ares_fbm(uv, vec2(9.0, 2.0), 4, 0.55, 302.0) + flute * 0.06;
	float clear = smoothstep(0.02, 0.12, run);
	// Thick ice is bluer: a slow field across the tile.
	float thick = smoothstep(-0.25, 0.3, ares_fbm(uv, vec2(3.0, 2.0), 3, 0.5, 303.0));
	// Rime: frost and old snow, grainy, a little lumpy.
	float grain = ares_gn(uv * 420.0, vec2(420.0), 304.0);
	float lump = ares_fbm(uv, vec2(24.0, 18.0), 4, 0.55, 305.0);
	// Bubbles caught in the clear ice: small pale specks.
	float bub = smoothstep(0.42, 0.5, ares_gn(uv * 160.0, vec2(160.0), 306.0)) * 0.7
		+ smoothstep(0.44, 0.5, ares_gn(uv * 70.0, vec2(70.0), 307.0)) * 0.5;
	// Fracture lines: a few pale cracks across the clear ice.
	vec2 cr = ares_scratches(uv, 8.0, 1, 1.4, 0.3, 1.0, 308.0);

	h = 0.5 + flute * 1.6 + lump * 0.6 * (1.0 - clear) + grain * 0.05 * (1.0 - clear) - clear * 0.4 - cr.x * 0.1;
	vec3 rime = vec3(0.80, 0.86, 0.91) * (1.0 + lump * 0.12 + grain * 0.04 + flute * 0.03);
	vec3 ice = mix(vec3(0.50, 0.68, 0.80), vec3(0.24, 0.45, 0.64), thick) * (1.0 + flute * 0.06);
	ice = mix(ice, vec3(0.78, 0.86, 0.92), clamp(bub * 0.6 + cr.x * 0.7, 0.0, 1.0));
	alb = clamp(mix(rime, ice, clear), 0.0, 1.0);
	met = 0.0;
	rgh = clamp(mix(0.82 + grain * 0.04 + lump * 0.05, 0.14 + bub * 0.12 + cr.x * 0.3, clear), 0.0, 1.0);
	ao = clamp(1.0 - (1.0 - fl) * 0.05, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_ice(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_ice(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_ice(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_ice(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_ice(uv, a, m, r, o, h); return h; }
