shader_type spatial;
// Marquee bulbs in a brass channel, drawn on one long thin quad. UV.x = metres along, UV.y
// across, UV2 = (width in metres, pattern). Lights chase along; far away the bulbs melt into
// an even glow so nothing crawls. CUSTOM0 = bulb colour.
render_mode diffuse_burley;
uniform vec2 power = vec2(1.0);
uniform float party = 0.0;     // the jackpot: every other bulb, fast
varying flat vec3 tint;
varying flat vec2 k;
void vertex() { tint = CUSTOM0.rgb; k = UV2; }
void fragment() {
	float w = k.x;
	float gap = w * 1.7;
	float x = UV.x / gap;
	float id = floor(x);
	vec2 q = vec2((fract(x) - 0.5) * gap, (UV.y - 0.5) * w);
	float px = min(max(fwidth(UV.x), fwidth(UV.y) * w), 1.0);
	float r = length(q);
	float R = w * 0.30;
	float speed = mix(3.0, 9.0, party);
	float ph = fract((id - floor(TIME * speed)) / 3.0);
	float on = ph < 0.5 ? 1.0 : 0.32;
	float bulb = 1.0 - smoothstep(R - px, R + px, r);
	float heart = exp(-r * r / (R * R) * 1.6);
	float halo = exp(-r / (w * 0.35)) * 0.35;
	float far = smoothstep(0.25, 0.7, px / R);
	float rim = smoothstep(0.42, 0.47, abs(UV.y - 0.5));
	vec3 hot = mix(tint, vec3(max(tint.r, max(tint.g, tint.b))), 0.55);
	vec3 near_c = mix(tint, hot, heart) * (bulb * (0.35 + 1.5 * heart) + halo) * on;
	vec3 far_c = mix(tint, hot, 0.12) * 0.42;
	EMISSION = mix(near_c, far_c, far) * power.y;
	ALBEDO = mix(vec3(0.10, 0.05, 0.025), vec3(0.65, 0.40, 0.15), rim) * (1.0 - bulb * 0.5);
	METALLIC = 0.3;
	ROUGHNESS = 0.35;
}
