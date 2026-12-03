shader_type spatial;
// `ShotFx`'s smoke and dust: soft puffs turned to the camera. The
// transform's X column's length is the radius, CUSTOM.x its turn, CUSTOM.y
// a seed that picks its billows. COLOR is the colour, alpha how thick.
// Lit only by a flat share of the sky (`light`), so it costs no lights.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float light = 1.0;

varying vec4 tint;
varying vec2 shape;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = INSTANCE_CUSTOM.x;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0 * size;
	vec3 p = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y;
	tint = COLOR;
	shape = INSTANCE_CUSTOM.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	vec2 seed = vec2(shape.y * 17.0, shape.y * 31.0);
	float n = noise(UV * 4.0 + seed) * 0.6 + noise(UV * 9.0 - seed) * 0.4;
	float r = length(c) + (n - 0.5) * 0.55;
	float puff = 1.0 - smoothstep(0.25, 0.95, r);
	ALBEDO = tint.rgb * light * mix(0.8, 1.1, n);
	ALPHA = puff * tint.a;
}
