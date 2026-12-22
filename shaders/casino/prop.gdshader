shader_type spatial;
// High Roller's big props with parts picked out by where they are and what colour they were:
// kind 0 chandelier (glowing crystal, gilt, lit candles), 1 bar back (coloured bottles lit from
// behind), 2 roulette wheel (red, black and green pockets), 3 card table (green felt).
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int kind = 0;
uniform vec2 power = vec2(1.0);
varying vec3 p;
varying vec3 on;
varying vec3 wp;
float h1(float n) { return fract(sin(n * 91.345) * 47453.545); }
float ln(float d, float w, float px) { return 1.0 - smoothstep(w - px, w + px, abs(d)); }
void vertex() { p = VERTEX; on = NORMAL; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float hi = max(c.r, max(c.g, c.b));
	float sat = (hi - min(c.r, min(c.g, c.b))) / max(hi, 0.001);
	NORMAL_MAP = texture(nrm, UV).xyz;
	vec3 e = vec3(0.0);
	float rough = 0.4;
	float metal = 0.0;
	float r = length(p.xz);
	float px = max(length(fwidth(p.xz)), 0.0005) * 0.7;
	if (kind == 0) {
		float cry = 1.0 - smoothstep(0.35, 0.6, sat);
		float cand = smoothstep(-0.21, -0.17, p.y) * (1.0 - smoothstep(-0.088, -0.080, p.y)) * smoothstep(0.62, 0.64, r);
		float spark = pow(abs(dot(normalize(NORMAL), normalize(vec3(0.3, 0.5, 0.8)))), 6.0);
		float low = 1.0 - smoothstep(-0.8, 0.0, p.y);
		c = mix(vec3(0.80, 0.52, 0.20), vec3(0.75, 0.78, 0.82), cry);
		e = mix(vec3(0.62, 0.34, 0.10) * (0.12 + 0.5 * spark), vec3(1.0, 0.86, 0.62) * (0.22 + 0.7 * spark + 0.25 * low), cry);
		e = mix(e, vec3(1.3, 0.95, 0.55), cand);
		rough = 0.25;
		metal = 0.35 * (1.0 - cry);
		e *= power.x;
	} else if (kind == 1) {
		// four shelves of glass; the pale parts of the model are the bottles
		float shelf = p.y > 0.302 ? 3.0 : (p.y > 0.111 ? 2.0 : (p.y > -0.016 ? 1.0 : 0.0));
		float base = p.y > 0.302 ? 0.302 : (p.y > 0.111 ? 0.111 : (p.y > -0.016 ? -0.016 : -0.115));
		float bot = smoothstep(0.10, 0.18, hi) * smoothstep(-0.125, -0.112, p.y);
		float bx = p.x / 0.0255;
		float id = floor(bx) + 61.0 * shelf + floor(wp.z / 6.0 + 0.5) * 7.0;
		float q = h1(id);
		vec3 g = q < 0.42 ? vec3(0.85, 0.26, 0.03) : (q < 0.58 ? vec3(0.05, 0.36, 0.10) : (q < 0.68 ? vec3(0.62, 0.02, 0.05) : (q < 0.78 ? vec3(0.04, 0.18, 0.62) : vec3(0.80, 0.62, 0.40))));
		float tall = clamp((p.y - base) / 0.12, 0.0, 1.0);
		float round_ = 1.0 - pow(abs(fract(bx) - 0.5) * 2.0, 2.0);
		round_ = mix(round_, 0.6, smoothstep(0.3, 1.0, fwidth(bx)));
		c = mix(c * vec3(1.9, 1.15, 0.8), g * 0.15, bot);
		e = g * bot * (0.12 + 0.5 * round_) * (0.35 + 0.65 * h1(id + 3.0)) * mix(1.0, 0.35, tall) * 0.8;
		rough = mix(0.4, 0.15, bot);
		e *= power.y;
	} else if (kind == 2) {
		float up = smoothstep(0.3, 0.7, on.y);
		float a = atan(p.z, p.x) / TAU * 36.0;
		float n = mod(floor(a), 36.0);
		vec3 pk = n < 0.5 ? vec3(0.01, 0.36, 0.10) : (mod(n, 2.0) < 0.5 ? vec3(0.62, 0.012, 0.025) : vec3(0.012));
		float low = 1.0 - step(0.12, p.y);
		float band = smoothstep(0.42 - px, 0.42 + px, r) * (1.0 - smoothstep(0.66 - px, 0.66 + px, r)) * low;
		c = vec3(0.20, 0.050, 0.018) * (0.6 + 1.6 * hi);                       // polished mahogany bowl
		c = mix(c, vec3(0.62, 0.40, 0.14), smoothstep(0.16, 0.28, hi));
		c = mix(c, pk, band);
		e = pk * band * 0.35;
		float fr = min(fract(a), 1.0 - fract(a)) / 36.0 * TAU * r;
		float gold = band * ln(fr, 0.006, px);
		gold = max(gold, low * max(max(ln(r - 0.42, 0.010, px), ln(r - 0.51, 0.006, px)), max(ln(r - 0.66, 0.012, px), ln(r - 0.80, 0.008, px))));
		gold = max(gold, (1.0 - smoothstep(0.33 - px, 0.33 + px, r)) * step(0.14, p.y));
		c = mix(c, vec3(0.16, 0.012, 0.018), low * (1.0 - step(0.41, r)));
		c = mix(c, vec3(0.50, 0.36, 0.18), gold);
		e += vec3(0.8, 0.5, 0.18) * gold * 0.05;
		metal = gold * 0.4;
		rough = 0.28;
		e *= power.x;
	} else {
		float top = smoothstep(0.6, 0.85, on.y) * step(0.3, p.y);
		float felt = top * (1.0 - smoothstep(0.71 - px, 0.71 + px, r)) * (1.0 - smoothstep(0.14, 0.24, hi));
		float a = atan(p.z, p.x);
		float line = max(ln(r - 0.63, 0.008, px), ln(r - 0.30, 0.007, px));
		float seat = abs(fract(a / TAU * 5.0) - 0.5) * TAU / 5.0 * 0.48;        // five betting rings
		line = max(line, ln(length(vec2(seat, r - 0.48)) - 0.055, 0.006, px));
		c = mix(c * vec3(2.6, 1.5, 1.1), mix(vec3(0.010, 0.115, 0.048), vec3(0.50, 0.42, 0.22), line), felt);
		e = c * felt * 0.12 * power.x;
		rough = mix(0.35, 0.95, felt);
	}
	ALBEDO = c;
	EMISSION = e;
	METALLIC = metal;
	ROUGHNESS = rough;
}
