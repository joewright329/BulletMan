// Water (next-round upgrade 4, 2026-12-19): moving ripples, see-through depth with colour
// that thickens the deeper it gets, refraction of what is under it, foam where it meets
// sand, walls and posts, and a fresnel sheen. Looks only.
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
uniform float refraction = 0.03;
uniform float foam_width = 0.5;
uniform vec4 foam_col : source_color = vec4(0.92, 0.95, 0.95, 1.0);

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = wp.xz * ripple_scale + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.6);
	vec2 uv2 = wp.xz * ripple_scale * 1.7 - vec2(TIME * ripple_speed * 0.8, -TIME * ripple_speed * 0.4);
	vec3 n = normalize(mix(texture(ripple_a, uv1).rgb, texture(ripple_b, uv2).rgb, 0.5) * 2.0 - 1.0);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n * 0.5 + 0.5, ripple_strength);

	// how much water lies between the surface and whatever is behind it
	float d_raw = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d_raw, 1.0);
	behind.xyz /= behind.w;
	float thick = max(VERTEX.z - behind.z, 0.0);   // view space: both negative

	vec2 ruv = SCREEN_UV + n.xy * refraction * clamp(thick, 0.0, 1.0);
	vec3 under = textureLod(screen_tex, ruv, 0.0).rgb;
	float k = clamp(thick / depth_scale, 0.0, 1.0);
	vec3 body = mix(shallow.rgb, deep.rgb, k);
	float see = exp(-thick / clarity);
	vec3 col = mix(body, under * mix(vec3(1.0), shallow.rgb * 1.4, 0.5), see);

	float foam = 1.0 - smoothstep(0.0, foam_width, thick);
	foam *= smoothstep(0.35, 0.65, texture(foam_noise, wp.xz * 0.35 + TIME * 0.02).r + foam * 0.3);
	col = mix(col, foam_col.rgb, clamp(foam, 0.0, 1.0) * 0.85);

	ALBEDO = col;
	ROUGHNESS = mix(0.04, 0.5, foam);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ALPHA = 1.0;   // the screen copy underneath already shows through
}
