shader_type spatial;
// Jungle Temple's added stone, moss and roots, and the pyramid behind the map (graphics swarm,
// 2026-12-22). Textures are laid on in world space from three sides, so the made-in-code pieces
// need no UVs. Moss settles on what faces up. COLOR.r shades a piece; COLOR.g = 1 is all moss,
// 0 = bare. The pyramid keeps its own bumps and dirt from its model texture.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D own_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D own_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_own = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metres = 1.6;
uniform float moss_metres = 1.3;
uniform float moss_up = 0.8;        // how much moss lies on level faces
uniform float moss_low = 0.0;       // and how much climbs the walls in patches
uniform float bump = 1.2;
uniform float rough = 0.85;

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 nn = normalize(wn);
	vec3 w = pow(abs(nn), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec2 ux = vec2(wp.z, -wp.y);
	vec2 uy = wp.xz;
	vec2 uz = vec2(wp.x, -wp.y);
	vec3 col = texture(albedo_tex, ux / metres).rgb * w.x + texture(albedo_tex, uy / metres).rgb * w.y + texture(albedo_tex, uz / metres).rgb * w.z;
	vec2 bx = texture(normal_tex, ux / metres).xy * 2.0 - 1.0;
	vec2 by = texture(normal_tex, uy / metres).xy * 2.0 - 1.0;
	vec2 bz = texture(normal_tex, uz / metres).xy * 2.0 - 1.0;
	col *= tint.rgb;
	float own_dark = 1.0;
	if (has_own) {
		vec3 o = texture(own_tex, UV).rgb;
		own_dark = clamp(dot(o, vec3(0.3, 0.5, 0.2)) / 0.22, 0.25, 1.25);
	}
	// moss
	float blot = vnoise(wp.xz * 0.9 + wp.y * 0.7) * 0.6 + vnoise(vec2(wp.x + wp.z, wp.y) * 2.3) * 0.4;
	float up = smoothstep(0.35, 0.85, nn.y);
	float mk = max(up * smoothstep(1.0 - moss_up, 1.25 - moss_up, blot), smoothstep(1.0 - moss_low, 1.12 - moss_low, blot));
	mk = max(mk * step(0.001, moss_up + moss_low), COLOR.g);
	if (mk > 0.01) {
		vec3 mc = texture(moss_tex, ux / moss_metres).rgb * w.x + texture(moss_tex, uy / moss_metres).rgb * w.y + texture(moss_tex, uz / moss_metres).rgb * w.z;
		col = mix(col, mc * (0.75 + 0.5 * blot), mk);
		bx = mix(bx, texture(moss_n, ux / moss_metres).xy * 2.0 - 1.0, mk);
		by = mix(by, texture(moss_n, uy / moss_metres).xy * 2.0 - 1.0, mk);
		bz = mix(bz, texture(moss_n, uz / moss_metres).xy * 2.0 - 1.0, mk);
	}
	col *= own_dark * COLOR.r;
	vec3 n = nn + (vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, -by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z) * bump;
	if (has_own) {
		NORMAL_MAP = texture(own_n, UV).rgb;
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	}
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.95, mk);
	SPECULAR = 0.3;
}
