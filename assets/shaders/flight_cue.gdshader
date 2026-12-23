// The flight cue (`FlightCue`): thin lines of light over a dark edge, drawn
// over what stands before it, or a slope near your feet hides it. UV.x runs -1 to 1 across a line.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

void fragment() {
	float off = abs(UV.x);
	float line = 1.0 - smoothstep(0.55, 0.7, off);
	float dark = 1.0 - smoothstep(0.7, 1.0, off);
	ALBEDO = COLOR.rgb * line;
	ALPHA = max(line, dark * 0.5) * COLOR.a;
}
