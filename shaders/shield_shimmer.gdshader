// Halo-style shield hit: a crackling energy skin that hugs the fighter's own
// outline (a pass on its materials, pushed out a hair along the normals).
// Bright at the silhouette edge and around the spot that was hit, with
// moving crackle lines; a pop floods the whole body, a refill sweeps up it.
shader_type spatial;
// Opaque with a dithered cut-out rather than blended: see battle_grime.gdshader
// (blended passes are hidden by the screen-reading effects in Compatibility).
render_mode cull_back, unshaded, shadows_disabled;

uniform float hit : hint_range(0.0, 1.0) = 0.0;     // fades after each hit
uniform float pop : hint_range(0.0, 1.0) = 0.0;     // shield broke
uniform float sweep : hint_range(-0.2, 1.2) = -0.2; // refill band, 0 feet -> 1 head
uniform vec3 hit_at = vec3(0.0, 1.0, 0.0);          // fighter space, metres from the feet
uniform vec4 tint : source_color = vec4(0.45, 0.8, 1.0, 1.0);
uniform float height = 1.8;

varying vec3 lp;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = w - NODE_POSITION_WORLD;
	vec3 ax = normalize(MODEL_MATRIX[0].xyz);
	vec3 ay = normalize(MODEL_MATRIX[1].xyz);
	vec3 az = normalize(MODEL_MATRIX[2].xyz);
	lp = vec3(dot(d, ax), dot(d, ay), dot(d, az));
	// Push out ~1.5 cm (mesh units can be centimetres: divide by the scale).
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX += NORMAL * (0.015 / max(s, 0.0001));
}

void fragment() {
	float on = max(max(hit, pop), step(-0.1, sweep) * step(sweep, 1.1));
	if (on <= 0.001) {
		discard;
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float t = TIME * 6.0;
	// Crackle: thin bright lines where moving noise crosses its middle.
	float n = noise(lp * 9.0 + vec3(0.0, t * 0.35, t * 0.2));
	float crackle = smoothstep(0.06, 0.0, abs(n - 0.5)) * (0.6 + 0.4 * noise(lp * 23.0 - t));
	float near = smoothstep(0.55, 0.0, distance(lp, hit_at));
	float h = clamp(lp.y / max(height, 0.5), 0.0, 1.0);
	float band = smoothstep(0.08, 0.0, abs(h - sweep));
	float a = hit * (rim * 0.7 + crackle * (0.2 + near * 0.8) + near * 0.45)
		+ pop * (0.5 + rim + crackle * 1.2)
		+ band * (0.8 + crackle);
	a = clamp(a, 0.0, 1.0);
	int x = int(mod(FRAGCOORD.x, 4.0));
	int y = int(mod(FRAGCOORD.y, 4.0));
	float bayer[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	if (a * 0.85 <= (bayer[y * 4 + x] + 0.5) / 16.0) {
		discard;
	}
	ALBEDO = tint.rgb * (1.0 + a * 1.5);
}
