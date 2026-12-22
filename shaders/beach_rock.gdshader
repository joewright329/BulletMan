shader_type spatial;
// Sunny Lagoon's boulders: stone mapped from three sides in the world, bleached on top, dark
// and weedy where the tide reaches. Vertex colour green is the shading in the hollows.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float metres = 2.2;
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 wp;
varying vec3 wn0;
varying float shade;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn0 = normalize(transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL);
	shade = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.99, 78.23))) * 437.5);
}

void fragment() {
	vec3 n = normalize(wn0);
	vec3 b = pow(abs(n), vec3(6.0));
	b /= b.x + b.y + b.z;
	vec3 p = wp / metres + shade * 3.0;
	vec3 c = texture(albedo_tex, p.zy).rgb * b.x + texture(albedo_tex, p.xz).rgb * b.y + texture(albedo_tex, p.xy).rgb * b.z;
	vec2 nx = texture(normal_tex, p.zy).xy * 2.0 - 1.0;
	vec2 ny = texture(normal_tex, p.xz).xy * 2.0 - 1.0;
	vec2 nz = texture(normal_tex, p.xy).xy * 2.0 - 1.0;
	vec3 nn = normalize(n + vec3(ny.x * b.y + nz.x * b.z, nx.y * b.x + nz.y * b.z, nx.x * b.x + ny.y * b.y) * 0.9);
	c *= tint * mix(0.86, 1.14, shade) * COLOR.g;
	float up = smoothstep(0.35, 0.9, nn.y);
	c *= mix(0.82, 1.22, up);
	float m = vnoise(wp.xz * 0.9 + wp.y * 0.7);
	// strata and darker weathered faces, so big stones aren't one even tone
	float band = vnoise(vec2(wp.y * 3.2 + m * 1.4, shade * 40.0 + wp.x * 0.25));
	c *= 0.74 + 0.5 * mix(band, vnoise(wp.xz * 2.3 + wp.y * 1.9), 0.45);
	// tide mark
	float shore = 1.0 - smoothstep(6.5, 8.0, wp.z);
	float wetk = (1.0 - smoothstep(-0.1, 0.45, wp.y + (m - 0.5) * 0.5)) * shore;
	c = mix(c, c * mix(vec3(0.74, 0.73, 0.7), vec3(0.45, 0.45, 0.42), 1.0 - smoothstep(-2.4, -0.4, wp.y)), wetk);
	c = mix(c, vec3(0.075, 0.09, 0.035), wetk * smoothstep(0.55, 0.85, m) * 0.45);
	// blown sand in the lee and on flat tops
	float s = smoothstep(0.72, 0.95, nn.y) * smoothstep(0.45, 0.7, m) * (1.0 - wetk) * 0.65;
	c = mix(c, texture(sand_tex, wp.xz * 0.3).rgb * vec3(0.95, 0.88, 0.78), s);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.88, 0.45, wetk);
	SPECULAR = 0.35;
}
