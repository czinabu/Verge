shader_type spatial;
// A ring of a ring race's course (`RingView`, view only): a hoop of light in
// the course's colour, the same light as the start ring it begins at
// (`halo_ring.gdshader`), with pulses running round it. The mesh is a torus
// one metre round its middle, and the node's scale is the ring's size. Its
// tube is `tube` metres across whatever that size, and never thinner on
// screen than `least_pixels`, so a ring a hundred metres off is a steady
// line and not a broken one. Right by the eye it dims (`near_lit`), or going
// through one in first person would be a flash across the view.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float tube = 0.14;
uniform float least_pixels = 2.2;
uniform float glow = 2.6;
uniform float pulses = 8.0;
// Turns a second the pulses go round.
uniform float speed = 0.12;
instance uniform vec4 tint : source_color = vec4(0.25, 0.9, 1.0, 1.0);
uniform float near_from = 1.5;
uniform float near_full = 9.0;
uniform float near_lit = 0.25;
instance uniform float lit = 1.0;

varying float clear;

void vertex() {
	vec3 spine = normalize(vec3(VERTEX.x, 0.0, VERTEX.z));
	vec3 out_of = normalize(VERTEX - spine);
	float size = length(MODEL_MATRIX[0].xyz);
	float far = length((MODELVIEW_MATRIX * vec4(spine, 1.0)).xyz);
	float pixel = 2.0 * far / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	VERTEX = spine + out_of * max(tube, pixel * least_pixels) * 0.5 / size;
	clear = mix(near_lit, 1.0, smoothstep(near_from, near_full, far));
}

void fragment() {
	float round_t = fract(UV.x * pulses - TIME * speed * pulses);
	float pulse = 0.6 + 0.4 * smoothstep(0.7, 1.0, round_t) + 0.3 * smoothstep(0.0, 0.08, 0.08 - round_t);
	ALBEDO = tint.rgb * glow * pulse * lit * clear;
}
