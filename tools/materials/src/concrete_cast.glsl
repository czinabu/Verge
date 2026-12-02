// concrete_cast: weathered cast-in-place concrete for world surfaces (assets/textures/ConcreteCast).
// The tile covers 4.5 m. Formwork panels on a 1.5 m grid (3 x 3 per tile) leave faint joint lines,
// a slight tone change from panel to panel and a few tie holes near the panel corners. Fine pores
// (bugholes) and exposed aggregate everywhere, a few hairline cracks, a rare trowelled patch repair, a
// little spalling along the joints, and darker water stains running down from the horizontal joints.
// On walls surface.gdshader maps world +Y to +V, so "down" the wall is towards smaller V (up the
// image): the stains run that way. Height output is in millimetres (+0.5 offset).
const float CC_TILE = 4.5;   // metres per tile
const float CC_GRID = 3.0;   // formwork panels per tile (1.5 m)
// The joints sit half a panel in from the tile's edges, so the edges are plain concrete.
const vec2 CC_SHIFT = vec2(0.5 / 3.0);
// Distance in metres from p (uv) to the nearest formwork joint along one axis.
float cc_joint_d(float u) { return abs(fract(u * CC_GRID + 0.5) - 0.5) / CC_GRID * CC_TILE; }

// Field whose zero lines are the hairline cracks (warped so they wander).
float cc_crack_field(vec2 uv, vec2 cw) { return ares_fbm(uv + cw * 0.025, vec2(5.0), 5, 0.6, 63.0); }

