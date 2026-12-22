// The flight hologram's body and rig (`FlightHolo`): the flyer's own meshes,
// posed where they are in the world and carried by `to_holo` into the small
// figure ahead of the eyes. Lit at the rim over a dark core, so it reads on
// bright snow and on a night sky alike. Its depth is squeezed up to the eye,
// so it stands in front of the world but still hides its own far side.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, fog_disabled, shadows_disabled, skip_vertex_transform;

uniform mat4 to_holo;
uniform vec4 ink : source_color = vec4(0.45, 0.95, 1.0, 1.0);
uniform vec4 core : source_color = vec4(0.02, 0.16, 0.22, 1.0);
uniform float shown = 1.0;
// The rig and helmet are one mesh of still pieces: UV.x is the piece, put in
// the world by `places`, and UV.y is 1 on the rig, drawn in `rig_ink`.
uniform bool pieced = false;
uniform mat4 places[96];
uniform vec4 rig_ink : source_color = vec4(0.45, 0.95, 1.0, 1.0);

varying flat float of_rig;

void vertex() {
	mat4 place = pieced ? places[int(UV.x + 0.5)] : MODEL_MATRIX;
	of_rig = pieced ? UV.y : 0.0;
	mat4 to_view = VIEW_MATRIX * to_holo * place;
	VERTEX = (to_view * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(to_view) * NORMAL + vec3(0.0, 0.0, 1e-9));
	vec4 at = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	// Nearer is greater, whichever renderer (and depth range) draws it.
	at.z = at.w * mix(0.99, 0.9, clamp(at.w / 3.0, 0.0, 1.0));
	POSITION = at;
}

void fragment() {
	vec3 lit = mix(ink.rgb, rig_ink.rgb, of_rig);
	vec3 dark = mix(core.rgb, rig_ink.rgb * 0.18, of_rig);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.8);
	float top = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5, 0.0, 1.0);
	float lines = 0.92 + 0.08 * sin(FRAGCOORD.y * 1.6 - TIME * 5.0);
	ALBEDO = (mix(dark, lit, 0.12 + 0.38 * top) + lit * rim * 0.9) * lines;
	ALPHA = shown * 0.94;
}
