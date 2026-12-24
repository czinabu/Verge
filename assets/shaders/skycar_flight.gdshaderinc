// How a flying car of the Concourse flies (see `skycar.gdshader`), shared by
// the car and by the glow of its lamps (`skycar_glow.gdshader`), so the two
// are never apart. `routes` holds a road a row: points spaced evenly round a
// closed loop, the loop's length (m) in alpha.
uniform sampler2D routes : filter_nearest, repeat_disable;
// How far off a car starts to be drawn bigger, so a road reads as lights.
uniform float swell = 450.0;
// 1 for what runs on a rail: no wander, no leaning, nose level.
uniform bool railed = false;

vec3 road(int row, int i, int count) {
	return texelFetch(routes, ivec2((i + count) % count, row), 0).xyz;
}

// Where the car is and how it sits (its left, its up, ahead). `custom` and
// `origin` are the instance's, `clock` the shader's TIME.
void fly(vec4 custom, vec3 origin, float clock, out mat3 body, out vec3 centre) {
	int row = int(custom.r + 0.5);
	int count = textureSize(routes, 0).x;
	float loop = texelFetch(routes, ivec2(0, row), 0).a;
	float way = custom.a;
	float speed = origin.z;
	float seed = custom.b;
	// The hands on the wheel: it closes up and drops back, wanders in its
	// lane and rides the air a little. Every rate fits a whole number of
	// times in the hour the clock runs round in.
	float hour = clock * 6.2831853 / 3600.0;
	float surge = 2.2 * sin(hour * 210.0 + seed * 40.0);
	float drift = 0.45 * sin(hour * 330.0 + seed * 71.0);
	float veer = 0.45 * cos(hour * 330.0 + seed * 71.0);
	float heave = 0.12 * sin(hour * 760.0 + seed * 93.0) + 0.05 * sin(hour * 1710.0 + seed * 17.0);

	if (railed) {
		surge = 0.0;
		drift = 0.0;
		veer = 0.0;
		heave = 0.0;
	}
	float at = fract((custom.g + (clock * speed + surge) * way) / loop) * float(count);
	int i = int(floor(at));
	float f = at - float(i);
	vec3 a = road(row, i - 1, count);
	vec3 b = road(row, i, count);
	vec3 c = road(row, i + 1, count);
	vec3 d = road(row, i + 2, count);
	float g = 1.0 - f;
	vec3 middle = (a * g * g * g + b * (3.0 * f * f * f - 6.0 * f * f + 4.0) + c * (-3.0 * f * f * f + 3.0 * f * f + 3.0 * f + 1.0) + d * f * f * f) / 6.0;
	vec3 slope = (-a * g * g + b * (3.0 * f * f - 4.0 * f) + c * (-3.0 * f * f + 2.0 * f + 1.0) + d * f * f) * 0.5;
	vec3 bend = a * g + b * (3.0 * f - 2.0) + c * (1.0 - 3.0 * f) + d * f;
	float step_length = loop / float(count);
	vec3 ahead = normalize(slope) * way;
	vec3 left = normalize(cross(vec3(0.0, 1.0, 0.0), ahead));
	float pull = dot(bend, left) / (step_length * step_length) * speed * speed / 9.8;
	float lean = clamp(atan(pull) * 0.75, -0.55, 0.55) + veer * 0.09;
	if (railed) {
		lean = 0.0;
	}
	// Nose a touch down, as a craft pushed along by its lift sits.
	ahead = railed ? ahead : normalize(ahead - vec3(0.0, 0.03 + 0.012 * cos(hour * 760.0 + seed * 93.0), 0.0) - left * drift * 0.02);
	left = normalize(cross(vec3(0.0, 1.0, 0.0), ahead));
	vec3 up = cross(ahead, left);
	vec3 tilted = left * cos(lean) - up * sin(lean);
	up = cross(ahead, tilted);
	body = mat3(tilted, up, ahead);
	centre = middle - left * (origin.x + drift) + vec3(0.0, origin.y + heave, 0.0);
}
