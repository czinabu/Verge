shader_type spatial;
// The planet beyond the sandbox's edge: banded rock and a thin lit air.

varying vec3 at;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = normalize(VERTEX);
}

void fragment() {
	float land = noise(at * 3.0) * 0.55 + noise(at * 8.0) * 0.28 + noise(at * 22.0) * 0.17;
	ALBEDO = mix(vec3(0.16, 0.09, 0.07), vec3(0.62, 0.36, 0.22), smoothstep(0.3, 0.7, land));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float lit = max(dot(NORMAL, LIGHT), 0.0);
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0);
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI + rim * lit * vec3(0.5, 0.75, 1.3);
}
