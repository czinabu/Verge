shader_type spatial;
// The Concourse's floor, one drawing laid out in world space, so every slab,
// disc and street that wears it lines up with its neighbours: pale stone in
// large slabs, darker bands edged in bronze ringing the spire and running
// down each boulevard, thin lines of light set in the bands, and panels of
// bronze fans. `ground` 1 is the open deck beside the paving, the same
// stone in a deeper tone. No textures and no geometry: a line never costs a
// draw. Every line is filtered by its own footprint on the screen, so none
// of it crawls at a distance.

uniform float ground = 0.0;
// The fountain's square: its middle (x, z) and radius.
uniform vec3 fountain = vec3(0.0, -100.0, 19.0);
uniform vec3 pale : source_color = vec3(0.70, 0.625, 0.525);
uniform vec3 dark : source_color = vec3(0.30, 0.265, 0.265);
uniform vec3 bronze : source_color = vec3(0.56, 0.435, 0.25);
uniform vec3 light : source_color = vec3(0.35, 0.9, 1.0);
uniform float light_energy = 1.5;
// What the lines of light throw on the stone either side of them.
uniform float line_spill = 0.7;
// The small lamps set in the wide ways' slim bands, every so many metres,
// and the pool each lays on the stone.
uniform vec3 inset : source_color = vec3(1.0, 0.7, 0.38);
uniform float inset_every = 8.0;
uniform float inset_energy = 3.5;
uniform float inset_pool = 2.2;
// The lit city in the polish, seen only at a low slant.
uniform vec3 city : source_color = vec3(1.0, 0.5, 0.45);
uniform float city_sheen = 0.22;

const float EDGE = 0.035;

varying vec2 deck;

