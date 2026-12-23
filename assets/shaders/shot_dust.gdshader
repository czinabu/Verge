shader_type spatial;
// `ShotFx`'s dust: what a round throws up off the ground, in the ground's
// own colour. Laid out as `shot_smoke` (the transform's X column's length is
// the radius, CUSTOM.x its turn, CUSTOM.y a seed, COLOR linear, alpha how
// thick), but lit by the world, at its corners only, so snow is white by day
// and dark at night like the snow it came off.
render_mode blend_mix, cull_disabled, depth_draw_never, vertex_lighting, specular_disabled, diffuse_lambert_wrap, skip_vertex_transform;

varying vec4 tint;
varying vec2 shape;
varying float near;
varying float up;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = INSTANCE_CUSTOM.x;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * 2.0 * size;
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float away = length(middle);
	// Drawn as if a radius nearer the eye (the same place on the screen), so
	// the flat card is never cut by the ground it rises from.
	VERTEX = (middle + vec3(q, 0.0)) * max(1.0 - size / max(away, 0.01), 0.3);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.35));
	up = q.y / max(size, 0.001);
	tint = COLOR;
	shape = INSTANCE_CUSTOM.xy;
	// Thin right at the eyes, so a wall shot point blank never blinds.
	near = smoothstep(0.3, 1.1, away);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	vec2 seed = vec2(shape.y * 17.0, shape.y * 31.0);
	float n = noise(UV * 4.0 + seed) * 0.55 + noise(UV * 10.0 - seed) * 0.45;
	float r = length(c) + (n - 0.5) * 0.7;
	float puff = 1.0 - smoothstep(0.2, 0.9, r);
	// Paler above, cooler and darker below and where it is thickest, so white
	// powder has a shape against white snow.
	float lit = clamp(0.55 + up * 0.45 + (n - 0.5) * 0.9, 0.0, 1.0);
	ALBEDO = min(tint.rgb * mix(vec3(0.46, 0.48, 0.52), vec3(1.12), lit), vec3(1.0));
	ALPHA = clamp(puff * tint.a * near, 0.0, 1.0);
}
