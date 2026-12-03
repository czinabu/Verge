shader_type spatial;
// A window with a room behind it, drawn on the flat glass: the ray from the
// eye is followed into the building and meets the room's back wall, floor
// or ceiling, so the room shifts with the view like a real one ("interior
// mapping"). No UVs: storeys come from the model's own height (a floor
// every `storey` metres up from its foot), rooms from the model's own
// position along the wall. Lit rooms glow warm from a lamp near the
// ceiling; dark ones show only a little of the street's light. The glass
// over it stays glossy. (`Look.building_material` "glass" and "glass_lit".)

uniform float lit : hint_range(0.0, 1.0) = 0.0;
// Set per building: its storey's height (a hall is one tall room).
instance uniform float storey = 3.3;
uniform float depth = 3.2;
uniform float room_width = 3.0;
uniform vec3 lamp : source_color = vec3(1.0, 0.62, 0.32);
uniform float glow = 3.4;

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 leye;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	// The camera in the model's own space.
	leye = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec3 n = normalize(lnrm);
	vec3 dir = normalize(lpos - leye);
	// Along the wall, to the right as you face it.
	vec3 along = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	float x = dot(lpos, along);
	float level = floor(lpos.y / storey);
	vec2 room = vec2(floor(x / room_width), level);
	float r1 = hash(room + n.xz * 17.0);
	float r2 = hash(room.yx + 3.1 + n.zx);
	float into = -dot(dir, n);
	float d = depth * mix(0.7, 1.3, r1);
	// Distances along the ray to the back wall, the floor and the ceiling.
	float t_back = into > 0.001 ? d / into : 1e6;
	float y_floor = level * storey + 0.05;
	float y_ceil = (level + 1.0) * storey - 0.35;
	float t_y = dir.y < 0.0 ? (y_floor - lpos.y) / dir.y : (y_ceil - lpos.y) / max(dir.y, 1e-4);
	float t = min(t_back, t_y);
	vec3 hit = lpos + dir * t;
	float h = clamp((hit.y - y_floor) / (y_ceil - y_floor), 0.0, 1.0);
	float deep = clamp(dot(lpos - hit, n) / d, 0.0, 1.0);
	vec3 wall = mix(vec3(0.66, 0.58, 0.48), vec3(0.52, 0.54, 0.5), r2) * mix(0.75, 1.1, r1);
	vec3 col;
	if (t_back <= t_y) {
		// The back wall: a dado darker below, a picture or a shelf now and then.
		col = wall * (h < 0.32 ? 0.7 : 1.0);
		float px = fract(dot(hit, along) / room_width + r2);
		if (r1 > 0.55 && h > 0.45 && h < 0.75 && abs(px - 0.5) < 0.12) {
			col *= 0.45;
		}
	} else if (dir.y < 0.0) {
		col = vec3(0.13, 0.1, 0.075);
	} else {
		col = vec3(0.55, 0.52, 0.48);
	}
	// A lit room is bright under its lamp and falls off toward the floor and
	// the back; a dark one keeps a trace of the street's glow near the glass.
	float light = mix(0.4, 1.0, h) * mix(1.0, 0.6, deep);
	float flicker = r2 > 0.93 ? 0.75 + 0.25 * sin(TIME * 23.0 + r1 * 40.0) * sin(TIME * 7.0) : 1.0;
	if (t_back <= t_y && h < 0.38) {
		// A cabinet or desk against the back wall in some rooms.
		float fx = fract(dot(hit, along) / room_width + r1 * 3.0);
		if (r2 > 0.35 && fx > 0.15 && fx < 0.15 + 0.5 * r2) {
			col = vec3(0.12, 0.09, 0.07);
		}
	}
	vec3 inside = col * mix(vec3(0.05, 0.03, 0.025) * (1.0 - deep), lamp * light * flicker, lit);
	// Blinds down over the top of the glass in some rooms, lit from behind.
	float r3 = hash(room * 1.7 + n.xz * 5.0);
	float on_glass = (lpos.y - level * storey) / storey;
	if (r3 > 0.6 && on_glass > mix(0.55, 0.78, r3)) {
		float slat = smoothstep(0.35, 0.5, fract(lpos.y / 0.07));
		vec3 blind = vec3(0.5, 0.45, 0.38) * mix(vec3(0.04), lamp * 0.7, lit);
		inside = mix(inside, blind, 0.35 + 0.6 * slat);
	}
	// From across the field a lit room reads as a lit window, as one does.
	float far = smoothstep(25.0, 90.0, length(lpos - leye));
	inside = mix(inside, lamp * 0.55, far * lit);
	ALBEDO = vec3(0.02);
	METALLIC = 0.6;
	ROUGHNESS = 0.08;
	EMISSION = inside * mix(0.6, glow, lit);
}
