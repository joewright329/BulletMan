shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Hollow Manor: moonlight falling through a window. Flat sheets along the beam; UV.x runs
// across the window, UV.y from the glass (0) to where the beam gives out (1).
uniform vec3 colour : source_color = vec3(0.5, 0.65, 1.0);
uniform float strength = 0.085;
float h1(float p) { return fract(sin(p * 91.7) * 4371.3); }
float n1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h1(i), h1(i + 1.0), f); }
void fragment() {
	float side = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float along = smoothstep(0.0, 0.05, UV.y) * pow(1.0 - UV.y, 1.3);
	float rays = 0.55 + 0.45 * n1(UV.x * 9.0 + UV2.x * 17.0 + TIME * 0.05);
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));   // a sheet seen edge-on would be a bright line
	float near = smoothstep(0.8, 5.0, length(VERTEX));
	ALBEDO = colour * strength * side * along * rays * smoothstep(0.05, 0.5, face) * near;
}
