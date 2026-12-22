// Daylight falling in from the Head Office windows (graphics swarm, 2026-12-22): brightens
// what is already drawn on the floor and ceiling near the glass. UV2.x = 0 at the wall to 1
// where it has faded out, UV2.y = metres from the nearer end of the window. No lamps needed.
shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 gain = vec3(1.5, 1.6, 1.75);

void fragment() {
	float k = pow(1.0 - clamp(UV2.x, 0.0, 1.0), 1.7) * smoothstep(-0.6, 1.2, UV2.y) * COLOR.r;
	ALBEDO = vec3(1.0) + gain * k;
}
