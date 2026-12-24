shader_type spatial;
// A Market Row shop's whole fit-out (`worlds/plaza/shop_kit.gd`): one mesh
// in the shop's own space, one material, so a furnished room is one draw.
// COLOR is a face's colour, COLOR.a how much of a metal it is; UV.x is what
// it is made of (the kit's kinds, below), UV.y how brightly it is lit from
// within; UV2 is where on the face, in metres, along the grain and across.
// The room's strip lights are worked out here from where they hang
// (`lamp_from`, `lamp_to`), so a dozen of them cost no light in the scene.

const int MAX_LAMPS = 16;
// Each strip light: its two ends, how far it reaches (from.w) and how
// bright it is (to.w).
uniform vec4 lamp_from[MAX_LAMPS];
uniform vec4 lamp_to[MAX_LAMPS];
uniform int lamps = 0;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.85, 0.68);
// The room: from its left back floor corner to its right front ceiling one.
uniform vec3 room_from = vec3(-7.75, 0.04, -10.75);
uniform vec3 room_to = vec3(7.75, 5.95, 0.0);

varying vec3 at;
varying vec3 facing;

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

// A line at every whole `every` metres, `wide` either side, never thinner
// than its pixel.
float line(float x, float every, float wide, float px) {
	float d = abs(fract(x / every + 0.5) - 0.5) * every;
	float h = max(wide, px * 0.5);
	return clamp((h + px * 0.5 - d) / px, 0.0, 1.0) * wide / h;
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
}

