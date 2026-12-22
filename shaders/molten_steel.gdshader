// Foundry channels (graphics swarm, 2026-12-22): molten steel under a drifting crust.
// heat 0: dark slag, thin dull-red cracks (safe). heat 1: the crust breaks into small
// rafts on bright flowing metal (burns). Mapped in world space on the pool's top face.
shader_type spatial;

uniform float heat : hint_range(0.0, 1.0) = 0.0;
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 17.3)); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 9.1) * 0.15; }

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	// metal runs away from the ladles, faster in the middle of the channel
	vec2 p = wp.xz;
	float mid = 1.0 - smoothstep(0.4, 1.75, abs(abs(p.x) - 8.0));
	float edge = smoothstep(1.2, 1.75, abs(abs(p.x) - 8.0));
	p.y -= TIME * 0.12;
	vec2 warp = vec2(fbm(p * 0.8), fbm(p * 0.8 + 21.0)) - 0.5;
	vec2 q = p * vec2(1.0, 0.7) + warp * 2.0;
	// crust plates: distance to the nearest border between cells
	vec2 ci = floor(q);
	vec2 cf = fract(q);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(ci + g) * 0.8 + 0.1;
			float d = length(g + o - cf);
			if (d < d1) { d2 = d1; d1 = d; id = hash(ci + g + 5.1); }
			else if (d < d2) { d2 = d; }
		}
	}
	float gap = d2 - d1;
	float px = length(fwidth(wp.xz));
	float grain = mix(fbm(p * 5.0), 0.5, smoothstep(0.03, 0.12, px));
	float hot = heat;
	float width = mix(0.012 + 0.035 * vnoise(p * 0.7 + 11.0), 0.24 + 0.34 * id, hot);
	float open = 1.0 - smoothstep(width * 0.35, width + 0.05 + px, gap + (grain - 0.5) * mix(0.12, 0.24, hot));
	open *= mix(0.12 + 0.88 * smoothstep(0.38, 0.72, vnoise(p * 0.55 + 40.0)), 1.0, hot);   // mostly frozen over when cold
	float swirl = fbm(vec2(p.x * 1.6, p.y * 0.7 - TIME * 0.25) + warp * 2.0);
	// colour by temperature
	vec3 dull = vec3(0.75, 0.085, 0.012);
	vec3 orange = vec3(1.0, 0.26, 0.03);
	vec3 yellow = vec3(1.0, 0.62, 0.17);
	vec3 melt = mix(orange, yellow, smoothstep(0.35, 0.75, swirl + mid * 0.18));
	float cooler = edge * 0.6;
	vec3 glow_hot = melt * mix(1.75, 1.0, cooler) * (0.7 + 0.6 * swirl);
	vec3 glow_cold = mix(dull, orange, open * open * 0.45) * (0.95 + 0.35 * sin(TIME * 0.9 + id * 20.0));
	vec3 crust_glow = mix(dull * 0.012 * smoothstep(0.35, 0.8, grain), orange * 0.42 * (0.3 + grain), hot);   // heat through the plates
	EMISSION = mix(crust_glow, mix(glow_cold, glow_hot, smoothstep(0.05, 0.6, hot)), open);
	ALBEDO = mix(vec3(0.052, 0.044, 0.038) * (0.25 + 1.5 * grain * grain * 2.0) * (0.6 + 0.8 * id), vec3(0.02), open);
	ROUGHNESS = mix(0.62 + 0.25 * grain, 0.5, open);
	METALLIC = 0.0;
	SPECULAR = 0.4;
}
