shader_type spatial;
// The Concourse spire's halo rings, its turning crest and the flight club's
// start ring (`worlds/plaza/plaza_dress.gd` `spire_halos`, view only): light,
// not things. Pulses run round each ring (UV.x goes once round it), and a
// ribbon (`ribbon` on) fades at its top and bottom edges (UV.y) with fine
// scan lines. With `tumble`, the mesh turns about its own x axis at that
// many radians a second, so the crest's rings wheel round each other on the
// GPU with no script stepping them. Hazed like the city.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.25, 0.9, 1.0, 1.0);
uniform float glow = 2.0;
uniform float pulses = 6.0;
// Turns a second the pulses go round.
uniform float speed = 0.04;
uniform float ribbon = 0.0;
uniform float haze_reach = 1500.0;
uniform float haze_max = 0.85;
instance uniform float tumble = 0.0;
instance uniform float phase = 0.0;

varying vec3 world_pos;

void vertex() {
	float a = TIME * tumble + phase;
	if (tumble != 0.0) {
		float c = cos(a);
		float s = sin(a);
		VERTEX = vec3(VERTEX.x, VERTEX.y * c - VERTEX.z * s, VERTEX.y * s + VERTEX.z * c);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float round_t = fract(UV.x * pulses - TIME * speed * pulses + phase);
	float pulse = 0.55 + 0.45 * smoothstep(0.75, 1.0, round_t) + 0.25 * smoothstep(0.0, 0.08, 0.08 - round_t);
	float edge = 1.0;
	if (ribbon > 0.5) {
		float v = abs(UV.y - 0.5) * 2.0;
		edge = (1.0 - smoothstep(0.55, 1.0, v)) * (0.7 + 0.3 * sin(UV.y * 90.0)) * 0.45 + smoothstep(0.85, 0.95, v)
				* (1.0 - smoothstep(0.95, 1.0, v)) * 0.9;
	}
	vec3 c = color.rgb * glow * pulse * edge;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float amount = (1.0 - exp(-dist / haze_reach)) * haze_max;
	// Added light fades into the haze rather than tinting it.
	ALBEDO = c * (1.0 - amount);
}
