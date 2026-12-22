// Water (next-round upgrade 4, 2026-12-19; shore and light, 2026-12-22): moving ripples,
// see-through depth with colour that thickens the deeper it gets, refraction of what is
// under it, a soft shore with a broken foam line that laps in and out, and the sky in it at
// low angles. Flat sheets laid a few centimetres over the ground (rivers, puddles: sheet)
// get their depth from how far the bank is instead. Looks only.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D ripple_a : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D ripple_b : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap;
uniform vec4 shallow : source_color = vec4(0.25, 0.62, 0.6, 1.0);
uniform vec4 deep : source_color = vec4(0.02, 0.16, 0.22, 1.0);
uniform float depth_scale = 2.5;     // metres to reach the deep colour
uniform float clarity = 1.2;         // metres you can see into it
uniform float ripple_scale = 0.12;
uniform float ripple_speed = 0.03;
uniform float ripple_strength = 0.7;
uniform vec2 flow = vec2(0.0);       // metres a second the surface drifts
uniform float refraction = 0.03;
uniform float foam_width = 0.5;
uniform vec4 foam_col : source_color = vec4(0.92, 0.95, 0.95, 1.0);
uniform bool sheet = false;
uniform vec4 sheet_rect = vec4(0.0, 0.0, 1000.0, 1000.0);   // centre x, z and half sizes
uniform float bank_slope = 0.4;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 seen_at(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, max(texture(depth_tex, uv).r, 0.00002), 1.0);
	return (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
}

void fragment() {
	float dist = length(VERTEX);
	vec2 at = wp.xz - flow * TIME;
	vec2 uv1 = at * ripple_scale + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.6);
	vec2 uv2 = at * ripple_scale * 2.7 - vec2(TIME * ripple_speed * 1.3, -TIME * ripple_speed * 0.7);
	vec2 n = (texture(ripple_a, uv1).xy + texture(ripple_b, uv2).xy - 1.0) * ripple_strength;
	n /= 1.0 + dist * 0.03;   // calmer far away: no glitter
	vec3 up = normalize(vec3(n.x, 1.0, n.y));
	bool above = FRONT_FACING;

	// what lies behind the surface, and how much water is in between
	vec3 bed = seen_at(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float thick = distance(bed, wp);
	float down = max(wp.y - bed.y, 0.0);
	float wet = 1.0;      // 0 = dry bank inside the sheet
	float shore = 1.0;    // darkened wet ground at the edge
	float foam_n = texture(foam_noise, wp.xz * 0.09).r;
	if (sheet) {
		vec2 e = sheet_rect.zw - abs(wp.xz - sheet_rect.xy);
		float bank = min(e.x, e.y) - 0.3 - foam_n * 0.9 - 0.02 * sin(TIME * 0.9 + wp.z * 0.8);
		wet = smoothstep(0.0, 0.1, bank);
		shore = mix(1.0, 0.5, smoothstep(-0.3, 0.0, bank));
		down = max(bank, 0.0) * bank_slope;
		thick = down / clamp(dot(NORMAL, VIEW), 0.3, 1.0);
	}
	if (!above) {
		down = 5.0;
	}

	// bend the view of the bed, but never pull in something standing in front of the water
	vec2 ruv = SCREEN_UV + n * refraction * clamp(thick * 2.0, 0.0, 1.0) * wet * 3.0 / max(dist * 0.4, 1.0);
	if (seen_at(ruv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX).y > wp.y + 0.03 && above) {
		ruv = SCREEN_UV;
	}
	vec3 under = textureLod(screen_tex, ruv, 0.0).rgb * shore;
	float k = 1.0 - exp(-thick * 1.6 / depth_scale);
	vec3 body = mix(shallow.rgb, deep.rgb, k);
	float see = exp(-thick / clarity);

	// foam: a line that laps at the edge, a fainter one following it, both eaten into lace
	float lace = texture(foam_noise, at * 0.45 + n * 0.05).r * 0.6 + texture(foam_noise, at * 1.3 - TIME * 0.02).r * 0.4;
	float lap = foam_width * (0.75 + 0.35 * sin(TIME * 0.8 + foam_n * 9.0));
	float edge = 1.0 - smoothstep(0.0, lap * 0.6, down);
	float trail = smoothstep(0.35, 0.0, abs(down / foam_width - 1.1 - 0.4 * sin(TIME * 0.5 + foam_n * 7.0))) * 0.55;
	float foam = max(edge, trail);
	if (sheet) {
		// the made-up banks only get a thin broken line; real foam goes round things standing in it
		foam *= 0.35;
		mat4 to_clip = PROJECTION_MATRIX * VIEW_MATRIX;
		float near_thing = 0.0;
		for (int i = 0; i < 6; i++) {
			float a = float(i) * 1.0472 + foam_n * 3.0;
			vec4 c = to_clip * vec4(wp + vec3(cos(a), 0.12, sin(a)) * vec3(0.24, 1.0, 0.24), 1.0);
			vec3 s = seen_at(c.xy / c.w * 0.5 + 0.5, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
			float d = distance(s.xz, wp.xz);
			near_thing += step(wp.y + 0.03, s.y) * (1.0 - smoothstep(0.12, 0.42, d));
		}
		foam = max(foam, clamp(near_thing * 0.35, 0.0, 0.8));
	}
	foam = smoothstep(0.62, 0.95, lace * 0.75 + foam * 0.62) * step(0.02, foam);
	foam *= wet * (1.0 - smoothstep(30.0, 60.0, dist)) * (above ? 1.0 : 0.0);

	ALBEDO = mix(body * (1.0 - see), foam_col.rgb, foam * 0.85) * wet;
	// what is under the water is lit already
	EMISSION = under * mix(vec3(1.0), mix(vec3(1.0), shallow.rgb * 1.5, 0.6), clamp(thick / clarity, 0.0, 1.0) * wet) * mix(1.0, see, wet) * (1.0 - foam * 0.85);
	NORMAL = normalize((VIEW_MATRIX * vec4(above ? up : -up, 0.0)).xyz);
	ROUGHNESS = mix(1.0, mix(0.06, 0.7, foam), wet);
	METALLIC = 0.0;
	SPECULAR = mix(0.6, 0.2, foam) * wet;
	ALPHA = 1.0;   // the screen copy underneath already shows through
}
