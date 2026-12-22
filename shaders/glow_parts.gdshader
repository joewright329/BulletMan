shader_type spatial;
// Everything that glows on a map and isn't a weapon or an effect: monitors, light strips,
// ceiling panels, lanterns, buttons, portholes. One merged mesh per map
// (scripts/art/screens.gd), one draw. Abstract pictures only: no letters or numbers.
// Fine detail fades to its average with distance, so nothing crawls without TAA.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tints : filter_nearest, repeat_disable, hint_default_black;   // colour x energy of each source material

varying flat vec4 info;   // kind, seed, tint index, 1 = the lit face
varying flat vec3 tint;
varying flat vec2 sz;     // face size in metres

void vertex() {
	info = CUSTOM0;
	sz = UV2;
	tint = texelFetch(tints, ivec2(int(info.z + 0.5), 0), 0).rgb;
}

float h1(float n) { return fract(sin(n * 91.345) * 47453.545); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.545); }
// A line of half width w at distance d, never thinner than a pixel (dims instead).
float ln(float d, float w, float px) {
	float ww = max(w, px * 0.7);
	return (1.0 - smoothstep(ww - px * 0.7, ww + px * 0.7, abs(d))) * min(1.0, w / ww + 0.15);
}
float boxd(vec2 p, vec2 h) { vec2 q = abs(p) - h; return max(q.x, q.y); }

