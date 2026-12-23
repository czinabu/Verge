// The flight ribbon (`FlightRibbon`): two thin rails of light along the way
// your momentum takes you, a faint pane between them, and chevrons running
// along the lit stretch, where a rig's timing window is open. In the world
// like anything else, so what stands before it hides it.
//
// UV.x runs -1 to 1 across the strip, UV.y the metres along it. UV2.x is the
// half width (m) there, UV2.y how lit it is (2: the
// white of a hit), COLOR.a how much of it shows.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 ink : source_color = vec3(0.45, 0.95, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.72, 0.22);
uniform vec3 shade : source_color = vec3(0.0, 0.04, 0.07);
// 1 as a window is hit, falling to 0: a white pulse running out along it.
uniform float flash = 0.0;
uniform float rail = 0.028;
uniform float glow = 1.6;

void fragment() {
	float across = abs(UV.x) * UV2.x;
	float lit = clamp(UV2.y, 0.0, 1.0);
	// At least a pixel or so wide far off.
	float thin = max(rail * (1.0 + lit), fwidth(UV.x * UV2.x) * 1.3);
	float edge = UV2.x - thin * 2.0;
	float off = abs(across - max(edge, 0.0));
	float line = 1.0 - smoothstep(thin * 0.5, thin, off);
	float dark = 1.0 - smoothstep(thin, thin * 2.4, off);
	float inside = 1.0 - step(edge, across);
	float along = UV.y - TIME * 6.0 + across * 1.6;
	float chevron = smoothstep(0.55, 0.62, fract(along * 0.8)) * inside * lit;
	float pane = inside * mix(0.07, 0.24, lit);
	vec3 tint = mix(mix(ink, hot, lit), vec3(1.0), clamp(UV2.y - 1.0, 0.0, 1.0));
	float front = (1.0 - flash) * 30.0;
	float pulse = step(0.001, flash) * exp(-pow((UV.y - front) * 0.22, 2.0)) * min(flash * 3.0, 1.0);
	float bright = clamp(max(line, chevron * 0.85), 0.0, 1.0);
	float show = max(max(bright, pane), pulse * max(inside * 0.3, line));
	float alpha = max(show, dark * 0.65);
	tint = mix(tint, vec3(1.0), pulse);
	ALBEDO = mix(shade, tint * mix(1.0, glow, max(lit, pulse)), clamp(show / max(alpha, 0.001), 0.0, 1.0));
	ALPHA = alpha * COLOR.a;
}
