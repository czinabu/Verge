shader_type spatial;
// Melee weapons: blades and heads (`part` 1) of brushed steel, fittings
// (0.5) of dark gunmetal and grips (0) of black wrap, worn on the corners
// and dirty in the seams the way our own guns are (gun_surface.gdshader).
// The energy is a thin hot line on the cutting edge and nothing else. Our own
// models bring an atlas of what is near a corner, a seam or the edge
// (`mapped`, `tools/blender/melee.py`); a part built in code has none and
// takes its edge from its own box.

// The model's own atlas (UV): red near a corner, green open to the air,
// blue near the cutting edge (1 on it, 0 from CUT_REACH away).
uniform sampler2D wear_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool mapped = false;
// The grain our own guns share (`Look.GUN_DETAIL`).
uniform sampler2DArray detail_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float gear_detail = 1.0;
uniform vec3 energy_color : source_color = vec3(0.3, 0.85, 1.0);
uniform float energy = 1.0;
// How worn out the one holding it is (`ActorSkin._update_worn`): the energy
// sinks and gutters like a failing lamp. It only ever dims, so it is never
// taken for the glint of a blow on its way.
instance uniform float gutter = 0.0;
// 1 for an edge (alloy), 0.5 for a fitting (gunmetal), 0 for a grip (polymer).
uniform float part = 1.0;
// How much of the finish is gone (0 as issued, 1 a wreck), and how much dirt
// sits in the seams.
uniform float wear = 0.35;
uniform float grime = 0.35;
// Object-space units a metre, so grain and edge keep their size.
uniform float unit = 1.0;
// The lit edge: how wide its core is and how far its heat reaches into the
// steel (metres), and how bright each is.
uniform float edge_core = 0.0009;
uniform float edge_heat = 0.002;
uniform float core_glow = 1.1;
uniform float heat_glow = 0.1;
uniform float pulse_speed = 2.2;
const float CUT_REACH = 0.012;
// The part's own object-space bounds, so the energy edge can run along the
// outer edges of a flat blade whatever the angle it is seen from.
// `edge_axis` is the mesh axis the blade is wide along (Look.blade_axes),
// and -1 for a part that is not flat or not edged (a hammer head), which
// gets no cutting edge.
uniform vec3 box_min = vec3(-1.0);
uniform vec3 box_max = vec3(1.0);
uniform int edge_axis = -1;
// The blade's thin axis (the flat's normal), from Look.blade_axes.
uniform int flat_axis = -1;
// The mesh axis that runs up the weapon: the steel is brushed along it.
uniform int length_axis = 1;

// Folding away (Look.set_extend): at `extend` 0 the part of the mesh more
// than nothing along `fold_axis` past `fold_origin` (object space) slides in:
// the first `fold_slide` of it shrinks to `fold_keep` of its length and the
// rest moves down with it. A blade folds all of itself into the hilt.
uniform float extend = 1.0;
// Same storm curve as character.gdshader. Worn blades set `storm_pop`.
global uniform float storm_fog_active = 0.0;
global uniform vec3 storm_fog_color : source_color = vec3(0.5);
global uniform float storm_fog_density = 0.01;
global uniform float storm_fog_depth = 0.0;
global uniform float storm_fog_begin = 0.0;
global uniform float storm_fog_end = 0.0;
global uniform float storm_fog_curve = 1.0;
global uniform float storm_fog_height = 0.0;
global uniform float storm_fog_height_density = 0.0;
uniform float storm_clear = 16.0;
uniform float storm_full = 72.0;
uniform float storm_keep_near = 0.2;
uniform float storm_rim_strength = 1.0;
uniform float storm_pop = 0.0;
uniform vec3 storm_rim : source_color = vec3(0.3, 0.9, 1.0);
uniform vec3 fold_origin = vec3(0.0);
uniform vec3 fold_axis = vec3(0.0, 1.0, 0.0);
uniform float fold_slide = 0.0;
uniform float fold_keep = 1.0;

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	if (fold_slide > 0.0 && extend < 1.0) {
		float d = dot(VERTEX - fold_origin, fold_axis);
		if (d > 0.0) {
			float k = mix(fold_keep, 1.0, extend);
			float folded = d < fold_slide ? d * k : d - fold_slide * (1.0 - k);
			VERTEX += fold_axis * (folded - d);
		}
	}
	opos = VERTEX;
	onrm = NORMAL;
}

