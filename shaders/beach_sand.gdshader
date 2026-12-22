shader_type spatial;
// Sunny Lagoon's ground: one sand for beach, banks, lagoon bed and the dunes inland. It gets
// darker and glossier toward the water, with a line of dried weed and broken shell where the
// last tide stopped, soft wind-blown dunes on the open beach, and green growth inland
// (vertex colour red). World-mapped, so separate meshes meet without a seam. Looks only.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dry : source_color = vec3(1.0, 0.95, 0.87);
uniform vec3 wet : source_color = vec3(0.76, 0.72, 0.68);

varying vec3 wp;
varying vec3 wn0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn0 = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// long low drifts across the wind
float drift(vec2 p) {
	return vnoise(vec2(p.x * 0.16 + p.y * 0.05, p.y * 0.34)) * 0.75 + vnoise(p * vec2(0.42, 0.85) + 7.0) * 0.25;
}

void fragment() {
	vec3 n = normalize(wn0);
	vec3 a = abs(n);
	vec2 uv = wp.xz;
	vec3 ta = vec3(1.0, 0.0, 0.0);
	vec3 tb = vec3(0.0, 0.0, 1.0);
	if (a.y < 0.45) {
		if (a.x > a.z) { uv = vec2(wp.z, -wp.y); ta = vec3(0.0, 0.0, 1.0); }
		else { uv = vec2(wp.x, -wp.y); }
		tb = vec3(0.0, -1.0, 0.0);
	}
	float dist = distance(wp, CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(10.0, 38.0, dist);
	vec2 uv2 = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * uv * 0.11 + vec2(0.37, 0.71);
	float big = vnoise(wp.xz * 0.11 + 3.0);
	float mixk = smoothstep(0.35, 0.65, big) * 0.7;
	vec3 c = mix(texture(albedo_tex, uv * 0.27).rgb, texture(albedo_tex, uv2).rgb, mixk);
	vec3 nm = mix(texture(normal_tex, uv * 0.27).xyz, texture(normal_tex, uv2).xyz, mixk) * 2.0 - 1.0;
	c = mix(vec3(dot(c, vec3(0.3, 0.55, 0.15))), c, 0.74) * dry;

	// how far inland from the nearest water's edge, metres
	float lagoon = max(abs(wp.x) - 30.0, wp.z - 5.0);
	float isle = min(7.0 - abs(wp.x), 6.0 - abs(wp.z + 14.0));
	float d = max(lagoon, isle);
	d = min(d, wp.z + 34.0);
	float wob = (vnoise(wp.xz * 0.45) - 0.5) * 1.3 + (vnoise(wp.xz * 1.7 + 4.0) - 0.5) * 0.35;
	float land = smoothstep(33.0, 40.0, wp.z);
	float w = max(1.0 - smoothstep(-0.1, 1.0, d + wob), 1.0 - smoothstep(-0.55, -0.12, wp.y + wob * 0.12));
	w *= 1.0 - land;
	float flatk = smoothstep(0.8, 0.95, n.y);

	// wind drifts: lit crests, shaded hollows
	float e = 0.35;
	float h0 = drift(wp.xz);
	vec2 g = vec2(drift(wp.xz + vec2(e, 0.0)) - h0, drift(wp.xz + vec2(0.0, e)) - h0) / e;
	float open = flatk * (1.0 - w) * (1.0 - COLOR.r);
	c *= 1.0 + (h0 - 0.5) * 0.38 * open;
	c *= 0.93 + 0.14 * big;
	// ripples in between, only close by
	float rp = sin((uv.x * 0.35 + uv.y) * 21.0 + vnoise(wp.xz * 0.9) * 9.0);
	float rk = near * near * flatk * smoothstep(0.58, 0.4, h0) * (1.0 - w * 0.4);
	c *= 1.0 + rp * 0.045 * rk * (1.0 - w * 0.7);

	// the last tide's line: weed, twigs and shell grit
	float line = 1.0 - smoothstep(0.0, 0.32, abs(d + wob * 1.1 - 1.55));
	float bits = smoothstep(0.42, 0.72, vnoise(wp.xz * 5.5) * 0.6 + vnoise(wp.xz * vec2(13.0, 9.0)) * 0.4 + line * 0.14);
	float weed = line * bits * flatk * (1.0 - land) * (0.4 + 0.6 * near);
	c = mix(c, vec3(0.13, 0.095, 0.05), weed * 0.72);
	float shells = step(0.93, vnoise(wp.xz * 17.0)) * smoothstep(1.3, 0.0, abs(d - 1.3)) * near * flatk * (1.0 - land);
	c = mix(c, vec3(0.85, 0.8, 0.72), shells * 0.8);

	// damp at the top of the bank, dark and packed at the low-tide line, with old tide lines,
	// ripple marks and patches of washed-up grit between
	float deepw = 1.0 - smoothstep(-2.5, -0.5, wp.y + wob * 0.5);
	float marks = sin((wp.y * 1.6 + (vnoise(wp.xz * 0.5) - 0.5) * 2.4) * 7.0) * 0.5 + 0.5;
	marks = smoothstep(0.72, 1.0, marks) * smoothstep(-2.6, -0.4, wp.y);
	float patches = vnoise(uv * 0.55 + 11.0) * 0.65 + vnoise(uv * 1.9) * 0.35;
	vec3 damp = c * mix(vec3(1.0), wet, 0.55 + 0.45 * deepw);
	damp = mix(damp, vec3(dot(damp, vec3(0.33))) * vec3(1.06, 1.0, 0.93), 0.32 + 0.2 * deepw);
	damp *= 0.8 + 0.42 * patches;
	damp *= 1.0 + 0.04 * rp * near * smoothstep(0.4, 0.6, patches);
	damp = mix(damp, damp * 1.28 + 0.015, marks * 0.35 * w);
	float grit = smoothstep(0.66, 0.8, vnoise(uv * 6.0) * 0.55 + vnoise(uv * 15.0) * 0.45) * smoothstep(0.45, 0.7, vnoise(uv * 0.8 + 5.0)) * near;
	damp = mix(damp, vec3(0.2, 0.17, 0.13), grit * 0.6);
	c = mix(c, damp, w);
	// green growth inland
	float gr = COLOR.r;
	if (gr > 0.01) {
		float clump = vnoise(wp.xz * 0.23) * 0.55 + vnoise(wp.xz * 0.9) * 0.3 + vnoise(wp.xz * 2.9) * 0.15;
		float k = smoothstep(1.0 - gr - 0.12, 1.0 - gr + 0.12, clump * 0.8 + 0.1);
		vec3 grass = texture(green_tex, uv * 0.33).rgb * vec3(0.72, 0.9, 0.5);
		vec3 bush = mix(vec3(0.035, 0.085, 0.022), vec3(0.15, 0.25, 0.06), smoothstep(0.3, 0.75, clump));
		c = mix(c, mix(grass, bush, smoothstep(0.55, 0.9, gr)), k);
		nm.xy += (vec2(vnoise(wp.xz * 0.9 + 3.0), vnoise(wp.xz * 0.9 + 9.0)) - 0.5) * k * 1.4;
	}
	c *= COLOR.g;
	vec3 nn = normalize(n + (ta * nm.x - tb * nm.y) * mix(0.9, 0.35, w) * (1.0 - smoothstep(25.0, 70.0, dist) * 0.6)
		- vec3(g.x, 0.0, g.y) * 0.55 * open);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.92, mix(0.72, 0.52, deepw), w * (1.0 - weed));
	SPECULAR = mix(0.25, 0.4, w);
}
