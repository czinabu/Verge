shader_type spatial;
// A heavy shell's cloud (`ShellView.blast_cloud`): cards that stand upright
// and turn to the camera, all played by one `age` in seconds. A card's X
// column's length is its whole width, CUSTOM.x a seed, .y what it is (0 a
// billow of smoke, 1 the filmed eruption, 2 thrown earth), .z how fast it
// rises, .w how long it lasts; COLOR its smoke's colour, the fire's own for
// the eruption. Lit by the world at its corners. View only.
render_mode blend_mix, cull_disabled, depth_draw_never, vertex_lighting, specular_disabled, diffuse_lambert_wrap, shadows_disabled, skip_vertex_transform;

#include "res://assets/shaders/blast_book.gdshaderinc"

uniform float age = 0.0;
// How much slower than a shell on the field it all goes.
uniform float slow = 1.0;
uniform vec3 centre;
uniform vec3 soot = vec3(0.075, 0.056, 0.044);
uniform sampler2DArray puffs : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray fire : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray earth : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec4 tint;
varying flat vec4 card;
varying flat vec2 up_on_card;
varying flat float fade;
varying flat float size;

void vertex() {
	tint = COLOR;
	card = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz;
	size = length(MODEL_MATRIX[0].xyz);
	float t = age / slow;
	float turn = 0.0;
	if (card.y < 0.5) {
		// Billows roll out from the heart, and the column's show as the
		// fireball they come from burns out.
		float out_there = 1.0 - exp(-t * 2.2);
		at = mix(centre, at, out_there) + vec3(0.0, age * card.z, 0.0);
		size *= (0.35 + 0.65 * out_there) * (1.0 + t * 0.045);
		turn = (card.x - 0.5) * (5.0 + t * 0.12);
		fade = smoothstep(0.35, 1.4, t) * (1.0 - smoothstep(card.w * 0.4, card.w, age));
	} else {
		fade = 1.0 - smoothstep(card.w * 0.6, card.w, age);
	}
	up_on_card = vec2(sin(turn), cos(turn));
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec3 middle = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.02, 0.0));
	vec3 right = normalize(cross(up, normalize(-middle)));
	// Not showing yet, or spent, a card draws nothing at all.
	VERTEX = (middle + right * q.x + up * q.y) * step(0.001, fade);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.35));
}

void fragment() {
	bool turned = card.x > 0.5;
	vec4 texel;
	float lit;
	vec3 smoke = tint.rgb;
	if (card.y < 0.5) {
		texel = texture(puffs, vec3(UV, floor(card.x * 15.99)));
		lit = blast_lit(texel, up_on_card);
	} else {
		vec2 uv = vec2(turned ? 1.0 - UV.x : UV.x, UV.y);
		float at = pow(clamp(age / card.w, 0.0, 1.0), card.y < 1.5 ? 0.62 : 0.8);
		if (card.y < 1.5) {
			texel = blast_frame(fire, uv, at, 64.0);
			EMISSION = blast_fire(texel.b, tint.rgb);
			smoke = soot * blast_soot(texel.b);
		} else {
			texel = blast_frame(earth, uv, at, 32.0);
		}
		lit = 0.75 * texel.r + 0.25 * (turned ? 1.0 - texel.g : texel.g);
	}
	// Soft where it meets the ground or a wall.
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float soft = smoothstep(0.0, (card.y > 1.5 ? 0.03 : 0.08) * size, VERTEX.z - behind.z / behind.w);
	soft *= smoothstep(0.5, 4.0, -VERTEX.z);
	ALBEDO = smoke * mix(0.35, 1.9, lit);
	ALPHA = texel.a * tint.a * fade * soft;
}
