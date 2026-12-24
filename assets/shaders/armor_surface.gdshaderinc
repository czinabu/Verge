// Worn gear (armor frames, helmets, packs), all of it one material: the paint
// in the vertices, worn through to metal on the edges, dirty in the seams,
// with a fine grain by what a part is made of. Shared by
// `armor_surface.gdshader` (whole) and `plate_wear.gdshader` (hit), so armor
// looks the same under its damage. The vertices are written by
// `GearShapes.surface`, the grain by `tools/materials/armor_detail.py`.

// Painted plate, bare metal, woven nylon, webbing, rubber: red and green a
// normal, blue shade, alpha where a finish wears first.
uniform sampler2DArray detail_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// How much dirt sits in the seams.
uniform float grime = 1.0;
// The "Fine surface detail on gear" setting (`Look.set_gear_detail`): off,
// gear is its flat colours, which sample nothing.
global uniform float gear_detail = 1.0;

// By what a part is made of (`GearShapes.KINDS`): painted plate, lacquer or
// ceramic, bare metal, cloth, webbing, rubber, a lit part, anything else.
const int GEAR_KINDS = 8;
const int GLOW = 6;
// Which square of the grain, how many metres it spans, how deep it is and
// how much its shade tells.
const float GRAIN[GEAR_KINDS] = { 0.0, 0.0, 1.0, 2.0, 3.0, 4.0, 0.0, 0.0 };
const float SPAN[GEAR_KINDS] = { 0.24, 0.3, 0.12, 0.12, 0.1, 0.25, 1.0, 1.0 };
const float DEEP[GEAR_KINDS] = { 0.8, 0.25, 0.8, 0.9, 0.9, 0.8, 0.0, 0.0 };
const float SHADE[GEAR_KINDS] = { 0.9, 0.35, 0.8, 0.9, 0.9, 0.8, 0.0, 0.0 };
// How easily it wears through, what shows there (linear), its metal and its
// roughness. Cloth and rubber only fade: the share of their own colour kept.
const float EASE[GEAR_KINDS] = { 1.0, 0.8, 0.9, 1.0, 1.0, 0.7, 0.0, 0.0 };
const vec3 UNDER[GEAR_KINDS] = { vec3(0.36, 0.36, 0.365), vec3(0.3, 0.3, 0.31), vec3(0.6, 0.6, 0.6), vec3(0.2, 0.19, 0.17),
		vec3(0.16, 0.15, 0.14), vec3(0.09, 0.09, 0.09), vec3(0.0), vec3(0.0) };
const float KEPT[GEAR_KINDS] = { 0.06, 0.06, 0.5, 0.9, 0.9, 0.7, 1.0, 1.0 };
const float UNDER_METAL[GEAR_KINDS] = { 0.8, 0.8, 0.95, 0.0, 0.0, 0.0, 0.0, 0.0 };
const float UNDER_ROUGH[GEAR_KINDS] = { 0.4, 0.4, 0.28, 0.98, 0.95, 0.7, 0.5, 0.5 };

// The part's kind and how worn it is, both packed in its colour's alpha.
varying flat int kind;
varying flat float worn;
varying vec3 paint;
// How much dirt it picks up all over, how open to the air it is, roughness,
// metal (a lit part's brightness, in eighths).
varying vec4 part;
// How far (m) from the edges of its triangle that are the piece's own.
varying vec3 creases;

struct Gear {
	vec3 col;
	float rough;
	float metal;
	vec2 lean;
	float deep;
	float ao;
	vec3 light;
	float edge;
};

int gear_kind(vec4 color) {
	return clamp(int(round(color.a * 255.0)) / 32, 0, GEAR_KINDS - 1);
}

float gear_worn(vec4 color) {
	return float(int(round(color.a * 255.0)) % 32) / 31.0;
}

vec3 gear_paint(vec4 color) {
	return mix(pow((color.rgb + 0.055) / 1.055, vec3(2.4)), color.rgb / 12.92, lessThan(color.rgb, vec3(0.04045)));
}

