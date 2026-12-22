shader_type spatial;
// Equipment energy skins: the bubble shield, regenerator dome, drainer field and
// the deployable cover's pane (scripts/equipment.gd). Glowing hexagon cells with waves
// of light running over them, a bright rim, and a hot line where it meets the ground.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.4, 0.8, 1.0, 1.0);
uniform float strength = 1.0;
uniform float bands = 18.0;        // cells across: about bands / 5 to the metre
uniform bool flat_pane = false;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

// Hexagon grid: x = 0 in the middle of a cell to 1 at its edge, y = a random number per cell.
vec2 hex(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 0.8660254)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	bool first = dot(h.xy, h.xy) < dot(h.zw, h.zw);
	vec2 q = abs(first ? h.xy : h.zw);
	vec2 id = first ? c.xy : c.zw + 0.5;
	float d = max(dot(q, s * 0.5), q.x) * 2.0;
	return vec2(d, fract(sin(dot(id, vec2(27.17, 91.31))) * 4375.5));
}

void fragment() {
	float rim = flat_pane ? 0.25 : pow(1.0 - abs(dot(NORMAL, VIEW)), 2.6);
	vec3 w = pow(abs(normalize(ln)), vec3(9.0));
	w /= w.x + w.y + w.z;
	float k = bands * 0.2;
	vec2 cell = hex(lp.zy * k) * w.x + hex(lp.xz * k) * w.y + hex(lp.xy * k) * w.z;
	// The lines melt away with distance instead of crawling.
	float px = fwidth(lp.x) + fwidth(lp.y) + fwidth(lp.z);
	float keep = 1.0 - smoothstep(0.05, 0.16, px * k);
	float lines = smoothstep(0.86, 0.98, cell.x) * keep;
	float inner = smoothstep(0.35, 1.0, cell.x) * keep;
	float wave = 0.5 + 0.5 * sin(lp.y * 2.6 - TIME * 2.2 + sin(lp.x * 1.7 + TIME * 0.7) * 1.2);
	wave *= wave;
	float blink = smoothstep(0.75, 1.0, sin(TIME * (0.8 + cell.y) + cell.y * 40.0)) * keep;
	float edge = flat_pane ? smoothstep(0.44, 0.5, max(abs(UV.x - 0.5), abs(UV.y - 0.5))) : 0.0;
	// Where it cuts into the ground, walls and people it burns brighter.
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - v.z / v.w;
	float touch = gap > 0.0 ? exp(-gap * 11.0) : 0.0;
	float a = 0.07 + rim * 0.75 + lines * (0.16 + 0.4 * wave) + inner * 0.08 + blink * 0.12 + touch * 0.75 + edge * 0.7;
	a *= strength;
	float hot = clamp(rim * 0.3 + lines * wave * 0.45 + touch * 0.6 + edge * 0.4, 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), hot) * (1.25 + hot * 0.9);
	ALPHA = clamp(a, 0.0, 0.92);
}
