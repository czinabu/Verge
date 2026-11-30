shader_type spatial;
// Planted greenery (`Look.foliage`), view only: a clump of long leaves
// arching out of a pot, drawn as a MultiMesh. UV.y runs from a leaf's
// root (0) to its tip (1): the leaf darkens toward the root, sways more
// toward the tip, and its tip glows faintly in the instance colour, the
// lit accent of a city kept green under lamps. Both sides drawn.
render_mode cull_disabled;

uniform vec3 root_color : source_color = vec3(0.04, 0.1, 0.07);
uniform vec3 leaf_color : source_color = vec3(0.13, 0.3, 0.19);
uniform float tip_glow = 0.55;
uniform float sway = 0.05;

varying vec3 accent;

void vertex() {
	accent = COLOR.rgb;
	float bend = UV.y * UV.y;
	vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 1.3 + world.x * 0.4 + world.z * 0.3;
	VERTEX.x += sin(t + VERTEX.y * 2.0) * sway * bend;
	VERTEX.z += cos(t * 0.8 + VERTEX.x * 2.0) * sway * bend;
}

void fragment() {
	float along = UV.y;
	// A paler vein down the middle of each leaf.
	float vein = 1.0 - smoothstep(0.0, 0.18, abs(UV.x - 0.5));
	vec3 col = mix(root_color, leaf_color, smoothstep(0.0, 0.6, along));
	col *= 1.0 + vein * 0.35;
	ALBEDO = col;
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	BACKLIGHT = leaf_color * 0.6;
	EMISSION = accent * pow(along, 6.0) * tip_glow;
}
