shader_type sky;
// Orbital Station's sky (graphics swarm wave 2, 2026-12-22): a soft band of galaxy with dust
// lanes (a picture, tools/space_textures.py) and sharp stars drawn here in three layers, from
// faint dust to a few bright coloured ones with a small glow. Stars crowd into the band.

uniform sampler2D nebula : source_color, filter_linear_mipmap, repeat_enable;
uniform float nebula_energy = 0.75;
uniform float star_energy = 1.0;

vec4 hash4(vec3 p) {
	vec4 q = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

// One star at most per square of a grid laid on the six faces of a cube round the camera.
vec3 stars(vec3 d, float grid, float chance, float size, float power, float halo) {
	vec3 a = abs(d);
	float face;
	vec3 q;
	if (a.x >= a.y && a.x >= a.z) { face = d.x > 0.0 ? 0.0 : 1.0; q = d.zyx; }
	else if (a.y >= a.z) { face = d.y > 0.0 ? 2.0 : 3.0; q = d.xzy; }
	else { face = d.z > 0.0 ? 4.0 : 5.0; q = d.xyz; }
	vec2 uv = q.xy / abs(q.z);
	vec2 c = floor(uv * grid);
	vec4 h = hash4(vec3(c, face * 17.0 + grid));
	if (h.z > chance) {
		return vec3(0.0);
	}
	vec2 at = (c + 0.2 + 0.6 * h.xy) / grid;
	float r = length(uv - at) / (1.0 + dot(at, at) * 0.35);
	float k = h.z / chance;
	float mag = 0.12 + pow(k, power);
	float s = size * (0.7 + 0.6 * k);
	vec3 tint = h.w < 0.5 ? mix(vec3(0.62, 0.76, 1.0), vec3(1.0), h.w * 2.0) : mix(vec3(1.0), vec3(1.0, 0.74, 0.5), h.w * 2.0 - 1.0);
	return tint * mag * (exp(-r * r / (s * s)) + halo * exp(-r / (s * 3.5)));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 uv = vec2(atan(d.z, d.x) / TAU, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 n = textureLod(nebula, uv, 0.0).rgb;
	vec3 c = n * nebula_energy + vec3(0.0016, 0.0026, 0.0056);
	if (!AT_CUBEMAP_PASS) {
		float crowd = clamp(dot(n, vec3(1.6)), 0.0, 1.0);
		c += stars(d, 80.0, 0.14 + 0.45 * crowd, 0.0011, 3.5, 0.0) * 0.42 * star_energy;
		c += stars(d, 30.0, 0.17, 0.0013, 5.0, 0.02) * 1.1 * star_energy;
		c += stars(d, 7.0, 0.16, 0.0019, 2.0, 0.05) * 3.0 * star_energy;
	}
	COLOR = c;
}
