shader_type spatial;
// Server cabinets (graphics swarm wave 2): one mesh, hundreds of copies. Each copy picks one
// of eight painted fronts; its little lights blink on their own. UV2.x says what a face is:
// 0 painted metal (COLOR), 1 the front picture, 2 a status light. The blinking evens out with
// distance, so far aisles glow softly instead of sparkling.

uniform sampler2D front_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D front_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D led_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float led_energy = 2.6;
uniform float alarm : hint_range(0.0, 1.0) = 0.0;

varying flat vec4 pick;
varying vec3 tx;
varying vec3 ty;
varying vec3 lp;

float hash(float p) { return fract(sin(p * 127.1) * 43758.5453); }

void vertex() {
	pick = INSTANCE_CUSTOM;
	tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	lp = VERTEX + vec3(pick.y * 7.0, 0.0, 0.0);
}

void fragment() {
	float dist = length(VERTEX);
	float far = smoothstep(7.0, 16.0, dist);
	float variant = floor(pick.x * 8.0 + 0.5);
	vec3 col;
	vec3 glow = vec3(0.0);
	float rough = 0.42;
	float metal = 0.35;
	vec3 n = NORMAL;
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		vec2 uv = vec2((variant + mix(0.004, 0.996, UV.x)) / 8.0, UV.y);
		col = texture(front_tex, uv).rgb;
		vec3 nm = texture(front_n, uv).xyz * 2.0 - 1.0;
		nm.xy *= mix(1.0, 0.35, far);
		n = normalize(NORMAL * max(nm.z, 0.3) + (tx * nm.x + ty * nm.y) * 1.2);
		float lum = dot(col, vec3(0.3, 0.5, 0.2));
		metal = 0.45 * smoothstep(0.03, 0.2, lum);
		rough = mix(0.72, 0.36, smoothstep(0.0, 0.25, lum));
		col *= 2.1;
		vec4 l = texture(led_tex, uv);
		float seed = floor(l.a * 60.0) + pick.y * 91.0;
		float t = floor(TIME * mix(1.5, 7.0, hash(seed + 2.0)) + hash(seed) * 20.0);
		float busy = step(0.42, hash(seed + t * 1.7));
		float on = l.a > 0.72 ? 1.0 : mix(mix(0.12, 1.0, busy), 0.62, far);
		glow = l.rgb * on;
	} else if (UV2.x > 1.5) {
		col = vec3(0.02);
		vec3 c = pick.z < 0.72 ? vec3(0.12, 0.72, 1.0) : (pick.z < 0.9 ? vec3(0.2, 1.0, 0.42) : vec3(1.0, 0.52, 0.1));
		glow = c * COLOR.r * (pick.z > 0.9 ? 0.6 + 0.4 * sin(TIME * 3.0 + pick.y * 30.0) : 1.0);
	} else {
		// paint: borrow the blank middle of the solid door for scuffs and tone
		vec2 q = abs(fract(vec2(lp.x + lp.z, lp.y) * vec2(0.55, 0.35)) * 2.0 - 1.0);
		vec3 p = texture(front_tex, vec2((1.12 + 0.76 * q.x) / 8.0, 0.47 + 0.23 * q.y)).rgb;
		col = COLOR.rgb * (dot(p, vec3(0.333)) / 0.075) * mix(0.82, 1.15, pick.w);
		col *= 0.62 + 0.38 * smoothstep(0.0, 0.5, lp.y);
	}
	glow = mix(glow, vec3(1.0, 0.10, 0.05) * dot(glow, vec3(0.5)), step(0.01, alarm)) * mix(1.0, 0.3 + 1.2 * alarm, step(0.01, alarm));
	ALBEDO = col;
	NORMAL = n;
	METALLIC = metal;
	ROUGHNESS = rough + 0.2 * far * step(0.5, UV2.x);
	SPECULAR = 0.5;
	EMISSION = glow * led_energy;
}
