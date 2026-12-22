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
	vec3 w = sides(nn);
	vec3 dx = dFdx(wp);
	vec3 dy = dFdy(wp);
	vec3 col;
	vec3 lean = vec3(0.0);
	bool near = length(VERTEX) < 32.0;   // too small to see past this
	if (leaf > 0.5) {
		float s = 1.0 / leaf_metres;
		vec3 lc = leaf_mix > 0.0 ? tri(leaf_tex, wp * s, dx * s, dy * s, w) : own;
		if (near) {
			lean = tri_bump(leaf_n, wp * s, dx * s, dy * s, w) * 1.1;
		}
		col = mix(own, lc * vec3(1.5, 1.35, 1.3), leaf_mix) * leaf_tint * foot;
	} else {
		float s = 1.0 / bark_metres;
		w.y *= 0.35;   // bark runs up the trunk: use the top view only on really flat parts
		w /= w.x + w.y + w.z;
		col = tri(bark_tex, wp * s, dx * s, dy * s, w);
		if (near) {
			lean = tri_bump(bark_n, wp * s, dx * s, dy * s, w) * 1.3;
		}
		col *= wood_light * tint.rgb * (0.8 + 0.4 * vnoise(vec2(wp.x + wp.z, wp.y * 0.4) * 0.8));
		// moss: thick at the foot, on the tops of roots, thinning up the trunk
		float blot = vnoise(vec2(wp.x - wp.z, wp.y) * 1.1) * 0.6 + vnoise(vec2(wp.x + wp.z, wp.y) * 3.1) * 0.4;
		float want = max(1.0 - wp.y / moss_height, 0.0) * 0.55 + max(nn.y, 0.0) * 0.45;
		float mk = smoothstep(0.0, 0.18, want - blot * 0.95 + 0.12) * 0.9;
		if (mk > 0.01) {
			col = mix(col, tri(moss_tex, wp * 0.6, dx * 0.6, dy * 0.6, w) * vec3(0.72, 0.86, 0.8), mk);
		}
		col *= mix(0.55, 1.0, smoothstep(0.0, 0.8, wp.y));   // dark where it meets the ground
	}
	vec3 n = nn + lean;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	ALBEDO = col;
	BACKLIGHT = col * vec3(1.1, 1.15, 0.6) * through * leaf;
	ROUGHNESS = mix(0.9, 0.62, leaf);
	SPECULAR = 0.25;
}
