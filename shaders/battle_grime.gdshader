// Battle damage drawn over a fighter (a second pass on its materials): dust and dirt that
// build up from the feet during a life, plus scorch from nearby blasts.
// Patchy, from 3D noise in the fighter's own space, so it sticks to the body
// as it moves. Cleared on respawn (player_look.gd).
shader_type spatial;
// Opaque with a dithered edge: a see-through pass would vanish under the
// screen-reading post effects in the Compatibility renderer.
render_mode cull_back, specular_disabled;

uniform float dirt : hint_range(0.0, 1.0) = 0.0;     // grows with time alive, slides, landings
uniform float scorch : hint_range(0.0, 1.0) = 0.0;   // blasts nearby
uniform vec3 scorch_from = vec3(0.0, 1.0, -1.0);     // fighter-space direction the blast came from
uniform float height = 1.8;                           // fighter height in metres
uniform vec3 dirt_color : source_color = vec3(0.36, 0.29, 0.21);
uniform vec3 soot_color : source_color = vec3(0.05, 0.045, 0.04);

varying vec3 lp;   // position relative to the feet, in fighter space
varying vec3 ln;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return noise(p) * 0.55 + noise(p * 2.3) * 0.3 + noise(p * 5.1) * 0.15;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// NODE_POSITION_WORLD is this mesh's origin, at the fighter's feet. Measure
	// along the mesh's own (unscaled) axes so the pattern turns with the body.
	vec3 d = w - NODE_POSITION_WORLD;
	vec3 ax = normalize(MODEL_MATRIX[0].xyz);
	vec3 ay = normalize(MODEL_MATRIX[1].xyz);
	vec3 az = normalize(MODEL_MATRIX[2].xyz);
	lp = vec3(dot(d, ax), dot(d, ay), dot(d, az));
	vec3 wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ln = normalize(vec3(dot(wn, ax), dot(wn, ay), dot(wn, az)));
}

void fragment() {
	float h = clamp(lp.y / max(height, 0.5), 0.0, 1.0);
	float n = fbm(lp * 9.0);
	float fine = noise(lp * 23.0);
	// Dirt: patches from the boots up, creeping higher and spreading as it grows.
	float reach = mix(0.12, 0.7, dirt);
	float band = smoothstep(reach, reach - 0.2, h);
	float patch = smoothstep(0.58, 0.63, n + dirt * 0.12 + (1.0 - h) * 0.16 - fine * 0.14);
	float dmask = band * patch * step(0.01, dirt);
	// Scorch: sooty blotches on the side that faced the blast.
	float facing = smoothstep(-0.1, 0.5, dot(ln, normalize(scorch_from)));
	float smask = smoothstep(0.62, 0.67, fbm(lp * 6.0 + 7.3) + scorch * 0.2 - fine * 0.12) * facing * step(0.05, scorch);
	vec3 dirt_c = dirt_color * (0.6 + 0.7 * fine) * (0.85 + 0.3 * n);
	vec3 col = mix(dirt_c, soot_color * (0.6 + 0.8 * fine), smask);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	float a = max(dmask, smask) * 0.97;
	// 4x4 ordered dither instead of blending.
	int x = int(FRAGCOORD.x) % 4;
	int y = int(FRAGCOORD.y) % 4;
	float bayer[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	if (a <= (bayer[y * 4 + x] + 0.5) / 16.0) {
		discard;
	}
}