void fragment() {
	int kind = int(UV.x + 0.5);
	vec2 p = UV2;
	float px = max(max(length(dFdx(p)), length(dFdy(p))), 0.0003);
	float near = 1.0 - smoothstep(0.004, 0.03, px);
	vec3 n = normalize(facing);
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	float rough = mix(0.6, 0.42, COLOR.a);
	float shade = 1.0;
	if (kind == 1) {
		// Timber: boards along the grain, each its own tone.
		float board = floor(p.y / 0.16);
		float tone = hash(vec2(board, 3.0));
		vec2 g = vec2(p.x * 1.3 + tone * 40.0, p.y * 34.0);
		float grain = noise(g + noise(g * 0.35) * 2.5) * 0.6 + noise(g * vec2(3.0, 3.2)) * 0.4;
		shade = (0.80 + 0.32 * tone) * mix(1.0, 0.72 + 0.5 * grain, near);
		shade *= 1.0 - 0.6 * line(p.y, 0.16, 0.003, px);
		rough = 0.5 + 0.15 * grain;
	} else if (kind == 2) {
		// Battens over a dark back, hollow by their shading alone.
		float show = 1.0 - smoothstep(0.011, 0.032, px);
		float s = fract(p.y / 0.09);
		float gap = smoothstep(0.62, 0.68, s) * (1.0 - smoothstep(0.96, 1.0, s));
		float tone = hash(vec2(floor(p.y / 0.09), 9.0));
		float grain = noise(vec2(p.x * 1.6 + tone * 30.0, p.y * 90.0));
		shade = mix(0.74, mix((0.82 + 0.3 * tone) * (1.0 + near * (0.3 * grain - 0.15)), 0.10, gap), show);
		shade *= mix(1.0, 1.0 + 0.35 * smoothstep(0.08, 0.0, s), show);
	} else if (kind == 3) {
		// Polished stone in large slabs.
		vec2 slab = floor(p / 1.2);
		float tone = hash(slab + 5.0);
		vec2 q = p + tone * 31.0;
		float cloud = noise(q * 1.1) * 0.55 + noise(q * 4.3) * 0.3 + noise(q * 17.0) * 0.15;
		float vein = 1.0 - smoothstep(0.0, 0.05, abs(noise(q * 0.9 + cloud * 1.3) - 0.5));
		shade = 0.84 + 0.18 * tone + (cloud - 0.5) * 0.5 + vein * 0.16;
		float joint = max(line(p.x, 1.2, 0.004, px), line(p.y, 1.2, 0.004, px));
		shade *= 1.0 - 0.55 * joint;
		rough = 0.36 + 0.25 * cloud + 0.2 * joint;
	} else if (kind == 4) {
		// Painted panels with a shadow gap between them.
		float joint = max(line(p.x, 1.55, 0.006, px), line(p.y, 1.25, 0.006, px));
		shade = (0.94 + 0.12 * noise(p * 1.7)) * (1.0 - 0.65 * joint);
		rough = 0.72;
	} else if (kind == 5) {
		// Felt and rubber.
		shade = 0.9 + 0.2 * mix(0.5, noise(p * 260.0), near);
		rough = 0.95;
	} else if (kind == 6) {
		// Brushed steel and bronze.
		shade = 0.92 + 0.16 * mix(0.5, noise(vec2(p.x * 3.0, p.y * 240.0)), near);
		rough = 0.4;
	} else if (kind == 7) {
		// Parquet: short boards laid in a herringbone.
		vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.7071 / 0.14;
		vec2 cell = floor(q);
		float way = mod(cell.x - cell.y, 8.0);
		bool flat_way = way < 4.0;
		// Which board: four squares long, along x or along y.
		vec2 id = flat_way ? vec2(cell.x - way, cell.y) : vec2(cell.x, cell.y + way - 7.0);
		vec2 in_board = q - id;
		vec2 g = flat_way ? in_board : in_board.yx;
		float tone = hash(id + (flat_way ? 0.0 : 57.0));
		float grain = noise(vec2(g.x * 0.5 + tone * 40.0, g.y * 6.0 + tone * 9.0));
		float w = px / 0.14 * 0.7;
		float edge = min(min(g.y, 1.0 - g.y), min(g.x, 4.0 - g.x));
		float seam = (1.0 - smoothstep(0.02, 0.02 + max(w, 0.02), edge)) * (1.0 - smoothstep(0.1, 0.5, w));
		shade = (0.82 + 0.3 * tone) * mix(1.0, 0.8 + 0.4 * grain, near) * (1.0 - 0.5 * seam);
		rough = 0.42 + 0.15 * grain;
	} else if (kind == 8) {
		// Ribbed sheet steel, round ribs by their shading alone.
		float show = 1.0 - smoothstep(0.02, 0.06, px);
		float s = p.y / 0.13 * TAU;
		shade = 0.86 + show * (0.2 * sin(s) + 0.12 * sin(s * 2.0 + 0.8));
		shade *= 0.92 + 0.16 * noise(p * vec2(0.7, 2.2));
		rough = 0.5;
	} else if (kind == 9) {
		// Hanging cloth in deep folds.
		float show = 1.0 - smoothstep(0.03, 0.1, px);
		float bend = noise(vec2(p.x * 0.5, p.y * 1.5)) * 0.12;
		float s = (p.y + bend) / 0.21 * TAU;
		float fold = 0.5 + 0.5 * sin(s + 0.9 * sin(s * 0.37));
		shade = mix(0.7, 0.32 + 0.85 * fold * sqrt(fold), show);
		rough = 0.95;
	}
	col *= shade;

	// Corners hold less light: each wall, the floor and the ceiling darken
	// what stands close to them.
	vec3 low = at - room_from;
	vec3 high = room_to - at;
	vec3 flat_to = 1.0 - abs(n);
	bool inside = at.z < -0.1;
	float ao = 1.0;
	if (inside) {
		vec3 a = mix(vec3(1.0), 0.5 + 0.5 * smoothstep(vec3(0.0), vec3(0.7), max(low, vec3(0.0))), flat_to);
		vec3 b = mix(vec3(1.0), 0.5 + 0.5 * smoothstep(vec3(0.0), vec3(0.7), max(high, vec3(0.0))), flat_to);
		ao = a.x * a.y * a.z * b.x * b.y;
	}
	vec3 lit = vec3(0.0);
	for (int i = 0; i < lamps; i++) {
		vec3 along = lamp_to[i].xyz - lamp_from[i].xyz;
		float t = clamp(dot(at - lamp_from[i].xyz, along) / max(dot(along, along), 0.0001), 0.0, 1.0);
		vec3 to = lamp_from[i].xyz + along * t - at;
		float d = length(to);
		float reach = max(1.0 - d / lamp_from[i].w, 0.0);
		// Wrapped a little, as a long strip lights round an edge.
		float face = max((dot(n, to / max(d, 0.001)) + 0.25) / 1.25, 0.0);
		lit += lamp_color * lamp_to[i].w * face * reach * reach / (0.35 + d);
	}
	ALBEDO = col;
	METALLIC = COLOR.a * 0.45;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	// The night outside reaches only so far in.
	AO = inside ? ao * mix(0.35, 0.8, smoothstep(-7.0, 0.0, at.z)) : 1.0;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = col * (lit * ao + 0.03) + COLOR.rgb * COLOR.rgb * UV.y;
}
