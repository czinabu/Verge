shader_type spatial;
// `ShotFx`'s muzzle flashes, drawn on the Blender flash shapes
// (`tools/blender/fx/build_fx.py`): UV.x runs from the bore out to the
// tips, UV.y across a petal or round a disc. White-hot at the bore, the
// gun's colour toward the tips, broken up by a flicker picked by
// CUSTOM.x (the seed); CUSTOM.y is how far through its life the flash
// is (the tips go first). COLOR is the colour, alpha the brightness.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

varying vec4 tint;
varying vec2 shape;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	tint = COLOR;
	shape = INSTANCE_CUSTOM.xy;
}

void fragment() {
	float out_t = UV.x;
	float across = abs(UV.y - 0.5) * 2.0;
	float n = noise(vec2(out_t * 5.0 + shape.x * 13.0, UV.y * 6.0 + shape.x * 7.0));
	// The tips burn out first as the flash ages.
	float reach = 1.0 - shape.y * 0.8;
	float body = (1.0 - smoothstep(reach * 0.55, reach, out_t + (n - 0.5) * 0.35));
	body *= 1.0 - smoothstep(0.5, 1.0, across) * 0.7;
	vec3 hot = mix(vec3(1.0, 0.97, 0.9), tint.rgb, smoothstep(0.05, 0.6, out_t));
	ALBEDO = hot * body * tint.a * mix(0.75, 1.25, n);
}
