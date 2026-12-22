shader_type spatial;
// High Roller's added trim (scripts/art/detail/casino.gd): a lit surface whose vertices also
// carry light from tubes and coves that have no real lamp. CUSTOM0 = that light, and which
// supply it hangs on: 0 the house lights (go out in the blackout), 1 neon, 2 a ceiling
// coffer lit from its own edge (house).
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metres = 1.0;       // 0 = use the mesh's own UV
uniform float rough = 0.4;
uniform float metal = 0.0;
uniform vec2 power = vec2(1.0);   // house, neon
varying flat vec4 lum;
varying vec3 wp;
varying flat vec3 wn;
void vertex() {
	lum = CUSTOM0;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 a = abs(wn);
	vec2 uv = UV;
	vec3 ta = vec3(1.0, 0.0, 0.0);
	vec3 tb = vec3(0.0, 0.0, 1.0);
	if (metres > 0.0) {
		if (a.y > 0.7) { uv = wp.xz; }
		else if (a.x > a.z) { uv = vec2(wp.z, -wp.y); ta = vec3(0.0, 0.0, 1.0); tb = vec3(0.0, -1.0, 0.0); }
		else { uv = vec2(wp.x, -wp.y); tb = vec3(0.0, -1.0, 0.0); }
		uv /= metres;
	}
	vec3 c = texture(tex, uv).rgb * COLOR.rgb;
	vec3 n = texture(nrm, uv).xyz * 2.0 - 1.0;
	if (metres > 0.0 || a.y > 0.7) {
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + ta * n.x - tb * n.y), 0.0)).xyz);
	}
	vec3 l = lum.rgb * (lum.a > 0.5 && lum.a < 1.5 ? power.y : power.x);
	if (lum.a > 1.5) {
		vec2 e2 = 0.5 - abs(UV - 0.5);
		float e = min(e2.x, e2.y);
		l *= 0.16 + exp(-e * 7.0) + 0.5 * exp(-e * 22.0);
	}
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	EMISSION = c * l;
}
