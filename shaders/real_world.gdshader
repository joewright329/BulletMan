shader_type spatial;
// BulletMan "real" surfaces (map upgrade, 2026-12-18): photographic tiling
// textures made in Meshy, mapped in world space like rich_world (no UV work on
// level geometry). Two scales are mixed and a slow macro tint is added so the
// tiling doesn't show; walls pick up dark grime near the ground and sand
// settles on their tops, which is what makes them read as gritty.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cover_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metres_per_tile = 2.0;
uniform float bump = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;
uniform float grime : hint_range(0.0, 1.0) = 0.6;
uniform float macro : hint_range(0.0, 1.0) = 0.35;
uniform float cover : hint_range(0.0, 1.0) = 0.0;   // sand settling on top faces
uniform float cover_tile = 3.0;
uniform float two_scale : hint_range(0.0, 1.0) = 0.0; // for big flat ground
uniform sampler2D patch_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patch_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float patch_amount : hint_range(0.0, 1.0) = 0.0;   // second ground blended in patches
uniform float patch_tile = 4.0;
uniform sampler2D under_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D under_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_under = false;   // a different texture on downward faces (ceilings)
uniform float under_tile = 2.4;
// Round 4 (Joe: "sharper close-up detail"): the surface's own texture again at a much finer,
// rotated scale, as fine grain in brightness and bumps. Fades in only within a few metres.
uniform float detail : hint_range(0.0, 1.0) = 0.4;
uniform float detail_scale = 5.3;
uniform float detail_near = 7.0;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.6 + vnoise(p * 2.13) * 0.3 + vnoise(p * 4.7) * 0.1; }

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
	vec2 wuv = uv;
	uv /= metres_per_tile;
	vec3 col = texture(albedo_tex, uv).rgb;
	vec3 nm = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	if (two_scale > 0.0) {
		// A second, rotated, larger sampling blended by noise hides repeats.
		mat2 rot = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
		vec2 uv2 = rot * uv * 0.41 + vec2(0.37, 0.71);
		float k = smoothstep(0.35, 0.65, fbm(wuv * 0.06)) * two_scale;
		col = mix(col, texture(albedo_tex, uv2).rgb, k);
		nm = mix(nm, texture(normal_tex, uv2).xyz * 2.0 - 1.0, k);
	}
	if (patch_amount > 0.0) {
		float pk = smoothstep(0.62 - patch_amount * 0.3, 0.7 - patch_amount * 0.3, fbm(wuv * 0.045 + vec2(13.0, 7.0)) + vnoise(wuv * 0.7) * 0.08);
		vec2 puv = wuv / patch_tile;
		col = mix(col, texture(patch_tex, puv).rgb, pk);
		nm = mix(nm, texture(patch_normal, puv).xyz * 2.0 - 1.0, pk);
	}
	bool under = has_under && world_nrm.y < -0.7;
	if (under) {
		col = texture(under_tex, wuv / under_tile).rgb;
		nm = texture(under_normal, wuv / under_tile).xyz * 2.0 - 1.0;
	}
	if (detail > 0.0) {
		float near = 1.0 - smoothstep(detail_near * 0.4, detail_near, distance(world_pos, CAMERA_POSITION_WORLD));
		if (near > 0.0) {
			mat2 drot = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6));
			vec2 duv = drot * (under ? wuv / under_tile : uv) * detail_scale + vec2(0.13, 0.29);
			vec3 dc;
			vec3 davg;
			vec3 dn;
			if (under) {
				dc = texture(under_tex, duv).rgb;
				davg = textureLod(under_tex, duv, 8.0).rgb;
				dn = texture(under_normal, duv).xyz * 2.0 - 1.0;
			} else {
				dc = texture(albedo_tex, duv).rgb;
				davg = textureLod(albedo_tex, duv, 8.0).rgb;
				dn = texture(normal_tex, duv).xyz * 2.0 - 1.0;
			}
			float dl = dot(dc, vec3(0.3, 0.5, 0.2)) / max(dot(davg, vec3(0.3, 0.5, 0.2)), 0.05);
			col *= mix(1.0, clamp(dl, 0.6, 1.4), detail * near * 0.6);
			nm = vec3(nm.xy + dn.xy * detail * near * 0.7, nm.z);
		}
	}
	col *= (under ? vec3(1.0) : tint.rgb) * COLOR.rgb;
	// Slow brightness/colour drift so big areas aren't flat.
	float m = fbm(wuv * 0.09);
	col *= mix(1.0, 0.78 + 0.4 * m, macro);
	// Grime near the ground on walls, plus streaks running down.
	float wall = 1.0 - smoothstep(0.6, 0.9, n.y);
	float low = 1.0 - smoothstep(0.0, 1.4, world_pos.y);
	float streak = smoothstep(0.55, 0.9, vnoise(vec2(wuv.x * 1.7, world_pos.y * 0.15)));
	col *= 1.0 - grime * wall * (low * 0.45 + streak * 0.18);
	// Sand settles on upward faces (tops of walls, ledges).
	float up = smoothstep(0.75, 0.95, world_nrm.y);
	float settle = up * cover * smoothstep(0.3, 0.6, fbm(wuv * 0.8));
	vec3 sandc = texture(cover_tex, wuv / cover_tile).rgb;
	col = mix(col, sandc, settle);
	nm = mix(nm, vec3(0.0, 0.0, 1.0), settle);
	vec3 wn = normalize(world_nrm + (ta * nm.x - tb * nm.y) * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	float lum = dot(col, vec3(0.3, 0.5, 0.2));
	ROUGHNESS = clamp(roughness_value + (0.5 - lum) * 0.15, 0.4, 1.0);
}
