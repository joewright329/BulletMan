shader_type sky;
// Server Farm's night sky (graphics swarm wave 2): low cloud lit from below by a far city,
// a few soft stars in the gaps, and a skyline of dark blocks with lit windows. It never
// moves (no TIME), so it is worked out once and costs next to nothing.

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.07 + 3.1;
		a *= 0.5;
	}
	return s;
}

// one row of buildings: how high the roof is at this bearing, and where in the block we are
vec3 blocks(float az, float n, float low, float high, float seed) {
	float x = az * n;
	float i = floor(x);
	float h = hash(vec2(i, seed));
	float cut = hash(vec2(i, seed + 5.0));
	float f = fract(x);
	float roof = mix(low, high, h * h);
	roof -= (f < 0.3 * cut || f > 1.0 - 0.25 * hash(vec2(i, seed + 9.0))) ? roof * 0.28 : 0.0;
	return vec3(roof, i, f);
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	float az = atan(d.x, d.z) / TAU + 0.5;
	// where the city is brightest: out to the west, beyond the yard wall
	float city = 0.45 + 0.55 * smoothstep(-0.6, 0.9, dot(normalize(d.xz + vec2(1e-4)), normalize(vec2(-1.0, 0.35))));
	vec3 col = mix(vec3(0.030, 0.050, 0.095), vec3(0.006, 0.012, 0.032), smoothstep(0.0, 0.7, up));
	vec2 cp = d.xz / (up + 0.16) * 1.15;
	float cl = fbm(cp + vec2(4.0, 1.7));
	float body = smoothstep(0.36, 0.66, cl);
	float fine = fbm(cp * 2.3 + cl * 2.0);
	// stars between the clouds
	vec2 sp = d.xz / (up + 0.35) * 95.0;
	vec2 sc = floor(sp);
	float sh = hash(sc);
	float star = step(0.965, sh) * smoothstep(0.30, 0.0, length(fract(sp) - 0.5 - 0.25 * (vec2(hash(sc + 3.0), hash(sc + 7.0)) - 0.5)));
	col += vec3(0.55, 0.65, 0.85) * star * (0.25 + sh) * (1.0 - body) * smoothstep(0.12, 0.4, up) * 0.7;
	vec3 lit = mix(vec3(0.055, 0.060, 0.085), vec3(0.30, 0.155, 0.070), city * exp(-up * 2.6));
	col = mix(col, lit * (0.35 + 1.1 * fine), body * 0.88);
	col += vec3(0.34, 0.17, 0.070) * city * exp(-up * 9.0) * 0.55;
	{   // below the horizon it is all dark blocks, so nothing glows through the fence
		vec3 b = blocks(az, 96.0, 0.05, 0.19, 2.0);
		if (d.y < b.x) {
			col = mix(vec3(0.050, 0.040, 0.045), vec3(0.020, 0.024, 0.034), smoothstep(0.0, 0.14, d.y));
			vec2 w = vec2(b.z * 7.0, d.y * 95.0);
			float on = step(0.80, hash(floor(w) + b.y * 13.0));
			vec2 q = abs(fract(w) - 0.5);
			col += mix(vec3(0.62, 0.42, 0.20), vec3(0.36, 0.50, 0.62), step(0.7, hash(floor(w) + 77.0))) * on * smoothstep(0.38, 0.22, q.x) * smoothstep(0.36, 0.2, q.y) * 0.62 * step(0.0, d.y);
		}
		vec3 n = blocks(az + 0.003, 58.0, 0.03, 0.115, 11.0);
		if (d.y < n.x) {
			col = vec3(0.011, 0.013, 0.019);
			vec2 w = vec2(n.z * 11.0, d.y * 80.0);
			float on = step(0.90, hash(floor(w) + n.y * 7.0));
			vec2 q = abs(fract(w) - 0.5);
			col += vec3(0.72, 0.50, 0.26) * on * smoothstep(0.40, 0.26, q.x) * smoothstep(0.36, 0.2, q.y) * 0.6 * step(0.0, d.y);
		}
	}
	COLOR = col;
}
