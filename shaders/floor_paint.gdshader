// UV.y is metres across from the line's middle, UV2.x its half width: the quad is wider than the
// line so a line thinner than a pixel fades instead of breaking into dashes.
// Worn paint lines on the mill floor (Foundry). COLOR is the paint; it chips and fades by
// world position, more where people walk. Detail melts away with distance.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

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
	float px = length(fwidth(wp.xz));
	float fine = 1.0 - smoothstep(0.01, 0.05, px);
	float big = vnoise(wp.xz * 0.8 + 3.0);
	float chip = big * 0.6 + mix(0.5, vnoise(wp.xz * 11.0) * 0.6 + vnoise(wp.xz * 27.0) * 0.4, fine) * 0.4;
	ALBEDO = COLOR.rgb * (0.75 + 0.4 * vnoise(wp.xz * 1.7));
	ALPHA = COLOR.a * (1.0 - 0.9 * smoothstep(0.44, 0.62, chip));
	float aw = fwidth(UV.y);
	float hw = max(UV2.x, aw * 0.5);
	ALPHA *= (1.0 - smoothstep(hw - aw * 0.5, hw + aw * 0.5, abs(UV.y))) * UV2.x / hw;
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
}
