shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Armor that has been hit (`GearShapes.worn_mat`, `plate_wear.gd`): the
// finish drawn exactly as its own StandardMaterial3D draws it, so the change
// to this one is not seen, with the damage over it. `hurt` is how much of
// the armor is gone and `mark0` to `mark3` where the last rounds landed,
// each set by the mesh, so every body shares one material per finish.

uniform vec4 base_color : source_color = vec4(1.0);
uniform float rough = 0.7;
uniform float metal = 0.0;
uniform bool finish_on = false;
uniform float finish_scale = 2.0;
uniform sampler2D finish_albedo : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D finish_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D finish_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D chip_mask : hint_default_black, filter_linear_mipmap, repeat_enable;
// Bare metal, and how much of it a chip in the finish shows.
uniform vec4 chip : source_color = vec4(0.5, 0.51, 0.52, 0.0);
// Skinned: the place at rest is in CUSTOM0, VERTEX is posed already.
uniform bool rest_on = false;
// Woven, not plate: it tears and scorches instead of chipping.
uniform bool cloth = false;

// 0 whole to 1 no armor left.
instance uniform float hurt = 0.0;
// A round's mark: its middle in the piece's own space (at rest), and its
// radius in metres (0 none).
instance uniform vec4 mark0 = vec4(0.0);
instance uniform vec4 mark1 = vec4(0.0);
instance uniform vec4 mark2 = vec4(0.0);
instance uniform vec4 mark3 = vec4(0.0);

varying vec3 at;
varying vec3 tri_at;
varying vec3 tri_w;
varying float rim;

#include "res://assets/shaders/plate_wear.gdshaderinc"

// The three-way projection exactly as StandardMaterial3D makes it.
vec4 three(sampler2D tex) {
	return texture(tex, tri_at.xy) * tri_w.z + texture(tex, tri_at.xz) * tri_w.y
			+ texture(tex, tri_at.zy * vec2(-1.0, 1.0)) * tri_w.x;
}

void vertex() {
	at = rest_on ? CUSTOM0.xyz : VERTEX;
	// Red is how near an edge it is; white is a mesh with no colours.
	rim = COLOR.r * (1.0 - COLOR.g);
	TANGENT = vec3(0.0, 0.0, -1.0) * abs(NORMAL.x) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.y) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.z);
	TANGENT = normalize(TANGENT);
	BINORMAL = vec3(0.0, 1.0, 0.0) * abs(NORMAL.x) + vec3(0.0, 0.0, -1.0) * abs(NORMAL.y) + vec3(0.0, 1.0, 0.0) * abs(NORMAL.z);
	BINORMAL = normalize(BINORMAL);
	tri_w = pow(abs(NORMAL), vec3(10.0));
	tri_w /= dot(tri_w, vec3(1.0));
	tri_at = VERTEX * finish_scale * vec3(1.0, -1.0, 1.0);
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
	vec3 col = base_color.rgb;
	float r = rough;
	float m = metal;
	if (finish_on) {
		col *= three(finish_albedo).rgb;
		vec3 orm = three(finish_orm).rgb;
		r *= orm.g;
		m *= orm.b;
		AO = orm.r;
		float worn = three(chip_mask).r;
		NORMAL_MAP = mix(three(finish_normal).rgb, vec3(0.5, 0.5, 1.0), worn);
		col = mix(col, chip.rgb, worn * chip.a);
	}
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
}