// One pane of a monitor. p in metres from its middle, h = half size. x = light, y = accent share.
vec2 pane(vec2 p, vec2 h, float s, float px) {
	float t = TIME + s * 37.0;
	float unit = min(h.x, h.y);
	vec2 q = p / unit;            // -1..1 on the short side
	float px1 = px / unit;
	float far = smoothstep(0.02, 0.12, px1);   // too small on screen for detail
	float lit = 0.0;
	float acc = 0.0;
	int mode = int(floor(h1(s * 3.7 + 0.31) * 4.999));
	float ax = h.x / unit;
	float ay = h.y / unit;
	if (mode == 0) {          // moving graph over a grid
		vec2 g = abs(fract(q * 2.5 + 0.5) - 0.5) / 2.5;
		lit += 0.10 * max(ln(g.x, 0.008, px1), ln(g.y, 0.008, px1)) * (1.0 - far);
		float x = q.x * 2.2 + t * 0.5;
		float y1 = 0.32 * sin(x * 1.7 + s) + 0.18 * sin(x * 4.3) + 0.08 * sin(x * 11.0 + s * 5.0);
		float y2 = -0.3 + 0.2 * sin(x * 2.3 + 2.0 + s * 3.0) * sin(x * 0.7);
		lit += 0.95 * ln((q.y - y1) * 0.6, 0.022, px1);
		float under = step(q.y, y1) * smoothstep(-ay, y1, q.y);
		lit += 0.20 * under;
		float l2 = ln((q.y - y2) * 0.7, 0.018, px1);
		lit += 0.8 * l2; acc = max(acc, l2);
	} else if (mode == 1) {   // sonar sweep
		vec2 c = q - vec2(clamp(0.45 * (ax - 1.0), 0.0, 1.0) * (h1(s) > 0.5 ? 1.0 : -1.0), 0.0);
		float r = length(c);
		float a = atan(c.y, c.x);
		float in_r = 1.0 - smoothstep(0.86 - px1, 0.86 + px1, r);
		float rings = ln(abs(fract(r / 0.215 + 0.5) - 0.5) * 0.215, 0.007, px1);
		lit += in_r * (0.3 * rings + 0.12 * (ln(c.x, 0.006, px1) + ln(c.y, 0.006, px1)));
		lit += 0.8 * ln(r - 0.86, 0.014, px1);
		float sw = fract((a + t * 1.1) / TAU);
		lit += in_r * pow(sw, 5.0) * 0.6;
		for (int i = 0; i < 5; i++) {
			float k = float(i) + s * 13.0;
			float ba = h1(k) * TAU;
			vec2 b = vec2(cos(ba), sin(ba)) * (0.2 + 0.6 * h1(k + 7.0));
			float seen = pow(fract((ba + t * 1.1) / TAU), 1.5);
			float d = 1.0 - smoothstep(0.02, 0.055, length(c - b));
			lit += d * seen; acc = max(acc, d);
		}
		if (ax > 1.35) {      // little level bars beside it
			float side = c.x * (h1(s) > 0.5 ? -1.0 : 1.0) - 1.0;
			float row = floor((q.y + 1.0) * 5.0);
			float len = (0.15 + 0.6 * h1(row + s * 9.0)) * (0.8 + 0.2 * sin(t * (0.6 + h1(row)) + row));
			lit += 0.5 * step(0.0, side) * step(side, len) * step(0.35, fract((q.y + 1.0) * 5.0)) * step(abs(q.y), 0.85);
		}
	} else if (mode == 2) {   // columns rising and falling, a trace above
		float n = floor(ax * 9.0);
		float cx = (q.x / ax * 0.5 + 0.5) * n;
		float id = floor(cx);
		float lv = 0.2 + 0.5 * h1(id + s * 11.0) + 0.22 * sin(t * (0.5 + h1(id * 3.0 + s)) + id);
		float y = q.y * 0.5 / ay + 0.5;
		float col = smoothstep(0.12, 0.2, fract(cx)) * smoothstep(0.0, 0.08, 0.92 - fract(cx));
		float cells = mix(step(0.25, fract(y * 16.0)), 0.75, far);
		float on = step(0.1, y) * step(y, 0.1 + lv * 0.75);
		lit += on * col * cells * mix(0.35, 0.8, y);
		float top = on * col * step(0.68, y);
		acc = max(acc, top);
		lit += 0.06 * col * step(0.1, y) * step(y, 0.88) * cells;
	} else if (mode == 3) {   // star map
		vec2 cell = floor(q * 5.0);
		vec2 f = fract(q * 5.0) - 0.5;
		float hs = h2(cell + s * 17.0);
		vec2 o = (vec2(h2(cell + 3.1), h2(cell + 8.7)) - 0.5) * 0.7;
		lit += step(0.55, hs) * (1.0 - smoothstep(0.03, 0.05 + 0.16 * hs * hs, length(f - o))) * (0.6 + 0.4 * sin(t * 2.0 * hs + hs * 40.0));
		for (int i = 1; i < 4; i++) {
			float k = float(i);
			float tilt = s * 6.0 + k * 0.35;
			vec2 e = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * q;
			e.y *= 1.7 + 0.3 * k;
			float r = length(e);
			float R = 0.32 * k;
			lit += 0.42 * ln((r - R) * 0.8, 0.008, px1);
			float w = t * 0.5 / k + k * 2.0;
			float d = 1.0 - smoothstep(0.03, 0.06, length((e - vec2(cos(w), sin(w)) * R) * vec2(1.0, 0.55)));
			lit += d; acc = max(acc, d);
		}
		lit += (1.0 - smoothstep(0.07, 0.11, length(q))) + 0.25 * exp(-length(q) * 5.0);
	} else {                  // status rows: block and level bars, one row flagged
		float n = floor(clamp(h.y / 0.05, 4.0, 9.0));
		float y = (q.y / ay * 0.5 + 0.5) * n;
		float id = floor(y);
		float x = q.x / ax * 0.5 + 0.5;
		float in_row = smoothstep(0.22, 0.3, fract(y)) * smoothstep(0.0, 0.08, 0.78 - fract(y));
		float icon = step(0.06, x) * step(x, 0.06 + 0.35 / n / max(ax / ay, 0.4) * 1.6);
		float len = 0.25 + 0.6 * h1(id + s * 5.0) * (0.85 + 0.15 * sin(t * 0.7 + id * 2.0));
		float bar = step(0.2, x) * step(x, 0.2 + 0.72 * len);
		float track = step(0.2, x) * step(x, 0.92);
		float hot = step(0.8, h1(id * 7.0 + s)) ;
		lit += in_row * (icon * 0.9 + bar * 0.62 + track * 0.09);
		acc = max(acc, in_row * max(icon * hot, bar * hot));
	}
	// thin border and corner ticks
	float bd = boxd(p, h * 0.94);
	lit += 0.35 * ln(bd, 0.003, px);
	return vec2(lit, acc);
}

