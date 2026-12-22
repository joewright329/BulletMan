shader_type spatial;
// Light thrown on a wall or floor by neon, sconces, chandeliers and slot screens, without a
// lamp: the surface's own picture times a soft pool of colour, added on top of it.
// CUSTOM0 = colour, and supply (0 house, 1 neon) + 2 x shape (0 fades from UV.y = 0, 1 round pool, 2 sconce fan).
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metres = 2.4;
uniform vec2 power = vec2(1.0);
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
	vec2 uv = (a.y > 0.7 ? wp.xz : (a.x > a.z ? vec2(wp.z, -wp.y) : vec2(wp.x, -wp.y))) / metres;
	int shape = int(lum.a * 0.5 + 0.01);
	float neon = lum.a - 2.0 * float(shape);
	float f;
	if (shape == 0) {
		float v = clamp(1.0 - UV.y, 0.0, 1.0);
		f = v * v * v;
	} else if (shape == 1) {
		float r = length(UV * 2.0 - 1.0);
		f = pow(clamp(1.0 - r * r, 0.0, 1.0), 1.6);
	} else {
		float v = UV.y;
		float w = 0.16 + 0.55 * v;
		float u = (UV.x - 0.5) * 2.0 / w;
		f = exp(-u * u * 1.6) * pow(1.0 - v, 1.7) * smoothstep(0.0, 0.05, v) * smoothstep(1.0, 0.8, abs(UV.x - 0.5) * 2.0);
	}
	ALBEDO = texture(tex, uv).rgb * lum.rgb * f * (neon > 0.5 ? power.y : power.x);
}
