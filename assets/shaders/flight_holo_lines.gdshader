// The flight hologram's strokes (`FlightHolo`): its ring, ground plate,
// arrow and flames, already placed, at the same squeezed depth as the
// figure (`flight_holo.gdshader`) so they pass behind and before it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

void vertex() {
	vec4 at = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	// Nearer is greater, whichever renderer (and depth range) draws it.
	at.z = at.w * mix(0.99, 0.9, clamp(at.w / 3.0, 0.0, 1.0));
	POSITION = at;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}