void vertex() {
	deck = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How much of a pixel `aa` metres wide a stripe `wide` either side of
// d = 0 covers.
float stripe(float d, float wide, float aa) {
	float h = max(wide, aa * 0.5);
	return clamp((h + aa * 0.5 - abs(d)) / aa, 0.0, 1.0) * wide / h;
}

// Rows of overlapping fans, each of four arcs: how much is arc.
float fans(vec2 p, float aa) {
	p /= 0.95;
	aa /= 0.95;
	float j = ceil((p.y - 1.0) * 2.0);
	float d = 1.0;
	for (int i = 0; i < 4; i++) {
		vec2 c = vec2(mod(j, 2.0), j * 0.5);
		c.x += 2.0 * floor((p.x - c.x) * 0.5 + 0.5);
		d = distance(p, c);
		if (d < 1.0) {
			break;
		}
		j += 1.0;
	}
	float ring = (fract(d * 4.0 + 0.5) - 0.5) * 0.25;
	return stripe(ring, 0.011, aa);
}

void fragment() {
	vec2 dx = dFdx(deck);
	vec2 dy = dFdy(deck);
	float px = max(max(length(dx), length(dy)), 0.0005);
	float r = max(length(deck), 0.001);
	vec2 out_dir = deck / r;
	float aa_r = max(abs(dot(out_dir, dx)) + abs(dot(out_dir, dy)), 0.0005);
	vec2 round_dir = vec2(-out_dir.y, out_dir.x);
	float aa_a = max(abs(dot(round_dir, dx)) + abs(dot(round_dir, dy)), 0.0005);

	// The nearest of the eight boulevards: how far along it, how far off it.
	float bearing = atan(deck.x, -deck.y);
	float k = floor(bearing / (TAU / 8.0) + 0.5);
	float turn = k * TAU / 8.0;
	vec2 dir = vec2(sin(turn), -cos(turn));
	vec2 side = vec2(-dir.y, dir.x);
	float along = dot(deck, dir);
	float across = dot(deck, side);
	float aa_x = max(abs(dot(side, dx)) + abs(dot(side, dy)), 0.0005);
	float aa_z = max(abs(dot(dir, dx)) + abs(dot(dir, dy)), 0.0005);
	bool major = mod(abs(k), 2.0) < 0.5;
	float half_way = major ? 6.0 : 3.5;
	float end = !major ? 155.0 : (abs(k) < 0.5 ? 183.0 : (abs(k) > 3.5 ? 62.0 : 116.0));
	bool on_way = along > (major ? 12.2 : 17.5) && along < end;

	vec2 from_f = deck - fountain.xy;
	float fr = max(length(from_f), 0.001);
	vec2 f_dir = from_f / fr;
	float aa_f = max(abs(dot(f_dir, dx)) + abs(dot(f_dir, dy)), 0.0005);
	bool in_f = fr < fountain.z;
	bool in_plaza = r < 40.0;

	// The slabs: rings of them round the spire and the fountain, courses
	// along a boulevard, square to the deck elsewhere.
	vec2 cell;
	float joint;
	if (in_plaza || in_f) {
		float rad = in_f ? fr : r;
		vec2 od = in_f ? f_dir : out_dir;
		float aa_o = in_f ? aa_f : aa_r;
		float ring = floor(rad / 2.8);
		float n = rad < 8.4 ? 12.0 : (rad < 16.8 ? 24.0 : 48.0);
		float s = (atan(od.x, -od.y) / TAU + 1.0) * n + 0.5 * mod(ring, 2.0);
		cell = vec2(ring + (in_f ? 90.0 : 0.0), floor(s));
		joint = max(stripe((fract(rad / 2.8 + 0.5) - 0.5) * 2.8, 0.012, aa_o),
				stripe((fract(s + 0.5) - 0.5) * TAU / n * rad, 0.012, in_f ? px : aa_a));
	} else {
		bool course = on_way && abs(across) < half_way;
		vec2 p = course ? vec2(across, along) : deck;
		vec2 aa = course ? vec2(aa_x, aa_z) : max(abs(dx) + abs(dy), vec2(0.0005));
		vec2 size = course ? vec2(3.0, 2.0) : vec2(3.0, 3.0);
		cell = floor(p / size) + (course ? vec2(k * 31.0, 7.0) : vec2(0.0));
		joint = max(stripe((fract(p.x / size.x + 0.5) - 0.5) * size.x, 0.012, aa.x),
				stripe((fract(p.y / size.y + 0.5) - 0.5) * size.y, 0.012, aa.y));
	}
	float slab = hash(cell + 17.0);

	// Clouding and flecks in the stone, gone once too small to see.
	float near = 1.0 - smoothstep(0.05, 0.35, px);
	float cloud = noise(deck * 0.9 + slab * 40.0) * 0.6 + noise(deck * 3.1 + slab * 70.0) * 0.4;
	float close = 1.0 - smoothstep(0.01, 0.06, px);
	vec2 grain = deck * vec2(13.0, 16.0) + cloud * 2.0 + slab * 90.0;
	float fleck = smoothstep(0.5, 0.85, noise(grain) * 0.55 + noise(grain * 2.3) * 0.45);
	float wear = 0.88 + 0.16 * slab + (cloud - 0.5) * 0.26 * near - fleck * 0.10 * close
			+ (noise(deck * 38.0) - 0.5) * 0.08 * close;

	vec3 stone = mix(pale, mix(pale, dark, 0.52), ground);
	float in_dark = 0.0;
	float metal = 0.0;
	float lit = 0.0;
	// Light lying on the stone that no lamp is there to throw.
	vec3 thrown = vec3(0.0);
	float lamp = 0.0;

	// Panels of fans: between the ways round the spire, and beside each
	// boulevard on the open deck.
	float lane = major ? 4.6 : 3.2;
	float panel = 0.0;
	if (r > 17.0 && r < 28.0) {
		panel = clamp((abs(across) - lane) / aa_x + 0.5, 0.0, 1.0);
		metal = stripe(abs(across) - lane, EDGE, aa_x);
	} else if (ground > 0.5 && r > 40.0 && along < end) {
		float w = half_way + 9.0;
		panel = clamp((w - abs(across)) / aa_x + 0.5, 0.0, 1.0);
		metal = stripe(abs(across) - w, EDGE, aa_x);
	}
	in_dark = panel;
	metal = max(metal, panel * fans(deck, px * 0.75) * 0.8);
	joint *= 1.0 - panel;

	// Down each boulevard: a dark band with the line of light in it, two
	// slimmer ones on the wide ways, and a bronze edge to the paving.
	if (on_way && !in_f) {
		float mid = major ? 0.6 : 0.4;
		float band = stripe(across, mid, aa_x);
		float trim = stripe(abs(across) - mid, EDGE, aa_x);
		if (major) {
			float off = abs(abs(across) - 3.3);
			band = max(band, stripe(off, 0.27, aa_x));
			trim = max(trim, stripe(off - 0.27, EDGE, aa_x));
		}
		if (r > 40.0) {
			trim = max(trim, stripe(abs(across) - half_way + 0.05, 0.06, aa_x));
		}
		in_dark = max(in_dark * (1.0 - trim), band);
		metal = mix(metal, trim, max(band, trim));
		lit = stripe(across, 0.055, aa_x);
		joint *= 1.0 - band;
		thrown += light * exp(-abs(across) / 0.7) * line_spill;
		if (major && r > 40.0) {
			vec2 to_lamp = vec2(abs(across) - 3.3, (fract(along / inset_every) - 0.5) * inset_every);
			float d = length(to_lamp);
			float aa = max(aa_x, aa_z);
			// Never thinner than its pixel, so a far one dims, not flickers.
			float disc = max(0.11, aa * 0.5);
			lamp = clamp((disc + aa * 0.5 - d) / aa, 0.0, 1.0) * 0.0121 / (disc * disc);
			// Fades to nothing half way to the next lamp, so no seam shows.
			float pool = max(1.0 - d / (inset_every * 0.5), 0.0);
			thrown += inset * pool * pool * pool * inset_pool;
		}
	}

	// The rings, over everything: round the spire, round the fountain, and
	// wider ones across the open deck.
	float ring_d = 1000.0;
	float ring_w = 0.55;
	float ring_aa = aa_r;
	float ring_lit = 0.0;
	if (in_f || fr < fountain.z + 1.0) {
		ring_aa = aa_f;
		ring_d = fr < 11.0 ? fr - 6.4 : fr - fountain.z + 0.6;
		ring_lit = fr < 11.0 ? 0.0 : 1.0;
	} else if (r < 22.0) {
		ring_d = r - 17.0;
	} else if (r < 34.0) {
		ring_d = r - 28.0;
		ring_w = 0.7;
		ring_lit = 1.0;
	} else if (r < 50.0) {
		ring_d = r - 40.0;
		ring_w = 0.7;
		ring_lit = 1.0;
	} else if (ground > 0.5) {
		ring_d = r < 79.0 ? r - 66.0 : (r < 150.0 ? r - 120.0 : r - 172.0);
	}
	float ring = stripe(ring_d, ring_w, ring_aa);
	float ring_trim = stripe(abs(ring_d) - ring_w, EDGE, ring_aa);
	in_dark = max(in_dark, ring);
	metal = mix(metal, ring_trim, max(ring, ring_trim));
	lit = mix(lit, stripe(ring_d, 0.065, ring_aa) * ring_lit, ring);
	joint *= 1.0 - ring;
	thrown += light * exp(-abs(ring_d) / 0.8) * line_spill * ring_lit;

	vec3 col = mix(stone, dark * (1.0 - 0.25 * ground), in_dark) * wear;
	col *= 1.0 - 0.55 * joint;
	col = mix(col, bronze, metal);
	ALBEDO = mix(col, light * 0.4, lit);
	ROUGHNESS = mix(0.46 + 0.2 * (cloud - 0.5) + 0.2 * joint + 0.06 * in_dark, 0.36, metal);
	METALLIC = metal * 0.45;
	SPECULAR = 0.42;
	// Soft fill from the city's windows, even under the market's canopy.
	float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	EMISSION = col * (vec3(0.07, 0.06, 0.065) + thrown) + light * light_energy * lit + inset * inset_energy * lamp
			+ (col + 0.06) * city * city_sheen * slant;
}
