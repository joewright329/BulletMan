shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Hollow Manor: the dining-room fire. Upright cards; UV.y is 1 at the logs, 0 at the tips.
uniform float strength = 2.2;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float up = 1.0 - UV.y;
	vec2 p = vec2(UV.x * 4.0 + UV2.x * 7.0, up * 2.4 - TIME * 1.7);
	float n = n2(p) * 0.6 + n2(p * 2.3 + 3.0) * 0.4;
	float x = abs(UV.x - 0.5) * 2.0;
	float body = 1.0 - x * x * 1.1 - up * 1.15 + (n - 0.5) * 1.3 * (0.35 + up);
	float f = smoothstep(0.05, 0.55, body) * smoothstep(0.0, 0.06, up);
	vec3 c = mix(vec3(0.9, 0.10, 0.01), vec3(1.0, 0.46, 0.08), smoothstep(0.1, 0.6, f));
	c = mix(c, vec3(1.0, 0.85, 0.45), smoothstep(0.65, 1.0, f) * (1.0 - up));
	ALBEDO = c * f * strength;
}
