shader_type spatial;
// A watch portal (`PortalOpening`): a clean cut in the air with the other
// place right behind it. A picture of that place (`view`, taken all the way
// round from where you land, `tests/visual/portal_views.gd`) is laid on a
// floor and a far wall behind the sheet and the eye's ray traced to them, so
// its ground meets the ground here and it shifts with the eye like a real
// opening, with no second camera. The same from both sides.
//
// A quad facing +Z, in metres, its middle `middle` above the ground. The
// outline is an upright oval standing on the ground, `half_size` across.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D view : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// 0 while the picture is still loading (the light of the place instead).
uniform float view_shown = 1.0;
uniform vec3 tint : source_color = vec3(1.0, 0.5, 0.2);
uniform float middle = 1.3;
uniform vec2 half_size = vec2(0.9, 1.25);
// Where the picture was taken: this high, this far in front of the sheet.
uniform float eye_height = 1.6;
uniform float stand_back = 3.0;
// The highest the eye counts as being (m above the ground).
uniform float look_height = 1.2;
// How far off the place's far wall is laid (m).
uniform float reach = 30.0;
// The picture's span in radians (x), and its top and bottom (y, z).
uniform vec3 span = vec3(3.14159265, 1.17809725, -1.17809725);
// How bright the place is, 1 as in its picture (dim when not for you).
uniform float gain = 1.0;
// The picture settings of the world it stands in (exposure, contrast,
// saturation), undone so that the place keeps its own colours.
uniform vec3 grade = vec3(1.0);
// Its weather, drifting in the opening: how fast (m/s) and how much.
uniform vec2 drift = vec2(0.0);
uniform vec3 speck : source_color = vec3(1.0);
uniform float specks = 0.0;

varying vec3 v_obj;
varying vec3 v_cam;

void vertex() {
	v_obj = VERTEX;
	v_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// The light that the game's picture settings (`Look`'s ACES, `grade`) turn
// back into `c`, so the place looks as it did in its picture rather than
// graded twice.
vec3 before_grade(vec3 c) {
	c = mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
	float grey = dot(c, vec3(1.0 / 3.0));
	c = grey + (c - grey) / max(grade.z, 0.1);
	c = clamp(0.5 + (c - 0.5) / max(grade.y, 0.1), vec3(0.0), vec3(1.0));
	c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	const mat3 from_out = mat3(
			vec3(0.643038, 0.059270, 0.005962),
			vec3(0.311187, 0.931437, 0.063929),
			vec3(0.045776, 0.009294, 0.930118));
	const mat3 to_rgb = mat3(
			vec3(1.764741, -0.147028, -0.036337),
			vec3(-0.675778, 1.160251, -0.162436),
			vec3(-0.088963, -0.013224, 1.198773));
	vec3 y = clamp(from_out * (c * 0.977), vec3(0.0), vec3(0.977));
	vec3 a = 1.0 - y * 0.983729;
	vec3 b = 0.0245786 - y * 0.432951;
	vec3 v = (-b + sqrt(b * b + 4.0 * a * (0.000090537 + y * 0.238081))) / (2.0 * a);
	return clamp(to_rgb * v / 1.8, vec3(0.0), vec3(1.6)) / max(grade.x, 0.1);
}

float drifting(vec2 at, float depth) {
	vec2 q = at * (1.0 + depth * 0.3) / 0.42 - drift * TIME / 0.42 + depth * 7.3;
	vec2 id = floor(q);
	vec2 off = (vec2(hash21(id), hash21(id + 17.3)) - 0.5) * 0.7;
	return smoothstep(0.05, 0.015, length(fract(q) - 0.5 - off)) * step(0.62, hash21(id + 5.1));
}

void fragment() {
	// How far outside the oval this is, in metres (below 0 inside).
	vec2 foot = vec2(v_obj.x, v_obj.y + middle - half_size.y);
	vec2 k = foot / half_size;
	float r = length(k);
	float slope = max(length(foot / (half_size * half_size)), 0.0001);
	float off = r * (r - 1.0) / slope;
	vec2 outward = normalize(foot / (half_size * half_size) + vec2(0.0, 0.00001));

	// The place behind it: the eye's ray through the sheet, from either side,
	// bent at the edge as by a thick lens.
	float bend = pow(clamp(1.0 + off / 0.13, 0.0, 1.0), 2.0);
	float side = v_cam.z >= 0.0 ? 1.0 : -1.0;
	vec3 from = vec3(v_obj.x * side, v_obj.y + middle, 0.0);
	// Looked into from no higher than its middle, so its horizon stands in
	// the opening and you see the place, not only its ground.
	vec3 cam = vec3(v_cam.x, min(v_cam.y, look_height - middle), v_cam.z);
	vec3 ray = normalize((v_obj - cam) * vec3(side, 1.0, side));
	ray = normalize(ray - vec3(outward.x * side, outward.y, 0.0) * bend * 0.45);
	ray.z = min(ray.z, -0.02);
	vec3 eye = vec3(0.0, eye_height, stand_back);
	// The far wall: a round room `reach` across the place it was taken from.
	vec2 o = from.xz - eye.xz;
	float qa = dot(ray.xz, ray.xz);
	float qb = dot(o, ray.xz);
	float along = (-qb + sqrt(max(qb * qb - qa * (dot(o, o) - reach * reach), 0.0))) / qa;
	if (ray.y < 0.0) {
		along = min(along, from.y / -ray.y);
	}
	vec3 seen = normalize(from + ray * along - eye);
	vec2 uv = vec2(atan(seen.x, -seen.z) / span.x + 0.5, (span.y - asin(seen.y)) / (span.y - span.z));
	vec3 place = before_grade(texture(view, clamp(uv, vec2(0.002), vec2(0.998))).rgb);
	vec3 col = mix(tint * (0.1 + 0.35 * max(1.0 - r, 0.0)), place, view_shown) * gain;
	if (specks > 0.0) {
		vec2 at = from.xy + ray.xy / -ray.z * 1.5;
		vec2 far_at = from.xy + ray.xy / -ray.z * 5.0;
		col = mix(col, speck, clamp((drifting(at, 1.5) + drifting(far_at, 5.0) * 0.6) * specks, 0.0, 1.0));
	}

	// The edge: one thin line, white hot in the middle, never thinner than
	// the screen can draw, and a short glow each side of it.
	float line_width = max(0.013, fwidth(off) * 0.9);
	float line = exp(-pow(off / line_width, 2.0));
	float halo = exp(-abs(off) / (off > 0.0 ? 0.045 : 0.03));
	float inside = 1.0 - smoothstep(-line_width * 0.5, line_width * 0.5, off);
	vec3 light = tint * halo * 1.1 + mix(tint, vec3(1.0), 0.6) * line * 2.4;
	// Faded out before the sheet ends.
	float fade = 1.0 - smoothstep(0.14, 0.22, off);
	ALBEDO = mix(tint * 1.6, col, inside) + light * (inside + line);
	ALPHA = clamp(max(inside, max(line, halo * 0.55)), 0.0, 1.0) * fade;
}
