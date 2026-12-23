shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// A blow on its way, drawn on the attacker (StrikeTell): one card that
// faces the view. Each kind has its own shape, so it reads without colour:
// 0 a light: a thin glint running along the edge, once;
// 1 a heavy: a broad glow that fills the weapon until the blow lands;
// 2 a blow no guard stops: a four-pointed cross flare at the kicking
//   knee or the hook, throwing out two rings.

uniform int kind = 0;
// World ends of the lit length: the weapon's (hand side, tip), or the same
// point twice for a hand or a foot.
uniform vec3 from_at = vec3(0.0);
uniform vec3 to_at = vec3(0.0, 1.0, 0.0);
// 0 as the blow starts, 1 as it lands (a light: as its glint is done).
uniform float progress = 0.0;
// Seconds since it started, for the flashes.
uniform float age = 0.0;
uniform float half_width = 0.12;
uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 1.0;
// Drawn this far (m) nearer the eye than it is, so the attacker's own arm
// and shoulder never hide it. A wall still does.
uniform float toward_eye = 0.45;

// Fades out right in front of the eye, so a blow arriving never fills the
// view with colour.
varying float near_fade;

void vertex() {
	vec3 a = (VIEW_MATRIX * vec4(from_at, 1.0)).xyz;
	vec3 b = (VIEW_MATRIX * vec4(to_at, 1.0)).xyz;
	vec3 mid = (a + b) * 0.5;
	vec3 ray = normalize(mid);
	vec3 along = b - a;
	along -= ray * dot(along, ray);
	float len = length(along);
	vec3 up = len > 0.02 ? along / len : normalize(vec3(0.0, 1.0, 0.0) - ray * ray.y);
	if (kind == 2) {
		up = normalize(vec3(0.0, 1.0, 0.0) - ray * ray.y);
		len = 0.0;
	}
	vec3 side = cross(up, ray);
	vec3 at = mid + side * VERTEX.x * 2.0 * half_width + up * VERTEX.y * (len + 2.0 * half_width);
	float far = length(at);
	VERTEX = at * (1.0 - min(toward_eye / max(far, 0.01), 0.25));
	near_fade = smoothstep(0.75, 1.35, length(mid));
	NORMAL = -ray;
	// Across, and along in metres from the middle, both in half widths.
	UV = vec2(UV.x * 2.0 - 1.0, (0.5 - UV.y) * (len + 2.0 * half_width) / half_width);
	UV2 = vec2(len * 0.5 / half_width, 0.0);
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float reach = UV2.x;
	// Past either end the card fades round, never cut off square.
	float over = max(abs(y) - reach, 0.0);
	float light = 0.0;
	if (kind == 0) {
		float head = mix(-reach, reach, progress);
		float line = exp(-abs(x) * 26.0) * smoothstep(-2.2, 0.0, y - head) * step(y, head);
		float r = length(vec2(x, y - head));
		float star = exp(-r * 9.0) * 1.5 + exp(-abs(x) * 30.0 - abs(y - head) * 3.0) + exp(-abs(y - head) * 30.0 - abs(x) * 3.5);
		light = (line * 0.8 + star) * smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.85, 1.0, progress));
	} else if (kind == 1) {
		float body = exp(-(x * x + over * over) * 5.0) - 0.0067;
		float core = exp(-(x * x + over * over) * 60.0);
		float top = mix(-reach, reach + 1.0, smoothstep(0.0, 0.8, progress));
		float filled = 1.0 - smoothstep(top - 0.5, top, y);
		float swell = mix(0.25, 1.0, progress * progress) + smoothstep(0.82, 1.0, progress) * 0.8;
		light = max(body + core * 0.9, 0.0) * filled * swell;
	} else {
		float r = length(vec2(x, y));
		// Four blades of light, thick at the heart and thin at the points.
		vec2 d = abs(vec2(x + y, x - y) * 0.7071);
		float thin = 0.012 + 0.07 * max(1.0 - r, 0.0);
		float spikes = (exp(-d.x / thin) + exp(-d.y / thin)) * (1.0 - smoothstep(0.45, 1.0, r));
		// Two flashes, in step with its two knocks, each throwing a ring out.
		float second = step(0.11, age);
		float since = mix(age, age - 0.11, second);
		float flash = exp(-since * 9.0);
		float ring = exp(-pow((r - 0.2 - 0.75 * (1.0 - exp(-since * 12.0))) * 14.0, 2.0)) * exp(-since * 5.0);
		light = (spikes * 1.3 + exp(-r * 7.0) * 1.2) * (0.75 + flash) + ring * 1.4;
		light *= 1.0 - smoothstep(0.9, 1.0, r);
	}
	light *= near_fade;
	// It covers a share of what is behind it as well as adding light, so
	// its colour holds against a bright sky.
	float cover = kind == 0 ? 0.3 : (kind == 1 ? 0.55 : 0.95);
	ALBEDO = tint * light * strength;
	ALPHA = clamp(light * cover, 0.0, 0.95);
}
