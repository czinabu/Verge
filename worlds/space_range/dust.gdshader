shader_type spatial;
// Specks of dust in a box that travels with the camera: each keeps its place
// in space and wraps round to the far side as the camera leaves it behind.
// With speed they brighten and draw out into streaks along the way it goes
// (the map sets `way`, `speed` and `streak`).
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;

uniform float box = 240.0;
uniform vec3 way = vec3(0.0, 0.0, -1.0);
uniform float speed = 0.0;
uniform float streak = 0.0;
varying float fade;

void vertex() {
	vec3 at = mod(MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD + box * 0.5, box) - box * 0.5;
	float away = length(at);
	fade = smoothstep(box * 0.5, box * 0.25, away) * smoothstep(3.0, 12.0, away);
	vec3 round_at = INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y;
	vec3 across = normalize(cross(at, way) + vec3(0.0001));
	vec3 drawn = across * VERTEX.x * 0.6 + way * (VERTEX.y + sign(VERTEX.y) * streak * 5.5);
	vec3 world = CAMERA_POSITION_WORLD + at + mix(round_at, drawn, step(0.02, streak));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float shape = smoothstep(0.5, 0.0, length(UV - 0.5));
	ALBEDO = vec3(0.7, 0.8, 1.0) * fade * shape * mix(0.4, 1.0, speed) * mix(1.0, 0.7, streak);
}
