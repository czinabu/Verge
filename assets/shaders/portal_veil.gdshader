shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A portal's way through, out in the world (`PortalVeil`): a sheet that
// shows the lane between worlds (`lane`, the same viewport the view between
// places draws) as if through a hole in the air. Read at the screen's own
// place, with the same edge and flare as `gate_transit.gdshader`, so the
// moment the sheet fills the view it is the view between places, pixel for
// pixel, and the hand-over to it (or from it) is no cut.
//
// `mode` 0, the way in: the lane shows inside a disc of `radius` (in the
// sheet's UV, from its middle), a lit rim round it. `mode` 1, the way out:
// the lane shows everywhere but inside the disc, where the world is seen.

uniform sampler2D lane : source_color, filter_linear;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.3);
uniform float flare = 0.0;
// How bright the flare burns (`GameSettings.portal_flash`): 1 as made, 0 none.
uniform float flash = 1.0;
uniform float focus = 0.65;
uniform float radius = 0.2;
uniform int mode = 0;
// The rim's width, a share of the radius.
uniform float rim = 0.035;
uniform float time_offset = 0.0;

void fragment() {
	vec2 from_middle = UV - 0.5;
	float r = length(from_middle);
	// A slow swirl along the rim, so the hole reads as moving light.
	float angle = atan(from_middle.y, from_middle.x);
	float wobble = 1.0 + 0.008 * sin(angle * 7.0 + TIME * 3.0 + time_offset) + 0.005 * sin(angle * 13.0 - TIME * 5.0);
	float edge_r = radius * wobble;
	float inside = 1.0 - smoothstep(edge_r - 0.0015, edge_r + 0.0015, r);
	float shown = mode == 0 ? inside : 1.0 - inside;

	vec3 col = texture(lane, SCREEN_UV).rgb;
	float edge = smoothstep(0.32, 1.05, length((SCREEN_UV - 0.5) * vec2(1.6, 1.0)));
	col *= 1.0 - edge * focus;
	float middle = 1.0 - smoothstep(0.0, 0.9, length((SCREEN_UV - 0.5) * vec2(1.6, 1.0)));
	vec3 burn = tint * (0.7 + middle * 0.8) + vec3(0.35 + middle * 0.4);
	col = mix(col, burn, clamp(flare * (0.55 + middle * 0.45), 0.0, 1.0));
	// Softened by the player's setting: the flare still covers the change of
	// place, but in the dark instead of in a flash.
	col *= 1.0 - (1.0 - flash) * 0.93 * clamp(flare * 1.5, 0.0, 1.0);

	// The rim: a band of the destination's light on the hole's edge, bright
	// at the edge and fading off on both sides.
	float band = max(edge_r * rim, 0.002);
	float glow = exp(-pow((r - edge_r) / band, 2.0));
	vec3 rim_col = (tint * 1.8 + vec3(0.15)) * mix(0.35, 1.0, flash);
	// Outside what is shown only the rim's own light, fading off.
	ALBEDO = mix(col, rim_col, glow * (1.0 - shown * 0.4));
	ALPHA = clamp(max(shown, glow * 0.85), 0.0, 1.0);
}
