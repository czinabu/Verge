shader_type spatial;
// The walls of the lane between worlds on a trip (`TitleBackdrop.enclosed`):
// a closed tunnel round the gates, so the view is held in and led to the
// light at its end instead of open dark. Dark panels in the destination's
// sky with seams round them, and threads of its light rushing along them
// toward you, faster and brighter as the lane jumps. The lane's fog takes
// the far walls into its haze. `UV.x` runs round the tunnel (0 to 1),
// `UV.y` down it in metres.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.62, 0.22);
uniform vec3 base : source_color = vec3(0.02, 0.025, 0.04);
// Metres the lane has moved past: the threads ride on it.
uniform float scroll = 0.0;
// 0 cruising, 1 at the height of a jump.
uniform float rush = 0.0;
// Threads round the tunnel.
uniform float lanes = 44.0;
// Where the light at the end stands (metres down the tunnel) and its
// colour: the walls blaze in it toward the way out.
uniform float end_at = 100000.0;
uniform vec3 end_light : source_color = vec3(1.0, 0.86, 0.68);

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	float round_at = UV.x * lanes;
	float lane_id = floor(round_at);
	float across = abs(fract(round_at) - 0.5) * 2.0;
	float h = hash(lane_id);
	float h2 = hash(lane_id + 31.7);
	// Panel seams across the tunnel every few metres and down its sides.
	float ring = smoothstep(0.94, 1.0, abs(fract((UV.y + scroll) / 8.5) - 0.5) * 2.0);
	float rib = smoothstep(0.9, 1.0, abs(fract(UV.x * 8.0) - 0.5) * 2.0);
	float seam = max(ring, rib);
	// A thread of light in some lanes, a dash running toward you.
	float along = (UV.y + scroll * (0.8 + h2 * 0.6)) / mix(26.0, 60.0, h);
	float dash = fract(along + h * 7.0);
	float length_of = mix(0.12, 0.35, h2) * (1.0 + rush * 2.5);
	float thread = step(0.45, h) * smoothstep(0.0, 0.02, dash) * (1.0 - smoothstep(length_of * 0.5, length_of, dash));
	thread *= 1.0 - smoothstep(0.08, 0.3 + rush * 0.4, across);
	// A faint glow over the whole wall, rising down the tunnel toward the light.
	float deep = smoothstep(4.0, 220.0, UV.y);
	vec3 col = (base + tint * 0.05) * (1.0 + seam * 0.7) + tint * deep * deep * 0.45;
	col += tint * thread * (1.4 + rush * 2.5);
	// The mouth: the walls lit by the light at the end, brightest beside it.
	float to_end = end_at - UV.y;
	float mouth = exp(-abs(to_end) / (to_end > 0.0 ? 16.0 : 6.0));
	col += end_light * (mouth * 0.55 + mouth * mouth * mouth * 0.9);
	ALBEDO = col;
}
