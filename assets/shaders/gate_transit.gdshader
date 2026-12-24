shader_type canvas_item;
// The view between places (`GateLook.transit`, `Main._fade_travel`): the
// lane between worlds (`TitleBackdrop`, the start screen's own lane, drawn
// into `lane`), with a flare in the destination's gate colour over it. The
// flare marks the step in and, as the trip lands and the lane jumps, burns
// up to clear onto the world. Its opacity is the rect's colour alpha.

uniform sampler2D lane : source_color, filter_linear;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.3);
// 0 for none, 1 for the full flare.
uniform float flare = 0.0;
// How bright the flare burns (`GameSettings.portal_flash`): 1 as made, 0 none.
uniform float flash = 1.0;
// How much the edges of the view are drawn in to the lane's middle, so the
// eye goes down it to where the trip leads.
uniform float focus = 0.65;

void fragment() {
	vec3 col = texture(lane, UV).rgb;
	float edge = smoothstep(0.32, 1.05, length((UV - 0.5) * vec2(1.6, 1.0)));
	col *= 1.0 - edge * focus;
	// The flare is brightest down the middle of the lane, where it leads.
	float middle = 1.0 - smoothstep(0.0, 0.9, length((UV - 0.5) * vec2(1.6, 1.0)));
	// A soft wash in the destination's colour with only a hint of white, and
	// never quite opaque, so the step in is not a blinding flash.
	vec3 burn = tint * (0.55 + middle * 0.45) + vec3(0.06 + middle * 0.1);
	col = mix(col, burn, clamp(flare * (0.5 + middle * 0.35), 0.0, 0.7));
	// Softened by the player's setting: the flare still covers the change of
	// place, but in the dark instead of in a flash.
	// (Drawn on the canvas, whose colours are already bent for the screen,
	// so the same softening is bent too.)
	col *= pow(1.0 - (1.0 - flash) * 0.93 * clamp(flare * 1.5, 0.0, 1.0), 0.4545);
	COLOR = vec4(col, COLOR.a);
}
