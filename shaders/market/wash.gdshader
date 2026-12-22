shader_type spatial;
// Lamplight falling on a wall or floor: multiplies what is already drawn there, so the
// brickwork and dirt show in it. UV = metres from the lamp's middle on the surface,
// UV2 = reach across and along (m), COLOR = light colour, COLOR.a * 8 = strength.
render_mode blend_mul, unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_back;

void fragment() {
	float d = length(UV / UV2);
	float k = clamp(1.0 - d, 0.0, 1.0);
	k = k * k * (3.0 - 2.0 * k);
	ALBEDO = vec3(1.0) + COLOR.rgb * COLOR.a * 8.0 * k;
}
