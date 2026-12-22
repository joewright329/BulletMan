shader_type spatial;
// Desert Ruins (graphics swarm, 2026-12-22): the far mesas. Rock strata by height, broken
// vertical columns cut into the smooth model, sand on the ledges and rubble slopes at the
// foot. Everything is mapped by place in the world, so the models' soft old textures and
// their seams don't show. Detail is big (metres across), so nothing crawls at a distance.

uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 light_band : source_color = vec4(0.72, 0.49, 0.34, 1.0);
uniform vec4 dark_band : source_color = vec4(0.45, 0.20, 0.12, 1.0);
uniform vec4 sand_col : source_color = vec4(0.76, 0.54, 0.36, 1.0);
uniform float carve = 5.0;        // metres the columns are cut in
uniform float fluting = 1.0;      // how much the columns shade
uniform float tile = 26.0;        // metres per texture
uniform float tile_fine = 9.0;
uniform float strata = 1.0;       // bands per metre, times this
uniform float slope_foot = 1.0;   // rubble slope at the bottom
uniform float bump = 0.8;

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// Buttresses and gullies: depends on where you are round the mesa, hardly on height.
float columns(vec3 p) {
	vec2 q = p.xz + vec2(p.y * 0.12, -p.y * 0.08);
	float a = abs(vnoise(q * 0.045) * 2.0 - 1.0);
	float b = abs(vnoise(q * 0.13 + 7.0) * 2.0 - 1.0);
	return a * 0.65 + b * 0.35;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL));
	vec3 mid = MODEL_MATRIX[3].xyz;
	vec2 out_dir = normalize(wp.xz - mid.xz + vec2(0.001));
	float tall = smoothstep(4.0, 14.0, wp.y);
	wp.xz -= out_dir * (0.55 - columns(wp)) * carve * tall;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wn);
	// columns' own slopes, as bumps in the light
	float e = 1.2;
	float c0 = columns(wp);
	vec3 g = vec3(columns(wp + vec3(e, 0, 0)) - c0, 0.0, columns(wp + vec3(0, 0, e)) - c0) / e;
	float steep = 1.0 - smoothstep(0.45, 0.8, n.y);
	n = normalize(n - (g - n * dot(g, n)) * 6.5 * steep * fluting);
	vec3 an = abs(normalize(wn));
	bool up = an.y > max(an.x, an.z);
	vec2 side = up ? wp.xz : (an.x > an.z ? vec2(wp.z, -wp.y) : vec2(wp.x, -wp.y));
	vec2 uv = side / tile;
	vec3 tex = texture(rock_tex, uv).rgb;
	vec3 fine = texture(rock_tex, side / tile_fine + 0.37).rgb;
	float l = dot(tex, vec3(0.3, 0.5, 0.2)) / 0.21;
	l = mix(l, dot(fine, vec3(0.3, 0.5, 0.2)) / 0.21, 0.4);
	vec3 nm = texture(rock_nrm, uv).xyz * 2.0 - 1.0;
	vec3 ta = !up && an.x > an.z ? vec3(0, 0, 1) : vec3(1, 0, 0);
	vec3 tb = up ? vec3(0, 0, -1) : vec3(0, 1, 0);
	n = normalize(n + (ta * nm.x + tb * nm.y) * bump);
	// strata: uneven bands that dip and wander a little
	float y = wp.y + (vnoise(wp.xz * 0.02) - 0.5) * 7.0 * fluting + (vnoise(side * 0.12) - 0.5) * 1.6 / strata;
	y *= strata;
	float band = vnoise(vec2(y * 0.16, 3.0)) * 0.6 + vnoise(vec2(y * 0.55, 9.0)) * 0.4;
	band = smoothstep(0.32, 0.68, band);
	vec3 col = mix(dark_band.rgb, light_band.rgb, band);
	col *= mix(1.0, clamp(l, 0.35, 1.8), 0.75);
	col *= mix(0.42, 1.12, mix(1.0, smoothstep(0.05, 0.5, c0), fluting));      // gullies hold shadow
	float ledge = smoothstep(0.5, 0.8, n.y + (vnoise(wp.xz * 0.2) - 0.5) * 0.3);
	float foot = 1.0 - smoothstep(3.0, 13.0, wp.y + (vnoise(wp.xz * 0.07) - 0.5) * 9.0);
	foot *= slope_foot;
	col = mix(col, sand_col.rgb * mix(1.0, l, 0.25), max(ledge * 0.85, foot * 0.75));
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
