shader_type spatial;
// Soft glow round candles, sconces and chandeliers: one merged mesh of cards that turn to
// face the camera. CUSTOM0 = colour; UV2 = (radius, supply 0 house / 1 neon).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform vec2 power = vec2(1.0);
varying flat vec3 c;
void vertex() {
	c = CUSTOM0.rgb * (UV2.y > 0.5 ? power.y : power.x);
	vec4 v = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	c *= smoothstep(0.6, 2.5, -v.z);
	v.xy += (UV * 2.0 - 1.0) * UV2.x;
	v.z += 0.08;
	POSITION = PROJECTION_MATRIX * v;
	VERTEX = v.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float f = clamp(1.0 - r, 0.0, 1.0);
	ALBEDO = c * (f * f * f + 0.6 * exp(-r * r * 40.0));
}
