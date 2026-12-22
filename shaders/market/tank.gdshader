shader_type spatial;
// A glass tank of water, drawn on its box: how far each line of sight runs through the
// water tints it (you can still see through), with a bright surface line, light falling from
// the lamp on top and ripples of light on the gravel. No screen reading.
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 half_size = vec3(1.9, 0.4, 0.6);
uniform float level = 0.8;        // water height, share of the tank
uniform vec3 lit : source_color = vec3(0.20, 0.72, 0.74);
uniform vec3 deep : source_color = vec3(0.01, 0.16, 0.22);

varying vec3 p;
varying vec3 eye;
varying vec3 n;

void vertex() {
	p = VERTEX;
	n = NORMAL;
	eye = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	vec3 rd = normalize(p - eye);
	vec3 inv = 1.0 / (rd + vec3(1e-5));
	vec3 tf = max((-half_size - p) * inv, (half_size - p) * inv);
	float t1 = max(min(tf.x, min(tf.y, tf.z)), 0.0);     // out the far side
	float top = (level * 2.0 - 1.0) * half_size.y;
	top += 0.006 * sin(p.x * 7.0 + p.z * 9.0 + TIME * 2.1);
	float ts = (top - p.y) * inv.y;                       // where the sight line meets the surface
	float t0 = 0.0;
	bool above = p.y > top;
	if (above) { t0 = rd.y < 0.0 ? min(ts, t1) : t1; }
	else if (rd.y > 0.0) { t1 = min(t1, ts); }
	float len = max(t1 - t0, 0.0);
	vec3 mid = p + rd * (t0 + len * 0.5);
	vec3 end = p + rd * t1;
	float h = clamp((mid.y + half_size.y) / (top + half_size.y), 0.0, 1.0);
	float along = half_size.x > half_size.z ? mid.x : mid.z;
	float rays = 0.5 + 0.5 * sin(along * 5.0 + mid.y * 1.6 + sin(TIME * 0.5 + along * 2.0) * 1.2);
	vec3 col = mix(deep, lit, h * h * 0.75 + 0.12) * (0.8 + 0.5 * rays * h);
	float a = 1.0 - exp(-len * 1.15);
	a = min(a, 0.5);
	// ripples of light on the bottom
	if (end.y < -half_size.y + 0.03 && len > 0.0) {
		vec2 q = end.xz * 5.0;
		float c = abs(sin(q.x + sin(q.y * 1.3 + TIME)) + sin(q.y * 1.1 - TIME * 0.7 + sin(q.x * 0.8)));
		col += vec3(0.25, 0.42, 0.34) * smoothstep(0.35, 0.0, c) * 0.5;
	}
	// looking down onto the surface: a pale sheen
	if (above && rd.y < 0.0 && ts < tf.x && ts < tf.z) {
		vec3 s = p + rd * ts;
		float w = 0.5 + 0.5 * sin(s.x * 9.0 + TIME * 1.3 + sin(s.z * 8.0 - TIME));
		col = mix(col, vec3(0.55, 0.80, 0.78), 0.18 + 0.3 * w * w);
		a = max(a, 0.4);
	}
	// the line where the water meets the glass, never thinner than a pixel
	float lw = max(0.012, fwidth(p.y));
	if (abs(n.y) < 0.5) {
		float line = 1.0 - smoothstep(lw * 0.5, lw * 1.5, abs(p.y - top));
		col = mix(col, vec3(0.75, 1.0, 0.95), line * 0.8);
		a = max(a, line * 0.7);
		// glass: a faint green edge down the corners and a diagonal glint
		vec3 e3 = half_size - abs(p);
		float e = abs(n.x) > 0.5 ? e3.z : e3.x;
		float edge = 1.0 - smoothstep(0.0, 0.05, e);
		col = mix(col, vec3(0.35, 0.65, 0.55), edge * 0.6);
		a = max(a, edge * 0.5);
		float side = abs(n.x) > 0.5 ? p.z : p.x;
		float g = smoothstep(0.10, 0.0, abs(fract((side + p.y * 0.6) * 0.42) - 0.5) - 0.05);
		col += vec3(0.10, 0.13, 0.13) * g;
		a = min(a + g * 0.05, 0.75);
	}
	ALBEDO = col;
	ALPHA = a;
}