Gear gear_surface(vec2 at) {
	Gear g;
	g.col = paint;
	g.rough = part.z;
	g.metal = part.w;
	g.lean = vec2(0.5);
	g.deep = 0.0;
	g.ao = 1.0;
	g.light = vec3(0.0);
	// 1 on an edge, gone about a centimetre in.
	g.edge = 1.0 - smoothstep(0.0, 0.011, min(creases.x, min(creases.y, creases.z)));
	if (kind == GLOW) {
		g.metal = 0.0;
		g.col = paint * 0.4;
		g.light = paint * part.w * 8.0;
	} else if (gear_detail > 0.5 && kind < GLOW) {
		vec4 fine = texture(detail_map, vec3(at / SPAN[kind], GRAIN[kind]));
		// The paint's own noise far wider: whole stretches of an edge hold
		// their paint, others lose it, and no two plates repeat.
		vec4 broad = texture(detail_map, vec3(at * 0.83 + 0.31, 0.0));

		// Shade: each plate a little uneven, faded here and there.
		g.col *= 1.0 + (fine.b - 0.5) * SHADE[kind] + (broad.b - 0.5) * 0.9;
		g.rough = clamp(g.rough + (0.5 - broad.b) * 0.5 + (0.5 - fine.b) * SHADE[kind] * 0.5, 0.12, 1.0);

		// Worn through where straps, walls and hands rub: the edges, in bites.
		float rub = g.edge + (broad.a - 0.5) * 0.75 + (fine.a - 0.5) * 0.4 - mix(1.45, 0.45, worn * EASE[kind]);
		// Paint chips clean, cloth fades.
		float bare = smoothstep(0.0, kind < 3 ? 0.07 : 0.6, rub);
		// A rim of thinned paint round the bare metal.
		float thin = smoothstep(-0.22, -0.02, rub) * (1.0 - bare);
		// Steel reads against the paint: dark where the paint is pale.
		float pale = kind < 2 ? smoothstep(0.12, 0.4, dot(paint, vec3(0.2126, 0.7152, 0.0722))) : 0.0;
		vec3 steel = UNDER[kind] * mix(1.0, 0.4, pale);
		vec3 under = mix(steel, paint * 1.45, KEPT[kind]) * (0.7 + 0.6 * fine.b);
		g.col = mix(g.col, mix(paint, steel, 0.35), thin * 0.4);
		g.col = mix(g.col, under, bare);
		g.rough = mix(g.rough - thin * 0.08, UNDER_ROUGH[kind] + (0.5 - fine.b) * 0.3, bare);
		g.metal = mix(g.metal, UNDER_METAL[kind], bare);

		// Dirt: thick in the seams, a thin uneven film over the rest.
		float seam = (1.0 - part.y * (1.0 - part.x)) * (0.55 + 0.9 * fine.a * broad.a + 0.35 * broad.a);
		float dirt = clamp((seam * 1.15 + smoothstep(0.6, 1.0, broad.a) * (kind == 1 ? 0.03 : 0.1)) * grime * (0.4 + worn), 0.0, 0.8) * (1.0 - bare * 0.6);
		g.col = mix(g.col, vec3(0.05, 0.042, 0.032), dirt);
		g.rough = mix(g.rough, 0.95, dirt);
		g.metal *= 1.0 - dirt * 0.85;

		g.lean = fine.rg;
		g.deep = DEEP[kind] * (1.0 - bare * 0.5);
		g.ao = mix(1.0, part.y, 0.6);
	}
	return g;
}

// `normal` leaned as the grain leans it. How the grain lies across the face
// is read off the screen, so the mesh carries no tangents.
vec3 gear_normal(vec3 normal, vec3 place, vec2 at, vec2 lean, float deep) {
	vec3 px = cross(dFdy(place), normal);
	vec3 py = cross(normal, dFdx(place));
	vec3 along = px * dFdx(at.x) + py * dFdy(at.x);
	vec3 up = px * dFdx(at.y) + py * dFdy(at.y);
	float size = max(dot(along, along), dot(up, up));
	if (size <= 0.0) {
		return normal;
	}
	vec2 by = (lean * 2.0 - 1.0) * deep;
	return normalize(normal + (along * by.x + up * by.y) * inversesqrt(size) * sign(dot(dFdx(place), px)));
}
