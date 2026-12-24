shader_type spatial;
// A tower people can come near (`worlds/plaza/skyscraper.gd`, view only).
// The mesh gives the shape (piers, ledges, balconies, a crown); this draws
// what is behind and on the glass. Every storey is a real 3.8 m, cut into
// bays about 1.6 m wide. A ray is followed through each pane into a room
// with a floor, a ceiling with lamps, walls and furniture, so rooms shift as
// you move past. The glass mirrors the night sky and the city across the way,
// each pane set at its own hair of an angle. Frames stand proud of the glass.
// Whatever drops under about a pixel is drawn as its average, so nothing
// shimmers far off. The haze is the megacity's own (`megacity.gdshader`):
// keep the two the same.
//
// UV: bays along the wall, storeys up it. UV2: the bay's width in metres,
// the wall's own number. COLOR: r the kind of surface (`KIND_*` in the
// script, over 8), g how open it is to the sky, b lamps washing up it,
// a its tone (for a light: which colour).
render_mode unshaded, fog_disabled, shadows_disabled;

uniform float storey = 3.8;
// 1 for a neon tower: its lamps wash the walls in its own colour, pulses of
// light climb its mullions, its glass mirrors more and some rooms are in colour.
uniform float neon = 0.0;
// For the glass of a model with none of the numbers above (the towers on the
// deck): bays, storeys and walls are worked out from the place on the model.
uniform bool by_place = false;
uniform float place_bay = 1.25;
uniform vec4 stone : source_color = vec4(0.66, 0.61, 0.58, 1.0);
uniform vec4 metal : source_color = vec4(0.36, 0.36, 0.42, 1.0);
uniform vec4 bronze : source_color = vec4(0.50, 0.40, 0.32, 1.0);
uniform vec4 lamp : source_color = vec4(1.0, 0.72, 0.42, 1.0);
// Each tower's own: its neon, and which of its rooms are lit.
instance uniform vec4 accent : source_color = vec4(0.25, 0.9, 1.0, 1.0);
instance uniform float seed = 0.0;
// The sky the glass mirrors, kept near what `city_sky.gdshader` draws.
uniform vec4 sky_high : source_color = vec4(0.14, 0.18, 0.36, 1.0);
uniform vec4 sky_mid : source_color = vec4(0.24, 0.27, 0.45, 1.0);
uniform vec4 sky_low : source_color = vec4(0.46, 0.37, 0.40, 1.0);
// Where the last of the sunset is, seen from above (xz).
uniform vec2 dusk_from = vec2(0.57, 0.82);
uniform float lit_share = 0.5;
// The light a face open to the whole sky gets.
uniform vec4 sky_light : source_color = vec4(0.53, 0.55, 0.75, 1.0);
uniform vec4 dusk_light : source_color = vec4(0.72, 0.56, 0.54, 1.0);
uniform float room_glow = 1.0;
uniform vec4 haze : source_color = vec4(0.16, 0.18, 0.30, 1.0);
uniform vec4 haze_low : source_color = vec4(0.30, 0.26, 0.33, 1.0);
uniform float haze_reach = 510.0;
uniform float haze_max = 0.85;
uniform float low_from = -320.0;
uniform float low_to = 60.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying flat float wall_id;
varying flat float bay;
varying flat float kind;
varying vec3 spot;
varying flat vec3 spot_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	bay = UV2.x;
	wall_id = UV2.y + seed;
	kind = floor(COLOR.r * 8.0 + 0.5);
	spot = VERTEX;
	spot_normal = NORMAL;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// The night sky along `d`, with the towers across the way standing in it.
