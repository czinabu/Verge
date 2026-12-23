// The noise and the cracks of broken armor, shared by `plate_wear.gdshader`
// and `plate_soot.gdshader`.

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Straight splits between shards about `1 / scale` across: 1 in one.
float splits(vec3 spot, float scale, float width) {
	vec3 p = spot * scale;
	vec3 cell = floor(p);
	float near = 9.0;
	float next = 9.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 c = cell + vec3(float(x), float(y), float(z));
				vec3 o = vec3(hash(c), hash(c + 17.3), hash(c + 41.7));
				float d = distance(p, c + o);
				if (d < near) {
					next = near;
					near = d;
				} else if (d < next) {
					next = d;
				}
			}
		}
	}
	return 1.0 - smoothstep(width * scale * 0.6, width * scale * 1.6, next - near);
}

// Char over broken armor, in blotches.
float char_over(vec3 spot, float n) {
	return smoothstep(0.35, 0.75, grain(spot * 9.0) * 0.75 + n * 0.25) * 0.85;
}
