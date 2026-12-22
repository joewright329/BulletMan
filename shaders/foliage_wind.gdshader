// Plants: grass, scrub, jungle leaves and tree crowns (living maps, 2026-12-19; leaf light
// and variety, 2026-12-22). Keeps the plant's own look (texture, tint or vertex colours),
// bends it from the root in gusts that roll across the map, lights both sides of every
// leaf the same way, lets some sun through, and darkens the foot so it sits on the ground.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform bool use_normal = false;
uniform bool use_vcol = false;
uniform bool vcol_srgb = true;
uniform bool baked = false;        // many tufts in one mesh: UV.y = height up the plant, UV.x = blade width left, UV2 = width direction, COLOR.a = how much it sways
uniform bool leaves_only = false;  // trees: only the green parts of the texture are leaf (not bark)
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform float specular = 0.25;
uniform float alpha_cut = 0.0;
uniform float sway = 0.1;          // metres the tip moves
uniform float speed = 1.4;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float y_min = 0.0;         // foot and height of the plant's mesh (not baked)
uniform float y_size = 1.0;
uniform float up_mix = 0.5;        // 1 = lit like the ground it stands on
uniform float through = 0.4;       // sun coming through the leaf
uniform float foot_dark = 0.35;    // brightness at the root
uniform float variety = 0.2;       // leaf-to-leaf colour difference

varying vec3 leaf_tint;
varying float foot;
varying vec3 vcol;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = distance(at, CAMERA_POSITION_WORLD);
	float h = clamp((VERTEX.y - y_min) / max(y_size, 0.01), 0.0, 1.0);
	if (baked) {
		root = at;
		h = UV.y;
		// far blades never get thinner than about a pixel: thin ones crawl as you move
		float w = length(UV2);
		if (w > 0.0) {
			VERTEX.xz += UV2 / w * max(dist * 0.0009 - w, 0.0) * UV.x;
		}
	}
	float t = TIME * speed;
	float gust = 0.55 + 0.45 * sin(dot(root.xz, wind_dir) * 0.09 - t * 0.6);
	float s = sin(t * 1.7 + root.x * 0.7 + root.z * 0.5) * 0.6 + sin(t * 3.1 + root.z * 1.3) * 0.25;
	vec2 bend = wind_dir * (s + gust * 0.8) * sway * h * h * (baked ? COLOR.a : 1.0);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(bend.x, 0.0, bend.y);

	vec3 up = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	float under = clamp(0.5 - 0.5 * normalize(mat3(MODEL_MATRIX) * NORMAL).y, 0.0, 1.0);
	NORMAL = normalize(mix(NORMAL, up, baked ? 0.0 : up_mix));
	float near = 1.0 - smoothstep(18.0, 50.0, dist);
	foot = baked ? mix(mix(foot_dark, 1.0, 0.65), mix(foot_dark, 1.0, smoothstep(0.0, 0.6, h)), near)
			: mix(foot_dark, 1.0, smoothstep(0.0, 0.55, h));
	if (leaves_only) {
		foot = mix(1.35, foot_dark, smoothstep(0.0, 0.75, under));   // the shaded underside of each clump of leaves
	}
	// clumps of leaves lean yellow, blue-green, light or dark
	float a = sin(at.x * 1.9 + at.y * 1.3) * sin(at.z * 2.1 - at.y * 0.9 + 1.0);
	float b = sin(root.x * 5.3 + root.z * 3.7) * 0.6 + sin(at.x * 0.6 + at.z * 0.45) * 0.4;
	leaf_tint = baked ? vec3(1.0) : vec3(1.0 + variety * (0.5 * a + 0.9 * b), 1.0 + variety * (0.6 * a + 0.35 * b), 1.0 + variety * (0.3 * a - 0.7 * b));
	vcol = COLOR.rgb;
}

void fragment() {
	vec4 c = tint;
	if (use_tex) {
		c *= texture(albedo_tex, UV);
	}
	if (use_vcol) {
		c.rgb *= vcol_srgb ? pow(vcol, vec3(2.2)) : vcol;
	}
	if (alpha_cut > 0.0 && c.a < alpha_cut) {
		discard;
	}
	float leaf = leaves_only ? smoothstep(0.0, 0.25, (c.g - max(c.r, c.b)) / max(c.g, 0.01)) : 1.0;
	// Godot turns the normal over on back faces, which lit half of every tuft from below
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ALBEDO = c.rgb * mix(vec3(1.0), leaf_tint, leaf) * mix(1.0, foot, max(leaf, leaves_only ? 0.0 : 1.0));
	BACKLIGHT = ALBEDO * vec3(1.1, 1.15, 0.6) * through * leaf;
	ROUGHNESS = mix(0.9, roughness, leaf);
	SPECULAR = specular;
}
