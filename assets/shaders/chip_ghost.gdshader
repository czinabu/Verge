// Phase Step's afterimage (`ChipView`): the body as it stood when it
// stepped, see-through and lit at its rim, breaking up into specks from
// the feet up as `fade` runs from 1 to 0.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform vec4 tint : source_color = vec4(0.62, 0.32, 1.0, 1.0);
uniform float fade = 1.0;
// The body's height, so the break-up climbs it.
uniform float height = 1.8;

varying vec3 local_pos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 cell = floor((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 22.0);
	float n = hash3(cell);
	float gone = 1.0 - fade;
	float climb = clamp(local_pos.y / max(height, 0.1), 0.0, 1.0);
	float cut = gone * 1.4 - (1.0 - climb) * 0.3;
	if (n < cut) {
		discard;
	}
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	float burn = smoothstep(cut + 0.12, cut, n) * step(0.001, gone);
	ALBEDO = tint.rgb * (0.15 + rim * 1.4 + burn * 2.5) * fade;
	ALPHA = 1.0;
}
