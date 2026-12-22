// Chain-link fence (Foundry yard). UV is in metres. Wires are never thinner than a pixel and
// melt into an even veil with distance, so the mesh does not sparkle.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 wire : source_color = vec4(0.50, 0.53, 0.56, 1.0);
uniform float mesh = 0.085;
uniform float thick = 0.007;

void fragment() {
	vec2 d = vec2(UV.x + UV.y, UV.x - UV.y) * 0.7071;
	vec2 aw = fwidth(d);
	vec2 k = abs(fract(d / mesh) - 0.5) * mesh;
	vec2 hw = max(vec2(thick * 0.5), aw * 0.5);
	vec2 m = (1.0 - smoothstep(hw, hw + aw, k)) * (thick * 0.5 / hw);
	m = mix(m, vec2(thick / mesh) * 1.6, smoothstep(0.15, 0.4, aw / mesh));
	ALBEDO = wire.rgb;
	ALPHA = clamp(max(m.x, m.y) + min(m.x, m.y) * 0.5, 0.0, 1.0) * 0.95;
	ROUGHNESS = 0.6;
	METALLIC = 0.2;
}
