shader_type spatial;
// `ShotFx`'s glows: the bloom at a muzzle, a struck spot's flash, sparks
// seen end on, a rail's spiral motes and an exhaust's fire. A quad turned
// to face the camera; its transform's X column's length is its radius,
// CUSTOM.x its turn (radians) and CUSTOM.y how star-shaped it is (0 round,
// 1 a four-point glint). COLOR is the colour, alpha the brightness.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

varying vec4 tint;
varying vec2 shape;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = INSTANCE_CUSTOM.x;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0 * size;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 p = MODEL_MATRIX[3].xyz + right * q.x + up * q.y;
	tint = COLOR;
	shape = INSTANCE_CUSTOM.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float r = length(c);
	float round_glow = exp(-r * r * 6.0) + exp(-r * 18.0) * 0.6;
	float star = exp(-abs(c.x) * 22.0) * (1.0 - smoothstep(0.0, 1.0, abs(c.y)))
			+ exp(-abs(c.y) * 22.0) * (1.0 - smoothstep(0.0, 1.0, abs(c.x)));
	float g = mix(round_glow, round_glow * 0.6 + star, shape.y) * (1.0 - smoothstep(0.8, 1.0, r));
	vec3 hot = mix(tint.rgb, vec3(1.0), clamp(exp(-r * 10.0), 0.0, 1.0) * 0.8);
	ALBEDO = hot * g * tint.a;
}
