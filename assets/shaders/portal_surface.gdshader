shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// A portal's surface you walk through (`PortalVeil`, the base's door): a
// sheet of moving light in the portal's colour that, as you step in, turns
// into the lane between worlds (`lane`, the view between places' own
// viewport, read at the screen's place with the same edge and flare as
// `gate_transit.gdshader`). Once the camera is at the surface it shows the
// view between places pixel for pixel, so going through it is no cut.
// `oval` shapes it as an upright oval with a soft lit edge; otherwise it
// fills its sheet.

uniform sampler2D lane : source_color, filter_linear;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.3);
// 0 the portal's own light, 1 the lane.
uniform float lane_mix = 0.0;
uniform float flare = 0.0;
// How bright the flare burns (`GameSettings.portal_flash`): 1 as made, 0 none.
uniform float flash = 1.0;
uniform float focus = 0.65;
uniform bool oval = true;
// How bright the idle surface is.
uniform float glow = 1.0;
// Laid over a portal with a look of its own (a squad portal's disc): it fades
// in over that look as it turns into the lane.
uniform bool over = false;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = oval ? length(p) : max(abs(p.x), abs(p.y));
	float mask = oval ? 1.0 - smoothstep(0.94, 1.0, r) : 1.0;

	// Its own light: slow swirling bands drawn in toward the middle.
	float angle = atan(p.y, p.x);
	float swirl = noise(vec2(angle * 2.5 + TIME * 0.6 + r * 3.0, r * 4.0 - TIME * 1.3));
	swirl += 0.5 * noise(vec2(angle * 5.0 - TIME * 0.9, r * 9.0 - TIME * 2.1));
	// Never below 0: the sheet's corners are past it, and a power of a
	// negative number drew them black.
	float depth = max(1.0 - r * 0.85, 0.0);
	vec3 own = tint * (0.25 + 0.9 * swirl * depth) + vec3(pow(depth, 6.0) * 0.9);
	own *= glow;

	vec3 seen = texture(lane, SCREEN_UV).rgb;
	float edge = smoothstep(0.32, 1.05, length((SCREEN_UV - 0.5) * vec2(1.6, 1.0)));
	seen *= 1.0 - edge * focus;
	float middle = 1.0 - smoothstep(0.0, 0.9, length((SCREEN_UV - 0.5) * vec2(1.6, 1.0)));
	vec3 burn = tint * (0.7 + middle * 0.8) + vec3(0.35 + middle * 0.4);
	seen = mix(seen, burn, clamp(flare * (0.55 + middle * 0.45), 0.0, 1.0));
	// Softened by the player's setting: the flare still covers the change of
	// place, but in the dark instead of in a flash.
	seen *= 1.0 - (1.0 - flash) * 0.93 * clamp(flare * 1.5, 0.0, 1.0);

	vec3 col = mix(own, seen, lane_mix);
	// The edge burns in the portal's light, less once the lane fills it.
	float rim = oval ? exp(-pow((r - 0.95) / 0.035, 2.0)) : 0.0;
	col += (tint * 2.0 + vec3(0.3)) * rim * (1.0 - lane_mix * 0.5) * mix(mix(1.0, 0.35, lane_mix), 1.0, flash);
	ALBEDO = col;
	ALPHA = clamp(mask + rim, 0.0, 1.0) * (over ? smoothstep(0.0, 0.5, lane_mix) : 1.0);
}
