shader_type spatial;
// A planet's ground (`PlanetGround`): one material for the open ground, the
// far horizon and the rocks scattered on it, so they always match. Four
// layers are picked by the surface itself, never painted: the base on level
// ground, rock on slopes, a cap on high ground (snow, ash, frost) and
// patches by a noise field (sand drifts, moss, salt crust, lava). Each layer
// is two colours mixed by large noise, with its own pattern: rock strata,
// wind ripples, cracks that may glow. Each layer may also wear a scanned
// surface (`PlanetType.surfaces`, CC0 sets in assets/textures): its colour
// map is used only for its detail, relative to its own average (the
// smallest mip), so the planet's colours still decide the hue, and its
// normal map for the relief. Both are sampled biplanar (no UVs), at a
// second, coarser scale far off so the tiling never shows, and the relief
// fades with distance so far ground stays calm instead of shimmering. A
// layer is sampled only where it shows. No splat map, no per-world art: a
// planet type is its numbers and its four surfaces.
// Close by, a scan's roughness map moves the layer's own roughness the same
// way, relative to its average, so packed earth, wet grit and ice catch the
// light and loose ground does not; and in blots of ground (`unrepeat`) a scan
// is taken a second time, turned and at another size, so its tile never
// lines up into a pattern across an open field.

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D base_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_rough_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_rough_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D cap_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cap_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cap_rough_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D patch_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patch_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patch_rough_map : hint_default_white, filter_linear_mipmap, repeat_enable;
// Which layers wear a surface (1) and which are colour only (0: lava, water).
uniform vec4 textured = vec4(0.0);
// Each layer's surface tile, in metres.
uniform vec4 tile = vec4(3.0, 6.0, 4.0, 3.0);
// How much of the scan's own colour variation shows (0 its brightness only).
uniform float photo_chroma = 0.45;
// How strongly the scan's detail marks the colour.
uniform float photo_detail = 0.85;
// How strongly the scan's roughness map moves a layer's roughness (0 not).
uniform float gloss_detail = 2.0;
// How much of the ground takes its scans turned and resized (0 none), by how
// many radians and at what share of the tile. A scan with a grain (wind
// ripples) is turned only a little, so the wind still blows one way.
uniform float unrepeat = 1.0;
// Off (0) where the player turned fine surface detail off: the mottle, the
// roughness maps and the turned samples are all skipped (`Planet.fit_detail`).
uniform float fine_ground = 1.0;
uniform float unrepeat_turn = 1.1;
uniform float unrepeat_size = 1.37;
// How far the ground's brightness and gloss wander over tens and hundreds of
// metres, so a wide flat field is not one even colour.
uniform float mottle = 0.3;

uniform vec3 base_a : source_color = vec3(0.4, 0.33, 0.27);
uniform vec3 base_b : source_color = vec3(0.3, 0.25, 0.22);
uniform float base_rough = 0.92;
uniform vec3 rock_a : source_color = vec3(0.32, 0.29, 0.27);
uniform vec3 rock_b : source_color = vec3(0.2, 0.18, 0.17);
uniform float rock_rough = 0.8;
uniform vec3 cap_color : source_color = vec3(0.9, 0.92, 0.95);
uniform float cap_rough = 0.7;
uniform vec3 patch_a : source_color = vec3(0.6, 0.5, 0.35);
uniform vec3 patch_b : source_color = vec3(0.5, 0.42, 0.3);
uniform float patch_rough = 0.95;

