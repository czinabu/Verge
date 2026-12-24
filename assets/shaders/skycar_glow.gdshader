shader_type spatial;
// The glow in the air round a flying car's lamps and nozzles (`glow` in
// `worlds/plaza/skycar.gd` makes the mesh; view only): soft discs turned to
// the eye, bright from where the lamp points and gone from behind it. Flown
// as the car is (`skycar_flight.gdshaderinc`).
//
// The mesh: VERTEX the lamp, NORMAL where it shines, UV the disc's corner,
// UV2 its radius (m) and which lamp (0 head, 1 tail, 2 jet).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://assets/shaders/skycar_flight.gdshaderinc"

uniform vec4 lamp : source_color = vec4(1.0, 0.90, 0.76, 1.0);
uniform vec4 tail : source_color = vec4(1.0, 0.03, 0.02, 1.0);
uniform vec4 jet : source_color = vec4(0.25, 0.62, 1.0, 1.0);
// The smallest a glow gets, as a share of how far off it is.
uniform float least = 0.0062;
uniform float haze_reach = 510.0;
uniform float haze_max = 0.85;

varying flat vec3 tint;
varying vec2 corner;

void vertex() {
	mat3 body;
	vec3 centre;
	fly(INSTANCE_CUSTOM, MODEL_MATRIX[3].xyz, TIME, body, centre);
	float away = length(centre - CAMERA_POSITION_WORLD);
	float size = max(1.0, away / swell);
	vec3 at = centre + body * ((VERTEX - vec3(0.0, 0.5, 0.0)) * size);
	vec3 back = normalize(CAMERA_POSITION_WORLD - at);
	float toward = max(dot(body * NORMAL, back), 0.0);
	// Far off a road is only its lights: they show from the side too, bigger.
	float far = smoothstep(110.0, 450.0, away);
	toward = mix(toward, 0.5 + 0.5 * toward, far * (UV2.y < 1.5 ? 1.0 : 0.0));
	vec4 seen = VIEW_MATRIX * vec4(at + back * 0.35 * size, 1.0);
	float which = UV2.y;
	float power = which < 0.5 ? pow(toward, mix(3.0, 1.0, far)) * 1.1 : (which < 1.5 ? toward * 0.40 : pow(toward, 1.5) * 0.45);
	tint = (which < 0.5 ? (INSTANCE_CUSTOM.b > 1.5 ? tail.rgb : lamp.rgb) : (which < 1.5 ? tail.rgb : jet.rgb)) * power;
	tint *= 1.0 + 2.2 * far;
	tint *= 1.0 - (1.0 - exp(-away / haze_reach)) * haze_max * 0.6;
	// Never smaller than a few pixels, or a far road would go dark.
	float wide = UV2.x * size * (0.6 + 0.4 * toward);
	seen.xy += UV * max(wide, away * least * (which < 1.5 ? 1.0 : 0.6));
	corner = UV;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	float r = length(corner);
	float soft = max(1.0 - r, 0.0);
	ALBEDO = tint * (soft * soft * soft * 0.55 + smoothstep(0.22, 0.0, r) * 0.7);
}
