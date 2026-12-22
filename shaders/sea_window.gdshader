shader_type spatial;
// Sunken Base: portholes, the hub's skylight. A painted view that moves with the eye like a real
// window: reef ridges and kelp against open water, or (sky = 1) the lit surface far overhead.
render_mode unshaded, fog_disabled, shadows_disabled;
#include "res://shaders/sea_common.gdshaderinc"
uniform sampler2D caustic_tex : filter_linear_mipmap, repeat_enable;
uniform float sky = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h1(float x) { return fract(sin(x * 91.7) * 4371.3); }
float n1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h1(i), h1(i + 1.0), f); }
void fragment() {
	vec3 dir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 c;
	if (sky > 0.5) {
		vec2 p = wp.xz + dir.xz / max(dir.y, 0.15) * 3.0;
		float ca = sea_caustic(caustic_tex, p * 0.8, TIME * 1.4);
		c = vec3(0.3, 0.75, 0.82) * 0.75 + vec3(0.75, 1.0, 1.0) * ca * 1.6;
	} else {
		dir.y = dir.y * 0.5 + 0.05;
		c = sea_color(dir) * 2.1;
		float a = atan(dir.x, dir.z) * 9.0 + (wp.x - wp.z) * 0.25;
		float far = 0.03 + 0.13 * n1(a * 0.8) + 0.04 * n1(a * 3.1);
		c = mix(c, vec3(0.016, 0.1, 0.15), smoothstep(far + 0.012, far - 0.012, dir.y));
		float close = -0.1 + 0.16 * n1(a * 1.1 + 7.0) + 0.05 * n1(a * 5.0);
		float leaf = abs(fract(a * 1.3 + sin(dir.y * 9.0 + TIME * 0.5) * 0.09) - 0.5);
		float strand = step(0.62, h1(floor(a * 1.3))) * smoothstep(0.05, 0.03, leaf + 0.025 * sin(dir.y * 150.0 + a));
		c = mix(c, vec3(0.012, 0.055, 0.06), max(smoothstep(close + 0.012, close - 0.012, dir.y), strand * smoothstep(0.34, 0.2, dir.y)));
	}
	ALBEDO = c;
}