// Where rock takes over, by the surface's up component.
uniform vec2 slope_range = vec2(0.82, 0.68);
// How far noise moves that edge, and how wide its blots are (metres). A
// steep edge running across the ground's grid otherwise follows the grid's
// steps and repeats as even teeth; a wide, strong blot breaks it into a
// natural ragged line (snow lying in drifts along a cliff's lip).
uniform float slope_noise = 0.08;
uniform float slope_blot = 9.0;
// How much of that edge's noise is fine grain (the rest is the wide blot).
// Fine grain on a strong edge breaks it into speckled shards.
uniform float slope_fine = 0.4;
// Where the cap starts and is full, in metres up.
uniform vec2 cap_range = vec2(1000.0, 1001.0);
// How much of the cap stays on slopes (0 only flats).
uniform float cap_on_slopes = 0.2;
// Share of the ground under patches, and how sharply they edge.
uniform float patch_amount = 0.0;
uniform float patch_edge = 0.06;
// Patches gather low: 0 anywhere, 1 only in hollows under `patch_low_at` metres.
uniform float patch_low = 0.0;
uniform float patch_low_at = 0.0;
// Patches laid by the wind (ash, sand): their edge torn this far by fine
// noise, and lit as if they stood this proud of the ground under them.
uniform float patch_torn = 0.0;
uniform float patch_drift = 0.0;
// How much of the patches' scanned relief shows (1 all of it).
uniform float patch_bump = 1.0;
// Whether a glowing planet's patches are molten and light themselves.
uniform float patch_molten = 1.0;

// Rock strata: bands this many metres apart, this strong.
uniform float strata_every = 3.0;
uniform float strata = 0.35;
// Wind ripples in the base and patch layers.
uniform vec2 ripple_dir = vec2(1.0, 0.3);
uniform float ripple_every = 0.6;
uniform float ripples = 0.0;
// Cracks: lines in the base, glowing where `crack_glow` is lit.
uniform float cracks = 0.0;
uniform vec3 crack_glow : source_color = vec3(0.0);
uniform float crack_energy = 0.0;
// How much wider the ground that cracks reaches (0 only the noise's highest
// spots, which patches cover first where they lie thick).
uniform float crack_reach = 0.0;
// Glitter on the cap (snow, salt), and a wet sheen in the patches.
uniform float sparkle = 0.0;
uniform float patch_wet = 0.0;

// Ash or sand on the wind, snaking low over the ground in streaks that come
// and go in gusts: how much (0 none), which way and how fast (m/s), and its
// colour. It is the ground's own colour that moves, so it lies on every rise
// and costs no draw. It fades out by `blown_reach` metres.
uniform float blown = 0.0;
uniform vec2 blown_dir = vec2(1.0, 0.3);
uniform float blown_speed = 7.0;
uniform vec3 blown_color : source_color = vec3(0.45, 0.4, 0.35);
uniform float blown_reach = 110.0;

uniform float detail_scale = 0.35;
uniform float detail_strength = 0.8;
uniform float detail_fade = 70.0;
uniform float saturation = 1.0;
// A band of the base's growth along a patch's edge (a marsh's moss banks):
// how strong, how wide (in the patch field's units) and its colour.
uniform float bank = 0.0;
uniform float bank_width = 0.1;
uniform float bank_rise = 2.5;
uniform vec3 bank_color : source_color = vec3(0.3, 0.4, 0.15);
// Rock far off (the horizon's mountains) takes its scan again at
// `vast_tile` times its tile, so cliffs a kilometre away keep their faces
// instead of going smooth. It fades in from `vast_from` metres, and only
// where the ground already leans.
uniform float vast_from = 350.0;
uniform float vast_tile = 45.0;
uniform float vast_relief = 1.6;

// A scanned rock (`PlanetProps`, `Planet.scan_material`) wears the ground's
// layers like the slopes round it, over its own scan: the scan's normal map
// gives it its cracks and ledges (and so where snow and scree lie on it),
// and the scan's brightness its grain. Off (0) for the ground itself.
uniform float scan_on = 0.0;
uniform sampler2D scan_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scan_grain = 0.8;

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 wtan;
varying vec3 wbin;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	if (scan_on > 0.5) {
		wtan = normalize(mat3(MODEL_MATRIX) * TANGENT);
		wbin = normalize(mat3(MODEL_MATRIX) * BINORMAL);
	}
}

// A normal map texel as a tangent-space normal. The map may be stored as
// two channels (RGTC), so z is rebuilt from x and y.
vec3 unpack(vec4 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// A point on level ground as the turned second sample takes it.
vec2 turned(vec2 p) {
	float c = cos(unrepeat_turn);
	float s = sin(unrepeat_turn);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y) / unrepeat_size + 0.43;
}

