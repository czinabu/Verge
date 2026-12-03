shader_type spatial;
// `ShotFx`'s streaks: tracers, rail beams, pellets and sparks. Each instance
// of the quad is one streak: its transform's X column runs from the tail to
// the head (its length), Y's length is its width, the origin its middle
// (all in world space). The quad is turned about that line to face the
// camera, never shown edge on, and kept `min_px` pixels wide far off (a
// thin streak is dimmed by as much as it grew, so it does not flare).
// COLOR is the colour, its alpha the brightness; CUSTOM.x the hot white
// core's share, CUSTOM.y how far the tail fades (0 none, 1 to nothing).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float min_px = 1.4;

varying vec4 tint;
varying vec2 shape;

void vertex() {
	vec3 axis = MODEL_MATRIX[0].xyz;
	float width = length(MODEL_MATRIX[1].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = centre + axis * VERTEX.y;
	vec3 to_cam = cam - p;
	float dist = max(length(to_cam), 0.05);
	vec3 side = cross(axis, to_cam);
	side = length(side) > 1e-6 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	float pixel = 2.0 * dist / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = max(width, min_px * pixel);
	p += side * VERTEX.x * w;
	tint = COLOR;
	tint.a *= width / w;
	shape = INSTANCE_CUSTOM.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	// UV.y is 0 at the head, 1 at the tail.
	float along = 1.0 - shape.y * UV.y;
	float body = (1.0 - smoothstep(0.25, 1.0, across)) * along;
	float core = pow(1.0 - across, 4.0) * shape.x;
	ALBEDO = (tint.rgb * body + vec3(core) * along) * tint.a;
}
