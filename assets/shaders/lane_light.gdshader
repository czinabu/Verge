shader_type spatial;
// The light at the end of the lane between worlds (`TitleBackdrop`): a soft
// round glow in the light of the world the trip leads to, laid over the far
// end so the window onto that world sits in a blaze. Added to what is
// behind it, unshaded and bright enough for the lane's glow to bloom it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 light : source_color = vec3(1.0, 0.8, 0.6);
uniform float energy = 2.0;
// Width over height of the quad, so the glow stays round.
uniform float aspect = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float r = length(p);
	// A bright core fading out in a long soft falloff.
	float glow = exp(-r * 3.2) * 0.9 + exp(-r * 9.0) * 1.4;
	// Gone to nothing before the quad's edge, so it never shows as a square.
	glow *= 1.0 - smoothstep(0.45, 0.98, r);
	ALBEDO = light * glow * energy;
}