// Biplanar: the two dominant projections only, cheaper than triplanar.
// `swap` is how much of the level ground's sample is the turned one.
vec3 bi_normal(sampler2D t, vec3 p, vec3 n, float s, float swap) {
	vec3 an = abs(n);
	vec3 ty = unpack(texture(t, p.xz));
	if (swap > 0.0) {
		vec3 other = unpack(texture(t, turned(p.xz)));
		// Its relief turned back, so the light still falls on it right.
		float c = cos(unrepeat_turn);
		float sn = sin(unrepeat_turn);
		other.xy = vec2(c * other.x + sn * other.y, -sn * other.x + c * other.y);
		ty = mix(ty, other, swap);
	}
	vec3 top = vec3(ty.x * s + n.x, ty.z * n.y, ty.y * s + n.z);
	vec3 side;
	if (an.x > an.z) {
		vec3 tx = unpack(texture(t, p.zy));
		side = vec3(tx.z * n.x, tx.y * s + n.y, tx.x * s + n.z);
	} else {
		vec3 tz = unpack(texture(t, p.xy));
		side = vec3(tz.x * s + n.x, tz.y * s + n.y, tz.z * n.z);
	}
	float wy = pow(an.y, 4.0);
	float ws = pow(max(an.x, an.z), 4.0);
	return normalize((top * wy + side * ws) / (wy + ws));
}

vec3 bi_albedo(sampler2D t, vec3 p, vec3 n, float swap) {
	vec3 an = abs(n);
	vec3 top = texture(t, p.xz).rgb;
	if (swap > 0.0) {
		top = mix(top, texture(t, turned(p.xz)).rgb, swap);
	}
	vec3 side = an.x > an.z ? texture(t, p.zy).rgb : texture(t, p.xy).rgb;
	float wy = pow(an.y, 4.0);
	float ws = pow(max(an.x, an.z), 4.0);
	return (top * wy + side * ws) / (wy + ws);
}

// A surface's detail as a multiplier round 1: the scan against its own
// average, at the tile near and a coarser tile far, mostly its brightness.
vec3 scan_detail(sampler2D t, vec3 p, vec3 n, float tile_m, float far, float swap) {
	vec3 avg = max(textureLod(t, vec2(0.5), 12.0).rgb, vec3(0.04));
	vec3 near_s = bi_albedo(t, p / tile_m, n, swap);
	vec3 far_s = bi_albedo(t, p / (tile_m * 4.7) + 0.31, n, 0.0);
	vec3 rel = mix(near_s, far_s, far) / avg;
	float lum = dot(rel, vec3(0.299, 0.587, 0.114));
	rel = mix(vec3(lum), rel, photo_chroma);
	return clamp(mix(vec3(1.0), rel, photo_detail), 0.25, 2.2);
}

// `bi_albedo` for a roughness map: a function's sampler must always be given
// the same kind of texture.
float bi_rough(sampler2D t, vec3 p, vec3 n, float swap) {
	vec3 an = abs(n);
	float top = texture(t, p.xz).r;
	if (swap > 0.0) {
		top = mix(top, texture(t, turned(p.xz)).r, swap);
	}
	float side = an.x > an.z ? texture(t, p.zy).r : texture(t, p.xy).r;
	float wy = pow(an.y, 4.0);
	float ws = pow(max(an.x, an.z), 4.0);
	return (top * wy + side * ws) / (wy + ws);
}

// How a scan's roughness moves its layer's: a multiplier round 1, from the
// map against its own average.
float scan_gloss(sampler2D t, vec3 p, vec3 n, float near, float swap) {
	if (near < 0.01 || fine_ground < 0.5 || gloss_detail <= 0.0) {
		return 1.0;
	}
	float avg = max(textureLod(t, vec2(0.5), 12.0).r, 0.05);
	float rel = bi_rough(t, p, n, swap) / avg;
	return clamp(1.0 + (rel - 1.0) * gloss_detail * near, 0.3, 1.5);
}

