shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Jungle Temple's trees, roots and vines (graphics swarm, 2026-12-22). Their model textures are
// a few flat colours stretched over a 27 m tree, so close up the bark was a brown blur with the
// normal map's weave showing. Here the model texture only says what is leaf and what is wood;
// the wood gets real bark with moss climbing from the ground, the crown gets real leaves, both
// laid on in world space from three sides. The leaf light is foliage_wind.gdshader's.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float bark_metres = 2.2;
uniform float leaf_metres = 3.4;
uniform float leaf_mix = 0.85;     // how much of the real leaves replaces the model's own green
uniform float sway = 0.0;
uniform float y_min = 0.0;
uniform float y_size = 1.0;
uniform float through = 0.7;
uniform float under_dark = 0.3;    // brightness of the shaded underside of a clump
uniform float moss_height = 4.0;   // metres up the trunk the moss reaches
uniform float wood_light = 1.7;

varying vec3 wp;
varying vec3 wn;
varying float foot;
varying vec3 leaf_tint;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (sway > 0.0) {
		float h = clamp((VERTEX.y - y_min) / max(y_size, 0.01), 0.0, 1.0);
		float t = TIME * 1.4;
		float s = sin(t * 1.7 + root.x * 0.7 + root.z * 0.5) * 0.6 + sin(t * 3.1 + root.z * 1.3) * 0.25;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * (vec3(0.8, 0.0, 0.6) * s * sway * h * h);
	}
	float under = clamp(0.5 - 0.5 * wn.y, 0.0, 1.0);
	foot = mix(1.3, under_dark, smoothstep(0.0, 0.75, under));
	float a = sin(wp.x * 1.9 + wp.y * 1.3) * sin(wp.z * 2.1 - wp.y * 0.9 + 1.0);
	float b = sin(root.x * 5.3 + root.z * 3.7) * 0.6 + sin(wp.x * 0.6 + wp.z * 0.45) * 0.4;
	leaf_tint = vec3(1.0 + 0.22 * a + 0.34 * b, 1.0 + 0.2 * a + 0.12 * b, 1.0 + 0.1 * a - 0.25 * b);
}

void fragment() {
	vec3 own = texture(albedo_tex, UV).rgb * tint.rgb;
	float leaf = smoothstep(0.05, 0.3, (own.g - max(own.r, own.b)) / max(own.g, 0.01));
	vec3 nn = normalize(wn);
	vec3 w = pow(abs(nn), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 ux = vec2(wp.z, -wp.y);
	vec2 uy = wp.xz;
	vec2 uz = vec2(wp.x, -wp.y);
	vec3 col;
	vec2 bx;
	vec2 by;
	vec2 bz;
	if (leaf > 0.5) {
		float s = 1.0 / leaf_metres;
		vec3 lc = texture(leaf_tex, ux * s).rgb * w.x + texture(leaf_tex, uy * s).rgb * w.y + texture(leaf_tex, uz * s).rgb * w.z;
		bx = texture(leaf_n, ux * s).xy * 2.0 - 1.0;
		by = texture(leaf_n, uy * s).xy * 2.0 - 1.0;
		bz = texture(leaf_n, uz * s).xy * 2.0 - 1.0;
		col = mix(own, lc * vec3(1.5, 1.35, 1.3), leaf_mix) * leaf_tint * foot;
	} else {
		float s = 1.0 / bark_metres;
		w.y *= 0.35;   // bark runs up the trunk: use the top view only on really flat parts
		w /= w.x + w.y + w.z;
		col = texture(bark_tex, ux * s).rgb * w.x + texture(bark_tex, uy * s).rgb * w.y + texture(bark_tex, uz * s).rgb * w.z;
		bx = texture(bark_n, ux * s).xy * 2.0 - 1.0;
		by = texture(bark_n, uy * s).xy * 2.0 - 1.0;
		bz = texture(bark_n, uz * s).xy * 2.0 - 1.0;
		col *= wood_light * tint.rgb * (0.8 + 0.4 * vnoise(vec2(wp.x + wp.z, wp.y * 0.4) * 0.8));
		// moss: thick at the foot, on the tops of roots, thinning up the trunk
		float blot = vnoise(vec2(wp.x - wp.z, wp.y) * 1.1) * 0.6 + vnoise(vec2(wp.x + wp.z, wp.y) * 3.1) * 0.4;
		float want = max(1.0 - wp.y / moss_height, 0.0) * 0.55 + max(nn.y, 0.0) * 0.45;
		float mk = smoothstep(0.0, 0.18, want - blot * 0.95 + 0.12) * 0.9;
		vec3 mc = texture(moss_tex, ux * 0.6).rgb * w.x + texture(moss_tex, uy * 0.6).rgb * w.y + texture(moss_tex, uz * 0.6).rgb * w.z;
		col = mix(col, mc * 0.95, mk);
		col *= mix(0.55, 1.0, smoothstep(0.0, 0.8, wp.y));   // dark where it meets the ground
	}
	vec3 n = nn + (vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, -by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z) * (leaf > 0.5 ? 1.1 : 1.3);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	ALBEDO = col;
	BACKLIGHT = col * vec3(1.1, 1.15, 0.6) * through * leaf;
	ROUGHNESS = mix(0.9, 0.62, leaf);
	SPECULAR = 0.25;
}
