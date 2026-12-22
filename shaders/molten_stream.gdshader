// The pour from a Foundry ladle: a falling rope of white-hot steel, streaked and ragged.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	float w = vnoise(vec2(VERTEX.y * 1.3 + TIME * 7.0, 3.0));
	VERTEX.xz *= 0.8 + 0.4 * w;
}
void fragment() {
	float n = vnoise(vec2(UV.x * 14.0, UV.y * 5.0 - TIME * 5.0));
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.5);
	vec3 c = mix(vec3(1.0, 0.72, 0.30), vec3(1.0, 0.34, 0.05), clamp(rim + n * 0.35, 0.0, 1.0));
	ALBEDO = c * mix(2.1, 1.1, rim);
}
