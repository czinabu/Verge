shader_type spatial;
// A flying car of the Concourse's air traffic (`worlds/plaza/skycar.gd` makes
// its mesh, `sky_lanes.gd` its road; view only). Every car is one MultiMesh
// instance flown by this shader alone from the clock, so the CPU never moves
// one. `routes` holds a road a row: points spaced evenly round a closed loop,
// the loop's length (m) in alpha. It is followed as a smooth curve, so a car
// leans into a bend as hard as its speed asks and noses up and down with the
// road. Unlit: it mirrors the night the towers do (`skyscraper.gdshader`) and its
// haze is the megacity's; keep them the same.
//
// The instance: INSTANCE_CUSTOM r its road, g where on it (m), b its own
// number, a which way it goes (1 or -1); its origin: x how far right of the
// road's middle (m), y how far over it, z its speed (m/s); COLOR its paint.
// The mesh: UV2.x the kind of surface (the constants in `skycar.gd`), UV the
// place on a thruster's disc.
render_mode unshaded, fog_disabled, shadows_disabled;

#include "res://assets/shaders/skycar_flight.gdshaderinc"

// The full car is drawn nearer than this, the light one from here on (m).
uniform float swap = 105.0;
uniform bool full = true;

uniform vec4 lamp : source_color = vec4(1.0, 0.95, 0.88, 1.0);
uniform vec4 tail : source_color = vec4(1.0, 0.015, 0.01, 1.0);
uniform vec4 jet : source_color = vec4(0.35, 0.75, 1.0, 1.0);
uniform vec4 sky_high : source_color = vec4(0.14, 0.18, 0.36, 1.0);
uniform vec4 sky_mid : source_color = vec4(0.24, 0.27, 0.45, 1.0);
uniform vec4 sky_low : source_color = vec4(0.46, 0.37, 0.40, 1.0);
uniform vec2 dusk_from = vec2(0.57, 0.82);
uniform vec4 sky_light : source_color = vec4(0.50, 0.52, 0.70, 1.0);
uniform vec4 dusk_light : source_color = vec4(0.80, 0.58, 0.52, 1.0);
uniform vec4 haze : source_color = vec4(0.16, 0.18, 0.30, 1.0);
uniform vec4 haze_low : source_color = vec4(0.30, 0.26, 0.33, 1.0);
uniform float haze_reach = 510.0;
uniform float haze_max = 0.85;
uniform float low_from = -320.0;
uniform float low_to = 60.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 spot;
varying vec3 spot_normal;
varying vec3 eye;
varying flat float kind;
varying flat float seed;
varying flat vec3 paint;

