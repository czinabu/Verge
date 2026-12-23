shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The air a blade's edge has just cut (`core/visual/blade_trail.gd`): thin
// and pale, brightest right behind the edge and gone in a tenth of a second.
// UV.x is how old that part is (0 at the blade, 1 gone), UV.y runs from the
// inner end of the edge (0) to the tip (1); COLOR.a is how fast it went.

uniform vec3 tint : source_color = vec3(0.86, 0.91, 0.96);
uniform vec3 energy_color : source_color = vec3(0.3, 0.85, 1.0);
// How much of the energy's colour is in it, how thick it is at most and how
// bright the line the tip leaves.
uniform float colored = 0.12;
uniform float body = 0.3;
uniform float tip_line = 0.6;

void fragment() {
	float left = 1.0 - clamp(UV.x, 0.0, 1.0);
	float sheet = smoothstep(0.0, 1.0, UV.y) * left * left * body;
	float line = smoothstep(0.86, 0.97, UV.y) * (1.0 - smoothstep(0.985, 1.0, UV.y)) * left * tip_line;
	ALBEDO = mix(tint, energy_color * 1.3, colored) * (1.0 + line * 0.6);
	ALPHA = clamp((sheet + line) * COLOR.a, 0.0, 1.0);
}
