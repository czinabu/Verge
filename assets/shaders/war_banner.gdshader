shader_type spatial;
// The cloth of an army's banner, hung beside the War Room's screen for the
// week after it wins (`WarRoom._hang_banners`): the army's colour with a pale
// border, its device in the upper half and a swallowtail foot, stirring a
// little. Matte, with a touch of its own light so it reads at night.
render_mode cull_disabled, specular_disabled;

uniform vec3 color : source_color = vec3(0.3, 0.45, 0.7);
// 0 a plain bar, 1 chevrons, 2 waves (`WorldDef.faction_emblem`).
uniform int emblem = 0;
// The cloth's width over its height.
uniform float aspect = 0.28;
uniform float glow = 0.8;

varying float fold;

void vertex() {
	float hang = UV.y;
	float phase = NODE_POSITION_WORLD.x * 0.7;
	fold = sin(UV.x * 17.0 + hang * 1.5 + phase + sin(TIME * 0.6 + phase) * 0.6);
	VERTEX.z += (fold * 0.05 + sin(hang * 5.0 - TIME * 1.3 + phase) * 0.09) * hang;
}

// 1 on a line `half_wide` either side of 0, soft over a pixel.
float line(float d, float half_wide) {
	float soft = max(fwidth(d), 0.0005);
	return 1.0 - smoothstep(half_wide - soft, half_wide + soft, abs(d));
}

void fragment() {
	// x across (-0.5 to 0.5), y down, both in banner widths.
	vec2 p = vec2(UV.x - 0.5, UV.y / aspect);
	float tall = 1.0 / aspect;
	// The swallowtail: the foot is cut up in the middle.
	float foot = tall - 0.55 * (1.0 - abs(p.x) * 2.0);
	if (p.y > foot) {
		discard;
	}
	float edge = min(min(0.5 - abs(p.x), p.y), (foot - p.y) * 0.67);
	float pale = line(edge - 0.07, 0.014);
	vec2 e = p - vec2(0.0, 1.15);
	float inside = step(abs(e.x), 0.3);
	if (emblem == 1) {
		for (int i = 0; i < 3; i++) {
			pale = max(pale, inside * line(e.y - abs(e.x) * 0.75 - (float(i) - 1.4) * 0.26, 0.06));
		}
	} else if (emblem == 2) {
		for (int i = 0; i < 3; i++) {
			pale = max(pale, inside * line(e.y - sin(e.x * 15.7) * 0.07 - (float(i) - 1.0) * 0.26, 0.05));
		}
	} else {
		pale = max(pale, inside * line(e.y, 0.09));
	}
	vec3 cloth = color * mix(0.42, 0.62, 0.5 + 0.5 * fold);
	cloth *= mix(1.0, 0.72, UV.y);
	vec3 shown = mix(cloth, vec3(0.8, 0.77, 0.7) * mix(0.8, 1.0, 0.5 + 0.5 * fold), pale);
	ALBEDO = shown;
	ROUGHNESS = 0.95;
	EMISSION = shown * glow;
}
