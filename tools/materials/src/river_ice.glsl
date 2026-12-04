// river_ice: thick, safe ice on a frozen river or lake shore for world surfaces (assets/textures/RiverIce,
// read by ice_sheet.gdshader). The tile covers 4 m; U runs across the river, V along its flow. Milky
// blue-grey ice, cloudy where it froze in layers, under wind-packed snow lying in long streaks along V
// (the wind blows down the valley), with trails of small bubbles that froze as the water ran (stretched
// along V), a network of white hairline cracks a hand or two across, and a few long pale fractures.
// Height output is in millimetres (+0.5 offset).
const float RI_TILE = 4.0;

// Periodic cell edges: 0 on a cell's edge, rising inside (in cell units). n cells across the tile.
float ri_cells(vec2 uv, float n, float salt) {
	vec2 p = uv * n;
	vec2 i = floor(p);
	float f1 = 9.0;
	float f2 = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 o = ares_h2(mod(c, vec2(n)) + vec2(salt * 97.0, salt * 41.0));
			float d = length(p - c - (0.15 + o * 0.7));
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return f2 - f1;
}

void ares_river(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	// Cloudy layers in the ice: slow, a little stretched along the flow.
	float cloud = ares_fbm(uv, vec2(3.0, 2.0), 4, 0.55, 401.0);
	float milk = smoothstep(-0.3, 0.35, ares_fbm(uv, vec2(6.0, 3.0), 4, 0.5, 402.0));
	float grain = ares_gn(uv * 512.0, vec2(512.0), 405.0);
	// Wind-packed snow: long streaks along V, broken into tongues.
	vec2 lift = vec2(ares_fbm(uv, vec2(5.0, 5.0), 2, 0.5, 416.0), 0.0) * 0.06;
	float wind = ares_fbm(uv + lift, vec2(8.0, 3.0), 4, 0.6, 403.0) + ares_fbm(uv, vec2(24.0, 8.0), 3, 0.5, 404.0) * 0.3;
	float snow = smoothstep(0.1, 0.16, wind + grain * 0.04 + ares_fbm(uv, vec2(48.0, 12.0), 2, 0.5, 415.0) * 0.08);
	float dust = smoothstep(-0.05, 0.1, wind) * (1.0 - snow);
	// Bubble trails: small specks strung out along the flow.
	float trail = smoothstep(0.1, 0.4, ares_fbm(uv, vec2(14.0, 3.0), 3, 0.5, 406.0));
	float bub = smoothstep(0.38, 0.48, ares_gn(uv * vec2(220.0, 60.0), vec2(220.0, 60.0), 407.0)) * trail;
	// Hairline cracks: the white edges of plates a hand or two across, and a few long fractures.
	// Jagged, not ruled: the lines are drawn through a little warped space.
	vec2 jag = vec2(ares_fbm(uv, vec2(64.0, 64.0), 2, 0.5, 411.0), ares_fbm(uv, vec2(64.0, 64.0), 2, 0.5, 412.0)) * 0.006;
	vec2 bend = vec2(ares_fbm(uv, vec2(6.0, 6.0), 2, 0.5, 413.0), ares_fbm(uv, vec2(6.0, 6.0), 2, 0.5, 414.0)) * 0.05;
	float plates = ri_cells(uv + jag + bend, 12.0, 408.0);
	float px = 12.0 / 1024.0;
	float hair = 1.0 - smoothstep(px * 0.7, px * 1.9, plates);
	hair *= smoothstep(0.05, 0.25, ares_fbm(uv, vec2(5.0, 5.0), 3, 0.5, 409.0));
	vec2 fr = ares_scratches(uv + jag * 1.5, 4.0, 1, 1.6, 0.5, 1.4, 410.0);
	float crack = clamp(hair * 0.6 + fr.x, 0.0, 1.0);

	vec3 ice = mix(vec3(0.46, 0.58, 0.67), vec3(0.66, 0.74, 0.80), milk) * (1.0 + cloud * 0.18);
	ice = mix(ice, vec3(0.80, 0.86, 0.90), bub * 0.55);
	ice = mix(ice, vec3(0.86, 0.91, 0.94), crack * 0.8);
	vec3 drift = vec3(0.88, 0.91, 0.94) * (1.0 + grain * 0.05);
	ice = mix(ice, drift, dust * 0.15);
	alb = clamp(mix(ice, drift, snow), 0.0, 1.0);
	met = 0.0;
	float ice_r = 0.2 + milk * 0.12 + bub * 0.08 + crack * 0.25 + dust * 0.2;
	rgh = clamp(mix(ice_r, 0.86 + grain * 0.05, snow), 0.0, 1.0);
	h = 0.5 + snow * (1.2 + grain * 0.15) + dust * 0.25 - crack * 0.35 * (1.0 - snow) + cloud * 0.15;
	ao = clamp(1.0 - crack * 0.12 * (1.0 - snow), 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_river(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_river(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_river(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_river(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_river(uv, a, m, r, o, h); return h; }
