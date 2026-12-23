shader_type spatial;
// The holes rounds leave (`ShotFx.Holes`), a quad flat on the face each.
// CUSTOM.x is which (`ShotFx.MARKS`), CUSTOM.y a seed, CUSTOM.z when it was
// made on the clock `now`; COLOR the ground's dust, linear. Lit, with the
// hole's own slopes in its normal, so a pit in snow reads as a pit.
render_mode blend_mix, depth_draw_never, specular_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform float life = 20.0;

varying flat vec4 tint;
varying flat vec4 hole;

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
	float age = now - INSTANCE_CUSTOM.z;
	hole = INSTANCE_CUSTOM;
	tint = vec4(COLOR.rgb, 1.0 - smoothstep(life - 3.0, life, age));
	// Nearer the eye by a hair, on the same spot of the screen: it never
	// flickers against the face it lies on. Gone, it draws nothing.
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.997 * step(age, life);
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	TANGENT = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	vec2 seed = vec2(hole.y * 23.0, hole.y * 41.0);
	int kind = int(hole.x + 0.5);
	float turn = atan(c.y, c.x);
	float ragged = noise(vec2(cos(turn), sin(turn)) * 2.6 + seed);
	float fine = noise(c * 9.0 + seed);
	float r = length(c);
	vec3 color = tint.rgb;
	float alpha = 0.0;
	// How steeply the face leans in (above 0) or out at this radius.
	float lean = 0.0;
	if (kind == 0) {
		// Stone: a small black hole in a ragged pale crater.
		float edge = 0.45 + ragged * 0.45;
		float crater = 1.0 - smoothstep(edge - 0.12, edge, r);
		float bore = 1.0 - smoothstep(0.13, 0.24, r + (fine - 0.5) * 0.08);
		color = mix(tint.rgb * mix(0.75, 1.15, fine), vec3(0.012), bore);
		alpha = max(crater * 0.85, bore);
		lean = crater * (1.0 - bore) * 0.7;
	} else if (kind == 1) {
		// Dirt, sand and snow: a soft pit with a thrown-up lip.
		float rr = r + (noise(c * 2.3 + seed) - 0.5) * 0.4 + (fine - 0.5) * 0.08;
		float pit = 1.0 - smoothstep(0.1, 0.5, rr);
		float lip = smoothstep(0.35, 0.55, rr) * (1.0 - smoothstep(0.6, 0.92, rr));
		color = tint.rgb * mix(1.05, 0.3, pit) * mix(0.85, 1.1, fine);
		alpha = max(pit * 0.9, lip * 0.75);
		lean = smoothstep(0.05, 0.35, rr) * (1.0 - smoothstep(0.4, 0.58, rr)) - lip * 0.6;
	} else if (kind == 2) {
		// Ice: a crushed white middle and cracks running out of it.
		float rays = 0.0;
		for (int k = 0; k < 7; k++) {
			float way = (float(k) + hash(vec2(float(k), hole.y)) * 0.8) * 0.8976;
			float reach = 0.45 + 0.5 * hash(vec2(hole.y, float(k) + 3.0));
			vec2 d = vec2(cos(way), sin(way));
			float along = dot(c, d);
			float off = abs(dot(c, vec2(-d.y, d.x)) + (noise(vec2(along * 6.0, float(k)) + seed) - 0.5) * 0.12);
			rays = max(rays, step(0.0, along) * (1.0 - smoothstep(0.008, 0.035, off)) * (1.0 - smoothstep(reach * 0.6, reach, along)));
		}
		float crush = 1.0 - smoothstep(0.12, 0.3, r + (ragged - 0.5) * 0.2);
		float bore = 1.0 - smoothstep(0.05, 0.11, r);
		color = mix(vec3(0.85, 0.93, 1.0), vec3(0.05, 0.1, 0.14), bore);
		alpha = max(max(rays * 0.8, crush * 0.8), bore);
	} else if (kind == 3) {
		// Wood: a dark hole with pale fibres torn along the grain.
		vec2 g = vec2(c.x, c.y * 0.45);
		float torn = 1.0 - smoothstep(0.2, 0.42, length(g) + (noise(vec2(c.x * 14.0, c.y * 1.5) + seed) - 0.5) * 0.35);
		float bore = 1.0 - smoothstep(0.16, 0.26, r);
		color = mix(tint.rgb * mix(0.8, 1.2, fine), vec3(0.015, 0.01, 0.007), bore);
		alpha = max(torn * 0.9, bore);
	} else if (kind == 4) {
		// Metal: a punched hole in a ring of bared bright steel, the paint
		// scorched round it.
		float bore = 1.0 - smoothstep(0.26, 0.34, r);
		float ring = 1.0 - smoothstep(0.42, 0.56, r + (ragged - 0.5) * 0.16);
		float scorch = 1.0 - smoothstep(0.4, 1.0, r);
		color = mix(vec3(0.03), vec3(0.62, 0.61, 0.6), ring);
		color = mix(color, vec3(0.008), bore);
		alpha = max(max(ring * 0.95, bore), scorch * 0.45);
		lean = ring * (1.0 - bore) * 0.9;
	} else {
		// A burn: soot, blackest in the middle.
		float soot = 1.0 - smoothstep(0.15, 0.95, r + (ragged - 0.5) * 0.35 + (fine - 0.5) * 0.15);
		color = vec3(0.012);
		alpha = soot * 0.85;
	}
	vec2 inward = -c / max(r, 0.001);
	NORMAL = normalize(NORMAL + (TANGENT * inward.x - BINORMAL * inward.y) * lean);
	ROUGHNESS = 0.95;
	ALBEDO = color;
	ALPHA = clamp(alpha * tint.a, 0.0, 1.0);
}