void fragment() {
	vec3 n = normalize(wnrm);
	float grain = 1.0;
	if (scan_on > 0.5) {
		vec3 t = unpack(texture(scan_normal, UV));
		n = normalize(normalize(wtan) * t.x + normalize(wbin) * t.y + n * t.z);
		vec3 sa = texture(scan_albedo, UV).rgb;
		float avg = max(dot(textureLod(scan_albedo, vec2(0.5), 12.0).rgb, vec3(0.333)), 0.04);
		grain = clamp(mix(1.0, dot(sa, vec3(0.333)) / avg, scan_grain), 0.3, 1.8);
	}
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(detail_fade * 0.5, detail_fade, dist);
	float far = smoothstep(detail_fade * 0.25, detail_fade * 1.5, dist);

	float big = texture(noise_tex, wpos.xz * 0.0045).r;
	float mid = texture(noise_tex, wpos.xz * 0.021 + 0.37).r;
	float fine = texture(noise_tex, wpos.xz * 0.11 + wpos.y * 0.05).r;
	// Where the ground takes its scans turned: blots some ten metres wide.
	float swap = near > 0.0 && fine_ground > 0.5 ? smoothstep(0.47, 0.57, texture(noise_tex, wpos.xz * 0.013 + 0.83).r) * unrepeat : 0.0;

	// Base: two colours over large noise, broken by finer.
	vec3 base = mix(base_a, base_b, smoothstep(0.3, 0.75, big * 0.7 + fine * 0.3));
	if (ripples > 0.0) {
		vec2 rd = normalize(ripple_dir);
		float along = dot(wpos.xz, rd) + mid * 6.0;
		float r = sin(along / ripple_every * 6.2832);
		base *= 1.0 + r * 0.08 * ripples * near;
	}
	float crack = 0.0;
	if (cracks > 0.0) {
		// Thin, branching lines on level ground, in some places only.
		float cn = texture(noise_tex, wpos.xz * 0.043 + 0.61).r;
		float width = 0.012 + 0.012 * smoothstep(0.6, 0.85, big);
		crack = 1.0 - smoothstep(0.0, width, abs(cn - 0.5));
		crack *= smoothstep(0.5, 0.68, big + crack_reach + fine * 0.15) * smoothstep(0.85, 0.95, n.y) * cracks;
		base = mix(base, base * 0.25, crack);
	}

	// Patches gather where the noise (and, if asked, the hollows) say.
	float pmask = 0.0;
	vec3 pc = vec3(0.0);
	if (patch_amount > 0.0) {
		float field = big * 0.55 + mid * 0.45 + (fine - 0.5) * patch_torn;
		float lowness = patch_low > 0.0 ? smoothstep(patch_low_at + 3.0, patch_low_at - 2.0, wpos.y) : 1.0;
		float lift = 1.0 - patch_amount;
		pmask = smoothstep(lift, lift + patch_edge, field) * mix(1.0, lowness, patch_low);
		if (bank > 0.0) {
			float wide = patch_low > 0.0 ? smoothstep(patch_low_at + 3.0 + bank_rise, patch_low_at - 2.0, wpos.y) : 1.0;
			float band = smoothstep(lift - bank_width, lift, field) * mix(1.0, wide, patch_low);
			band = clamp(band - pmask, 0.0, 1.0);
			base = mix(base, bank_color * mix(0.85, 1.1, fine), band * bank);
		}
		pc = mix(patch_a, patch_b, fine);
		if (ripples > 0.0) {
			vec2 rd = normalize(ripple_dir);
			float r = sin((dot(wpos.xz, rd) + mid * 6.0) / (ripple_every * 1.6) * 6.2832);
			pc *= 1.0 + r * 0.1 * ripples * near;
		}
	}

	// Far off, the rock's coarse relief breaks up the slope test too, so
	// snow and scree lie on ledges of a far cliff, not in smooth blobs.
	float vast = textured.y > 0.5 ? smoothstep(vast_from * 0.6, vast_from, dist) : 0.0;
	float vt = tile.y * vast_tile;
	vec3 vn = vast > 0.001 ? bi_normal(rock_normal, wpos / vt, n, vast_relief, 0.0) : n;
	// Only ground that already leans takes the coarse relief into its slope
	// test, so a far flat (a salt pan, a lake bed) never turns to rock.
	float lean = smoothstep(0.995, 0.93, n.y);
	vec3 sn = normalize(mix(n, vn, vast * lean));
	// Rock on slopes, banded by strata.
	float blot = slope_noise > 0.081 ? mix(texture(noise_tex, wpos.xz / slope_blot * 0.11 + wpos.y * 0.013).r, fine, slope_fine) : fine;
	float rock = smoothstep(slope_range.x, slope_range.y, sn.y + (blot - 0.5) * slope_noise);
	// Layers of uneven thickness, gently warped, with thin dark seams.
	float layer = texture(noise_tex, vec2(wpos.y / strata_every * 0.061 + mid * 0.12, 0.71 + big * 0.05)).r;
	float seam = 1.0 - smoothstep(0.0, 0.035, abs(layer - 0.5));
	vec3 rc = mix(rock_a, rock_b, smoothstep(0.3, 0.7, layer * 0.7 + fine * 0.3));
	rc *= 1.0 - strata * 0.55 * seam;

	// The cap on high ground.
	float cap = smoothstep(cap_range.x, cap_range.y, wpos.y + (mid - 0.5) * 6.0);
	cap *= mix(cap_on_slopes, 1.0, smoothstep(0.55, 0.8, sn.y));
	vec3 cc = cap_color * mix(0.88, 1.0, fine);

	// How much each layer shows, in the order they cover one another.
	float w_cap = cap;
	float w_rock = rock * (1.0 - cap);
	float w_patch = pmask * (1.0 - rock) * (1.0 - cap);
	float w_base = (1.0 - pmask) * (1.0 - rock) * (1.0 - cap);

	// Each layer's scan, sampled only where the layer shows.
	float s = detail_strength * near;
	float r_base = base_rough;
	float r_rock = rock_rough;
	float r_cap = cap_rough;
	float r_patch = mix(patch_rough, 0.08, patch_wet);
	vec3 nrm = n * 0.0001;
	if (w_base > 0.003) {
		if (textured.x > 0.5) {
			base *= scan_detail(base_albedo, wpos, n, tile.x, far, swap);
			nrm += bi_normal(base_normal, wpos / tile.x, n, s, swap) * w_base;
			r_base *= scan_gloss(base_rough_map, wpos / tile.x, n, near, swap);
		} else {
			nrm += n * w_base;
		}
	}
	if (w_rock > 0.003) {
		if (textured.y > 0.5) {
			vec3 rd = vast < 0.999 ? scan_detail(rock_albedo, wpos, n, tile.y, far, 0.0) : vec3(1.0);
			vec3 rn = vast < 0.999 ? bi_normal(rock_normal, wpos / tile.y, n, s * 1.2, 0.0) : n;
			if (vast > 0.001) {
				vec3 vd = scan_detail(rock_albedo, wpos, n, vt, 0.0, 0.0);
				rd = mix(rd, vd * vd, vast);
				rn = normalize(mix(rn, vn, vast));
			}
			rc *= rd;
			r_rock *= scan_gloss(rock_rough_map, wpos / tile.y, n, near, 0.0);
			nrm += rn * w_rock;
		} else {
			nrm += n * w_rock;
		}
	}
	if (w_cap > 0.003) {
		if (textured.z > 0.5) {
			cc *= scan_detail(cap_albedo, wpos, n, tile.z, far, swap);
			nrm += bi_normal(cap_normal, wpos / tile.z, n, s, swap) * w_cap;
			r_cap *= scan_gloss(cap_rough_map, wpos / tile.z, n, near, swap);
		} else {
			nrm += n * w_cap;
		}
	}
	if (w_patch > 0.003) {
		if (textured.w > 0.5) {
			pc *= scan_detail(patch_albedo, wpos, n, tile.w, far, swap);
			nrm += bi_normal(patch_normal, wpos / tile.w, n, s * patch_bump, swap) * w_patch;
			r_patch *= scan_gloss(patch_rough_map, wpos / tile.w, n, near, swap);
		} else {
			nrm += n * w_patch;
		}
	}
	nrm = normalize(nrm);
	if (patch_drift > 0.0 && near > 0.01) {
		// The drifts' own swell: the slope of the noise that lays them.
		float mx = texture(noise_tex, (wpos.xz + vec2(0.9, 0.0)) * 0.021 + 0.37).r - mid;
		float mz = texture(noise_tex, (wpos.xz + vec2(0.0, 0.9)) * 0.021 + 0.37).r - mid;
		float fx = texture(noise_tex, (wpos.xz + vec2(0.35, 0.0)) * 0.11 + wpos.y * 0.05).r - fine;
		float fz = texture(noise_tex, (wpos.xz + vec2(0.0, 0.35)) * 0.11 + wpos.y * 0.05).r - fine;
		// Steepest where a drift ends over bare earth.
		float lip = 1.0 + 2.0 * pmask * (1.0 - pmask) * 4.0;
		nrm = normalize(nrm - vec3(mx * 3.0 + fx, 0.0, mz * 3.0 + fz) * patch_drift * lip * near * (w_patch + w_base * 0.4));
	}

	vec3 col = (base * w_base + pc * w_patch + rc * w_rock + cc * w_cap) * grain;
	float rough = r_base * w_base + r_patch * w_patch + r_rock * w_rock + r_cap * w_cap;
	if (mottle > 0.0 && fine_ground > 0.5) {
		float wide = texture(noise_tex, wpos.xz * 0.0017 + 0.27).r * 0.55 + texture(noise_tex, wpos.zx * 0.0089 + 0.52).r * 0.45;
		float wander = clamp((wide - 0.5) * 2.4, -1.0, 1.0) * mottle;
		col *= 1.0 + wander;
		// Where it is dark it is packed and damp, so it shines a little more.
		rough *= 1.0 + min(wander, 0.0) * 0.6;
	}
	EMISSION += crack_glow * crack_energy * crack * smoothstep(0.62, 0.8, big + crack_reach) * w_base;
	// A molten patch lights itself.
	EMISSION += crack_glow * crack_energy * w_patch * patch_molten * 0.35 * step(0.001, crack_energy) * smoothstep(0.4, 0.8, fine);

	if (sparkle > 0.0) {
		vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
		float g = texture(noise_tex, wpos.xz * 2.7 + v.xz * 0.6).r;
		EMISSION += vec3(1.0) * smoothstep(0.86, 0.9, g) * sparkle * near * max(cap, 1.0 - rock) * 0.6;
	}

	if (blown > 0.0 && dist < blown_reach) {
		vec2 bd = normalize(blown_dir);
		vec2 bp = vec2(dot(wpos.xz, bd) - TIME * blown_speed, dot(wpos.xz, vec2(-bd.y, bd.x)));
		// Long thin streaks, bent by the ground's own noise, in wide gusts.
		float streak = texture(noise_tex, vec2(bp.x * 0.012, bp.y * 0.075 + mid * 0.5)).r;
		float gust = texture(noise_tex, vec2(bp.x + TIME * blown_speed * 0.35, bp.y) * 0.0065 + 0.19).r;
		float on = smoothstep(0.48, 0.72, streak) * smoothstep(0.42, 0.62, gust);
		on *= blown * smoothstep(0.75, 0.95, n.y) * (1.0 - smoothstep(blown_reach * 0.4, blown_reach, dist));
		col = mix(col, blown_color, on);
		nrm = normalize(mix(nrm, n, on * 0.7));
		EMISSION *= 1.0 - on;
	}

	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(vec3(lum), col, saturation);
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
}