// Axes picked by a dot product, never a dynamic index (some Vulkan drivers
// cannot compile one).
vec3 axis_of(int i) {
	return vec3(float(i == 0), float(i == 1), float(i == 2));
}

void fragment() {
	bool steel = part > 0.75;
	bool fitting = !steel && part > 0.25;
	vec3 col = steel ? vec3(0.4, 0.41, 0.43) : (fitting ? vec3(0.05, 0.055, 0.063) : vec3(0.022, 0.022, 0.024));
	float metal = steel ? 1.0 : (fitting ? 0.85 : 0.0);
	float rough = steel ? 0.3 : (fitting ? 0.4 : 0.85);
	vec3 own = mapped ? texture(wear_map, UV).rgb : vec3(0.0, 1.0, 0.0);

	// How far this spot is from the cutting edge, in metres.
	float edge = 1.0;
	if (mapped) {
		edge = (1.0 - own.b) * CUT_REACH + step(own.b, 0.03);
	} else if (steel && edge_axis >= 0) {
		vec3 ax = axis_of(edge_axis);
		float half_w = max(dot(box_max - box_min, ax) * 0.5, 1e-4);
		edge = max(half_w - abs(dot(opos - (box_max + box_min) * 0.5, ax)), 0.0) / unit;
	}

	if (gear_detail > 0.5) {
		// The grain, laid flat the way each face mostly faces and brushed
		// along the weapon.
		vec3 along = axis_of(length_axis);
		vec3 n = abs(onrm) * (1.0 - along);
		vec3 side = n.x >= n.y && n.x >= n.z ? vec3(1.0, 0.0, 0.0) : (n.y >= n.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
		vec3 across = cross(side, along);
		vec2 at = vec2(dot(opos, along), dot(opos, across)) / (unit * 0.1);
		vec4 fine = texture(detail_map, vec3(at * (part < 0.25 ? 0.7 : 1.0), part < 0.25 ? 1.0 : 0.0));
		float broad = texture(detail_map, vec3(at * 0.17 + 0.31, 2.0)).a;
		col *= 1.0 + (fine.b - 0.5) * 1.1 + (broad - 0.5) * 0.07;
		rough = clamp(rough + (0.5 - fine.b) * (steel ? 0.45 : 0.7) + (broad - 0.5) * (steel ? 0.05 : 0.18), 0.12, 1.0);

		// Bare where it rubs: the corners, in bites.
		float ease = steel ? 0.7 : (fitting ? 0.95 : 0.45);
		float rub = pow(own.r, 2.5) + (broad - 0.5) * 0.3 + (fine.a - 0.5) * 0.3 - mix(1.3, 0.55, wear * ease);
		float bare = smoothstep(0.0, 0.09, rub);
		vec3 under = steel ? vec3(0.66, 0.66, 0.67) : (fitting ? vec3(0.2, 0.205, 0.215) : vec3(0.055, 0.055, 0.057));
		col = mix(col, under * (0.75 + 0.5 * fine.b), bare);
		rough = mix(rough, steel ? 0.24 : (fitting ? 0.38 : 0.6), bare);

		// Freshly ground toward the edge, dull and stained on the flat.
		if (steel && mapped) {
			float honed = smoothstep(0.011, 0.007, edge);
			float stain = smoothstep(0.55, 1.0, broad + (fine.a - 0.5) * 0.3) * wear * (1.0 - honed);
			col = mix(col * mix(0.72, 1.12, honed), vec3(0.2, 0.19, 0.175), stain * 0.3);
			rough = clamp(rough + mix(0.1, -0.06, honed) + stain * 0.12, 0.12, 1.0);
			metal = mix(metal, 0.75, stain);
		}

		// Dirt: thick in the seams, a thin uneven film over the rest.
		float seam = (1.0 - own.g) * (0.65 + 0.7 * fine.a);
		float dirt = clamp((seam * 1.3 + smoothstep(0.55, 1.0, broad) * 0.08) * grime, 0.0, 0.85) * (1.0 - bare * 0.7);
		col = mix(col, vec3(0.034, 0.029, 0.023), dirt);
		rough = mix(rough, 0.92, dirt);
		metal *= 1.0 - dirt * 0.8;
		AO = mix(1.0, own.g, 0.7);

		vec3 bump = (along * (fine.r - 0.5) + across * (fine.g - 0.5)) * (part < 0.25 ? 1.0 : 0.55);
		NORMAL = normalize(NORMAL + normalize((MODEL_NORMAL_MATRIX * (onrm + bump))) - normalize(MODEL_NORMAL_MATRIX * onrm));
	}
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.12, 1.0);
	SPECULAR = 0.5;

	// The lit edge: a hairline that never falls under a pixel's width, so it
	// is still there across a room, and a little heat behind it.
	float pixel = length(vec2(dFdx(opos.x), dFdy(opos.x))) + length(vec2(dFdx(opos.y), dFdy(opos.y))) + length(vec2(dFdx(opos.z), dFdy(opos.z)));
	pixel = min(pixel / unit, 0.01);
	float line = 1.0 - smoothstep(edge_core, edge_core + max(pixel, 0.0004), edge);
	float heat = exp(-edge / max(edge_heat, 1e-4)) * clamp(1.0 - edge / CUT_REACH, 0.0, 1.0);
	float pulse = 0.9 + 0.1 * sin(TIME * pulse_speed + dot(opos, axis_of(length_axis)) / unit * 18.0);
	vec3 glow = energy_color * (line * core_glow + heat * heat_glow) * pulse;
	// The steel under the line gives way to it, so its colour is not washed
	// out by the daylight on the metal.
	ALBEDO *= 1.0 - clamp(line + heat * min(heat_glow, 1.0) * 0.6, 0.0, 0.9);
	// Uneven slow dips (three a second at the most), never a strobe.
	float dips = smoothstep(0.35, 0.95, 0.5 + 0.28 * sin(TIME * 17.0) + 0.3 * sin(TIME * 7.3 + 1.7));
	EMISSION = glow * energy * (1.0 - gutter * (0.3 + 0.62 * dips));
	float dist = length(VERTEX);
	float storm_edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	float storm_band = smoothstep(8.0, 22.0, dist) * (1.0 - smoothstep(60.0, 95.0, dist));
	EMISSION += storm_rim * storm_edge * storm_rim_strength * storm_pop * storm_band;
	float amount = 0.0;
	if (storm_fog_active > 0.5) {
		if (storm_fog_depth > 0.5) {
			float fog_z = smoothstep(storm_fog_begin, storm_fog_end, dist);
			amount = pow(max(fog_z, 0.0), max(storm_fog_curve, 0.001)) * storm_fog_density;
		} else {
			amount = 1.0 - exp(-dist * storm_fog_density);
		}
		float world_y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
		float y_dist = world_y - storm_fog_height;
		float vfog = 1.0 - exp(min(0.0, y_dist * storm_fog_height_density));
		amount = max(amount, vfog);
		float far = clamp((dist - storm_clear) / max(storm_full - storm_clear, 0.001), 0.0, 1.0);
		float keep = mix(mix(1.0, storm_keep_near, storm_pop), 1.0, far);
		amount *= keep;
	}
	FOG = vec4(storm_fog_color, clamp(amount, 0.0, 1.0));
}
