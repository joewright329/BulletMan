shader_type spatial;
// Jungle Temple's forest floor (graphics swarm, 2026-12-22): leaf-strewn soil, moss that grows
// in drifts and up to the river, wet hollows, a muddy pebbled bank, and sunlight broken up by
// the canopy. The broken sunlight is in light(), so it moves with the real sun and shadows.
// Everything is in world space: the ground is one big flat box.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // the map's mud: bullets and footsteps read the surface kind from this
uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 river = vec2(31.0, 3.0);    // centre x and half width
uniform float moss_amount = 0.66;
uniform float shade = 0.26;              // sunlight left under a leaf shadow

varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz;
	mat2 rot = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	float big = vnoise(p * 0.085 + 3.7);
	float mid = vnoise(p * 0.31 + 11.0);
	float small = vnoise(p * 1.3);
	// soil at two scales, swapped in patches, so no leaf turns up twice in view
	float sw = smoothstep(0.42, 0.58, vnoise(p * 0.17 + 40.0) * 0.8 + small * 0.2);
	vec2 sa = p / 2.9;
	vec2 sb = rot * p / 3.7 + 0.37;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec3 soil;
	vec3 sn;
	if (sw < 0.99) {   // two reads only in the seams between patches
		soil = textureGrad(soil_tex, sa, dx / 2.9, dy / 2.9).rgb;
		sn = textureGrad(soil_n, sa, dx / 2.9, dy / 2.9).xyz;
	}
	if (sw > 0.01) {
		vec3 sb_c = textureGrad(soil_tex, sb, rot * dx / 3.7, rot * dy / 3.7).rgb;
		vec3 sb_n = textureGrad(soil_n, sb, rot * dx / 3.7, rot * dy / 3.7).xyz;
		soil = sw < 0.99 ? mix(soil, sb_c, sw) : sb_c;
		sn = sw < 0.99 ? mix(sn, sb_n, sw) : sb_n;
	}
	sn = sn * 2.0 - 1.0;
	soil = mix(vec3(dot(soil, vec3(0.3, 0.5, 0.2))), soil, 0.72) * vec3(0.58, 0.63, 0.66);
	vec2 ma = rot * p / 2.3;

	float to_bank = abs(p.x - river.x) - river.y;   // metres from the water's edge
	float bank = 1.0 - smoothstep(0.1, 1.5 + mid * 1.2, to_bank);
	// moss: where the slow noise says, with an edge that follows the soil's own bumps
	float grow = big * 0.62 + mid * 0.38 + small * 0.10 + (1.0 - smoothstep(1.0, 6.0, to_bank)) * 0.16;
	float lum = dot(soil, vec3(0.3, 0.5, 0.2));
	float mk = smoothstep(0.0, 0.10, grow - (0.72 - moss_amount * 0.4) + (0.055 - lum) * 0.7);
	mk *= 1.0 - bank * 0.9;
	vec3 col = soil;
	vec3 n = sn;
	if (mk > 0.01) {
		vec3 moss = textureGrad(moss_tex, ma, rot * dx / 2.3, rot * dy / 2.3).rgb;
		vec3 mn = textureGrad(moss_n, ma, rot * dx / 2.3, rot * dy / 2.3).xyz * 2.0 - 1.0;
		col = mix(soil, moss * vec3(0.66, 0.84, 0.78), mk);
		n = mix(sn, mn, mk);
	}
	col *= 0.66 + 0.62 * vnoise(p * 0.12 + 21.0) + 0.16 * (mid - 0.5);   // slow light and dark
	// the bank: darker, wetter, siltier toward the water
	col = mix(col, soil * vec3(0.62, 0.60, 0.56), bank * 0.85);
	// wet hollows that hold a film of water
	float hollow = smoothstep(0.70, 0.80, vnoise(p * 0.23 + 77.0) * 0.8 + small * 0.2) * (1.0 - mk);
	float wet = max(hollow, bank * 0.8);
	col *= 1.0 - hollow * 0.5;
	n.xy *= 1.0 - hollow * 0.75;
	vec3 wn = normalize(vec3(n.x * 1.15, 1.0, -n.y * 1.15));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.86, 0.95, mk), 0.34, wet);
	SPECULAR = mix(0.25, 0.5, wet);
}

void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 lc = LIGHT_COLOR * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		// gaps in the canopy: broad pools a few metres across with leafy, soft edges
		vec2 q = wp.xz + vec2(sin(TIME * 0.35), cos(TIME * 0.28)) * 0.10;
		float g = vnoise(q * 0.19 + 5.0) * 0.62 + vnoise(q * 0.62 + 9.0) * 0.26 + vnoise(q * 2.1) * 0.12;
		float open = smoothstep(0.49, 0.59, g);
		lc *= mix(vec3(shade * 0.85, shade, shade * 0.85), vec3(1.25, 1.17, 0.98), open);
	}
	DIFFUSE_LIGHT += lc * nl / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float a = ROUGHNESS * ROUGHNESS;
	float nh = max(dot(NORMAL, h), 0.0);
	float dd = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += lc * nl * min(a * a / (PI * dd * dd), 6.0) * 0.04 * SPECULAR_AMOUNT;
}
