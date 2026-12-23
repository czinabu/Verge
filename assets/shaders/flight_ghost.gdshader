// A flight drill's ghost (`FlightDrills`): a body drawn as a faint edge of
// light and nothing inside it, gone when it is close to the eye, so it never
// stands between you and where you are flying.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.6, 0.95, 1.0, 1.0);
uniform float strength = 0.35;
// Metres from the eye at which it starts to show, and shows in full.
uniform float near_from = 2.5;
uniform float near_full = 7.0;

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	float clear = smoothstep(near_from, near_full, length(VERTEX));
	ALBEDO = tint.rgb * (0.12 + edge) * strength * clear;
	ALPHA = 1.0;
}
