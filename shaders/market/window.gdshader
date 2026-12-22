shader_type spatial;
// Lit windows over the market: a warm room behind dusty glass. UV = -1..1 across and up,
// COLOR = the room's light, COLOR.a = how bright, UV2.x = a number of its own.
render_mode unshaded, shadows_disabled;

varying flat float num;   // flat: a hash of it must be the same all over the pane

void vertex() { num = UV2.x; }

float h1(float p) { return fract(sin(p * 91.7) * 43758.5); }

void fragment() {
	float s = num;
	vec2 p = UV;
	// a lamp hanging somewhere in the room, floor falling into shadow
	vec2 l = vec2((h1(s) - 0.5) * 1.0, 0.45);
	float g = exp(-dot(p - l, p - l) * 1.1);
	vec3 col = COLOR.rgb * (0.16 + 1.1 * g);
	// curtains drawn part of the way, in folds
	float open = 0.35 + 0.6 * h1(s + 2.0);
	float w = fwidth(p.x) + 0.02;
	float cur = smoothstep(open - w, open + w, abs(p.x));
	vec3 cloth = mix(vec3(0.75, 0.22, 0.10), vec3(0.75, 0.62, 0.35), step(0.5, h1(s + 5.0)));
	float fold = 0.75 + 0.25 * sin(p.x * 26.0) * (1.0 - smoothstep(0.05, 0.2, w));
	col = mix(col, cloth * COLOR.rgb * (0.35 + 0.8 * g) * fold, cur * step(0.25, h1(s + 9.0)));
	// something standing on the sill, dark against the light
	float hgt = -0.95 + 0.55 * h1(floor(p.x * 3.0 + s) + s) * step(0.4, h1(floor(p.x * 3.0 + s) * 1.7 + s));
	col *= mix(0.25, 1.0, smoothstep(-0.03, 0.03, p.y - hgt));
	col *= 0.7 + 0.3 * smoothstep(1.0, 0.7, max(abs(p.x), abs(p.y)));
	ALBEDO = col * COLOR.a * 2.0;
}
