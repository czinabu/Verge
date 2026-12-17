shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// Two strands of light climbing the recessed face of each spire panel.
void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = UV.y;
	float wave = sin(y * 0.27 - TIME * 0.55);
	float a = abs(x - 0.52 * wave);
	float b = abs(x + 0.52 * wave);
	vec3 cyan = vec3(0.16, 0.83, 1.0);
	vec3 violet = vec3(0.52, 0.34, 1.0);
	vec3 light = cyan * (exp(-a * 4.0) + 1.7 * exp(-a * 32.0));
	light += violet * (exp(-b * 5.0) + exp(-b * 28.0));
	ALBEDO = light + cyan * 0.13;
	ALPHA = (1.0 - smoothstep(0.78, 1.0, abs(x))) * smoothstep(6.0, 7.5, y);
}
