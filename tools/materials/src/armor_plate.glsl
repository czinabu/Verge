// armor_plate: painted composite/steel plate. Height output is in millimetres (+0.5 offset).
// Chips: the chip field above ARES_CHIP_T is bare metal. Frequencies are 1.5x the first version's
// (chips about two-thirds the size) and the threshold is higher (fewer chips): lightly worn at body scale.
const float ARES_CHIP_T = 0.20;
float ares_plate_chipfield(vec2 uv) {
	vec2 w = vec2(ares_fbm(uv, vec2(9.0), 3, 0.5, 11.0), ares_fbm(uv, vec2(9.0), 3, 0.5, 12.0));
	vec2 q = uv + w * 0.02;
	float lo = ares_fbm(q, vec2(6.0), 3, 0.5, 13.0);
	float hi = ares_fbm(q, vec2(42.0), 4, 0.55, 14.0);
	return lo * 0.6 + hi;
}
void ares_plate(vec2 uv, out float alb, out float met, out float rgh, out float ao, out float h) {
	float mott = ares_fbm(uv, vec2(3.0), 4, 0.5, 1.0);
	float fine = ares_fbm(uv, vec2(96.0), 2, 0.5, 2.0);
	float dent = ares_dents(uv, 10.0, 0.20, 3.0) + 0.6 * ares_dents(uv, 26.0, 0.12, 4.0);
	vec2 sc = ares_scratches(uv, 14.0, 1, 1.0, 0.2, 1.0, 5.0);
	float cf = ares_plate_chipfield(uv);
	float chip = smoothstep(ARES_CHIP_T, ARES_CHIP_T + 0.012, cf);
	float rim = clamp(smoothstep(ARES_CHIP_T - 0.03, ARES_CHIP_T, cf) - chip, 0.0, 1.0);
	float metal = max(chip, sc.y * 0.85);
	float paint_a = 0.52 + mott * 0.10 + fine * 0.01 + sc.x * 0.05;
	paint_a = mix(paint_a, 0.575, rim * 0.6);
	float metal_a = 0.64 + fine * 0.03 + mott * 0.03;
	alb = mix(paint_a, metal_a, metal);
	met = mix(0.1, 0.9, metal);
	rgh = mix(0.55 + mott * 0.08 + sc.x * 0.08, 0.32 + fine * 0.06, metal);
	h = 0.5 + fine * 0.006 + dent * 0.45 - sc.x * 0.02 - chip * 0.10 + rim * 0.01;
	ao = clamp(1.0 + dent * 0.10 - sc.x * 0.06 - chip * 0.08, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { float a; float m; float r; float o; float h; ares_plate(uv, a, m, r, o, h); return vec3(a); }
float ares_out_metallic(vec2 uv) { float a; float m; float r; float o; float h; ares_plate(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { float a; float m; float r; float o; float h; ares_plate(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { float a; float m; float r; float o; float h; ares_plate(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { float a; float m; float r; float o; float h; ares_plate(uv, a, m, r, o, h); return h; }