void vertex() {
	seed = INSTANCE_CUSTOM.b;
	paint = COLOR.rgb;
	kind = UV2.x;
	mat3 body;
	vec3 centre;
	fly(INSTANCE_CUSTOM, MODEL_MATRIX[3].xyz, TIME, body, centre);
	float away = length(centre - CAMERA_POSITION_WORLD);
	float size = max(1.0, away / swell);
	spot = VERTEX;
	spot_normal = NORMAL;
	world_normal = body * NORMAL;
	world_pos = centre + body * ((VERTEX - vec3(0.0, 0.5, 0.0)) * size);
	eye = (CAMERA_POSITION_WORLD - centre) * body + vec3(0.0, 0.5, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_pos, 1.0);
	if ((away < swap) != full) {
		// The other mesh draws this one: every corner in one place, nothing drawn.
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	}
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// The dusk along `d` and the lit towers standing round.
vec3 mirrored(vec3 d) {
	vec3 sky = mix(sky_low.rgb, sky_mid.rgb, smoothstep(-0.05, 0.38, d.y));
	sky = mix(sky, sky_high.rgb, smoothstep(0.3, 0.85, d.y));
	vec2 flat_d = normalize(d.xz + vec2(0.0001));
	sky *= 0.75 + 0.45 * max(dot(flat_d, dusk_from), 0.0);
	float around = atan(d.x, d.z) * 3.0;
	float block = floor(around);
	float tall = 0.15 + 0.6 * hash(vec2(block, 3.0));
	float side = smoothstep(0.0, 0.12, fract(around)) * smoothstep(0.0, 0.12, 0.9 - fract(around));
	float city = (1.0 - smoothstep(tall - 0.05, tall + 0.05, d.y)) * side;
	vec3 lit = mix(vec3(0.05, 0.045, 0.09), vec3(0.75, 0.42, 0.24), 0.35 * hash(vec2(block, 8.0)));
	vec3 col = mix(sky, lit, city * 0.75);
	return mix(col, mix(vec3(0.02, 0.015, 0.03), haze_low.rgb * 0.5, smoothstep(-0.25, -1.0, d.y)), smoothstep(0.03, -0.06, d.y));
}

// A line `wide` metres across where `x` is 0, softened below a pixel.
float line(float x, float wide) {
	float px = fwidth(x);
	return (1.0 - smoothstep(wide * 0.5, wide * 0.5 + px, abs(x))) * min(1.0, wide / max(px, 0.0001));
}

// How far along `d` from `o` a ball is, or a long way.
float ball(vec3 o, vec3 d, vec3 at, vec3 half_size) {
	vec3 p = (o - at) / half_size;
	vec3 q = d / half_size;
	float a = dot(q, q);
	float b = dot(p, q);
	float h = b * b - a * (dot(p, p) - 1.0);
	return h < 0.0 ? 1000.0 : (-b - sqrt(h)) / a;
}

// The cabin seen through the glass at `o` along `d`: two rows of seats, who
// is in them, a lit dash.
vec3 cabin(vec3 o, vec3 d) {
	vec3 col = vec3(0.012, 0.012, 0.02);
	float down = d.y < 0.0 ? (0.45 - o.y) / d.y : 1000.0;
	vec3 low = o + d * down;
	if (down < 50.0 && low.z > 0.45 && low.z < 1.1 && abs(low.x) < 0.6) {
		// The dash: a wide screen in cool light.
		float glyphs = step(0.45, hash(floor(vec2(low.x * 26.0, low.z * 30.0))));
		col = vec3(0.03, 0.16, 0.22) * (0.25 + 0.75 * glyphs * step(0.78, low.z) * step(low.z, 0.98));
	}
	float best = 900.0;
	for (int k = 0; k < 4; k++) {
		vec3 seat = vec3(k % 2 == 0 ? 0.33 : -0.33, 0.0, k < 2 ? 0.0 : -0.8);
		float back = ball(o, d, seat + vec3(0.0, 0.66, -0.16), vec3(0.22, 0.36, 0.09));
		if (back > 0.0 && back < best) {
			best = back;
			col = vec3(0.032, 0.026, 0.026) * (0.5 + 1.2 * smoothstep(0.55, 1.0, (o + d * back).y));
		}
		// The driver always, the others now and then.
		if (k == 0 || hash(vec2(float(k), seed * 50.0)) > 0.6) {
			vec3 cloth = mix(vec3(0.012, 0.016, 0.03), vec3(0.07, 0.04, 0.035), hash(vec2(seed * 30.0, float(k) + 5.0)));
			float head = ball(o, d, seat + vec3(0.0, 0.98, 0.03), vec3(0.078, 0.115, 0.10));
			float chest = ball(o, d, seat + vec3(0.0, 0.58, 0.0), vec3(0.23, 0.30, 0.12));
			if (chest > 0.0 && chest < best) {
				best = chest;
				col = cloth * (0.6 + 0.6 * smoothstep(0.5, 0.95, (o + d * chest).y));
			}
			if (head > 0.0 && head < best) {
				best = head;
				col = mix(vec3(0.012, 0.009, 0.008), vec3(0.11, 0.06, 0.045), step(0.05, (o + d * head).z - seat.z) * step((o + d * head).y, 1.045));
			}
		}
	}
	return col;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	vec3 day = sky_light.rgb * (0.68 + 0.32 * n.y);
	day += dusk_light.rgb * 0.55 * pow(max(dot(n.xz, dusk_from), 0.0), 1.3);
	day += haze_low.rgb * 0.4 * (0.5 - 0.5 * n.y);
	float facing = clamp(-dot(view, n), 0.0, 1.0);
	float edge = pow(1.0 - facing, 5.0);
	vec3 seen = mirrored(reflect(view, n));
	vec3 col;
	float light = 0.0;

	// Far off a lamp is all that is left of a car.
	float carry = mix(1.0, 2.4, smoothstep(120.0, 500.0, dist));
	bool roof = kind == 1.0 && (spot.z < -0.95 || (abs(spot.x) < 0.30 && spot.z < 0.02 && spot_normal.y > 0.5));
	if (kind == 0.0 || roof) {
		// Paint under a clear coat; doors, bonnet and flap drawn on it.
		vec3 base = paint;
		float shade = 1.0;
		if (kind == 0.0) {
			float flank = step(abs(spot_normal.y), 0.75) * step(abs(spot.x), 0.95);
			float shut = max(line(spot.z - 0.86, 0.014), line(spot.z + 0.42, 0.014));
			shut = max(shut, line(spot.y - 0.22, 0.014)) * flank * step(-0.42, spot.z) * step(spot.z, 0.86);
			float handle = line(spot.y - 0.60, 0.028) * step(-0.32, spot.z) * step(spot.z, -0.12) * flank;
			float top = step(0.75, spot_normal.y) * step(0.45, spot.y);
			float bonnet = max(line(abs(spot.x) - 0.42, 0.012), line(spot.z - 2.2, 0.012)) * step(1.35, spot.z) * step(spot.z, 2.2) * step(abs(spot.x), 0.43);
			float boot = max(line(abs(spot.x) - 0.5, 0.012), line(spot.z + 2.28, 0.012)) * step(spot.z, -1.7) * step(-2.29, spot.z) * step(abs(spot.x), 0.51);
			shade = 1.0 - 0.8 * max(max(shut, handle), max(bonnet, boot) * top);
			// Dirt and shadow gather toward the sill.
			shade *= 0.62 + 0.38 * smoothstep(0.1, 0.5, spot.y);
		} else {
			float vents = step(0.5, fract(spot.z * 9.0)) * step(spot.z, -1.2) * step(abs(spot.x), 0.26);
			shade = 1.0 - 0.7 * vents * (1.0 - smoothstep(0.3, 0.8, fwidth(spot.z * 9.0)));
			shade *= 1.0 - 0.8 * line(spot.z + 0.95, 0.03);
		}
		col = base * day * shade;
		// The coat mirrors the dusk over it and the dark of the canyon under it.
		col = col * 0.85 + seen * (0.13 + 0.7 * edge) * shade;
	} else if (kind == 1.0) {
		// Glass, with its hoops: one over the seats, one round the screen.
		float hoop = max(line(spot.z + 0.12, 0.09), line(spot.z + 0.93, 0.06));
		hoop = max(hoop, line(abs(spot.x) - 0.30, 0.03) * step(spot.z, 0.02) * step(0.5, spot_normal.y));
		hoop = max(hoop, line(spot.z - 0.02, 0.03) * step(abs(spot.x), 0.30));
		vec3 inside = dist < 90.0 ? cabin(spot, normalize(spot - eye)) : vec3(0.03, 0.035, 0.045);
		float shine = 0.13 + 0.8 * edge;
		col = inside * (1.0 - shine) + seen * shine;
		col = mix(col, vec3(0.03) * day + seen * 0.06, hoop);
	} else if (kind == 2.0) {
		col = vec3(0.045, 0.045, 0.055) * day + seen * (0.02 + 0.25 * edge);
	} else if (kind == 10.0) {
		// A thruster's shell: gunmetal in three pieces, a band of the paint.
		float seams = max(line(spot.z - 1.62, 0.012), line(spot.z + 1.30, 0.014));
		float band = max(step(1.68, spot.z) * step(spot.z, 1.80), step(-1.22, spot.z) * step(spot.z, -1.06));
		col = mix(vec3(0.085, 0.085, 0.10), paint, band) * day * (1.0 - 0.8 * seams) + seen * (0.12 + 0.7 * edge);
	} else if (kind == 3.0) {
		col = vec3(0.30, 0.30, 0.33) * day * 0.6 + seen * vec3(0.55, 0.55, 0.6) * 0.45;
	} else if (kind == 4.0) {
		// Lamps throw forward: blinding from ahead, a lit edge from the side.
		light = 1.0;
		col = lamp.rgb * (0.9 + 5.0 * pow(facing, 2.0) * step(0.3, spot_normal.z));
	} else if (kind == 5.0) {
		light = 1.0;
		col = tail.rgb * (1.1 + 0.9 * facing);
	} else if (kind == 6.0) {
		// Hot in the middle, blue at the rim, never quite steady.
		light = 0.8;
		float r = length(UV);
		float flick = 0.9 + 0.1 * sin(TIME * 31.0 + seed * 90.0);
		col = mix(vec3(1.0, 0.96, 0.9) * 2.6, jet.rgb * 1.5, smoothstep(0.1, 0.75, r)) * flick;
		col *= full ? 1.0 - 0.6 * smoothstep(0.85, 1.0, r) : 0.7;
	} else if (kind == 7.0) {
		// A lift panel: rows of bright cells, average below a pixel.
		light = 0.6;
		vec2 cell = spot.xz * vec2(14.0, 7.0);
		float px = max(fwidth(cell.x), fwidth(cell.y));
		vec2 q = abs(fract(cell) - 0.5);
		float lit = mix(smoothstep(0.46, 0.34, max(q.x, q.y)), 0.55, smoothstep(0.3, 0.8, px));
		col = jet.rgb * (0.08 + 1.25 * lit * mix(0.45, 1.0, facing));
	} else if (kind == 8.0) {
		// The fan, turning too fast to see but for a shimmer.
		float r = length(UV);
		float blades = 0.5 + 0.5 * sin(atan(UV.y, UV.x) * 11.0 + r * 5.0 + TIME * 9.0);
		col = vec3(0.10, 0.10, 0.12) * day * (0.25 + 0.5 * blades) * smoothstep(1.02, 0.7, r);
		col = mix(vec3(0.22) * day, col, smoothstep(0.22, 0.26, r));
	} else {
		// Port red, starboard green, a blink out of step with the next car's.
		light = 1.0;
		float blink = 0.35 + 0.65 * step(0.82, fract(TIME * 0.8 + seed * 7.0));
		col = (spot.x > 0.0 ? vec3(1.0, 0.06, 0.04) : vec3(0.05, 1.0, 0.35)) * 2.2 * blink;
	}

	float low = 1.0 - smoothstep(low_from, low_to, world_pos.y);
	float amount = (1.0 - exp(-dist / haze_reach)) * haze_max;
	amount = clamp(amount + low * 0.35 * smoothstep(80.0, 600.0, dist), 0.0, 0.97);
	// A lamp carries further through the haze than what it hangs on.
	ALBEDO = mix(col * mix(1.0, carry, light), mix(haze.rgb, haze_low.rgb, low), amount * (1.0 - 0.45 * light));
}
