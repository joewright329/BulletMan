shader_type spatial;
// Sunken Base: rippling light on the floors under glass. A thin added layer just above the floor;
// fades with distance so it never crawls.
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/sea_common.gdshaderinc"
uniform sampler2D caustic_tex : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.3;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = distance(wp, CAMERA_POSITION_WORLD);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALBEDO = vec3(0.45, 0.85, 0.9) * sea_caustic(caustic_tex, wp.xz * 1.25, TIME * 1.3) * strength * edge * (1.0 - smoothstep(9.0, 24.0, d));
}
