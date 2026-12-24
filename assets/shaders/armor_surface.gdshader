shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Worn gear as it is drawn whole: one material for every frame, helmet and
// pack (`GearShapes.worn_surface`). Hit, armor changes to `plate_wear.gdshader`,
// which draws the same surface with its damage over it.

#include "res://assets/shaders/armor_surface.gdshaderinc"

void vertex() {
	kind = gear_kind(COLOR);
	worn = gear_worn(COLOR);
	paint = gear_paint(COLOR);
	part = CUSTOM1;
	creases = CUSTOM2.xyz;
}

void fragment() {
	Gear g = gear_surface(UV);
	ALBEDO = g.col;
	ROUGHNESS = g.rough;
	METALLIC = g.metal;
	SPECULAR = 0.5;
	AO = g.ao;
	NORMAL = gear_normal(NORMAL, VERTEX, UV, g.lean, g.deep);
	EMISSION = g.light;
}