vec3 mirrored(vec3 d, float blur) {
	float up = d.y;
	vec3 sky = mix(sky_low.rgb, sky_mid.rgb, smoothstep(-0.05, 0.38, up));
	sky = mix(sky, sky_high.rgb, smoothstep(0.3, 0.85, up));
	vec2 flat_d = normalize(d.xz + vec2(0.0001));
	sky *= 0.75 + 0.45 * max(dot(flat_d, dusk_from), 0.0);
	float around = atan(d.x, d.z) * 4.0;
	float block = floor(around);
	float tall = 0.12 + 0.62 * hash(vec2(block, 3.0));
	float edge = 0.03 + blur;
	float side = smoothstep(0.0, edge * 3.0, fract(around)) * smoothstep(0.0, edge * 3.0, 0.92 - fract(around));
	float city = (1.0 - smoothstep(tall - edge, tall + edge, up)) * side;
	vec3 dark = mix(vec3(0.05, 0.045, 0.09), mix(haze.rgb, haze_low.rgb, 0.12), 1.0 - smoothstep(-0.7, 0.0, up));
	return mix(sky, dark, city * 0.7);
}

// The room behind the pane at `p` (metres in from the room's own corner),
// seen along `d` (x along the wall, y up, z into the building).
vec3 room(vec2 p, vec3 d, vec2 size, float deep, float id, vec3 light) {
	float floor_y = 0.32;
	float ceil_y = size.y - 0.35;
	p.y = clamp(p.y, floor_y + 0.01, ceil_y - 0.01);
	vec3 inv = 1.0 / (abs(d) + 0.0001);
	float tx = (d.x > 0.0 ? size.x - p.x : p.x) * inv.x;
	float ty = (d.y > 0.0 ? ceil_y - p.y : p.y - floor_y) * inv.y;
	float tz = deep * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 hit = vec3(p, 0.0) + d * t;
	vec3 paint = mix(vec3(0.62, 0.55, 0.48), vec3(0.45, 0.47, 0.52), hash(vec2(id, 5.0)));
	vec3 col;
	if (t == ty && d.y > 0.0) {
		// The ceiling, its lamps in rows back from the glass.
		vec2 g = vec2(fract(hit.x / 1.6), fract(hit.z / 2.4 + 0.2));
		float tube = smoothstep(0.18, 0.26, g.x) * smoothstep(0.82, 0.74, g.x) * smoothstep(0.34, 0.4, g.y) * smoothstep(0.64, 0.58, g.y);
		col = paint * 0.55 + tube * 2.2;
	} else if (t == ty) {
		col = vec3(0.26, 0.21, 0.18) * (0.7 + 0.3 * hash(vec2(id, 9.0)));
	} else if (t == tz) {
		// The back wall: a door or a run of shelves on it.
		float across = hit.x / size.x;
		float at = hash(vec2(id, 2.0)) * 0.7;
		float panel = step(at, across) * step(across, at + 0.24) * step(hit.y, floor_y + 2.3);
		col = paint * mix(1.0, 0.45, panel) * (0.75 + 0.35 * hit.y / size.y);
	} else {
		col = paint * 0.72;
	}
	col *= 1.0 - 0.45 * clamp(hit.z / deep, 0.0, 1.0);
	// Desks, plants and backs of chairs, standing a little way in.
	float to = (1.2 + 1.8 * hash(vec2(id, 4.0))) * inv.z;
	if (to < t) {
		vec2 s = p + d.xy * to;
		float item = floor(s.x / 0.75);
		float high = floor_y + 0.45 + 1.25 * pow(hash(vec2(item, id)), 2.0);
		if (s.y < high && hash(vec2(item + 3.0, id)) > 0.35) {
			col = vec3(0.10, 0.08, 0.08);
		}
	}
	return col * light;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float open = COLOR.g;
	float wash = COLOR.b;
	float tone = COLOR.a;
	vec2 uv = UV;
	float width = bay;
	float wall = wall_id;
	float sort = kind;
	if (by_place) {
		vec3 across = normalize(vec3(spot_normal.z, 0.0, -spot_normal.x) + vec3(0.00001));
		width = place_bay;
		uv = vec2(dot(spot, across) / place_bay, spot.y / storey);
		wall = floor(atan(world_normal.x, world_normal.z) * 5.0 + 20.5) + floor(MODEL_MATRIX[3].x * 0.37) * 3.0 + 400.0;
		sort = 0.0;
		open = 1.0;
		wash = 0.0;
		tone = 0.0;
	}

	// What light reaches a solid face: the sky over it, the last of the
	// sunset on the side toward it, the glow of the streets from under it.
	vec3 day = sky_light.rgb * (0.68 + 0.32 * n.y);
	day += dusk_light.rgb * 0.55 * pow(max(dot(n.xz, dusk_from), 0.0), 1.3);
	day += haze_low.rgb * 0.4 * (0.5 - 0.5 * n.y) * (1.0 - smoothstep(-250.0, 250.0, world_pos.y));
	day *= mix(0.3, 1.0, open);
	vec3 lamps = mix(lamp.rgb * 4.0, accent.rgb * 4.6, neon) * wash * wash;
	vec3 col;

	if (sort > 2.5 && sort < 3.5) {
		// A light.
		vec3 tint = tone < 0.25 ? lamp.rgb : (tone < 0.75 ? accent.rgb : vec3(0.8, 0.03, 0.02));
		col = tint * (tone < 0.25 ? 1.5 : 1.3);
		if (tone > 0.25 && tone < 0.75 && width < 1.3) {
			// A tube: hotter down its middle.
			float core = 1.0 - abs(uv.x * 2.0 - 1.0);
			col += (vec3(0.5) + tint * 0.5) * smoothstep(0.45, 0.95, core) * (1.0 - smoothstep(0.3, 0.8, fwidth(uv.x)));
		}
	} else if (sort > 0.5) {
		// Stone, metal and bronze, in panels a storey high.
		vec3 base = tone < 0.33 ? metal.rgb : (tone < 0.66 ? bronze.rgb : stone.rgb);
		vec2 q = sort < 1.5 ? uv : (sort < 2.5 ? vec2(uv.x, uv.y * 9.0) : world_pos.xz / 2.4);
		vec2 px = fwidth(q);
		float fine = 1.0 - smoothstep(0.25, 0.6, max(px.x, px.y));
		vec2 f = fract(q);
		if (sort > 1.5 && sort < 2.5) {
			// Louvres: each blade catches the sky and shades the one below.
			float blade = mix(0.42, 0.2 + 0.55 * f.y, 1.0 - smoothstep(0.25, 0.6, px.y));
			col = base * blade * (day + lamps);
		} else {
			float seam = max(smoothstep(px.y + 0.012, 0.012, min(f.y, 1.0 - f.y)), smoothstep(px.x + 0.012, 0.012, min(f.x, 1.0 - f.x)));
			float shade = 0.9 + 0.2 * hash(floor(q) + wall);
			col = base * mix(1.0, shade * (1.0 - 0.45 * seam), fine) * (day + lamps);
		}
	} else {
		// The curtain wall. `d` is the view in the wall's own axes.
		vec3 along = vec3(n.z, 0.0, -n.x);
		vec3 d = vec3(dot(view, along), view.y, max(-dot(view, n), 0.02));
		vec2 px = fwidth(uv);
		float small = smoothstep(0.3, 0.75, max(px.x, px.y));
		vec2 size = vec2(width, storey);
		vec2 cell = floor(uv);
		vec2 f = fract(uv);
		// The frame: a mullion each bay, a spandrel over the slab, a slim
		// transom. The glass sits 0.2 m behind it, so its sides show.
		vec2 half_px = px * 0.5;
		vec2 set_back = uv + d.xy / d.z * 0.2 / size;
		vec2 g = fract(set_back);
		float bar = 0.055 / width;
		float front = max(1.0 - smoothstep(bar - half_px.x, bar + half_px.x, min(f.x, 1.0 - f.x)),
				1.0 - smoothstep(0.2 - half_px.y, 0.2 + half_px.y, f.y));
		float reveal = max(step(min(g.x, 1.0 - g.x), bar), step(g.y, 0.2));
		reveal = max(reveal, step(0.5, abs(floor(set_back.x) - cell.x) + abs(floor(set_back.y) - cell.y)));
		bool lobby = tone > 0.9;
		vec3 base = tone < 0.33 ? metal.rgb : bronze.rgb;
		float is_bar = smoothstep(bar + 0.02, bar, min(f.x, 1.0 - f.x));
		vec3 frame = mix(base * 0.62, base * 1.15, is_bar) * (day + lamps);
		// Pulses climbing some of the mullions, a slow wave across the wall.
		float strand = step(0.4, hash(vec2(cell.x + floor(f.x + 0.5), wall)));
		float climb = 0.5 + 0.5 * sin(uv.y * 0.55 - TIME * 0.9 + (cell.x + floor(f.x + 0.5)) * 0.35 + wall);
		frame += accent.rgb * neon * is_bar * strand * climb * climb * climb * 2.2;

		// Who is in: floors let in runs of rooms, busier and quieter blocks.
		float bays = 4.0;
		float across = floor(cell.x / bays);
		float block = hash(vec2(floor(cell.y / 6.0), wall));
		float whole = step(0.86, hash(vec2(cell.y, wall + 2.0)));
		float share = clamp(lit_share * (0.35 + 1.3 * block) + whole * 0.6, 0.0, 1.0);
		float tenant = floor((across + floor(hash(vec2(cell.y, wall)) * 3.0)) / 2.0);
		float id = hash(vec2(across + wall * 7.0, cell.y)) * 97.0;
		float in_use = step(mix(hash(vec2(tenant, cell.y) + wall), hash(vec2(id, 1.0)), 0.35), share);
		float warmth = hash(vec2(tenant + 11.0, cell.y) + wall);
		vec3 light = mix(vec3(1.0, 0.56, 0.24), vec3(1.0, 0.78, 0.52), warmth);
		light = mix(light, vec3(0.62, 0.85, 1.0), step(0.84, warmth));
		// On a neon tower a tenant or two lives in its colour.
		light = mix(light, accent.rgb * 1.3 + 0.08, neon * step(0.86, hash(vec2(tenant + 31.0, cell.y) + wall)));
		if (lobby) {
			// A sky lobby: every room lit, white over the tower's colour.
			in_use = 1.0;
			share = 1.0;
			light = mix(lamp.rgb, accent.rgb, neon * 0.65) * 1.7 + 0.15;
		}
		light *= (0.55 + 0.75 * hash(vec2(id, 6.0))) * room_glow;

		vec2 p = vec2((cell.x - across * bays + g.x) * width, g.y * storey);
		vec3 inside = room(p, d, vec2(bays * width, storey), 5.0 + 3.0 * block, id, light) * in_use;
		// Blinds let down over some panes, lit through from behind.
		float drawn = lobby ? 0.0 : hash(cell + wall * 3.0);
		float drop = drawn > 0.68 ? 1.0 - 0.85 * hash(cell + 40.0) : 1.0;
		inside = mix(inside, light * in_use * 0.42 + 0.012, step(drop, g.y));
		vec3 average = (lobby ? light : vec3(1.0, 0.68, 0.40)) * share * 0.36 * room_glow;
		inside = mix(inside, average, small);

		// The mirror in the glass: every pane a hair out of true.
		vec2 lean = (vec2(hash(cell + 1.7), hash(cell + 9.2)) - 0.5) * 0.02 * (1.0 - small);
		lean += (f - 0.5) * 0.012 * (1.0 - small);
		vec3 mirror_n = normalize(n + along * lean.x + vec3(0.0, lean.y, 0.0));
		float facing = clamp(d.z, 0.0, 1.0);
		float shine = 0.16 + 0.14 * neon + (0.74 - 0.14 * neon) * pow(1.0 - facing, 4.0);
		vec3 glass = inside * (1.0 - shine) + mirrored(reflect(view, mirror_n), small * 0.12) * shine * mix(0.55, 1.0, open);
		glass += lamps * mix(0.05, 0.12, neon);
		vec3 near_col = mix(mix(glass, frame * 0.5, reveal), frame, front);
		vec3 far_col = mix(glass, frame, 0.27) + accent.rgb * neon * 0.03;
		col = mix(near_col, far_col, small);
	}

	float low = 1.0 - smoothstep(low_from, low_to, world_pos.y);
	float amount = (1.0 - exp(-dist / haze_reach)) * haze_max;
	amount = clamp(amount + low * 0.35 * smoothstep(80.0, 600.0, dist), 0.0, 0.97);
	ALBEDO = mix(col, mix(haze.rgb, haze_low.rgb, low), amount);
}
