shader_type spatial;

// One continuous course of satin stone across the overlapping street slabs.
varying vec2 deck;

void vertex() {
	deck = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 tile = deck / vec2(2.0, 1.0);
	vec2 cell = floor(tile);
	vec2 edge = abs(fract(tile) - 0.5);
	vec2 aa = max(fwidth(tile), vec2(0.0001));
	vec2 joint = smoothstep(vec2(0.496) - aa, vec2(0.5), edge)
			* (1.0 - smoothstep(vec2(0.01), vec2(0.13), aa));
	float seam = max(joint.x, joint.y);
	float fleck = fract(dot(fract(cell * vec2(0.1031, 0.11369)), vec2(17.7, 13.3)));
	vec3 pearl = vec3(0.275, 0.30, 0.35) * (0.85 + 0.22 * fleck);
	ALBEDO = pearl * (1.0 - 0.62 * seam);
	ROUGHNESS = 0.23 + 0.11 * fleck + 0.22 * seam;
	METALLIC = 0.14;
	// Soft fill from the surrounding windows, even under the market canopy.
	EMISSION = ALBEDO * vec3(0.055, 0.065, 0.095);
}
