// Reading the explosion pictures (`assets/textures/fx`, made by
// `tools/blast_sheets`). A texel is not a colour but what it takes to light
// one: r the light reaching it from above, g from the right, b its heat,
// a how much it hides.

// Frame `at` (0 to 1 through the sheet) of a film of `frames`, each running
// into the next.
vec4 blast_frame(sampler2DArray book, vec2 uv, float at, float frames) {
	float f = clamp(at, 0.0, 1.0) * (frames - 1.0);
	vec4 a = texture(book, vec3(uv, floor(f)));
	vec4 b = texture(book, vec3(uv, min(floor(f) + 1.0, frames - 1.0)));
	return mix(a, b, fract(f));
}

// How brightly the smoke at a texel is lit, `up` being the way to the sky on
// the card (x right, y up), so a turned card is still lit from above.
float blast_lit(vec4 texel, vec2 up) {
	float side = up.x > 0.0 ? texel.g : 1.0 - texel.g;
	float over = up.y > 0.0 ? texel.r : 1.0 - texel.r;
	return over * up.y * up.y + side * up.x * up.x;
}

// How much of the world's light the smoke at a texel shows: none where it burns.
float blast_soot(float heat) {
	return 1.0 - smoothstep(0.05, 0.45, heat) * 0.9;
}

// What burns at `heat`, in the blast's own colour: embers, flame, and near
// white where it is hottest.
vec3 blast_fire(float heat, vec3 tint) {
	vec3 ember = tint * tint * 0.45;
	vec3 flame = tint * mix(vec3(1.0), tint, 0.7) * 1.25;
	vec3 white = mix(tint, vec3(1.0, 0.82, 0.42), 0.55) * 1.9;
	vec3 c = ember * smoothstep(0.04, 0.3, heat);
	c = mix(c, flame, smoothstep(0.22, 0.6, heat));
	return mix(c, white, smoothstep(0.6, 1.0, heat));
}
