// A sculpted beast's hide (`tools/blender/creatures`, `ActorSkin._wear_creature_model`):
// colour, relief, roughness and lit freckles baked from the Blender sculpt,
// with a tiling detail of fine scales laid over it up close (too fine for
// the bake to carry) and fading with distance. The freckles breathe slowly,
// as the old hides' did. `flash` whitens it for a hit. View only.
shader_type spatial;
render_mode cull_back;

uniform sampler2D base_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec3 base_color : source_color = vec3(1.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
// Roughness in green, as glTF keeps it.
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
// What glows (the freckles), baked in the glow's own colour.
uniform sampler2D glow_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform float glow_energy = 2.2;
uniform sampler2D detail_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Detail tiles across the texture, how strong, and where it is gone (metres).
uniform float detail_tiles = 28.0;
uniform float detail_amount = 0.55;
uniform float detail_far = 9.0;
// A faint lit edge where the hide turns away, in the glow's colour.
uniform vec3 glow : source_color = vec3(0.5, 1.0, 0.65);
uniform float rim = 0.05;
uniform float flash = 0.0;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 c = texture(base_tex, UV).rgb * base_color;
	ALBEDO = mix(c, vec3(1.0), flash);
	ROUGHNESS = texture(rough_tex, UV).g;
	SPECULAR = 0.45;
	vec3 n = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	float near = 1.0 - smoothstep(detail_far * 0.4, detail_far, length(VERTEX));
	if (near > 0.0) {
		vec3 d = texture(detail_tex, UV * detail_tiles).rgb * 2.0 - 1.0;
		// Whiteout blend: the detail's slopes added to the bake's.
		n = normalize(vec3(n.xy + d.xy * detail_amount * near, n.z * d.z));
	}
	NORMAL_MAP = n * 0.5 + 0.5;
	float breathe = 0.7 + 0.3 * sin(TIME * 1.1 + hash2(floor(UV * 48.0)) * 6.283);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = texture(glow_tex, UV).rgb * glow_energy * breathe + glow * edge * rim + vec3(flash) * 1.5;
}
