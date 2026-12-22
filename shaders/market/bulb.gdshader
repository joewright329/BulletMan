shader_type spatial;
// Bulbs on strings: VERTEX is the bulb's middle, NORMAL the way out of it, UV = (radius,
// energy). Never drawn smaller than about a pixel (it dims instead), so far strings of
// bulbs glow steadily and don't twinkle.
render_mode unshaded, shadows_disabled;

varying float power;

void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float r = max(UV.x, -c.z * 0.0026);
	power = UV.y * pow(UV.x / r, 1.5);
	VERTEX += NORMAL * r;
}

void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = COLOR.rgb * power * (0.45 + 0.75 * f * f);
}
