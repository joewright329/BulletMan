// Big steel-framed factory windows (Foundry): dirty daylight behind small panes. UV is in
// metres. Bars are never thinner than a pixel and blend to their average far away: no shimmer.
shader_type spatial;

uniform vec3 day = vec3(0.52, 0.70, 0.95);
uniform float energy = 1.25;
uniform vec2 pane = vec2(0.55, 0.72);
varying float seed;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float bars(vec2 uv, vec2 cell, float w) {
	vec2 aw = fwidth(uv);
	vec2 d = abs(fract(uv / cell + 0.5) - 0.5) * cell;
	vec2 hw = max(vec2(w * 0.5), aw * 0.5);
	vec2 m = (1.0 - smoothstep(hw, hw + aw, d)) * (w * 0.5 / hw);
	m = mix(m, vec2(w) / cell, smoothstep(0.25, 0.6, aw / cell));
	return max(m.x, m.y);
}
void fragment() {
	vec2 id = floor(UV / pane + 0.5);
	float r = hash(id);
	float far = smoothstep(0.1, 0.5, length(fwidth(UV)));
	float dirt = 0.62 + 0.5 * vnoise(UV * vec2(0.9, 0.45)) - 0.18 * vnoise(UV * 5.0) * (1.0 - far);
	float level = mix(0.75 + 0.4 * hash(id + 3.3), 0.92, far);
	float dead = r > 0.93 ? mix(0.16, 0.8, far) : 1.0;      // boarded or painted out
	float gone = r < 0.05 ? mix(1.45, 1.0, far) : 1.0;      // no glass: clean sky
	float b = max(bars(UV, pane, 0.045), bars(UV, pane * vec2(4.0, 3.0), 0.12));
	ALBEDO = mix(vec3(0.05, 0.06, 0.07), vec3(0.03), b);
	EMISSION = day * energy * dirt * level * dead * gone * (1.0 - b);
	ROUGHNESS = 0.35;
	SPECULAR = 0.5;
}
