shader_type spatial;
// Sunken Base: tunnel and dome glass. Clear face-on so the sea shows, silvery at a glancing
// angle, with wiped streaks and algae creeping up from the bottom frame.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D dirt_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float fres = pow(1.0 - clamp(abs(dot(v, normalize(wn))), 0.0, 1.0), 3.0);
	float wall = 1.0 - step(0.5, abs(wn.y));
	float along = abs(wn.x) > 0.5 ? wp.z : wp.x;
	float foot = wp.y > 9.0 ? wp.y - 9.5 : wp.y;
	float d = texture(dirt_tex, vec2(along, wp.y) * 0.23).r;
	float d2 = texture(dirt_tex, vec2(along, wp.y) * 0.71 + 0.3).r;
	float algae = wall * smoothstep(0.75, 0.0, foot + d * 0.9 - 0.25) * (0.35 + 0.65 * d2);
	// soft diagonal light on the pane, sliding a little as you walk past
	float g = along * 0.75 + wp.y * 0.55 + dot(v.xz, vec2(1.0)) * 0.8;
	float glint = wall * smoothstep(0.8, 1.0, sin(g * 1.7) * 0.6 + sin(g * 0.63 + 1.0) * 0.5) * (0.4 + 0.6 * d);
	vec3 col = mix(vec3(0.05, 0.2, 0.26), vec3(0.2, 0.34, 0.38), wall);
	float a = 0.03 + fres * mix(0.16, 0.24, wall) + glint * 0.07;
	col = mix(col, vec3(0.07, 0.11, 0.05), clamp(algae * 1.4, 0.0, 1.0));
	a = max(a, algae * 0.62);
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 0.75);
}
