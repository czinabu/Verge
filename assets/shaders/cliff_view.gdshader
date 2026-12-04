// The cliffside's view out (DESIGN.md "Designs"): a valley at golden hour
// seen from high on a cliff, ranges fading into haze, a river catching the
// light far below. One panorama on a far quad, view only.
shader_type spatial;
render_mode unshaded, cull_disabled;

// Where the horizon falls on the quad (0 bottom, 1 top): the quad stands
// from 320 m below the floor to 200 m above it, far out.
uniform float horizon = 0.615;

float hash(float n) { return fract(sin(n) * 43758.5453); }
float noise(float x) { float i = floor(x); float f = fract(x); return mix(hash(i), hash(i + 1.0), smoothstep(0.0, 1.0, f)); }
float ridge(float x, float scale, float seed) {
	return noise(x * scale + seed) * 0.6 + noise(x * scale * 2.7 + seed * 1.7) * 0.28 + noise(x * scale * 7.3 + seed * 3.1) * 0.12;
}

void fragment() {
	vec2 uv = UV;
	float y = 1.0 - uv.y;
	float h = y - horizon;
	vec3 haze = vec3(0.98, 0.72, 0.5);
	vec3 zenith = vec3(0.26, 0.36, 0.55);
	vec3 sky = mix(haze, zenith, smoothstep(0.0, 0.32, h));
	float sun = exp(-pow(length((uv - vec2(0.3, 1.0 - horizon - 0.06)) * vec2(1.4, 1.0)) * 9.0, 2.0));
	sky += vec3(1.0, 0.78, 0.5) * sun * 1.2;
	sky += vec3(1.0, 0.85, 0.65) * exp(-abs(h) * 40.0) * 0.25;
	// Long thin clouds lit from below.
	float cloud = smoothstep(0.55, 0.85, noise(uv.x * 6.0 + h * 40.0) * noise(uv.x * 17.0 - h * 25.0) * 1.8);
	sky = mix(sky, vec3(1.0, 0.66, 0.52), cloud * smoothstep(0.04, 0.12, h) * (1.0 - smoothstep(0.2, 0.3, h)) * 0.5);
	vec3 col = sky;
	// Three ranges, the far ones paler in the haze.
	float far = horizon + 0.035 + 0.06 * ridge(uv.x, 5.0, 1.0);
	float mid = horizon + 0.005 + 0.07 * ridge(uv.x, 3.5, 7.0);
	float near = horizon - 0.04 + 0.09 * ridge(uv.x, 2.2, 13.0);
	if (y < far) col = mix(vec3(0.55, 0.42, 0.42), haze, 0.55);
	if (y < mid) col = mix(vec3(0.34, 0.27, 0.3), haze, 0.35);
	if (y < near) {
		// The near range's slopes, lit on the sun's side.
		float lit = smoothstep(0.3, 0.6, noise(uv.x * 40.0 + y * 8.0));
		col = mix(vec3(0.2, 0.17, 0.17), vec3(0.42, 0.3, 0.22), lit * 0.6);
		col = mix(col, haze, 0.18);
	}
	// The valley floor below the near range: fields, a river with the sun on it.
	float floor_top = horizon - 0.07 + 0.015 * noise(uv.x * 9.0);
	if (y < floor_top) {
		float depth = clamp((floor_top - y) / 0.5, 0.0, 1.0);
		vec3 ground = mix(vec3(0.38, 0.32, 0.22), vec3(0.2, 0.22, 0.14), depth);
		float field = step(0.5, hash(floor(uv.x * 60.0) + floor(y * 90.0) * 61.0));
		ground *= 0.85 + 0.15 * field;
		float river_x = 0.52 + 0.08 * sin(y * 30.0) + 0.03 * sin(y * 71.0);
		float river = smoothstep(0.012 + depth * 0.03, 0.0, abs(uv.x - river_x));
		ground = mix(ground, vec3(1.0, 0.8, 0.55), river * 0.85);
		float lights = step(0.992, hash(floor(uv.x * 200.0) + floor(y * 150.0) * 211.0));
		ground += vec3(1.0, 0.75, 0.4) * lights * 0.8;
		col = mix(ground, haze, 0.25 * (1.0 - depth));
	}
	ALBEDO = col;
}
