shader_type spatial;
// The Concourse's standing stone: tower feet, the spire's base, the gate
// wall, kerbs and podiums. Laid in courses in world space, and fluted by
// its shading alone (`flute`, metres a groove, 0 for plain), so a wall of
// columns is still one box. `wash` is the warm light set in the floor at
// its foot, fading as it climbs: no lamp is there to pay for.

uniform vec3 tint : source_color = vec3(0.70, 0.625, 0.525);
uniform float flute = 0.0;
uniform float wash = 0.0;
uniform float wash_height = 2.6;
uniform vec3 wash_color : source_color = vec3(1.0, 0.72, 0.42);

varying vec3 at;
varying vec3 facing;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(facing);
	bool wall = abs(n.y) < 0.5;
	vec3 along = wall ? normalize(cross(vec3(0.0, 1.0, 0.0), n)) : vec3(1.0, 0.0, 0.0);
	vec2 p = wall ? vec2(dot(at, along), at.y) : at.xz;
	float px = max(max(length(dFdx(p)), length(dFdy(p))), 0.0005);
	float near = 1.0 - smoothstep(0.04, 0.3, px);
	float shade = 1.0;
	if (wall) {
		float course = abs(fract(p.y / 2.4 + 0.5) - 0.5) * 2.4;
		shade -= 0.45 * near * (1.0 - smoothstep(0.012, 0.012 + px, course));
		if (flute > 0.0) {
			// A groove is hollow: its sides lean in, its arrises catch light.
			float show = 1.0 - smoothstep(0.25, 0.7, px / flute);
			float s = fract(p.x / flute) * 2.0 - 1.0;
			n = normalize(n - along * s * 0.75 * show);
			shade *= mix(0.84, 0.72 + 0.38 * s * s, show);
			shade *= 1.0 - 0.3 * show * smoothstep(0.88, 1.0, abs(s));
		}
	}
	float cloud = noise(p * 0.8) * 0.6 + noise(p * 3.3) * 0.4;
	ALBEDO = tint * shade * (1.0 + (cloud - 0.5) * 0.18);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float lift = wall ? exp(-max(at.y, 0.0) / wash_height) : 0.0;
	EMISSION = ALBEDO * (vec3(0.05, 0.045, 0.055) + wash_color * wash * lift);
}
