// Sunken Base: the look of open water, shared by everything outside the glass, so the seabed,
// rocks, kelp and fish all fade into exactly the same blue as the water behind them.

vec3 sea_color(vec3 dir) {
	float y = dir.y;
	vec3 c = mix(vec3(0.008, 0.066, 0.115), vec3(0.002, 0.024, 0.052), smoothstep(0.02, -0.55, y));
	return mix(c, vec3(0.05, 0.3, 0.4), pow(clamp(y, 0.0, 1.0), 1.3));
}

// col: the thing's own lit colour. to: from the eye to it, in metres. Red goes first.
vec3 sea_fade(vec3 col, vec3 to) {
	float d = length(to);
	vec3 keep = exp(-d * vec3(0.05, 0.026, 0.021));
	return col * keep + sea_color(to / max(d, 0.001)) * (1.0 - keep.g);
}

float sea_caustic(sampler2D tex, vec2 p, float t) {
	float a = texture(tex, p * 0.21 + vec2(t * 0.021, t * 0.013)).r;
	float b = texture(tex, p * 0.17 + vec2(-t * 0.017, t * 0.019) + 0.4).r;
	return min(a, b);
}
