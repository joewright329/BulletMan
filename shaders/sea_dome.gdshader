shader_type spatial;
// Sunken Base: open water all round: bright towards the surface, dark below, slow light rays.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://shaders/sea_common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 dir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 c = sea_color(dir);
	float up = clamp(dir.y, 0.0, 1.0);
	vec2 q = dir.xz / (dir.y + 0.35);
	float a = atan(q.y + 0.35, q.x - 0.2);
	float ray = sin(a * 23.0 + TIME * 0.12) * 0.5 + sin(a * 41.0 - TIME * 0.17) * 0.3 + sin(a * 11.0 + 1.3) * 0.5;
	c += vec3(0.05, 0.14, 0.15) * max(ray, 0.0) * smoothstep(0.03, 0.5, up) * smoothstep(1.0, 0.75, up);
	ALBEDO = c;
}
