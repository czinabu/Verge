shader_type spatial;
// A real bot far off, drawn as a baked copy (core/visual/far_bodies.gd,
// core/visual/pose_baker.gd): its colour is baked into the vertices (sRGB),
// lit and fogged like the body it stands in for. Bodies alike but for
// their clothes and skin share one bake, each drawn in its own: the vertex
// alpha says what a vertex is (`PoseBaker.SKIN_MARK` 1/3 bare skin, whose
// red is then the texture's own brightness; `SUIT_MARK` 2/3 the undersuit;
// `LEGS_MARK` 1 the undersuit on the legs; 0 anything else), and the
// instance's custom data carries this body's suit top, legs and skin tone,
// each sRGB packed as 1 + r * 65536 + g * 256 + b, 0 for none
// (`ActorSkin.far_colours`). Bare skin is worked out as the character
// shader does it (`character.gdshader`, `SKIN_SATURATION` and
// `SKIN_BRIGHTNESS`).
render_mode cull_back, depth_draw_opaque;

varying vec3 top;
varying vec3 legs;
varying vec3 skin;
varying vec3 has;

vec3 unpack(float packed) {
	float p = max(packed - 1.0, 0.0);
	return vec3(floor(p / 65536.0), mod(floor(p / 256.0), 256.0), mod(p, 256.0)) / 255.0;
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	top = unpack(INSTANCE_CUSTOM.r);
	legs = unpack(INSTANCE_CUSTOM.g);
	skin = to_linear(unpack(INSTANCE_CUSTOM.b));
	has = step(vec3(0.5), INSTANCE_CUSTOM.rgb);
}

void fragment() {
	vec3 c = to_linear(COLOR.rgb);
	if (COLOR.a > 0.83) {
		c = mix(c, to_linear(legs), has.g);
	} else if (COLOR.a > 0.5) {
		c = mix(c, to_linear(top), has.r);
	} else if (COLOR.a > 0.17) {
		vec3 tone = has.b > 0.5 ? skin : vec3(0.5, 0.36, 0.27);
		vec3 lit = tone * (0.45 + 1.1 * COLOR.r);
		float l = dot(lit, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(l), lit, 0.85) * 0.82;
	}
	ALBEDO = c;
	ROUGHNESS = 0.8;
	METALLIC = 0.05;
}
