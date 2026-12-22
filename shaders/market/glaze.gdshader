shader_type spatial;
// Glazed wall tiles for the lower walls and the tank counters of Lantern Market.
// World-mapped; COLOR = glaze, UV.y = height above the floor (m). Joints melt away with
// distance instead of crawling.

uniform float size = 0.2;
uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;

float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}

void fragment() {
	vec2 p = abs(wn.x) > 0.5 ? wp.zy : wp.xy;
	vec2 uv = p / size;
	uv.y -= 0.0;
	vec2 id = floor(uv);
	vec2 f = abs(fract(uv) - 0.5);
	vec2 px = fwidth(uv);
	float far = smoothstep(0.12, 0.45, max(px.x, px.y));
	float jw = 0.035;
	vec2 j2 = smoothstep(vec2(0.5 - jw) - px, vec2(0.5 - jw) + px, f);
	float joint = mix(max(j2.x, j2.y), 0.12, far);
	float r = mix(h1(id), 0.5, far);
	float r2 = mix(h1(id + 7.3), 0.5, far);
	vec3 n = texture(wear_noise, p * 0.31).rgb;
	vec3 n2 = texture(wear_noise, p * 1.3 + 0.4).rgb;
	vec3 col = COLOR.rgb * (0.78 + 0.44 * r) * (0.9 + 0.2 * n2.g);
	// a few tiles gone, down to the dark bed; grime climbing from the floor
	float gone = step(0.985, r2) * (1.0 - far);
	col = mix(col, vec3(0.16, 0.14, 0.12) * (0.7 + 0.6 * n2.r), gone);
	col = mix(col, vec3(0.075, 0.065, 0.055), joint * 0.85);
	float dirt = clamp(exp(-UV.y * 2.6) * 0.85 + 0.45 * smoothstep(0.25, 1.0, n.r), 0.0, 0.85);
	col = mix(col, vec3(0.085, 0.07, 0.05), dirt * 0.75);
	ALBEDO = col;
	ROUGHNESS = clamp(0.2 + 0.5 * dirt + joint * 0.5 + gone * 0.5 + far * 0.15, 0.2, 1.0);
	SPECULAR = 0.55;
	// each tile set a hair out of true, so the wall glints unevenly close up
	vec3 tilt = (vec3(h1(id + 1.7), h1(id + 3.1), h1(id + 5.9)) - 0.5) * 0.07 * (1.0 - far);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + tilt), 0.0)).xyz);
}
