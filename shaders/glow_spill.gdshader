shader_type spatial;
// Light spilled on the wall or floor round a lit part: a soft additive card lying on it.
// UV = metres from the middle of the lit part, UV2 = its half size, CUSTOM0 = reach, strength, tint index.
render_mode blend_add, depth_draw_never, cull_back, unshaded, shadows_disabled, fog_disabled;

uniform sampler2D tints : filter_nearest, repeat_disable, hint_default_black;

varying flat vec3 tint;
varying flat vec3 info;

void vertex() {
	info = CUSTOM0.xyz;
	tint = texelFetch(tints, ivec2(int(info.z + 0.5), 0), 0).rgb;
	tint /= max(1.0, max(tint.r, max(tint.g, tint.b)) / 2.4);
	if (tint.r > tint.b * 1.8) tint.g += tint.r * 0.07;   // red light warms towards orange on what it hits
}

void fragment() {
	float d = length(max(abs(UV) - UV2, 0.0));
	float k = clamp(1.0 - d / info.x, 0.0, 1.0);
	float g = k * k * (0.35 + 0.65 * exp(-d * 9.0 / info.x));
	float dist = length(VERTEX);
	ALBEDO = tint * g * info.y * (1.0 - smoothstep(22.0, 48.0, dist)) * smoothstep(0.15, 0.6, dist);
}
