shader_type spatial;
// Sunken Base: the specimen tanks on the observation deck: lit water, rising bubbles, bright rim.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
varying vec3 op;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	op = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float edge = 1.0 - clamp(abs(dot(v, normalize(wn))), 0.0, 1.0);
	float h = clamp((wp.y - 9.5) / 2.6, 0.0, 1.0);
	vec3 col = mix(vec3(0.03, 0.17, 0.15), vec3(0.16, 0.5, 0.42), h * h);
	// bubbles, on the plane through the tank that faces the eye
	vec2 q = vec2(dot(normalize(wn).xz, vec2(-v.z, v.x)) * 0.9, wp.y);
	vec2 g = vec2(q.x * 7.0, q.y * 5.0);
	float lane = floor(g.x);
	g.y -= TIME * (1.6 + h2(vec2(lane, 3.0)) * 1.4);
	vec2 id = vec2(lane, floor(g.y));
	vec2 f = fract(g) - 0.5 - vec2((h2(id) - 0.5) * 0.5, 0.0);
	float r = length(f * vec2(1.0, 1.4));
	float near = 1.0 - smoothstep(6.0, 14.0, distance(wp, CAMERA_POSITION_WORLD));
	float bub = step(0.55, h2(id + 9.0)) * smoothstep(0.13, 0.07, r) * (0.3 + 0.5 * smoothstep(0.03, 0.1, r)) * near;
	ALBEDO = col + vec3(0.35, 0.6, 0.55) * (pow(edge, 3.0) * 0.6 + bub * 0.6);
	ALPHA = clamp(0.38 + 0.45 * pow(edge, 2.0) + bub * 0.4, 0.0, 0.92);
}
