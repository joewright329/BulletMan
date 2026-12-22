shader_type spatial;
// Burnt wood and coals: glowing cracks that breathe where COLOR.r (heat) is high.
uniform sampler2D wood : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	float heat = COLOR.r;
	vec3 n = texture(wear_noise, UV * vec2(1.3, 1.9)).rgb;
	vec3 n2 = texture(wear_noise, UV * vec2(3.1, 2.3) + 0.37).rgb;
	vec3 w = texture(wood, UV * vec2(1.6, 0.9)).rgb * vec3(0.62, 0.44, 0.30);
	float ash = smoothstep(0.62, 0.85, n2.g) * heat * COLOR.g;
	float char_ = smoothstep(0.08, 0.40, heat + (n.r - 0.5) * 0.35);
	vec3 col = mix(w, vec3(0.022, 0.019, 0.018), char_);
	col = mix(col, vec3(0.42, 0.40, 0.38), ash * 0.7);
	ALBEDO = col * COLOR.a;
	ROUGHNESS = 0.95;
	float crack = 1.0 - smoothstep(0.02, 0.16, abs(n.r - 0.5));
	float breathe = 0.65 + 0.35 * sin(TIME * 1.7 + n2.r * 9.0);
	float g = smoothstep(0.45, 1.0, heat) * (crack * 0.8 + smoothstep(0.45, 0.8, n2.r) * 0.6 * heat) * breathe;
	EMISSION = mix(vec3(1.0, 0.10, 0.01), vec3(1.0, 0.42, 0.08), g) * g * 5.0 * (1.0 - ash * 0.7);
}
