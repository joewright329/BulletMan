shader_type spatial;
// Polar Outpost's snow and ice (graphics swarm wave 2, 2026-12-22): wind-carved snow with cool
// hollows; the frozen lake drawn straight into the ground, with cracks at the surface and more
// of them below it, frost streaks and snow drifted over the shore; blue layered ice on the walls
// of the crevasse. World space, so the ground, the drifts on it and the snow on roofs all meet
// without a seam. scripts/art/detail/antarctica.gd uses it.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // snow or ice: also tells hits and footsteps what this is
uniform sampler2D snow_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ice_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wind_tex : filter_linear_mipmap_anisotropic, repeat_enable;   // RG slope, B height
uniform sampler2D lake_tex : filter_linear_mipmap_anisotropic, repeat_disable;  // R cracks, G snow on it, B clear and deep
uniform bool all_ice = false;      // crevasse floor, bridges, ice ramps
uniform bool block = false;        // free-standing ice blocks
uniform bool peaks = false;        // the far mountains: ice_tex holds rock
uniform bool has_lake = false;     // the big ground block only
uniform vec4 lake_rect = vec4(-28.0, 17.0, 56.0, 22.0);   // x, z, width, depth

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 ice_at(vec2 p, vec3 v, float crack, float deep_crack, float clear, out float frost) {
	vec2 under = v.xz / max(v.y, 0.28);              // how far a look into the ice slides per metre of depth
	vec3 top = texture(ice_tex, p / 4.5).rgb;
	vec3 low = texture(ice_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * (p - under * 0.45) / 9.0).rgb;
	vec3 c = mix(vec3(0.016, 0.050, 0.080), vec3(0.030, 0.115, 0.160), clear);
	c += low * vec3(0.14, 0.25, 0.30);
	c += vec3(0.045, 0.105, 0.135) * deep_crack * deep_crack;
	frost = smoothstep(0.16, 0.55, top.r);
	c = mix(c, vec3(0.42, 0.57, 0.68), frost * 0.50);
	return mix(c, vec3(0.52, 0.66, 0.75), smoothstep(0.12, 0.95, crack) * 0.72);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	bool side_on = n.y < 0.5;
	vec2 suv = abs(n.x) > abs(n.z) ? vec2(wp.z, -wp.y) : vec2(wp.x, -wp.y);
	vec2 uv = side_on ? suv : wp.xz;
	float far = smoothstep(14.0, 60.0, distance(CAMERA_POSITION_WORLD, wp));

	// snow
	vec2 wuv = mat2(vec2(0.86, 0.51), vec2(-0.51, 0.86)) * uv;     // ridges lie across the wind
	vec3 w1 = texture(wind_tex, wuv / 11.0).rgb;
	vec3 w2 = texture(wind_tex, wuv.yx / 37.0 + 0.31).rgb;
	vec3 s1 = texture(snow_tex, uv / 5.0).rgb;
	vec3 s2 = texture(snow_tex, wuv / 13.0).rgb;
	vec3 snow = mix(s1, s2, 0.5);
	float hollow = w1.b * 0.6 + w2.b * 0.4;
	snow *= mix(vec3(0.72, 0.80, 0.92), vec3(1.0, 0.99, 0.97), smoothstep(0.18, 0.62, hollow));
	vec2 slope = (w1.rg - 0.5) * mix(0.44, 0.20, far) + (w2.rg - 0.5) * 0.24;
	slope = vec2(slope.x * 0.86 - slope.y * 0.51, slope.x * 0.51 + slope.y * 0.86);
	vec2 fine = (texture(snow_n, uv / 5.0).xy - 0.5) * 1.4 * (1.0 - far);
	slope += vec2(-fine.x, fine.y);
	vec3 bent;
	if (side_on) {
		vec3 along = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		bent = normalize(n - along * slope.x * 0.5 + vec3(0.0, slope.y * 0.5, 0.0));
	} else {
		bent = normalize(n - vec3(slope.x, 0.0, slope.y));
	}
	vec3 col = snow;
	float rough = 0.86;
	float spec = 0.22;

	float ice = 0.0;
	if (peaks) {
		// wind-packed snow everywhere it can lie, bare rock on the steep faces and in ribs
		vec3 m1 = texture(wind_tex, wp.xz / 90.0).rgb;
		vec3 m2 = texture(wind_tex, wp.zx / 34.0).rgb;
		vec3 rock = (texture(ice_tex, (wp.xz + wp.y) / 23.0).rgb + 0.035) * vec3(1.15, 1.30, 1.60);
		float lies = smoothstep(0.66, 0.82, n.y + (m1.b - 0.45) * 0.34 + (m2.b - 0.45) * 0.30);
		col = mix(rock, vec3(0.62, 0.70, 0.82), lies);
		bent = normalize(n - vec3(m1.r - 0.5, 0.0, m1.g - 0.5) * 0.45);
	} else if (!side_on) {
		float crack = 0.0;
		float deep = 0.0;
		float lie = 1.0;
		float clear = w2.b;
		vec2 in_lake = (wp.xz - lake_rect.xy) / lake_rect.zw;
		if (all_ice) {
			lie = block ? 1.0 : smoothstep(0.60, 0.86, w1.b * 0.55 + w2.b * 0.55);
			ice = 1.0;
		} else if (has_lake && wp.y < 0.02 && all(greaterThan(in_lake, vec2(0.0))) && all(lessThan(in_lake, vec2(1.0)))) {
			vec3 l = texture(lake_tex, in_lake).rgb;
			vec2 under = v.xz / max(v.y, 0.28);
			crack = l.r;
			deep = texture(lake_tex, (wp.xz - under * 0.35 - lake_rect.xy) / lake_rect.zw).r;
			lie = l.g;
			clear = l.b;
			ice = 1.0;
		}
		if (ice > 0.0) {
			float frost;
			vec3 ic = ice_at(wp.xz, v, crack, deep, clear, frost);
			if (all_ice) ic = mix(ic, vec3(0.24, 0.38, 0.48), 0.45);   // trodden and scuffed: fighters stand out on it
			float k = smoothstep(0.22, 0.72, lie + (w1.b - 0.45) * 0.45 + (s1.r - 0.84) * 1.6 + (frost - 0.3) * 0.12);
			// a thin rim of wet blue where the snow stops
			col = mix(ic, snow, k);
			bent = normalize(mix(normalize(n - vec3(slope.x, 0.0, slope.y) * 0.05 + vec3(0.0, 0.0, crack * 0.05)), bent, k));
			rough = mix(mix(all_ice ? 0.45 : 0.17, 0.5, max(frost, crack * 0.6)), rough, k);
			spec = mix(all_ice ? 0.12 : 0.45, spec, k);   // the crevasse floor must not mirror the warm horizon: it went brown
		}
	} else if (wp.y < 0.0 || block) {
		// crevasse wall: snow at the lip, then layers of old ice, darker and bluer going down
		float d = block ? 1.0 : -wp.y + (w1.b - 0.5) * 0.7;
		float k = smoothstep(0.12, 0.75, d);
		vec3 band = texture(wind_tex, vec2(suv.x / 15.0, suv.y / 3.1)).rgb;
		vec3 grain = texture(ice_tex, suv / 3.6).rgb;
		vec3 ic = mix(vec3(0.115, 0.33, 0.46), vec3(0.50, 0.71, 0.82), smoothstep(0.2, 0.75, block ? mix(0.42, band.b, 0.35) : band.b));
		ic = ic * (0.72 + 1.6 * grain.g) * mix(1.0, 0.62, smoothstep(0.6, 2.6, -wp.y));
		col = mix(snow, ic, k * 0.92);
		bent = normalize(mix(bent, normalize(bent + vec3(0.0, (band.g - 0.5) * 0.9, 0.0)), k));
		rough = mix(rough, 0.38, k);
		spec = mix(spec, 0.45, k);
	}
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
