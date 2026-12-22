shader_type spatial;
// The lit glass on every slot machine (one merged mesh): spinning reels, a sunburst in the
// arched top, a picture on the belly and the row of buttons. No two machines alike.
// UV2 = (part, seed). Parts: 0 reels, 1 arch, 2 belly, 3 buttons.
render_mode diffuse_burley;
uniform sampler2D symbols : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 power = vec2(1.0);
uniform float party = 0.0;
varying flat vec2 k;
void vertex() { k = UV2; }
float h1(float n) { return fract(sin(n * 91.345) * 47453.545); }
vec3 hue(float h) {
	vec3 c = clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return c * c;
}
vec4 sym(float id, vec2 q, float lod) {     // q 0..1, y down
	vec2 c = clamp(q, 0.02, 0.98);
	return textureLod(symbols, (vec2(mod(id, 4.0), floor(id / 4.0)) + c) / vec2(4.0, 2.0), lod);
}
void fragment() {
	float s = k.y;
	int part = int(k.x + 0.5);
	float t = TIME;
	vec2 fw = fwidth(UV);
	float h0 = floor(h1(s * 3.1) * 6.0) / 6.0;            // six house colours
	vec3 A = hue(h0 + 0.02);
	vec3 B = hue(h0 + 0.42 + 0.2 * h1(s * 8.0));
	vec3 e = vec3(0.0);
	if (part == 0) {
		float col = floor(UV.x * 3.0);
		float x = fract(UV.x * 3.0);
		float T = mix(6.0 + 7.0 * h1(s * 5.0), 2.2, party);
		float c = t / T + h1(s * 2.0);
		float go = 0.22 + 0.09 * col;
		float run = clamp(fract(c) / go, 0.0, 1.0);
		run = 1.0 - (1.0 - run) * (1.0 - run);
		float pos = (floor(c) + run) * (8.0 + col) + h1(s + col * 3.3) * 7.0;
		pos = floor(pos) + smoothstep(0.0, 1.0, fract(pos)) * step(run, 0.999);
		float y = (1.0 - UV.y) * 1.9 - 0.45 - pos;
		float row = floor(y);
		float id = floor(h1(mod(row, 64.0) * 1.7 + col * 7.1 + s * 31.0) * 7.999);
		float curve = 1.0 - pow(abs(UV.y - 0.5) * 2.0, 2.5) * 0.7;
		float lod = log2(max(max(fw.x * 3.0, fw.y * 1.9) * 256.0, 1.0));
		vec4 p = sym(id, vec2((x - 0.5) * 1.12 + 0.5, fract(y)), lod);
		vec3 bg = mix(A * 0.16 + 0.015, vec3(0.75, 0.66, 0.5), step(0.6, h1(s * 9.0)) * 0.55);
		float gapx = smoothstep(0.03, 0.06, 0.5 - abs(x - 0.5));
		e = mix(bg, p.rgb * 1.25, p.a) * curve * gapx;
		float win = 1.0 - smoothstep(0.012, 0.012 + fw.y * 1.5, abs(UV.y - 0.5) - 0.0);
		e += vec3(1.0, 0.25, 0.1) * win * 0.35;
	} else if (part == 1) {                              // UV -1..1 across, 0..1 up
		vec2 q = vec2(UV.x, UV.y * 0.85);
		float r = length(UV);
		float an = atan(q.y + 0.05, q.x);
		float px = length(fw) * 0.7;
		float ray = smoothstep(-0.25, 0.25, sin(an * 12.0 + t * (0.6 + party * 3.0)));
		ray = mix(ray, 0.5, smoothstep(0.03, 0.12, px));
		e = mix(A * 0.9, B * 0.55, ray) * (0.35 + 0.65 * (1.0 - r));
		float lod = log2(max(max(fw.x, fw.y) * 256.0 / 0.95, 1.0));
		vec2 sq = vec2(UV.x / 0.86 + 0.5, 1.0 - (UV.y - 0.10) / 0.76);
		vec4 p = sym(floor(h1(s * 4.4) * 7.999), sq, lod);
		float inside = step(abs(sq.x - 0.5), 0.5) * step(abs(sq.y - 0.5), 0.5);
		e = mix(e, p.rgb * 1.4, p.a * inside);
		float bx = (UV.y < 0.02 ? 0.0 : an / PI) * 13.0;
		float bd = length(vec2((fract(bx) - 0.5) * 0.24, r - 0.89));
		float on = fract((floor(bx) - floor(t * 4.0)) / 3.0) < 0.4 ? 1.0 : 0.25;
		float bulb = 1.0 - smoothstep(0.045 - px, 0.045 + px, bd);
		e = mix(e, vec3(0.03), smoothstep(0.80, 0.82, r) * 0.7);
		e += vec3(1.5, 1.15, 0.6) * mix(bulb * on, 0.12 * smoothstep(0.78, 0.86, r), smoothstep(0.03, 0.1, px));
	} else if (part == 2) {
		vec2 q = (UV - 0.5) * vec2(2.0, 1.0);
		float px = length(fwidth(q)) * 0.7;
		float d = abs(fract((q.x + q.y) * 3.0) - 0.5) + abs(fract((q.x - q.y) * 3.0) - 0.5);
		float dia = mix(smoothstep(0.45, 0.55, d), 0.5, smoothstep(0.02, 0.1, px));
		e = mix(B, A, UV.y) * (0.16 + 0.10 * dia);
		e += A * 0.9 * exp(-dot(q, q) * 7.0);
		float lod = log2(max(max(fw.x * 2.4, fw.y * 1.2) * 256.0, 1.0));
		for (int i = -1; i <= 1; i++) {
			float big = i == 0 ? 1.0 : 0.62;
			vec2 sq = (q - vec2(float(i) * 0.62, 0.0)) / (0.78 * big);
			float inside = step(max(abs(sq.x), abs(sq.y)), 0.5);
			vec4 p = sym(floor(h1(s * 6.6 + abs(float(i))) * 7.999), vec2(sq.x + 0.5, 0.5 - sq.y), lod);
			e = mix(e, p.rgb * 1.1, p.a * inside);
		}
		vec2 ed = 0.5 - abs(UV - 0.5);
		float b = min(ed.x * 2.0, ed.y);
		e += vec3(1.2, 0.8, 0.3) * (1.0 - smoothstep(0.02, 0.02 + px, abs(b - 0.035))) * 0.7;
	} else {
		float n = 5.0;
		float id = floor(UV.x * n);
		vec2 q = vec2(fract(UV.x * n) - 0.5, (UV.y - 0.5) * 0.9);
		float on = 0.4 + 0.6 * step(0.5, fract(t * 0.8 + h1(id + s * 7.0)));
		float cap = 1.0 - smoothstep(0.33, 0.38, max(abs(q.x), abs(q.y)));
		e = hue(h1(id * 3.0 + s)) * cap * on;
	}
	ALBEDO = vec3(0.01);
	ROUGHNESS = 0.25;
	SPECULAR = 0.35;
	float flash = 1.0 + party * 0.5 * sin(t * 14.0 + s * 40.0);
	EMISSION = e * 1.15 * power.y * flash;
}
