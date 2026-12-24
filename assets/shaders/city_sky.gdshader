shader_type sky;
// The sky over a lit city (`Look.atmosphere` with "clouds", the Concourse): the colours are
// worked out, the clouds are photographed. `clouds` is the upper half of a sky
// photo with its own colour taken out (`tools/sky_clouds/make_clouds.py`):
// red is how much cloud stands there, green how light it is against what is
// round it. So the clouds have real shapes while their light is this sky's:
// the last of the sunset from one side and the city's own glow from under
// them, both fading up the sky. Stars and a moon show in the gaps.
// It keeps the uniforms `Look.apply_mood` writes. Nothing reads TIME, so the
// radiance map is only drawn when a uniform changes.

uniform sampler2D clouds : filter_linear, repeat_enable;
uniform float rotation = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float energy = 1.0;
uniform float saturation = 1.0;

uniform vec3 sky_high : source_color = vec3(0.10, 0.12, 0.36);
uniform vec3 sky_mid : source_color = vec3(0.34, 0.27, 0.56);
// The air at the horizon and everything under it: the same colour the city's
// own haze ends in, so the far ground meets the sky without an edge.
uniform vec3 haze_color : source_color = vec3(0.5, 0.3, 0.36);
uniform float haze_height = 0.2;

// Where the sun went down (xz), and what it left there.
uniform vec2 dusk_from = vec2(0.57, 0.82);
uniform vec3 dusk_color : source_color = vec3(1.0, 0.55, 0.38);
uniform float dusk = 0.5;

uniform float cloud_cover = 0.9;
uniform vec3 cloud_light : source_color = vec3(0.66, 0.5, 0.7);
uniform vec3 cloud_shade : source_color = vec3(0.2, 0.17, 0.36);
// The city's light on the undersides, and how high up the sky it reaches.
uniform vec3 city_color : source_color = vec3(1.0, 0.55, 0.42);
uniform float city_glow = 0.4;
uniform float city_reach = 0.35;

uniform float stars = 0.0;
uniform vec3 moon_dir = vec3(-0.5, 0.6, -0.6);
// Radians across; 0 for no moon.
uniform float moon_size = 0.0;
uniform vec3 moon_color : source_color = vec3(0.95, 0.95, 0.9);

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float bumps(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 low = vec4(hash31(i), hash31(i + vec3(1, 0, 0)), hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)));
	i.z += 1.0;
	vec4 high = vec4(hash31(i), hash31(i + vec3(1, 0, 0)), hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)));
	vec4 m = mix(low, high, f.z);
	return mix(mix(m.x, m.y, f.x), mix(m.z, m.w, f.x), f.y);
}

// Stars: at most one to a cell, each a point about a pixel wide (`pixel`, in
// radians) whatever the screen or the zoom, so none winks as the view turns.
float star_field(vec3 d, float pixel) {
	vec3 p = d * 130.0;
	vec3 cell = floor(p);
	float pick = hash31(cell + 7.0);
	if (pick < 0.90) {
		return 0.0;
	}
	vec3 at = cell + 0.25 + 0.5 * vec3(hash31(cell + 17.0), hash31(cell + 31.0), hash31(cell + 53.0));
	float off = length(normalize(at) - d) / max(pixel, 0.0004);
	float bright = pow((pick - 0.90) / 0.10, 5.0);
	return exp(-off * off) * (0.12 + 1.6 * bright);
}

void sky() {
	vec3 d = EYEDIR;
	float pixel = max(length(dFdx(d)), length(dFdy(d)));
	if (d.y <= 0.0) {
		COLOR = haze_color;
	} else {
		float up = d.y;
		// One fall-off up the sky does for the gradient, the dusk and its
		// light on the clouds: this fills the screen, so it has to be cheap.
		float low = exp(-up * 2.2);
		float toward = 0.5 + 0.5 * dot(normalize(d.xz + vec2(0.00001)), dusk_from);
		vec3 last_light = dusk_color * (dusk * toward * toward * low);

		vec2 uv = vec2(fract(SKY_COORDS.x + rotation), min(SKY_COORDS.y * 2.0, 0.998));
		vec2 photo = textureLod(clouds, uv, 0.0).rg;
		// The photo's own pinch straight overhead is left out.
		float cover = smoothstep(0.08, 0.92, photo.r) * cloud_cover * (1.0 - smoothstep(0.965, 0.998, up));
		float light = smoothstep(0.22, 0.82, photo.g);

		vec3 c = mix(sky_high, sky_mid, low) + last_light * low;
		vec3 cloud = mix(cloud_shade, cloud_light, light);
		cloud += last_light * (0.25 + 0.9 * light);
		cloud += city_color * (city_glow * exp(-up / city_reach) * (0.35 + 0.9 * light));

		if (!AT_CUBEMAP_PASS && stars > 0.0 && up > 0.08) {
			c += vec3(0.85, 0.92, 1.0) * (star_field(d, pixel) * stars * smoothstep(0.08, 0.5, up));
		}
		if (moon_size > 0.0) {
			vec3 m = normalize(moon_dir);
			float facing = dot(d, m);
			// Its light in the air and on the clouds is spent well before a right angle.
			if (facing > 0.1) {
				float angle = acos(min(facing, 1.0));
				float off = angle / moon_size;
				if (off < 1.0) {
					vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), m));
					vec2 q = vec2(dot(d, side), dot(d, cross(m, side))) / sin(moon_size);
					vec3 on = vec3(q, sqrt(max(1.0 - dot(q, q), 0.0)));
					float seas = bumps(on * 2.3 + 4.0) * 0.6 + bumps(on * 6.0) * 0.28 + bumps(on * 17.0) * 0.12;
					// A little short of full, its dark side just showing.
					float lit = smoothstep(-0.08, 0.3, dot(on, normalize(vec3(0.75, 0.25, 0.6))));
					vec3 face = moon_color * (mix(0.42, 1.0, smoothstep(0.36, 0.62, seas)) * (0.03 + 0.97 * lit));
					c = mix(c, face * 1.25 + c * 0.35, smoothstep(1.0, 0.97, off));
				}
				// Its light in the air, stronger in thin cloud in front of it.
				float far_glow = exp(-max(off - 1.0, 0.0) * 0.12);
				float glow = far_glow * far_glow;
				glow *= glow;
				c += moon_color * ((0.10 * glow + 0.035 * far_glow) * (1.0 + 1.5 * cover * (1.0 - cover)));
				cloud += moon_color * (0.30 * light * far_glow);
			}
		}
		c = mix(c, cloud, cover);

		float l = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(l), c, saturation) * tint * energy;
		COLOR = mix(c, haze_color, exp(-up / max(haze_height, 0.001) * 2.2));
	}
}
