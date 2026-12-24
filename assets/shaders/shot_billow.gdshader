shader_type spatial;
// `ShotFx`'s heavy smoke, what an explosion leaves: laid out as `shot_smoke`
// (the transform's X column's length is the radius, CUSTOM.x its turn,
// CUSTOM.y a seed, COLOR linear, alpha how thick), but lit by the world like
// `shot_dust` and soft where it meets something.
render_mode blend_mix, cull_disabled, depth_draw_never, vertex_lighting, specular_disabled, diffuse_lambert_wrap, skip_vertex_transform;

#include "res://assets/shaders/blast_book.gdshaderinc"

uniform sampler2DArray puffs : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec4 tint;
varying flat vec4 how;
varying float size;

void vertex() {
	// The billow fills about two thirds of its picture.
	size = length(MODEL_MATRIX[0].xyz) * 1.45;
	float turn = INSTANCE_CUSTOM.x;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0 * size;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(q, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.35));
	tint = COLOR;
	how = vec4(sin(turn), cos(turn), floor(INSTANCE_CUSTOM.y * 15.99), 0.0);
}

void fragment() {
	vec4 texel = texture(puffs, vec3(UV, how.z));
	float lit = blast_lit(texel, how.xy);
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float soft = smoothstep(0.0, 0.3 * size, VERTEX.z - behind.z / behind.w);
	soft *= smoothstep(0.4, 2.2, -VERTEX.z);
	ALBEDO = min(tint.rgb * mix(0.35, 1.9, lit), vec3(1.0));
	ALPHA = texel.a * tint.a * soft;
}
