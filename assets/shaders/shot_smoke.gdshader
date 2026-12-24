shader_type spatial;
// `ShotFx`'s smoke and dust: soft puffs turned to the camera. The
// transform's X column's length is the radius, CUSTOM.x its turn, CUSTOM.y
// a seed that picks its picture (`assets/textures/fx/puff.png`). COLOR is the colour, alpha how thick.
// Lit only by a flat share of the sky (`light`), so it costs no lights.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/blast_book.gdshaderinc"

uniform float light = 1.0;
uniform sampler2DArray puffs : filter_linear_mipmap, repeat_disable;

varying vec4 tint;
varying flat vec2 shape;

void vertex() {
	// The billow fills about two thirds of its picture.
	float size = length(MODEL_MATRIX[0].xyz) * 1.45;
	float turn = INSTANCE_CUSTOM.x;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0 * size;
	vec3 p = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y;
	tint = COLOR;
	shape = INSTANCE_CUSTOM.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec4 texel = texture(puffs, vec3(UV, floor(shape.y * 15.99)));
	float lit = blast_lit(texel, vec2(sin(shape.x), cos(shape.x)));
	ALBEDO = tint.rgb * light * mix(0.7, 1.25, lit);
	ALPHA = texel.a * tint.a;
}