void ares_concrete(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	float px = CC_TILE / 2048.0; // metres per pixel at 2048
	// --- Formwork joints and panels ---
	float jx = cc_joint_d(uv.x);
	float jy = cc_joint_d(uv.y);
	float jd = min(jx, jy);
	float joint = 1.0 - smoothstep(px * 0.6, px * 1.8, jd);
	vec2 cell = mod(floor(uv * CC_GRID), vec2(CC_GRID));
	float ptone = ares_h1(cell + vec2(17.0, 3.0)) - 0.5; // per panel tone
	// Plywood face: very faint board grain along U inside each panel.
	float ply = ares_fbm(uv, vec2(6.0, 180.0), 2, 0.5, 11.0);
	// --- Tie holes: up to four around each grid intersection, 0.15 m in from the corner ---
	float tie = 0.0;
	float tie_ring = 0.0;
	{
		vec2 g = uv * CC_GRID;
		vec2 ic = floor(g + 0.5);              // nearest intersection
		vec2 d = (g - ic) / CC_GRID * CC_TILE;  // metres from it
		vec2 q = sign(d + 1e-6);
		vec2 hc = q * 0.15;
		float r = length(d - hc);
		vec2 icw = mod(ic, vec2(CC_GRID));
		float keep = step(0.55, ares_h1(icw * 7.0 + q * 2.0 + vec2(41.0, 5.0)));
		tie = keep * (1.0 - smoothstep(0.011, 0.011 + px, r));
		tie_ring = keep * (1.0 - smoothstep(0.016, 0.022, r)) * (1.0 - tie);
	}
	// --- Pores (bugholes) and aggregate ---
	float pore1 = ares_dents(uv, 300.0, 0.22, 21.0);   // 2-5 mm bugholes
	float pore2 = ares_dents(uv, 700.0, 0.18, 22.0);   // pinholes
	float pore = clamp(-(pore1 + pore2 * 0.7), 0.0, 1.0);
	float agg = ares_gn(uv * 900.0, vec2(900.0), 23.0) + ares_gn(uv * 1800.0, vec2(1800.0), 24.0) * 0.6;
	float sand = ares_gn(uv * 300.0, vec2(300.0), 26.0);
	float aggc = ares_gn(uv * 450.0, vec2(450.0), 25.0);
	// --- Mottling: cement tone drifting over metres ---
	float mott = ares_fbm(uv, vec2(3.0), 4, 0.55, 31.0);
	float mott2 = ares_fbm(uv, vec2(12.0), 3, 0.5, 32.0);
	// --- Patch repairs: a few trowelled blobs ---
	vec2 pw = vec2(ares_fbm(uv, vec2(8.0), 2, 0.5, 41.0), ares_fbm(uv, vec2(8.0), 2, 0.5, 42.0));
	float pf = ares_fbm(uv + pw * 0.03, vec2(4.0), 4, 0.55, 43.0);
	float patch_ = smoothstep(0.26, 0.275, pf);
	float patch_edge = smoothstep(0.245, 0.26, pf) - patch_;
	// --- Spalling: chips broken off along the joints ---
	float sn = ares_fbm(uv, vec2(60.0), 4, 0.55, 51.0);
	float sz = ares_fbm(uv, vec2(6.0), 2, 0.5, 52.0);
	float spall = (1.0 - smoothstep(0.012, 0.05, jd)) * smoothstep(0.16, 0.19, sn + sz * 0.5 - jd * 2.0);
	spall *= 1.0 - tie;
	// --- Hairline cracks: thin meandering zero lines of a warped field, only in a few places ---
	vec2 cw = vec2(ares_fbm(uv, vec2(10.0), 3, 0.5, 61.0), ares_fbm(uv, vec2(10.0), 3, 0.5, 62.0));
	float cf = cc_crack_field(uv, cw);
	// Distance to the zero line in pixels (value over gradient), so the crack keeps a hairline width.
	float ce = 1.0 / 2048.0;
	vec2 cg = vec2(cc_crack_field(uv + vec2(ce, 0.0), cw) - cf, cc_crack_field(uv + vec2(0.0, ce), cw) - cf);
	float cpx = abs(cf) / max(length(cg), 1e-6);
	float cmask = smoothstep(0.1, 0.2, ares_fbm(uv, vec2(2.0), 2, 0.5, 64.0));
	float crack = (1.0 - smoothstep(0.35, 1.1, cpx)) * cmask * mix(0.6, 1.0, smoothstep(-0.1, 0.1, ares_fbm(uv, vec2(16.0), 2, 0.5, 65.0)));
	// --- Water stains: vertical streaks running down (towards smaller v) from the horizontal joints ---
	float below = fract(-uv.y * CC_GRID) / CC_GRID * CC_TILE;  // metres below the joint above
	float slen = mix(0.15, 0.7, ares_fbm(uv, vec2(9.0, 1.0), 2, 0.5, 71.0) + 0.5);
	// Only some stretches of each joint drip: a sparse mask across U, then streaks within it.
	float drip = smoothstep(0.0, 0.12, ares_fbm(uv, vec2(7.0, 3.0), 3, 0.5, 73.0));
	float streak = drip * smoothstep(-0.03, 0.1, ares_fbm(uv, vec2(36.0, 2.0), 4, 0.55, 72.0));
	float stain_j = streak * exp(-below / slen) * smoothstep(0.0, 0.03, below + 0.004);
	// Broad run-off down the whole wall, faint and patchy.
	float stain_w = smoothstep(0.05, 0.16, ares_fbm(uv, vec2(16.0, 2.0), 3, 0.5, 74.0) * 0.6 + ares_fbm(uv, vec2(5.0), 3, 0.5, 75.0)) * 0.3;
	float stain = clamp(max(stain_j, stain_w), 0.0, 1.0) * (1.0 - patch_ * 0.5);

	// --- Height (mm) ---
	h = 0.5
		+ mott2 * 0.6 + agg * 0.05 + ply * 0.08
		+ joint * 0.35                       // a faint fin where the form panels met
		- pore * 1.2
		- tie * 12.0 - tie_ring * 0.4
		- spall * (3.5 + sn * 3.0)
		- crack * 0.5
		+ patch_ * (0.4 + mott2 * 0.3) + patch_edge * 0.3;
	// --- Colour ---
	vec3 base = vec3(0.535, 0.500, 0.438);
	float mid = ares_fbm(uv, vec2(24.0), 3, 0.5, 33.0);
	float fine = ares_fbm(uv, vec2(64.0), 3, 0.5, 34.0);
	// Each pour panel: its own shade (+-4 %) and a slight top-to-bottom drift of its own.
	float pgrad = (ares_h1(cell + vec2(5.0, 29.0)) - 0.5) * (fract(uv.y * CC_GRID) - 0.5);
	float t = 1.0 + mott * 0.35 + mott2 * 0.55 + mid * 0.45 + fine * 0.25 + sand * 0.06 + ptone * 0.08 + pgrad * 0.06 + ply * 0.02;
	vec3 c = base * t;
	// Aggregate: small grains a touch lighter or darker, some warmer.
	c *= 1.0 + agg * 0.08;
	c = mix(c, c * vec3(1.05, 1.0, 0.92), smoothstep(0.1, 0.35, aggc) * 0.5);
	c *= 1.0 - pore * 0.28;
	c *= 1.0 - joint * 0.18;
	// Patch repairs: newer, greyer and a little lighter cement, smoother.
	vec3 pc = vec3(0.56, 0.535, 0.49) * (t * 0.5 + 0.5) * (1.0 + agg * 0.03);
	c = mix(c, pc, patch_);
	c *= 1.0 - patch_edge * 0.08;
	// Spalls: fresh, darker broken face with coarse aggregate.
	c = mix(c, base * (0.80 + agg * 0.12 + sn * 0.2), spall);
	c *= 1.0 - crack * 0.35;
	c = mix(c, vec3(0.16, 0.15, 0.14), tie);
	c *= 1.0 - tie_ring * 0.08;
	// Stains: darker, slightly cooler grey-brown.
	c = mix(c, c * vec3(0.70, 0.70, 0.72), stain * 0.75);
	alb = clamp(c, 0.0, 1.0);
	met = 0.0;
	rgh = clamp(0.86 + mott2 * 0.05 + agg * 0.02 + pore * 0.06 + spall * 0.06 - patch_ * 0.06 - stain * 0.08 + tie * 0.08, 0.0, 1.0);
	ao = clamp(1.0 - pore * 0.4 - tie * 0.6 - spall * 0.15 - crack * 0.3, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return h; }
