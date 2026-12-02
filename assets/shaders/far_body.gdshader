shader_type spatial;
// A real bot far off, drawn as a baked copy (core/visual/far_bodies.gd,
// core/visual/pose_baker.gd): its colour is baked into the vertices, lit
// and fogged like the body it stands in for.
render_mode cull_back, depth_draw_opaque;

void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ROUGHNESS = 0.8;
	METALLIC = 0.05;
}
