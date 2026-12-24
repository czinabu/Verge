shader_type spatial;
// `ShotFx`'s explosions: a filmed burst (`blast_book.gdshaderinc`) on a card
// that stands upright and turns to the camera. The transform's X column's
// length is half its width, CUSTOM.x how far through it is, CUSTOM.y a seed
// (which way round it is), CUSTOM.z how far down it the ground lies (0 none). COLOR is the
// fire's colour, alpha how thick; without `burns`, the smoke's own.
render_mode blend_mix, cull_disabled, depth_draw_never, vertex_lighting, specular_disabled, diffuse_lambert_wrap, skip_vertex_transform;

#include "res://assets/shaders/blast_book.gdshaderinc"

uniform sampler2DArray book : filter_linear_mipmap, repeat_disable;
uniform float frames = 64.0;
uniform bool burns = true;
uniform vec3 soot = vec3(0.09, 0.074, 0.063);
// Where in its life it starts to thin out.
uniform float thins = 0.5;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec4 tint;
varying flat vec4 how;
varying float size;

void vertex() {
	size = length(MODEL_MATRIX[0].xyz);
	vec2 q = VERTEX.xy * 2.0 * size;
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Upright in the world as far as the camera's tilt allows.
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * vec3(1.0, 1.0, 0.35) + vec3(0.0, 0.02, 0.0));
	vec3 right = normalize(cross(up, normalize(-middle)));
	VERTEX = middle + right * q.x + up * q.y;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.35));
	tint = COLOR;
	how = INSTANCE_CUSTOM;
}

void fragment() {
	bool turned = how.y > 0.5;
	vec2 uv = vec2(turned ? 1.0 - UV.x : UV.x, UV.y);
	// Fast as it bursts, slower as it hangs.
	vec4 texel = blast_frame(book, uv, pow(how.x, 0.62), frames);
	float lit = 0.75 * texel.r + 0.25 * (turned ? 1.0 - texel.g : texel.g);
	// Soft where it meets the ground, a wall or a body.
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float soft = smoothstep(0.0, 0.16 * size, VERTEX.z - behind.z / behind.w);
	if (how.z > 0.0) {
		soft *= smoothstep(-0.01, 0.14, how.z - UV.y);
	}
	// And thin right at the eyes.
	soft *= smoothstep(0.4, 2.2, -VERTEX.z);
	ALBEDO = (burns ? soot : tint.rgb) * mix(0.35, 1.9, lit) * (burns ? blast_soot(texel.b) : 1.0);
	if (burns) {
		EMISSION = blast_fire(texel.b, tint.rgb);
	}
	ALPHA = texel.a * tint.a * soft * (1.0 - smoothstep(thins, 1.0, how.x));
}
