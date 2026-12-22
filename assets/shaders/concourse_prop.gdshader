shader_type spatial;
// The Concourse's lamps, trees, benches, climbing plants and fountain
// (`worlds/plaza/plaza_kit.gd`): one material for all of them, what a face
// is made of carried by its vertices, so a whole tree is one draw. COLOR is
// its colour, COLOR.a how much of a metal it is; UV.x is above 0 on a leaf
// (how far it sways), UV.y how brightly it is lit from within. Leaves are
// cut in geometry, never a see-through texture, so a canopy has no
// overdraw to blend.
render_mode cull_disabled;

uniform vec3 lamp : source_color = vec3(1.0, 0.72, 0.40);
uniform float lamp_energy = 3.2;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 1.1 + root.x * 0.4 + root.z * 0.3;
	VERTEX.x += sin(t + VERTEX.y * 1.7 + VERTEX.z) * UV.x;
	VERTEX.z += cos(t * 0.8 + VERTEX.x * 1.9) * UV.x;
}

void fragment() {
	bool leaf = UV.x > 0.0005;
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = col;
	METALLIC = COLOR.a * 0.5;
	ROUGHNESS = leaf ? 0.7 : mix(0.62, 0.38, COLOR.a);
	SPECULAR = leaf ? 0.2 : 0.4;
	if (leaf) {
		// Lit as the round of the canopy, whichever way the leaf itself lies.
		NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
		BACKLIGHT = col * 0.5;
	}
	EMISSION = col * (leaf ? 0.12 : 0.05) + (leaf ? col * 6.0 : vec3(1.0)) * lamp * lamp_energy * UV.y;
}
