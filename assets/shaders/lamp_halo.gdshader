shader_type spatial;
// The glow a lamp or a fire hangs in smoky air (`Look.halos`): one soft disc
// an instance, turned to the eye, all of a map's drawn together. An
// instance's transform is its place and size, its colour the light's (the
// alpha how strong), its custom data (phase, how much it flickers, 0, 0).
// A disc is drawn a little toward the eye, so its own lamp and the wall
// behind never cut it in half, and thins out as the eye comes inside it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// What a storm leaves of the glow (1 all of it); the map's to set.
uniform float shown = 1.0;
// The smoke swallows a glow over about this many metres.
uniform float reach = 420.0;

varying flat vec4 glow;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	float far = length(at);
	// Toward the eye by a third of its size, but never up to the lens.
	at *= 1.0 - min(size * 0.33, far * 0.5) / max(far, 0.001);
	POSITION = PROJECTION_MATRIX * vec4(at + vec3(VERTEX.xy * size * (1.0 - min(size * 0.33, far * 0.5) / max(far, 0.001)), 0.0), 1.0);
	float t = TIME * 6.0 + INSTANCE_CUSTOM.x * 40.0;
	float flick = 0.5 + 0.25 * sin(t) + 0.25 * sin(t * 2.37 + 1.1);
	glow = COLOR;
	glow.a *= (1.0 - INSTANCE_CUSTOM.y * flick) * exp(-far / reach) * smoothstep(size * 0.25, size * 0.9, far) * shown;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	// A small bright heart in a wide faint veil.
	float veil = max(1.0 - r, 0.0);
	float heart = max(1.0 - r * 4.0, 0.0);
	ALBEDO = glow.rgb * glow.a * (veil * veil * veil * 0.55 + heart * heart * 0.45);
}
