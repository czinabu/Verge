shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Armor that has been hit (`GearShapes.hit_surface`, `plate_wear.gd`): the
// surface drawn exactly as `armor_surface.gdshader` draws it, so the change
// to this one is not seen, with the damage over it. `hurt` is how much of
// the armor is gone and `mark0` to `mark3` where the last rounds landed,
// each set by the mesh, so every body shares one material. Apart from the
// whole one because each mesh drawn with it takes room among the
// renderer's per-instance values, which a full battle would run out of.

#include "res://assets/shaders/armor_surface.gdshaderinc"
#include "res://assets/shaders/plate_wear.gdshaderinc"

// 0 whole to 1 no armor left.
instance uniform float hurt = 0.0;
// Its lit parts are out.
instance uniform float dark = 0.0;
// A round's mark: its middle in the piece's own space (at rest), and its
// radius in metres (0 none).
instance uniform vec4 mark0 = vec4(0.0);
instance uniform vec4 mark1 = vec4(0.0);
instance uniform vec4 mark2 = vec4(0.0);
instance uniform vec4 mark3 = vec4(0.0);

varying vec3 at;

void vertex() {
	// The place at rest: a piece laid on a body is posed already.
	at = CUSTOM0.xyz;
	kind = gear_kind(COLOR);
	worn = gear_worn(COLOR);
	paint = gear_paint(COLOR);
	part = CUSTOM1;
	creases = CUSTOM2.xyz;
}

// What the mark `m` does here: x its bare middle, y the scorch round it,
// z a crack running out of it.
vec3 struck(vec4 m, float n, float n2) {
	if (m.w <= 0.0) {
		return vec3(0.0);
	}
	float d = distance(at, m.xyz) / m.w + (n - 0.5) * 0.55;
	float crack = (1.0 - smoothstep(0.012, 0.05, abs(n2 - 0.5))) * (1.0 - smoothstep(1.1, 2.4, d)) * step(0.35, d);
	return vec3(1.0 - smoothstep(0.3, 0.45, d), 1.0 - smoothstep(0.55, 1.5, d), crack);
}

void fragment() {
	Gear g = gear_surface(UV);
	vec3 col = g.col;
	float r = g.rough;
	float m = g.metal;
	float rim = g.edge;
	// Woven, not plate: it tears and scorches instead of chipping.
	bool cloth = kind == 3 || kind == 4 || kind == 5;
	float fine = grain(at * 190.0);
	float n = grain(at * 70.0) * 0.6 + fine * 0.4;
	float n2 = grain(at * 34.0 + 7.0) * 0.8 + fine * 0.2;
	vec3 hit = max(max(struck(mark0, n, n2), struck(mark1, n, n2)), max(struck(mark2, n, n2), struck(mark3, n, n2)));
	float gone = smoothstep(0.97, 1.0, hurt);
	float soot = max(hit.y, gone * char_over(at, n));
	if (cloth) {
		// Burnt through in the middle, with a pale frayed ring.
		float fray = hit.y * (1.0 - hit.x) * smoothstep(0.45, 0.7, fine);
		col *= mix(1.0, 0.3, soot);
		col = mix(col, vec3(0.16, 0.14, 0.12), fray * 0.6);
		col = mix(col, vec3(0.004), hit.x);
		r = mix(r, 1.0, hit.x);
	} else {
		// Paint goes from the edges first, further in as the armor goes.
		// in bites, not all round: a stretch of edge goes, the next holds.
		float bite = grain(at * 22.0 + 11.0);
		float edge = rim * rim * rim * 0.62 + (bite - 0.5) * 0.75 + (n - 0.5) * 0.45;
		float lost = smoothstep(0.0, 0.07, edge - mix(0.95, 0.4, hurt));
		float bare = max(lost * smoothstep(0.0, 0.08, hurt), hit.x);
		col *= mix(1.0, 0.22, soot);
		r = mix(r, 0.92, soot);
		m *= 1.0 - soot * 0.7;
		// Fresh metal is bright, soot dulls it once the armor is gone.
		vec3 steel = mix(vec3(0.34, 0.34, 0.35), vec3(0.16, 0.155, 0.15), gone * 0.6) * (0.65 + 0.7 * fine);
		col = mix(col, steel, bare);
		r = mix(r, 0.42, bare);
		m = mix(m, 0.8, bare);
		float crack = hit.z;
		if (gone > 0.0) {
			crack = max(crack, gone * splits(at + (n - 0.5) * 0.006, 13.0, 0.0011));
		}
		col = mix(col, vec3(0.006), crack);
		r = mix(r, 1.0, crack);
		m *= 1.0 - crack;
	}
	ALBEDO = col;
	ROUGHNESS = r;
	METALLIC = m;
	SPECULAR = 0.5;
	AO = g.ao;
	NORMAL = gear_normal(NORMAL, VERTEX, UV, g.lean, g.deep);
	EMISSION = g.light * (1.0 - dark);
}
