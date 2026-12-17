shader_type spatial;
// BulletMan's shared world look: small crisp pixel textures mapped in world
// space (no UV work needed on blocky level geometry), modern lighting.
// "Cleaner retro": nearest-neighbour texels, but no wobble or jitter.

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metres_per_tile = 2.0;  // one texture repeat covers this many metres
uniform float roughness_value : hint_range(0.0, 1.0) = 0.95;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;  // soft edge light, helps silhouettes in fog

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Pick the plane the face points along, so each face gets an unstretched texture.
	vec3 n = abs(world_nrm);
	vec2 uv;
	if (n.y >= n.x && n.y >= n.z) {
		uv = world_pos.xz;
	} else if (n.x >= n.z) {
		uv = vec2(world_pos.z, -world_pos.y);
	} else {
		uv = vec2(world_pos.x, -world_pos.y);
	}
	vec4 tex = texture(albedo_tex, uv / metres_per_tile);
	ALBEDO = tex.rgb * tint.rgb * COLOR.rgb;
	ROUGHNESS = roughness_value;
	RIM = rim_strength;
	RIM_TINT = 0.5;
}
