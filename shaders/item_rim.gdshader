shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// Drawn over an item on a pad: light catching its outline, so a dark gun reads against a
// dark room (graphics swarm, 2026-12-22). Fades out with distance.
uniform vec3 tint : source_color = vec3(0.7, 0.9, 1.0);
uniform float strength = 0.5;

void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.2);
	float sweep = 0.75 + 0.25 * sin(TIME * 2.2 - VERTEX.y * 4.0);
	ALBEDO = tint * strength * (f * sweep + 0.045) * (1.0 - smoothstep(14.0, 26.0, length(VERTEX)));
}
