shader_type spatial;
// Sunken Base: seabed and rocks. Lit in the shader (sun from above, moving caustics, a little warm
// spill from the tunnels in COLOR.g, shade under the base in COLOR.r), so no lamp has to reach them.
render_mode unshaded, fog_disabled, shadows_disabled;
#include "res://shaders/sea_common.gdshaderinc"
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D caustic_tex : filter_linear_mipmap, repeat_enable;
uniform float all_rock = 0.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 b = pow(abs(n), vec3(4.0));
	b /= b.x + b.y + b.z;
	vec3 rock = texture(rock_tex, wp.zy / 3.4).rgb * b.x + texture(rock_tex, wp.xz / 3.4).rgb * b.y + texture(rock_tex, wp.xy / 3.4).rgb * b.z;
	vec3 sand = texture(sand_tex, wp.xz / 3.2).rgb;
	sand = mix(sand, texture(sand_tex, wp.zx / 7.7).rgb, 0.4) * vec3(1.9, 1.75, 1.5);
	float k = clamp(smoothstep(0.86, 0.7, n.y) + all_rock * smoothstep(1.03, 0.84, n.y), 0.0, 1.0);
	vec3 col = mix(sand, rock * vec3(2.3, 2.2, 2.1), k);
	float sun = max(dot(n, normalize(vec3(0.25, 0.95, 0.15))), 0.0);
	vec3 to = wp - CAMERA_POSITION_WORLD;
	float near = 1.0 - smoothstep(18.0, 50.0, length(to));
	float ca = sea_caustic(caustic_tex, wp.xz + wp.y * 0.3, TIME) * near;
	vec3 light = vec3(0.2, 0.36, 0.42) * (0.6 + 0.4 * n.y) + vec3(0.62, 0.95, 1.0) * sun * (0.45 + ca * 2.0);
	light *= COLOR.r;
	light += vec3(1.0, 0.62, 0.3) * COLOR.g * 0.8;
	ALBEDO = sea_fade(col * light, to);
}
