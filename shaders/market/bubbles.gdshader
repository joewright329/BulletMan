shader_type spatial;
// Bubbles climbing in the fish tanks. VERTEX = foot of the column, NORMAL = way out of the
// bubble, UV = (radius, column height), UV2 = (its own number, speed).
render_mode unshaded, shadows_disabled;

varying float show;

void vertex() {
	float t = fract(UV2.x + TIME * UV2.y);
	VERTEX += vec3(sin(t * 14.0 + UV2.x * 40.0) * 0.025, t * UV.y, cos(t * 11.0 + UV2.x * 60.0) * 0.025);
	float d = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	show = 1.0 - smoothstep(12.0, 20.0, d);
	VERTEX += NORMAL * UV.x * (0.6 + 0.6 * t) * show;
}

void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(vec3(0.85, 1.0, 1.0), vec3(0.10, 0.42, 0.46), smoothstep(0.2, 0.8, f)) + pow(f, 8.0) * 0.3;
}
