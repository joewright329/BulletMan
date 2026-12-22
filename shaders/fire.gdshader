shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A small open flame on one card that turns to face the camera (graphics swarm, 2026-12-22).
uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	// turn about the upright axis only
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	to_cam.y = 0.0;
	vec3 z = normalize(to_cam + vec3(0.0001, 0.0, 0.0));
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), z));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(z, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);   // y = 0 at the logs
	float n = texture(wear_noise, vec2(p.x * 0.28, p.y * 0.33 - TIME * 0.62)).r;
	float m = texture(wear_noise, vec2(p.x * 0.55 + 0.3, p.y * 0.5 - TIME * 0.95)).g;
	p.x += (n - 0.5) * 0.75 * p.y;
	// three tongues of different heights
	float h = max(0.98 - abs(p.x) * 2.1, max(0.66 - abs(p.x + 0.36) * 2.4, 0.58 - abs(p.x - 0.38) * 2.4));
	float f = h - p.y * 0.92 + (n * 0.62 + m * 0.42 - 0.56) * (0.35 + p.y * 0.9);
	f *= smoothstep(0.0, 0.10, p.y) * (1.0 - smoothstep(0.8, 1.0, abs(UV.x * 2.0 - 1.0)));
	float a = smoothstep(0.02, 0.20, f);
	vec3 col = mix(vec3(1.4, 0.16, 0.01), vec3(2.6, 0.85, 0.10), smoothstep(0.05, 0.32, f));
	col = mix(col, vec3(3.2, 2.0, 0.75), smoothstep(0.30, 0.62, f));
	ALBEDO = col;
	ALPHA = a * 0.9;
}
