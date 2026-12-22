shader_type spatial;
// Blocks of ice in the cold store: clear and blue deep down, frosted white at the edges,
// with cracks and trapped air that shift as you walk past. UV/UV2 from mesh_kit.gd.

uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 flat_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	return a.y > max(a.x, a.z) ? p.xz : (a.x > a.z ? p.zy : p.xy);
}

void fragment() {
	vec3 rd = normalize(wp - CAMERA_POSITION_WORLD);
	rd = refract(rd, wn, 0.77);
	vec3 a = texture(wear_noise, flat_uv(wp, wn) * 0.7).rgb;
	vec3 b = texture(wear_noise, flat_uv(wp + rd * 0.18, wn) * 0.9 + 0.3).rgb;
	vec3 c = texture(wear_noise, flat_uv(wp + rd * 0.45, wn) * 0.6 + 0.6).rgb;
	float e = 1.0;
	if (UV2.x > 0.0) { e = min(e, min(UV.x, UV2.x - UV.x)); }
	if (UV2.y > 0.0) { e = min(e, min(UV.y, UV2.y - UV.y)); }
	if (UV2.x == 0.0 && UV2.y == 0.0) { e = 0.0; }
	vec3 col = mix(vec3(0.03, 0.17, 0.25), vec3(0.16, 0.42, 0.52), c.r);
	col = mix(col, vec3(0.50, 0.74, 0.80), smoothstep(0.25, 1.0, b.g) * 0.7);
	float frost = clamp(exp(-e * 11.0) * 0.85 + smoothstep(0.3, 1.0, a.r) * 0.4 + max(wn.y, 0.0) * 0.3, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.60, 0.80, 0.92), frost);
	EMISSION = col * 0.18 * (1.0 - frost);
	ROUGHNESS = mix(0.12, 0.7, frost);
	SPECULAR = 0.55;
}
