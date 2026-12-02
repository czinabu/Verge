// concrete_cast: the structure laid over a photo scan for weathered cast-in-place concrete
// (assets/textures/ConcreteCast). The scan (ambientCG Concrete012, CC0) gives the base colour, fine
// pores, aggregate, stains and roughness; convert_surfaces.py tiles it once per 4.5 m and combines it
// with this graph. So this graph draws only the structure, as changes to that base:
//   albedo    = a multiplier on the scan's colour, stored halved (0.5 = no change),
//   roughness = an offset on the scan's roughness, stored around 0.5 (0.5 = no change),
//   height    = the structure's own relief in mm, which becomes a normal map blended over the scan's.
// The structure: formwork panels on a 1.5 m grid (3 x 3 per tile) with 1 cm joint grooves and a
// little spalling along them, each panel one flat shade (+-5 %), tie holes near some panel corners,
// a few hairline cracks and short water stains below stretches of the horizontal joints. On walls
// surface.gdshader maps world +Y to +V, so "down" the wall is towards smaller V: the stains run that
// way. The joints sit half a panel in from the tile's edges, so the edges are plain concrete.
const float CC_TILE = 4.5;   // metres per tile
const float CC_GRID = 3.0;   // formwork panels per tile (1.5 m)
const vec2 CC_SHIFT = vec2(0.5 / 3.0);
// Distance in metres from u to the nearest formwork joint along one axis.
float cc_joint_d(float u) { return abs(fract(u * CC_GRID + 0.5) - 0.5) / CC_GRID * CC_TILE; }
// Field whose zero lines are the hairline cracks (warped so they wander).
float cc_crack_field(vec2 uv, vec2 cw) { return ares_fbm(uv + cw * 0.025, vec2(5.0), 5, 0.6, 63.0); }

void ares_concrete(vec2 uv, out vec3 alb, out float met, out float rgh, out float ao, out float h) {
	float px = CC_TILE / 2048.0; // metres per pixel at 2048
	// --- Formwork joints and panels ---
	float jd = min(cc_joint_d(uv.x), cc_joint_d(uv.y));
	float joint = 1.0 - smoothstep(0.0035, 0.0035 + px * 1.5, jd);  // a groove about 1 cm wide
	vec2 cell = mod(floor(uv * CC_GRID), vec2(CC_GRID));
	float ptone = ares_h1(cell + vec2(17.0, 3.0)) - 0.5;  // one flat shade per panel
	// --- Tie holes: up to four around each grid intersection, 0.15 m in from the corner ---
	float tie = 0.0;
	float tie_ring = 0.0;
	{
		vec2 g = uv * CC_GRID;
		vec2 ic = floor(g + 0.5);
		vec2 d = (g - ic) / CC_GRID * CC_TILE;
		vec2 q = sign(d + 1e-6);
		float r = length(d - q * 0.15);
		vec2 icw = mod(ic, vec2(CC_GRID));
		float keep = step(0.55, ares_h1(icw * 7.0 + q * 2.0 + vec2(41.0, 5.0)));
		tie = keep * (1.0 - smoothstep(0.0125, 0.0125 + px, r));  // about 2.5 cm across
		tie_ring = keep * (1.0 - smoothstep(0.018, 0.025, r)) * (1.0 - tie);
	}
	// --- Spalling: chips broken off along the joints ---
	float sn = ares_fbm(uv, vec2(60.0), 4, 0.55, 51.0);
	float sz = ares_fbm(uv, vec2(6.0), 2, 0.5, 52.0);
	float spall = (1.0 - smoothstep(0.012, 0.05, jd)) * smoothstep(0.16, 0.19, sn + sz * 0.5 - jd * 2.0);
	spall *= 1.0 - tie;
	// --- Hairline cracks, kept about a pixel wide (distance to the zero line in pixels) ---
	vec2 cw = vec2(ares_fbm(uv, vec2(10.0), 3, 0.5, 61.0), ares_fbm(uv, vec2(10.0), 3, 0.5, 62.0));
	float cf = cc_crack_field(uv, cw);
	float ce = 1.0 / 2048.0;
	vec2 cg = vec2(cc_crack_field(uv + vec2(ce, 0.0), cw) - cf, cc_crack_field(uv + vec2(0.0, ce), cw) - cf);
	float cpx = abs(cf) / max(length(cg), 1e-6);
	float cmask = smoothstep(0.1, 0.2, ares_fbm(uv, vec2(2.0), 2, 0.5, 64.0));
	float crack = (1.0 - smoothstep(0.35, 1.1, cpx)) * cmask * mix(0.6, 1.0, smoothstep(-0.1, 0.1, ares_fbm(uv, vec2(16.0), 2, 0.5, 65.0)));
	// --- Water stains: short streaks running down (towards smaller v) from stretches of the joints ---
	float below = fract(-uv.y * CC_GRID) / CC_GRID * CC_TILE;  // metres below the joint above
	float slen = mix(0.3, 0.6, ares_fbm(uv, vec2(9.0, 1.0), 2, 0.5, 71.0) + 0.5);
	float drip = smoothstep(0.0, 0.12, ares_fbm(uv, vec2(7.0, 3.0), 3, 0.5, 73.0));
	float streak = drip * smoothstep(-0.03, 0.1, ares_fbm(uv, vec2(36.0, 2.0), 4, 0.55, 72.0));
	float stain = clamp(streak * exp(-below / slen) * smoothstep(0.0, 0.03, below + 0.004), 0.0, 1.0);

	// --- Height (mm): the structure only ---
	h = 0.5 - joint * 1.0 - tie * 12.0 - tie_ring * 0.4 - spall * (3.5 + sn * 3.0) - crack * 0.5;
	// --- Colour multiplier on the scan ---
	float k = 1.0 + ptone * 0.10;
	k *= 1.0 - joint * 0.35;
	k *= mix(1.0, 0.82 + sn * 0.2, spall);
	k *= 1.0 - crack * 0.35;
	k = mix(k, 0.2, tie);
	k *= 1.0 - tie_ring * 0.08;
	vec3 m = vec3(k);
	m = mix(m, m * vec3(0.84, 0.84, 0.855), stain);  // stains: about 15 % darker, slightly cooler
	alb = clamp(m * 0.5, 0.0, 1.0);
	met = 0.0;
	rgh = clamp(0.5 + spall * 0.06 - stain * 0.08 + tie * 0.08, 0.0, 1.0);
	ao = clamp(1.0 - tie * 0.6 - spall * 0.15 - crack * 0.3, 0.0, 1.0);
}
vec3 ares_out_albedo(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return a; }
float ares_out_metallic(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return m; }
float ares_out_roughness(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return r; }
float ares_out_ao(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return o; }
float ares_out_height(vec2 uv) { vec3 a; float m; float r; float o; float h; ares_concrete(uv + CC_SHIFT, a, m, r, o, h); return h; }
