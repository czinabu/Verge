// steel_worn: worn painted steel for world surfaces (assets/textures/SteelWorn, the "metal" kind).
// The tile covers 2.5 m. Near-neutral grey paint (worlds tint it heavily), faintly mottled, with soft
// edge-less wear patches where the paint has gone and darker bare steel shows, small scratches through
// it, a faint rust bloom kept close to a neutral brown-grey, and a few shallow dents.
// Height output is in millimetres (+0.5 offset).
const float SW_TILE = 2.5;

void ares_steel(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	// Paint: faint mottling over metres and a fine orange-peel grain.
	float mott = ares_fbm(uv, vec2(3.0), 4, 0.55, 201.0);
	float mott2 = ares_fbm(uv, vec2(14.0), 3, 0.5, 202.0);
	float peel = ares_gn(uv * 380.0, vec2(380.0), 203.0);
	// Wear patches: soft blobs (no edge wear: the surface has no edges), ragged at their rims.
	vec2 ww = vec2(ares_fbm(uv, vec2(6.0), 2, 0.5, 204.0), ares_fbm(uv, vec2(6.0), 2, 0.5, 205.0));
	float wf = ares_fbm(uv + ww * 0.04, vec2(4.0), 3, 0.55, 206.0) * 0.6 + ares_fbm(uv + ww * 0.02, vec2(12.0), 3, 0.55, 216.0) * 0.6
		+ ares_fbm(uv, vec2(48.0), 3, 0.6, 207.0) * 0.25;
	float wear = smoothstep(0.2, 0.235, wf);
	float thin = smoothstep(0.08, 0.2, wf) * (1.0 - wear);   // thinned, scuffed paint around the patches
	// Scratches: small, a few cm long, a few through to bare steel.
	vec2 sc = ares_scratches(uv, 30.0, 1, 1.1, 0.3, 1.1, 208.0);
	vec2 sc2 = ares_scratches(uv, 64.0, 1, 0.8, 0.2, 0.8, 209.0) * step(0.1, ares_fbm(uv, vec2(5.0), 2, 0.5, 217.0));
	float scr = max(sc.x, sc2.x * 0.7);
	float scr_bare = sc.y;
	float bare = clamp(max(wear, scr_bare), 0.0, 1.0);
	// Rust bloom: faint, in and around the bare patches and in a few blotches of its own.
	float rf = ares_fbm(uv, vec2(24.0), 4, 0.55, 210.0);
	float bloom = clamp(smoothstep(0.05, 0.3, rf + wear * 0.25 + thin * 0.1) * smoothstep(0.0, 0.25, ares_fbm(uv, vec2(4.0), 2, 0.5, 211.0) + 0.1), 0.0, 1.0);
	// Dents: shallow, wide.
	float dent = ares_dents(uv, 7.0, 0.35, 212.0) + ares_dents(uv, 19.0, 0.2, 213.0) * 0.5;
	// Steel: darker, faint mill scale and brushing.
	float mill = ares_fbm(uv, vec2(20.0, 6.0), 3, 0.5, 214.0);
	float brush = ares_gn(uv * vec2(600.0, 30.0), vec2(600.0, 30.0), 215.0);

	h = 0.5 + peel * 0.006 + mott2 * 0.02 + dent * 3.5 - wear * 0.12 - thin * 0.03 - scr * 0.05 + brush * 0.004;
	vec3 paint = vec3(0.455) * (1.0 + mott * 0.4 + mott2 * 0.2 + peel * 0.012);
	paint *= 1.0 + thin * 0.05;
	paint = mix(paint, paint * 1.18, max(sc.x, sc2.x * 0.7) * (1.0 - scr_bare) * 0.8);
	vec3 steel = vec3(0.33, 0.328, 0.322) * (1.0 + mill * 0.12 + brush * 0.03);
	vec3 c = mix(paint, steel, bare);
	vec3 rust = c * vec3(1.04, 0.93, 0.84) * 0.88;   // brown-grey, mostly neutral
	c = mix(c, rust, bloom * mix(0.45, 0.55, bare));
	alb = clamp(c, 0.0, 1.0);
	met = mix(0.0, 0.8, bare);
	rgh = clamp(mix(0.74 + mott2 * 0.04 + peel * 0.02 + thin * 0.03, 0.50 + mill * 0.06 + brush * 0.02, bare) + bloom * 0.08, 0.0, 1.0);
	ao = clamp(1.0 + dent * 0.08 - scr * 0.05, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_steel(uv, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_steel(uv, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_steel(uv, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_steel(uv, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_steel(uv, a, m, r, o, h); return h; }
