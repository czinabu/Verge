shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
// Laid over a broken frame's yoke (`plate_wear.gd`), which is drawn in the
// weathered gear shader: the same char and splits its plates get.

#include "res://assets/shaders/plate_wear.gdshaderinc"

varying vec3 at;

void vertex() {
	at = CUSTOM0.xyz;
}

void fragment() {
	float n = grain(at * 70.0) * 0.6 + grain(at * 190.0) * 0.4;
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	ALPHA = max(char_over(at, n) * 0.8, splits(at + (n - 0.5) * 0.006, 13.0, 0.0011) * 0.85);
}
