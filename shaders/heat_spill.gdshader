// Glow that hot metal throws on what is beside it (Foundry). A flat overlay: UV.y is 0 at the
// metal and 1 where the light has died away. heat follows the pour; idle is what is left between.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color = vec3(1.0, 0.3, 0.06);
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float idle = 0.06;
uniform float strength = 0.55;
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float k = 1.0 - clamp(UV.y, 0.0, 1.0);
	float ends = smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x);
	float n = 0.75 + 0.5 * (vnoise(vec2(wp.z * 0.5 - TIME * 0.35, wp.x * 0.3)) - 0.5);
	ALBEDO = color * k * k * ends * n * mix(idle, strength, heat);
}
