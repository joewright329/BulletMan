shader_type spatial;
render_mode cull_back;
// The lit plate of a jump pad (moving chevrons) or a teleporter (a turning whirl)
// (graphics swarm, 2026-12-22). Dark glass with light under it, not a flat bright disc.
// UV = place on the plate, -1..1 on both axes; -Y is the way a jump pad throws you.

uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.2, 1.0, 0.5);
uniform float portal = 0.0;
uniform float energy = 2.4;

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x);
	float far = smoothstep(14.0, 32.0, length(VERTEX));
	float rim = smoothstep(0.86, 0.92, r) * (1.0 - smoothstep(0.96, 1.0, r));
	float lit;
	if (portal < 0.5) {
		float w = fract((UV.y + abs(UV.x) * 0.75) * 1.5 + TIME * 0.9);
		float band = smoothstep(0.0, 0.08, w) * (1.0 - smoothstep(0.36, 0.44, w));
		band *= 1.0 - smoothstep(0.50, 0.58, abs(UV.x));
		band *= 1.0 - smoothstep(0.72, 0.80, r);
		// brighter towards the way it throws you
		band *= 0.35 + 0.65 * smoothstep(0.7, -0.6, UV.y);
		float ring = smoothstep(0.80, 0.82, r) * (1.0 - smoothstep(0.83, 0.85, r)) * 0.4;
		lit = mix(band, 0.16, far * 0.5) + ring + 0.05;
	} else {
		float n1 = texture(wear_noise, vec2(a / 6.2832 * 2.0 + r * 1.1 - TIME * 0.10, r * 0.45 + TIME * 0.12)).r;
		float n2 = texture(wear_noise, vec2(a / 6.2832 * 3.0 + r * 1.6 - TIME * 0.17, r * 0.3 + TIME * 0.2)).g;
		// blend the seam where the angle wraps (both repeat a whole number of times)
		lit = pow(max(0.0, n1 * n2), 1.2) * 1.5 * smoothstep(0.0, 0.35, r) + 0.9 * pow(max(0.0, 1.0 - r * 1.9), 2.0);
	}
	lit += rim * (0.8 + 0.2 * sin(TIME * 3.0 + a * 2.0));
	vec3 white = mix(tint, vec3(1.0), 0.35 * smoothstep(0.5, 1.2, lit));
	ALBEDO = vec3(0.025) + tint * 0.02;
	METALLIC = 0.0;
	ROUGHNESS = 0.25;
	EMISSION = white * lit * energy;
}
