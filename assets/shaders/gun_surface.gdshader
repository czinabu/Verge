shader_type spatial;
// Our own guns and their attachments (`Look.gun_surface`): the paint in the
// vertices (sRGB, alpha says what the part is made of), worn through to what
// is under it on the corners, dirty in the seams, with the gun's stencilled
// markings and a fine grain that runs along the gun. The meshes and the
// atlas come from `tools/blender/gunskin.py`, the grain from
// `tools/materials/gun_detail.py`.

// The gun's own atlas (UV2): red near a corner, green open to the air, blue
// its markings as a distance field.
uniform sampler2D wear_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
// Brushed metal, stippled polymer, smooth paint, pitted scrap (UV, metres):
// red and green a normal, blue shade, alpha where a finish wears first.
uniform sampler2DArray detail_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// How much of the finish is gone: 0 as issued, 1 a wreck.
uniform float wear = 0.5;
// How much dirt sits in the seams and dulls the open faces.
uniform float grime = 0.5;
uniform vec3 mark_color : source_color = vec3(0.78, 0.76, 0.7);
// Metres a square of the grain spans.
uniform float tile = 0.1;
// The "Fine surface detail on gear" setting (`Look.set_gear_detail`): off,
// a gun is its flat colours, which sample nothing.
global uniform float gear_detail = 1.0;

// By what a part is made of (`gunskin.KINDS`): Metal, Polymer, Shell,
// Steel, Rubber, Accent, Scrap, Rust, Tape.
const int KINDS = 9;
const float METAL[KINDS] = { 0.85, 0.0, 0.05, 1.0, 0.0, 0.0, 0.7, 0.3, 0.0 };
const float ROUGH[KINDS] = { 0.38, 0.62, 0.5, 0.28, 0.85, 0.45, 0.6, 0.85, 0.95 };
// Which square of the grain, how deep it is, how many times finer.
const float GRAIN[KINDS] = { 0.0, 1.0, 2.0, 0.0, 1.0, 2.0, 3.0, 3.0, 1.0 };
const float BUMP[KINDS] = { 0.7, 0.8, 0.8, 0.9, 1.2, 0.8, 0.8, 1.0, 1.3 };
const float FINER[KINDS] = { 1.0, 1.0, 1.0, 1.0, 0.7, 1.0, 1.0, 1.0, 0.6 };
// How easily it wears through, and what shows there: its colour (linear),
// metal and roughness.
const float EASE[KINDS] = { 0.95, 0.62, 1.0, 0.8, 0.45, 1.0, 0.9, 0.75, 0.4 };
const vec3 UNDER[KINDS] = { vec3(0.15, 0.155, 0.165), vec3(0.25, 0.25, 0.21), vec3(0.33, 0.33, 0.33), vec3(0.62, 0.62, 0.63),
		vec3(0.055, 0.055, 0.057), vec3(0.42, 0.42, 0.42), vec3(0.34, 0.33, 0.31), vec3(0.24, 0.22, 0.2), vec3(0.09, 0.085, 0.07) };
const float UNDER_METAL[KINDS] = { 0.95, 0.0, 0.9, 1.0, 0.0, 0.9, 0.9, 0.8, 0.0 };
const float UNDER_ROUGH[KINDS] = { 0.38, 0.45, 0.42, 0.28, 0.6, 0.42, 0.36, 0.5, 0.8 };

varying flat int kind;
varying vec3 paint;

void vertex() {
	kind = clamp(int(COLOR.a * 16.0), 0, KINDS - 1);
	paint = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	vec3 col = paint;
	float rough = ROUGH[kind];
	float metal = METAL[kind];
	if (gear_detail > 0.5) {
		vec3 own = texture(wear_map, UV2).rgb;
		vec2 at = UV / tile;
		vec4 fine = texture(detail_map, vec3(at * FINER[kind], GRAIN[kind]));
		// The same noise far wider: whole stretches of a corner hold their
		// paint, others lose it, and no two faces repeat.
		float broad = texture(detail_map, vec3(at * 0.17 + 0.31, 2.0)).a;

		// Shade: each part a little uneven, never one flat colour.
		col *= 1.0 + (fine.b - 0.5) * 1.1 + (broad - 0.5) * 0.07;
		rough = clamp(rough + (0.5 - fine.b) * 0.7 + (broad - 0.5) * 0.18, 0.08, 1.0);

		// Markings, before the wear so they wear off with the paint.
		float soft = max(fwidth(own.b), 0.02);
		float mark = smoothstep(0.5 - soft, 0.5 + soft, own.b) * step(0.05, own.b) * smoothstep(0.0, 0.06, fine.a);
		col = mix(col, mark_color, mark * 0.85);
		rough = mix(rough, 0.6, mark);
		metal *= 1.0 - mark;

		// Bare where hands, slings and walls rub: the corners, in bites.
		float rub = pow(own.r, 2.5) + (broad - 0.5) * 0.3 + (fine.a - 0.5) * 0.3 - mix(1.3, 0.55, wear * EASE[kind]);
		float bare = smoothstep(0.0, 0.09, rub);
		// and thinned just inside them, where the finish only shines.
		float thin = smoothstep(-0.4, 0.05, rub) * (1.0 - bare);
		col = mix(col, UNDER[kind] * (0.75 + 0.5 * fine.b), bare);
		col = mix(col, UNDER[kind], thin * 0.12);
		rough = mix(rough - thin * 0.1, UNDER_ROUGH[kind] + (0.5 - fine.b) * 0.3, bare);
		metal = mix(metal, UNDER_METAL[kind], bare);

		// Dirt: thick in the seams, a thin uneven film over the rest.
		float seam = (1.0 - own.g) * (0.65 + 0.7 * fine.a);
		float film = smoothstep(0.55, 1.0, broad) * 0.08;
		float dirt = clamp((seam * 1.3 + film) * grime, 0.0, 0.85) * (1.0 - bare * 0.7);
		col = mix(col, vec3(0.034, 0.029, 0.023), dirt);
		rough = mix(rough, 0.92, dirt);
		metal *= 1.0 - dirt * 0.8;

		NORMAL_MAP = vec3(fine.rg, 1.0);
		NORMAL_MAP_DEPTH = BUMP[kind] * (1.0 - bare * 0.5);
		AO = mix(1.0, own.g, 0.7);
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.2, 1.0);
	METALLIC = metal;
	SPECULAR = 0.5;
}
