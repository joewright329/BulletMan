shader_type spatial;
// Equipment energy skins: the bubble shield, regenerator dome, drainer field and
// the deployable cover's pane (scripts/equipment.gd).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.4, 0.8, 1.0, 1.0);
uniform float strength = 1.0;
uniform float bands = 18.0;
uniform bool flat_pane = false;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float rim = flat_pane ? 0.3 : pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	// hex-like cells: two crossing sets of bands, drifting slowly
	vec3 q = lp * bands * 0.25 + vec3(0.0, TIME * 0.15, 0.0);
	float cells = abs(sin(q.x * 3.1 + q.y * 1.7)) * abs(sin(q.z * 3.1 - q.y * 1.7 + (flat_pane ? q.x * 2.0 : 0.0)));
	float lines = smoothstep(0.9, 1.0, 1.0 - cells);
	float sweep = smoothstep(0.85, 1.0, 0.5 + 0.5 * sin(lp.y * 5.0 - TIME * 3.0));
	float edge = flat_pane ? smoothstep(0.43, 0.5, max(abs(UV.x - 0.5), abs(UV.y - 0.5))) : 0.0;
	float a = (0.16 + rim * 0.75 + lines * 0.3 + sweep * 0.12 + edge * 0.7) * strength;
	ALBEDO = mix(tint.rgb, vec3(1.0), clamp(rim * 0.35 + edge * 0.4, 0.0, 1.0)) * 1.3;
	ALPHA = clamp(a, 0.0, 0.92);
}
