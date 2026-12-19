// Grass, scrub and weeds swaying in the wind (living maps, 2026-12-19).
// Keeps the plant's own look (texture, tint or vertex colours) and bends it from the
// root: the higher a point on the plant, the further it moves. Gusts roll across the map.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform bool use_vcol = false;
uniform bool vcol_srgb = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform float alpha_cut = 0.0;
uniform float strength = 0.08;     // metres of sway at 1 m up
uniform float speed = 1.4;
uniform vec2 wind_dir = vec2(0.8, 0.6);

varying vec4 vcol;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	float t = TIME * speed;
	float gust = 0.55 + 0.45 * sin(dot(root.xz, wind_dir) * 0.09 - t * 0.6);
	float sway = sin(t * 1.7 + root.x * 0.7 + root.z * 0.5) * 0.6 + sin(t * 3.1 + root.z * 1.3) * 0.25;
	vec2 bend = wind_dir * (sway + gust * 0.8) * strength * h * h;
	// bend in world space, applied in the plant's own space
	vec3 w = (inverse(mat3(MODEL_MATRIX)) * vec3(bend.x, 0.0, bend.y));
	VERTEX += w;
	vcol = COLOR;
}

void fragment() {
	vec4 c = tint;
	if (use_tex) {
		c *= texture(albedo_tex, UV);
	}
	if (use_vcol) {
		c.rgb *= vcol_srgb ? pow(vcol.rgb, vec3(2.2)) : vcol.rgb;
	}
	if (alpha_cut > 0.0 && c.a < alpha_cut) {
		discard;
	}
	ALBEDO = c.rgb;
	ROUGHNESS = roughness;
}
