shader_type sky;
// The space sandbox's sky: stars in the dark, worked out from the direction.

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float stars(vec3 dir, float cells, float share) {
	vec3 at = dir * cells;
	vec3 cell = floor(at);
	float lit = step(1.0 - share, hash(cell + 17.0));
	vec3 middle = vec3(hash(cell), hash(cell + 5.0), hash(cell + 9.0)) * 0.6 + 0.2;
	return lit * smoothstep(0.16, 0.0, length(fract(at) - middle)) * (0.35 + 0.65 * hash(cell + 3.0));
}

void sky() {
	float band = exp(-pow(dot(EYEDIR, normalize(vec3(0.3, 0.9, 0.25))) * 3.0, 2.0));
	vec3 dark = mix(vec3(0.004, 0.006, 0.012), vec3(0.020, 0.018, 0.034), band);
	float light = stars(EYEDIR, 60.0, 0.03) * 1.6 + stars(EYEDIR, 130.0, 0.02 + 0.05 * band) * 0.7;
	COLOR = dark + vec3(0.9, 0.95, 1.0) * light;
	if (LIGHT0_ENABLED) {
		float sun = dot(EYEDIR, LIGHT0_DIRECTION);
		COLOR += LIGHT0_COLOR * (smoothstep(0.9994, 0.9997, sun) * 8.0 + pow(max(sun, 0.0), 700.0) * 0.6);
	}
}
