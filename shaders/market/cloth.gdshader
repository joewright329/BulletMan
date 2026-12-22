shader_type spatial;
// Lantern Market's stall canopies, awnings and hanging banners: striped cloth lit through by
// the bulbs behind it. COLOR = main colour (a = how much light comes through), UV = metres
// across the stripes / down the slope, UV2.x = distance (m) to the bulb, UV2.y = kind:
// 0 stripes, 1 plain with a fish mark (UV then runs -1..1 across, 0..1 down).
render_mode cull_disabled;

uniform vec3 pale : source_color = vec3(0.80, 0.70, 0.54);
uniform vec3 bulb : source_color = vec3(1.0, 0.60, 0.26);
uniform float stripe = 0.3;
uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;

varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float mark(vec2 p) {   // a plain fish: two arcs and a tail
	float body = max(length(p - vec2(0.0, 0.42)), length(p + vec2(0.0, 0.42))) - 0.72;
	vec2 t = p - vec2(0.55, 0.0);
	float tail = max(abs(t.y) - t.x * 0.9 - 0.02, t.x - 0.32);
	return min(body, tail);
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (UV2.y < 0.5) {
		float w = fwidth(UV.x) / stripe + 0.02;
		float s = abs(fract(UV.x / stripe * 0.5) * 2.0 - 1.0) - 0.5;   // soft-edged stripes that melt to an even mix far off
		float k = smoothstep(-w, w, s);
		col = mix(col, pale, mix(k, 0.5, smoothstep(0.35, 0.9, w)));
	} else {
		float w = fwidth(UV.x) * 1.2 + 0.01;
		vec2 q = vec2(UV.x, (UV.y - 0.42) * 3.4);
		float ring = abs(length(q) - 0.78) - 0.05;
		float d = min(mark(q * 1.75) / 1.75, ring);
		col = mix(pale, col, smoothstep(-w, w, d));
		col = mix(col, col * 0.55, smoothstep(0.93, 0.95, abs(UV.x)));
	}
	vec3 n = textureLod(wear_noise, wp.xz * 0.23 + wp.y * 0.31, 4.0).rgb;
	col *= 0.78 + 0.32 * n.r;
	col = mix(col, vec3(0.13, 0.10, 0.07), 0.4 * smoothstep(0.3, 1.0, n.g));
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	float through = COLOR.a * exp(-UV2.x * UV2.x * 0.9);
	EMISSION = col * bulb * through * (FRONT_FACING ? 1.5 : 2.6);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