void fragment() {
	int kind = int(info.x + 0.5);
	float s = info.y;
	bool face = info.w > 0.5;
	vec2 m = (UV - 0.5) * sz;                    // metres from the middle of the face
	vec2 fw = fwidth(m);
	float px = max(max(fw.x, fw.y), 0.0004);
	float peak = max(max(tint.r, tint.g), max(tint.b, 0.0001));
	bool fiery = tint.r > tint.b * 1.8;          // red and amber run hot to orange and yellow, not pink
	vec3 white_hot = mix(tint, peak * (fiery ? vec3(1.0, 0.62, 0.3) : vec3(1.0)), 0.55);
	ALBEDO = vec3(0.03, 0.033, 0.037);
	METALLIC = 0.0;
	ROUGHNESS = 0.45;
	SPECULAR = 0.3;
	vec3 e = vec3(0.0);
	if (kind == 1) {                             // ---- monitor
		if (face) {
			vec2 h = sz * 0.5;
			vec2 p = m;
			float ps = s;
			float asp = sz.x / max(sz.y, 0.01);
			if (asp > 2.3) {                      // wide wall screens carry several panes
				float n = floor(asp / 1.5);
				float w = sz.x / n;
				float id = floor(UV.x * n);
				p.x = m.x + h.x - (id + 0.5) * w;
				h.x = w * 0.5;
				ps = fract(s + id * 0.377);
			}
			vec2 v = pane(p, h * 0.97, ps, px);
			float dark = min(1.0, v.x);
			vec3 accent = mix(vec3(peak * 1.0, peak * 0.55, peak * 0.16), tint.brg * 0.6 + vec3(peak * 0.4), step(0.6, h1(s * 5.0)));
			vec3 base = tint * (0.10 + 0.07 * UV.y);
			vec3 line = mix(mix(tint, vec3(peak), 0.18), accent, clamp(v.y, 0.0, 1.0));
			e = base + line * dark * 1.35;
			float scan = 0.5 + 0.5 * sin(m.y * TAU / 0.012);
			e *= mix(mix(0.78, 1.08, scan), 0.93, smoothstep(0.002, 0.005, px));
			float roll = fract(UV.y + TIME * 0.09 + s);
			e *= 1.0 + 0.22 * smoothstep(0.94, 1.0, roll);
			vec2 ed = 0.5 - abs(UV - 0.5);
			e *= mix(0.55, 1.0, smoothstep(0.0, 0.12, ed.x * asp) * smoothstep(0.0, 0.12, ed.y));
			ALBEDO = vec3(0.01, 0.012, 0.015);
			ROUGHNESS = 0.3;
		}
	} else if (kind == 0) {                      // ---- light strip: UV.x runs along it
		float across = abs(UV.y - 0.5) * 2.0;
		if (face) {
			float wide = smoothstep(0.03, 0.07, sz.y);
			float core = 1.0 - smoothstep(0.0, 0.5, across);
			float body = 1.0 - smoothstep(0.45, 0.95, across);
			float near = 1.0 - smoothstep(0.15, 0.5, px / max(sz.y, 0.001));
			float prof = mix(0.75, 0.10 + 0.62 * body, wide * near);
			float hotk = mix(0.35, core, wide * near);
			e = mix(tint, white_hot, hotk * 0.75) * (prof + 0.5 * core * wide * near);
			// a joint every metre between lengths of tube
			float x = m.x + sz.x * 0.5;
			float n = max(1.0, floor(sz.x + 0.5));
			float seg = abs(fract(x / sz.x * n + 0.5) - 0.5) * sz.x / n;
			float joint = 1.0 - smoothstep(0.012, 0.03, seg);
			e *= 1.0 - 0.8 * joint * wide * (1.0 - smoothstep(0.012, 0.03, px));
			if (sz.y < 0.02) {                    // hair-thin status rails: separate little lamps
				float id = floor(x / 0.11);
				float r = h1(id + s * 50.0);
				float bl = r > 0.7 ? step(0.35, fract(TIME * (0.4 + r) + r * 9.0)) : 1.0;
				float led = smoothstep(0.05, 0.12, fract(x / 0.11)) * smoothstep(0.62, 0.55, fract(x / 0.11)) * bl * (r < 0.16 ? 0.1 : 1.0);
				e = mix(tint, white_hot, 0.35) * mix(led * 1.3, 0.55, smoothstep(0.02, 0.06, px));
			}
		} else {
			e = tint * mix(0.22, 0.75, info.w < -0.5 ? 1.0 : smoothstep(7.0, 13.0, length(VERTEX)));   // its channel sinks away by then
		}
	} else if (kind == 2) {                      // ---- ceiling panel or tube fitting behind a diffuser
		if (face) {
			float n = max(1.0, floor(sz.x / 1.9 + 0.5));
			float L = sz.x / n;
			float x = (fract(UV.x * n) - 0.5) * L;
			float ends = L * 0.5 - abs(x);
			float side = sz.y * 0.5 - abs(m.y);
			float ty = sz.y > 0.3 ? abs(abs(m.y) - sz.y * 0.23) : abs(m.y);
			float tube = exp(-pow(ty / (sz.y * (sz.y > 0.3 ? 0.11 : 0.2)), 2.0));
			tube *= smoothstep(0.02, 0.2, ends);
			float lens = 0.5 + 0.5 * sin(m.x * TAU / 0.035) * sin(m.y * TAU / 0.035);
			lens = mix(0.8 + 0.4 * lens, 1.0, smoothstep(0.006, 0.014, px));
			float rim = smoothstep(0.0, 0.035, side) * smoothstep(0.0, 0.035, ends);
			e = mix(tint * 0.2 * lens, white_hot * 0.85, tube * 0.85) * mix(0.18, 1.0, rim);
			e = mix(e, tint * 0.8, smoothstep(0.15, 0.5, px / sz.y));   // far off: one even light
			e *= peak < 1.6 ? 1.35 : 1.0;
			float bar = 1.0 - smoothstep(0.018, 0.028, n > 1.5 ? ends : 1.0);
			e *= 1.0 - bar * (1.0 - smoothstep(0.02, 0.05, px));
			ALBEDO = vec3(0.12);
		} else {
			e = tint * 0.06;
		}
	} else if (kind == 3) {                      // ---- lantern: metal frame, glass, a hot heart
		vec2 q = UV * 2.0 - 1.0;
		if (face) {
			float fr = max(abs(q.x), abs(q.y));
			float bar = min(abs(q.x), abs(q.y + 0.1));
			float metal = max(smoothstep(0.76, 0.8, fr), 1.0 - smoothstep(0.045, 0.075, bar));
			float r = length(q * vec2(1.0, 0.8) + vec2(0.0, 0.15));
			float fl = tint.r > tint.b * 2.5 ? 0.86 + 0.1 * sin(TIME * 7.3 + s * 40.0) + 0.06 * sin(TIME * 17.0 + s * 9.0) : 1.0;
			vec3 g = mix(tint * 0.28, white_hot * 1.25, exp(-r * r * 3.2)) * fl;
			e = g * (1.0 - metal) + tint * 0.02 * metal;
			ALBEDO = mix(vec3(0.05), vec3(0.075, 0.062, 0.05), metal);
			METALLIC = 0.6 * metal;
		} else {
			ALBEDO = vec3(0.075, 0.062, 0.05);
			METALLIC = 0.6;
		}
	} else if (kind == 4) {                      // ---- button or pilot lamp: domed cap in a dark ring
		if (face) {
			vec2 q = (UV * 2.0 - 1.0);
			float r = length(q);
			float cap = 1.0 - smoothstep(0.76, 0.86, r);
			float bl = h1(s * 77.0) > 0.72 ? 0.25 + 0.75 * step(0.5, fract(TIME * 0.6 + s * 8.0)) : 1.0;
			e = mix(tint * 0.4, mix(tint, white_hot, 0.5) * 0.8, exp(-dot(q + vec2(0.15, -0.2), q + vec2(0.15, -0.2)) * 3.0)) * cap * bl;
			ALBEDO = vec3(0.06);
		}
	} else if (kind == 5) {                      // ---- porthole: the sea through thick glass
		if (face) {
			vec2 q = UV * 2.0 - 1.0;
			float r = length(q);
			float w = sin(q.x * 5.0 + TIME * 0.5 + sin(q.y * 4.0 - TIME * 0.4) * 1.5) * sin(q.y * 6.0 + TIME * 0.35 + s * 9.0);
			e = tint * mix(0.12, 0.75, smoothstep(-1.0, 1.0, q.y)) * (0.8 + 0.35 * w * w);
			e *= mix(1.0, 0.12, smoothstep(0.62, 0.98, r));
			e += tint * 0.35 * smoothstep(0.1, 0.0, abs(length(q - vec2(-0.1, 0.05)) - 0.72)) * smoothstep(0.2, 0.9, dot(normalize(q + 0.001), normalize(vec2(-0.6, 0.8))));
			ROUGHNESS = 0.3;
		}
	} else if (kind == 7) {                      // ---- neon sign: bent tubes on a dark board (no letters)
		if (face) {
			float u = min(sz.x, sz.y) * 0.5;
			vec2 q = m / u;
			float ax = sz.x * 0.5 / u;
			float pw = px / u;
			float d1 = abs(boxd(q, vec2(ax, sz.y * 0.5 / u) - 0.16));      // the outline
			float d2;
			int k = int(h1(s * 13.0) * 3.999);
			if (k == 0) {                         // a row of rings
				float n = max(1.0, floor(ax / 0.62));
				float w = 2.0 * (ax - 0.25) / n;
				float x = (fract((q.x + ax - 0.25) / w) - 0.5) * w;
				d2 = min(abs(length(vec2(x, q.y)) - 0.42), abs(length(vec2(x, q.y)) - 0.2));
				d2 = abs(q.x) > ax - 0.25 ? 1.0 : d2;
			} else if (k == 1) {                  // a fish: two arcs and a tail
				vec2 f = q + vec2(0.12, 0.0);
				float body = max(length(f - vec2(0.0, 0.55)) , length(f + vec2(0.0, 0.55))) - 0.98;
				float tail = f.x > 0.8 && f.x < 1.12 ? abs(abs(f.y) - (f.x - 0.8) * 1.1) : 1.0;
				d2 = min(min(abs(body), tail), abs(length(f + vec2(0.45, -0.08)) - 0.07));
			} else if (k == 2) {                  // waves
				float y = q.y + 0.17 * sin(q.x * 4.5);
				d2 = abs(q.x) < ax - 0.32 ? 0.8 * min(abs(y), abs(abs(y) - 0.32)) : 1.0;
			} else {                              // zigzag between two bars
				float z = abs(fract(q.x * 0.9 + 0.25) - 0.5) * 2.0;
				d2 = abs(q.x) < ax - 0.32 ? min(abs(q.y - (z - 0.5) * 0.6) * 0.55, abs(abs(q.y) - 0.52)) : 1.0;
			}
			vec3 t2 = mix(tint.gbr, tint, 0.25);
			t2 *= peak / max(max(t2.r, t2.g), max(t2.b, 0.001));
			float core1 = ln(d1, 0.035, pw);
			float core2 = ln(d2, 0.045, pw);
			e = tint * (0.09 * exp(-d1 * 5.0)) + t2 * (0.13 * exp(-d2 * 5.0)) + tint * 0.012;
			e += mix(tint, vec3(peak), 0.3) * core1 * 0.7 + mix(t2, vec3(peak), 0.35) * core2 * 0.8;
			ALBEDO = vec3(0.025);
			ROUGHNESS = 0.4;
		} else {
			e = tint * 0.02;
		}
	} else if (kind == 8) {                      // ---- hearth: coals below, licking flame above
		if (face) {
			vec2 q = vec2(m.x, UV.y * sz.y);
			float rise = TIME * 0.9;
			float n1 = sin(q.x * 9.0 + s * 9.0 + sin(q.y * 7.0 - rise * 3.0) * 1.2) * 0.5 + 0.5;
			float n2 = sin(q.x * 21.0 - sin(q.y * 15.0 - rise * 7.0) * 1.4 + 2.0) * 0.5 + 0.5;
			float top = 0.35 + 0.35 * n1 + 0.2 * n2;
			float fl = smoothstep(top, top - 0.4, UV.y) * smoothstep(0.0, 0.12, 0.5 - abs(UV.x - 0.5));
			vec2 cc = floor(q / vec2(0.09, 0.07));
			float coal = step(UV.y, 0.22) * (0.35 + 0.65 * h2(cc + s)) * (0.8 + 0.2 * sin(TIME * 1.7 + h2(cc) * 20.0));
			e = tint * 0.05 + tint * fl * (0.35 + 0.5 * n2 * n1) + white_hot * pow(fl, 3.0) * 0.45 + tint * coal * 0.6;
			ALBEDO = vec3(0.02);
		} else {
			e = tint * 0.08;
		}
	} else {                                     // ---- plain lamp glass: hot middle, soft edge
		vec2 q = UV * 2.0 - 1.0;
		e = mix(tint * 0.35, white_hot * 1.15, exp(-dot(q, q) * 1.6));
	}
	EMISSION = e;
}
