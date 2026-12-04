shader_type spatial;
// Frozen water: a river's or a lake's sheet of ice (`Look.ice_sheet`). Two
// Material Maker sets laid in the mesh's own UV, in metres (U across a river
// and V along its flow, or x and z on a lake): safe ice (RiverIce, milky
// under wind-packed snow) and young black ice over deep water (ThinIce).
// UV2.x says how far inside the thin ice a vertex is, in metres (below 0 is
// safe ice; a river has none), so the edge is drawn where the rules put it,
// a little ragged, with a band of pale shattered ice on its safe side.
// COLOR.r is snow drifted onto the ice at its banks. Wind-blown snow lies
// in patches on the safe ice, never on the thin, so the two read apart
// from far off.

uniform sampler2D safe_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D safe_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D safe_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D thin_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D thin_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D thin_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
// Tiles per metre (the sets tile at 4 m).
uniform float tex_scale = 0.25;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 snow_color : source_color = vec3(0.86, 0.9, 0.95);
// How much of the safe ice the wind's snow covers.
uniform float dust = 0.3;
// How far under the black ice its lower layer of bubbles and cracks shows.
uniform float depth = 0.45;
// How wide the pale shattered band is on the thin ice's safe side, metres.
uniform float rim = 2.2;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * tex_scale;
	float big = texture(noise_tex, wpos.xz * 0.011).r;
	float mid = texture(noise_tex, wpos.xz * 0.043 + vec2(0.31, 0.17)).r;
	// Two scales of the safe set blended by a slow field, so its 4 m repeat
	// does not show from the shore.
	float swap = smoothstep(0.38, 0.62, big);
	vec3 sa = mix(texture(safe_albedo, p).rgb, texture(safe_albedo, p * 0.41 + 0.37).rgb, swap);
	float sr = mix(texture(safe_rough, p).r, texture(safe_rough, p * 0.41 + 0.37).r, swap);
	vec3 sn = mix(texture(safe_normal, p).xyz, texture(safe_normal, p * 0.41 + 0.37).xyz, swap);

	// The black ice, and a second layer under it drawn with parallax, so you
	// look down into it.
	vec3 ta = texture(thin_albedo, p).rgb;
	vec3 view = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 sink = -view.xz / max(view.y, 0.3) * depth;
	vec3 under = texture(thin_albedo, (UV + sink) * tex_scale * 0.73 + vec2(0.5, 0.21)).rgb;
	ta = max(ta, under * 0.45);
	float tr = texture(thin_rough, p).r;
	vec3 tn = texture(thin_normal, p).xyz;

	// Where the thin ice is: crisp at the rule's edge, wandering half a metre.
	float inside = UV2.x + (mid - 0.5) * 1.2;
	float thin = smoothstep(-0.25, 0.25, inside);
	// Shattered ice along its edge on the safe side: pale, rough, cracked.
	float band = smoothstep(-rim, -0.3, inside) * (1.0 - thin) * smoothstep(0.25, 0.55, mid + texture(safe_albedo, p * 2.3).g * 0.4);
	// Wind-blown snow on the safe ice, heavier at the banks.
	float drift = smoothstep(1.0 - dust, 1.15 - dust, mid * 0.6 + big * 0.5 + sa.r * 0.15) * 0.85;
	float snow = clamp(max(drift, COLOR.r * (0.75 + mid * 0.5)), 0.0, 1.0) * (1.0 - thin);

	vec3 alb = mix(sa * tint, ta, thin);
	alb = mix(alb, vec3(0.8, 0.86, 0.9), band * 0.6);
	alb = mix(alb, snow_color * (0.94 + sa.r * 0.08), snow);
	ALBEDO = alb;
	ROUGHNESS = mix(mix(mix(sr, tr, thin), 0.55, band * 0.6), 0.9, snow);
	// Black ice is a mirror of the sky only at grazing angles: keep its
	// reflection low so it stays dark from a distance too.
	SPECULAR = mix(0.5, 0.32, thin);
	NORMAL_MAP = mix(mix(sn, tn, thin), vec3(0.5, 0.5, 1.0), snow * 0.8);
}
