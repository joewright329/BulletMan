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

// Three-sided texture lookups that only read the sides that show (most pixels: one or two).
vec3 tri(sampler2D t, vec3 p, vec3 dx, vec3 dy, vec3 w) {
	vec3 c = vec3(0.0);
	if (w.x > 0.0) { c += textureGrad(t, vec2(p.z, -p.y), vec2(dx.z, -dx.y), vec2(dy.z, -dy.y)).rgb * w.x; }
	if (w.y > 0.0) { c += textureGrad(t, p.xz, dx.xz, dy.xz).rgb * w.y; }
	if (w.z > 0.0) { c += textureGrad(t, vec2(p.x, -p.y), vec2(dx.x, -dx.y), vec2(dy.x, -dy.y)).rgb * w.z; }
	return c;
}
// The same for a normal map: the lean it adds, in world space.
vec3 tri_bump(sampler2D t, vec3 p, vec3 dx, vec3 dy, vec3 w) {
	vec3 b = vec3(0.0);
	if (w.x > 0.0) { vec2 n = textureGrad(t, vec2(p.z, -p.y), vec2(dx.z, -dx.y), vec2(dy.z, -dy.y)).xy * 2.0 - 1.0; b += vec3(0.0, n.y, n.x) * w.x; }
	if (w.y > 0.0) { vec2 n = textureGrad(t, p.xz, dx.xz, dy.xz).xy * 2.0 - 1.0; b += vec3(n.x, 0.0, -n.y) * w.y; }
	if (w.z > 0.0) { vec2 n = textureGrad(t, vec2(p.x, -p.y), vec2(dx.x, -dx.y), vec2(dy.x, -dy.y)).xy * 2.0 - 1.0; b += vec3(n.x, n.y, 0.0) * w.z; }
	return b;
}
vec3 sides(vec3 n) {
	vec3 w = max(abs(n) - 0.28, 0.0);
	w *= w;
	return w / (w.x + w.y + w.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 nn = normalize(wn);
	vec2 piece = has_own ? vec2(1.0, 0.0) : COLOR.rg;   // models carry no colours (they read as white)
	vec3 w = sides(nn);
	vec3 dx = dFdx(wp);
	vec3 dy = dFdy(wp);
	vec3 q = wp / metres;
	vec3 col = tri(albedo_tex, q, dx / metres, dy / metres, w);
	vec3 lean = has_own ? vec3(0.0) : tri_bump(normal_tex, q, dx / metres, dy / metres, w);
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
	mk = max(mk * step(0.001, moss_up + moss_low), piece.y);
	if (mk > 0.01) {
		vec3 mc = tri(moss_tex, wp / moss_metres, dx / moss_metres, dy / moss_metres, w);
		col = mix(col, mc * vec3(0.78, 0.92, 0.85) * (0.75 + 0.5 * blot), mk);
		if (!has_own) {
			lean = mix(lean, tri_bump(moss_n, wp / moss_metres, dx / moss_metres, dy / moss_metres, w), mk);
		}
	}
	col *= own_dark * piece.x;
	vec3 n = nn + lean * bump;
	if (has_own) {
		NORMAL_MAP = texture(own_n, UV).rgb;
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	}
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.95, mk);
	SPECULAR = 0.3;
}
