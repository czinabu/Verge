// Kinetic Barrier's shell (`ChipView`): the hex cells of `chip_shell.glb`
// drawn as lit lines over a faint fill, brighter at the rim. A round that
// strikes it leaves a bright spot and a ring running out over the cells
// (`hits`); as the barrier wears, cells crack (`cracks`), and at its end
// they break away (`shatter`). UV: U is how far a point is from its
// cell's middle (1 on the edge), V a number for the cell.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.12, 1.0);
// Overall strength: 0 out, 1 up.
uniform float strength = 1.0;
uniform float cracks = 0.0;
uniform float shatter = 0.0;
// Each hit: xyz its direction from the middle (the shell's own frame), w
// seconds since it struck (below 0: none).
uniform vec4 hits[4];
uniform float line_width = 0.1;

varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	float edge = UV.x;
	float id = UV.y;
	if (id < shatter) {
		discard;
	}
	float line = smoothstep(1.0 - line_width, 1.0 - line_width * 0.4, edge);
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 3.0);
	float glow = 0.05 + line * 0.55 + rim * 0.5;
	// Cracked cells flicker dark with hot edges.
	float cracked = step(id, cracks * 0.7);
	glow = mix(glow, line * 1.6 + 0.01, cracked);
	vec3 n = normalize(dir);
	float hit_glow = 0.0;
	for (int i = 0; i < 4; i++) {
		float age = hits[i].w;
		if (age < 0.0 || age > 0.6) {
			continue;
		}
		float ang = acos(clamp(dot(n, normalize(hits[i].xyz)), -1.0, 1.0));
		float fade = 1.0 - age / 0.6;
		hit_glow += exp(-ang * ang * 90.0) * 4.0 * fade;
		float ring_at = age * 3.2;
		float ring = exp(-pow((ang - ring_at) * 14.0, 2.0)) * fade;
		hit_glow += ring * (0.4 + line * 1.6);
	}
	glow += hit_glow;
	// The edge of a breaking cell burns bright as it goes.
	glow += smoothstep(shatter + 0.08, shatter, id) * step(0.001, shatter) * 2.0;
	// Seen from inside (its wearer's own eyes, either view, when the
	// camera is within it) the cells are kept faint, so it never blinds.
	float inside = 1.0 - smoothstep(0.85, 1.0, distance(CAMERA_POSITION_WORLD, NODE_POSITION_WORLD) / max(length(MODEL_MATRIX[0].xyz), 0.01));
	ALBEDO = tint.rgb * glow * strength * 1.4 * mix(1.0, 0.14, inside);
	ALPHA = 1.0;
}
