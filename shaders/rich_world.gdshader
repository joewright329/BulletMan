shader_type spatial;
// BulletMan's house look (Joe, 2026-12-18): bright and colourful, with richer
// textures. Same world-space mapping as retro_world (no UV work on level
// geometry), but smooth filtering and a bump (normal) map for surface detail.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metres_per_tile = 2.0;
uniform float bump = 0.9;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float grime : hint_range(0.0, 1.0) = 0.5;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(world_nrm);
	vec2 uv;
	vec3 ta;
	vec3 tb;
	if (n.y >= n.x && n.y >= n.z) {
		uv = world_pos.xz; ta = vec3(1.0, 0.0, 0.0); tb = vec3(0.0, 0.0, 1.0);
	} else if (n.x >= n.z) {
		uv = vec2(world_pos.z, -world_pos.y); ta = vec3(0.0, 0.0, 1.0); tb = vec3(0.0, -1.0, 0.0);
	} else {
		uv = vec2(world_pos.x, -world_pos.y); ta = vec3(1.0, 0.0, 0.0); tb = vec3(0.0, -1.0, 0.0);
	}
	uv /= metres_per_tile;
	vec3 col = texture(albedo_tex, uv).rgb * tint.rgb * COLOR.rgb;
	float wall = 1.0 - smoothstep(0.6, 0.9, n.y);
	float low = 1.0 - smoothstep(0.0, 1.6, world_pos.y);
	col *= 1.0 - grime * wall * low * 0.5;
	float stain = sin(world_pos.x * 0.37 + sin(world_pos.z * 0.23) * 2.0) * sin(world_pos.z * 0.31 + world_pos.y * 0.5);
	col *= 1.0 - grime * 0.15 * smoothstep(0.3, 1.0, stain);
	vec3 nm = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	vec3 wn = normalize(world_nrm + (ta * nm.x - tb * nm.y) * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	RIM = rim_strength;
	RIM_TINT = 0.5;
}
