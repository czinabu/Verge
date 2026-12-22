shader_type spatial;
// Marks laid over open ground (`GroundDress.marks`): burnt earth in a crater,
// a drift of pale ash, a dark wet patch, a frost glaze. Each mark is a disc
// draped on the ground in one shared mesh. Its vertex colour is the mark's
// tint and COLOR.a how strongly it shows (1 in the middle, 0 at its rim).
// The rim is torn by noise rather than faded, so the mesh stays opaque
// (no sorting, one draw for every mark on the map). UV.x is the mark's
// seed, UV.y its kind: 0 plain, 1 burnt (embers glint in the black), 2
// glazed (a smooth sheen: ice, oil), 3 a trail (UV2: metres from its middle
// line and along it): two wheel ruts with their lugs pressed in and boot
// prints down the middle, nothing drawn between. View only.
render_mode cull_back;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_tile = 3.0;
uniform float detail_strength = 0.7;
uniform vec3 ember : source_color = vec3(1.0, 0.35, 0.08);
uniform float ember_energy = 1.4;
// How ragged a rim is: 0 a clean circle, 1 torn far in.
uniform float tear = 0.55;

varying vec3 wpos;

// How much of a trail shows at `p` (metres across, along) and, in y, how deep
// its tread is pressed there.
vec2 trail(vec2 p) {
	float rut = 1.0 - smoothstep(0.2, 0.27, abs(abs(p.x) - 0.95));
	float lug = step(0.5, fract(p.y / 0.2 + abs(abs(p.x) - 0.95) * 1.6));
	// A boot either side of the middle, a stride apart.
	float foot = p.x < 0.0 ? 0.0 : 0.38;
	vec2 b = vec2(abs(p.x) - 0.16, mod(p.y + foot, 0.76) - 0.38);
	float sole = 1.0 - smoothstep(0.8, 1.0, length(b / vec2(0.065, 0.16)));
	return vec2(max(rut, sole), rut * lug + sole * 0.8);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 unpack(vec4 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

void fragment() {
	float seed = UV.x;
	float kind = UV.y;
	float big = texture(noise_tex, wpos.xz * 0.045 + seed * 7.3).r;
	float fine = texture(noise_tex, wpos.xz * 0.21 + seed * 3.1).r;
	float edge = COLOR.a;
	// Torn rim: a mark reaches further where the noise is high.
	float reach = edge * (1.0 + tear) - tear * (1.0 - (big * 0.7 + fine * 0.3));
	vec2 worn = vec2(1.0, 0.0);
	if (kind > 2.5) {
		worn = trail(UV2);
		// Blown over in small bites toward its ends, not cut off.
		float bite = texture(noise_tex, wpos.xz * 0.63).r * 0.6 + fine * 0.4;
		reach = min(worn.x - 0.4, edge - 1.15 * (1.0 - bite) + 0.35);
	}
	if (reach < 0.02) {
		discard;
	}
	float body = smoothstep(0.02, 0.35, reach);
	vec2 duv = wpos.xz / detail_tile;
	vec3 scan = texture(detail_albedo, duv).rgb;
	float avg = max(dot(textureLod(detail_albedo, vec2(0.5), 12.0).rgb, vec3(0.333)), 0.05);
	float lum = clamp(dot(scan, vec3(0.333)) / avg, 0.3, 1.8);
	// The mark's colour is given like any Color in Godot, in sRGB.
	vec3 c = COLOR.rgb;
	vec3 tint = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	vec3 col = tint * mix(1.0, lum, detail_strength) * mix(0.8, 1.12, fine) * (1.0 - 0.42 * worn.y);
	// The rim blends into what is under it by darkening less, never by alpha.
	ALBEDO = col * mix(1.15, 1.0, body);
	vec3 tn = unpack(texture(detail_normal, duv));
	NORMAL_MAP = vec3(tn.xy * 0.5 * detail_strength + 0.5, 1.0);
	bool glazed = kind > 1.5 && kind < 2.5;
	ROUGHNESS = glazed ? mix(0.25, 0.08, body) : 1.0;
	SPECULAR = glazed ? 0.6 : 0.25;
	if (kind > 0.5 && kind < 1.5) {
		// Embers still glinting in the burnt middle.
		float glint = smoothstep(0.82, 0.9, texture(noise_tex, wpos.xz * 0.9 + seed).r) * smoothstep(0.45, 0.8, reach);
		EMISSION = ember * glint * ember_energy * (0.6 + 0.4 * sin(TIME * 1.3 + seed * 40.0 + wpos.x));
	}
}
