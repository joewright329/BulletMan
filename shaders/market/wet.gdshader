shader_type spatial;
// Water lying on Lantern Market's floor. One see-through sheet a hair over the tiles:
// puddles darken them and mirror the lanterns, bulbs, neon, windows and skylights, worked out
// from where those are (no screen reading, no lights: works the same on Low and Medium).
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled, cull_back;

const int N = 40;
uniform vec4 spot[N];        // xyz, w = size
uniform vec4 tint[N];        // colour, a = strength
uniform int spots = 0;

varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float slab(vec3 ro, vec3 inv, vec3 lo, vec3 hi) {   // how far to a box, or far away
	vec3 a = (lo - ro) * inv;
	vec3 b = (hi - ro) * inv;
	vec3 mn = min(a, b);
	vec3 mx = max(a, b);
	float n = max(mn.x, max(mn.y, mn.z));
	float f = min(mx.x, min(mx.y, mx.z));
	return n < f && n > 0.0 ? n : 1000.0;
}

vec3 lantern(vec3 ro, vec3 rd, vec3 c, float r, float smear) {
	vec3 v = c - ro;
	float t = dot(v, rd);
	vec3 q = v - rd * t;
	q.y *= 0.36;            // reflections on water draw out up and down
	r += t * smear;
	float k = dot(q, q) / (r * r);
	return t > 0.0 ? mix(vec3(1.0, 0.10, 0.03), vec3(1.6, 0.55, 0.14), exp(-k * 3.0)) * exp(-k * 1.4) : vec3(0.0);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	float dist = length(VERTEX);
	float n = vn(p * 0.33 + 3.7) * 0.6 + vn(p * 0.83 + 9.1) * 0.28 + vn(p * 2.3) * 0.12;
	bool hall = abs(p.x) < 9.8 && abs(p.y) < 7.8;
	n += hall ? 0.05 : 0.0;                        // hosed down all day
	float pool = smoothstep(0.49, 0.60, n);       // standing water
	float damp = smoothstep(0.30, 0.52, n);        // wet round it
	float fade = 1.0 - smoothstep(26.0, 46.0, dist);
	float wet = max(pool, damp * 0.42);
	// the hall's doorsills stay dry: inside and outside mirror different things
	vec2 sill = abs(p) - vec2(10.0, 8.0);
	wet *= smoothstep(0.15, 1.1, abs(max(sill.x, sill.y)));
	if (wet * fade < 0.01) { discard; }
	vec3 rd = normalize(wp - CAMERA_POSITION_WORLD);
	// slow swells, broader on the damp tiles
	vec2 w = vec2(vn(p * 2.6 + TIME * 0.25), vn(p * 2.6 + 17.0 - TIME * 0.21)) - 0.5;
	w += (vec2(vn(p * 7.0), vn(p * 7.0 + 31.0)) - 0.5) * (1.0 - smoothstep(6.0, 14.0, dist));
	vec3 nm = normalize(vec3(w.x * mix(0.07, 0.016, pool), 1.0, w.y * mix(0.07, 0.016, pool)));
	float c = clamp(-dot(rd, nm), 0.0, 1.0);
	float fres = 0.05 + 0.95 * pow(1.0 - c, 4.0);
	vec3 r = reflect(rd, nm);
	r.y = abs(r.y) + 0.002;
	vec3 inv = 1.0 / (r + vec3(1e-5));
	float smear = mix(0.075, 0.02, pool);
	vec3 col = vec3(0.0);
	float stop = 1000.0;
	bool cold = p.x > 29.5;
	bool shop = abs(p.x) > 15.0 && abs(p.x) < 27.0 && abs(p.y) > 13.0 && abs(p.y) < 23.0;
	if (hall) {
		vec3 tf = max((vec3(-9.8, 0.0, -7.8) - wp) * inv, (vec3(9.8, 6.0, 7.8) - wp) * inv);
		stop = min(tf.x, min(tf.y, tf.z));
		vec3 h = wp + r * stop;
		col = h.y > 5.9 ? vec3(0.035, 0.022, 0.012) : vec3(0.17, 0.10, 0.05) * (0.4 + 0.6 * smoothstep(0.0, 4.0, h.y));
		// the two rows of lanterns
		for (int i = 0; i < 2; i++) {
			float z = i == 0 ? -2.6 : 2.6;
			float t = (4.5 - wp.y) * inv.y;
			float x = clamp(round((wp.x + r.x * t) / 2.4), -3.0, 3.0) * 2.4;
			col += lantern(wp, r, vec3(x, 4.5, z), 0.22, smear) * 1.6;
		}
	} else if (cold) {
		col = vec3(0.10, 0.13, 0.15);
		stop = -1.0;
	} else if (shop) {
		col = vec3(0.07, 0.05, 0.03);
		stop = -1.0;
	} else {
		stop = slab(wp, inv, vec3(-10.7, 0.0, -8.7), vec3(10.7, 6.3, 8.7));
		for (int i = 0; i < 4; i++) {
			vec2 s = vec2(i < 2 ? -1.0 : 1.0, (i & 1) == 0 ? -1.0 : 1.0);
			vec3 m = vec3(s.x * 21.0, 2.4, s.y * 18.0);
			stop = min(stop, slab(wp, inv, m - vec3(6.2, 2.4, 5.2), m + vec3(6.2, 2.4, 5.2)));
		}
		float roof = (13.1 - wp.y) * inv.y;
		vec3 tw = max((vec3(-29.0, 0.0, -25.0) - wp) * inv, (vec3(29.0, 20.0, 25.0) - wp) * inv);
		float side = min(tw.x, tw.z);
		if (stop < min(roof, side)) {
			vec3 h = wp + r * stop;
			col = vec3(0.20, 0.115, 0.055) * (0.35 + 0.65 * smoothstep(0.5, 4.5, h.y));
		} else if (side < roof) {
			stop = side;
			vec3 h = wp + r * side;
			col = vec3(0.075, 0.065, 0.045);
			// the row of lit windows
			float a = tw.x < tw.z ? h.z : h.x;
			float bx = abs(fract(a / 4.0 + 0.5) - 0.5) * 4.0;
			col += vec3(0.75, 0.38, 0.14) * smoothstep(1.1, 0.5, bx) * smoothstep(1.3, 0.5, abs(h.y - 4.7));
		} else {
			stop = roof;
			float z = wp.z + r.z * roof;
			float g = min(abs(z), abs(abs(z) - 14.0));
			col = mix(vec3(0.03, 0.026, 0.022), vec3(0.36, 0.34, 0.31), smoothstep(3.4, 0.9, g));
		}
		// four strings of lanterns, 3 m apart
		float t = (6.0 - wp.y) * inv.y;
		vec2 h = wp.xz + r.xz * t;
		for (int i = 0; i < 2; i++) {
			float s = i == 0 ? -1.0 : 1.0;
			vec3 a = vec3(clamp(round(h.x / 3.0), -9.0, 9.0) * 3.0, 5.95, s * 16.0);
			vec3 b = vec3(s * 20.0, 5.6, clamp(round(h.y / 3.0), -4.0, 4.0) * 3.0);
			if (length(a - wp) < stop + 1.0) { col += lantern(wp, r, a, 0.32, smear) * 1.7; }
			if (length(b - wp) < stop + 1.0) { col += lantern(wp, r, b, 0.32, smear) * 1.7; }
		}
	}
	int count = fres * wet > 0.012 ? spots : 0;    // looking straight down at damp tiles shows none of it
	for (int i = 0; i < count; i++) {
		vec3 v = spot[i].xyz - wp;
		float t = dot(v, r);
		if (t < 0.0 || t > stop + 0.6) { continue; }
		vec3 q = v - r * t;
		q.y *= 0.4;
		float s = spot[i].w + t * smear;
		col += tint[i].rgb * tint[i].a * exp(-dot(q, q) / (s * s));
	}
	float under = shop ? 0.5 : 1.0;
	ALBEDO = col * fres * wet * fade * under;
	ALPHA = clamp((mix(0.28, 0.62, pool) * wet + fres * wet * 0.5) * fade, 0.0, 0.9);
}
