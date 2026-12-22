// Coated lens at the back of a scope (scripts/art/fp_view.gd): dark glass with a colour
// coating at the rim, a curved bright reflection that drifts as you turn, and a faint inner ring.
shader_type spatial;
render_mode cull_back;

uniform float room_light = 0.5;
uniform vec3 coat = vec3(0.08, 0.30, 0.38);

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) {
		discard;
	}
	// bulge the glass
	vec3 n = normalize(NORMAL + (TANGENT * q.x - BINORMAL * q.y) * 0.35);
	NORMAL = n;
	vec3 w = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	float window = smoothstep(0.15, 0.4, w.y) * (1.0 - smoothstep(0.62, 0.8, w.y));
	window *= 0.55 + 0.45 * smoothstep(-0.2, 0.3, sin(atan(w.x, w.z) * 3.0 + 0.6));
	float ring = smoothstep(0.62, 0.7, r) * (1.0 - smoothstep(0.7, 0.8, r));
	float edge = smoothstep(0.55, 1.0, r);
	ALBEDO = vec3(0.004, 0.007, 0.009);
	METALLIC = 0.0;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	vec3 glow = coat * (0.03 + 0.14 * edge * edge) + mix(coat, vec3(0.8, 0.95, 1.0), 0.45) * window * 0.34 + coat * ring * 0.05;
	EMISSION = glow * room_light * (1.0 - smoothstep(0.93, 1.0, r) * 0.9);
}
