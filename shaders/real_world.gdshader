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

// Immersion round (2026-12-21): worn, chipped box edges and dirt at the foot of
// walls. scripts/art/surface_wear.gd sets box_half (half the CSG box size) on each
// box; zero (the default) turns it off. wear sets how strong, per material.
instance uniform vec3 box_half = vec3(0.0);
uniform float wear : hint_range(0.0, 1.0) = 0.5;
// Rough rock (Deep Shaft, Jungle): warps the texture and adds uneven bumps so a
// flat wall reads as broken stone, not a photo on a plane.
uniform float rocky : hint_range(0.0, 1.0) = 0.0;
// Each box a slightly different shade (bricks from different batches, repairs).
uniform float box_vary : hint_range(0.0, 1.0) = 0.0;

// Graphics swarm (2026-12-22). real_mat.gd sets these per texture.
// How the surface answers light: bright (worn, polished) and dark (dirty, or wet when
// rough_var is negative) parts of the texture get different gloss, and slow drifts of
// polish and stains keep a big floor from reflecting evenly.
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform float rough_var : hint_range(-1.0, 1.0) = 0.2;
uniform float tex_mean = 0.2;            // the texture's average brightness
uniform vec2 tile_shift = vec2(0.0);     // jump the tiling by this in noise-shaped areas; 0 = off
uniform float bevel : hint_range(0.0, 1.0) = 1.0;   // rounded box edges

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 obj_pos;
varying vec3 obj_nrm;
varying float box_seed;
varying vec3 bh;   // box_half, or the merged box's own (below)
varying flat vec3 box_x;   // the box's own x and y directions in the world
varying flat vec3 box_y;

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
	// dividing by the squared scale keeps slopes right on unevenly stretched pieces
	vec3 sc2 = vec3(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz), dot(MODEL_MATRIX[2].xyz, MODEL_MATRIX[2].xyz));
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL / sc2, 0.0)).xyz);
	if (CUSTOM1.w > 0.5) {
		// Merged with other still boxes into one mesh (scripts/art/static_batch.gd): each
		// corner carries its own box's position, normal, half size and place in the world.
		obj_pos = CUSTOM0.xyz;
		obj_nrm = CUSTOM2.xyz;
		bh = CUSTOM1.xyz;
		box_seed = fract(sin(dot(CUSTOM3.xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		// The box's turn isn't stored, but its normal and corner are known both in the box
		// and in the world: that pair of directions fixes it.
		vec3 oc = normalize(cross(CUSTOM2.xyz, CUSTOM0.xyz) + vec3(1e-6));
		vec3 wc = normalize(cross(world_nrm, world_pos - CUSTOM3.xyz) + vec3(1e-6));
		mat3 ob = mat3(CUSTOM2.xyz, oc, cross(CUSTOM2.xyz, oc));
		mat3 wb = mat3(world_nrm, wc, cross(world_nrm, wc));
		mat3 turn = wb * transpose(ob);
		box_x = turn[0];
		box_y = turn[1];
	} else {
		obj_pos = VERTEX;
		obj_nrm = NORMAL;
		bh = box_half;
		box_seed = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		box_x = normalize(MODEL_MATRIX[0].xyz);
		box_y = normalize(MODEL_MATRIX[1].xyz);
	}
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
	float px = length(fwidth(world_pos)) * 0.7;   // metres one pixel covers here
	bool boxed = bh.x > 0.0;
	vec3 an = abs(obj_nrm);
	vec3 bx = normalize(box_x);
	vec3 by = normalize(box_y);
	vec3 bz = cross(bx, by);
	if (boxed) {
		// Lay the texture along the box's own faces, so ramps and turned walls aren't
		// stretched. Same as the world directions above on every straight box.
		vec3 a = (an.x >= an.y && an.x >= an.z) ? by : bx;
		vec3 b = (an.z > an.x && an.z > an.y) ? by : bz;
		if (abs(dot(a, ta)) < abs(dot(b, ta))) { vec3 t = a; a = b; b = t; }
		ta = a * (dot(a, ta) < 0.0 ? -1.0 : 1.0);
		tb = b * (dot(b, tb) < 0.0 ? -1.0 : 1.0);
		uv = vec2(dot(world_pos, ta), dot(world_pos, tb));
	}
	vec2 wuv = uv;
	vec2 rock_bump = vec2(0.0);
	if (rocky > 0.0) {
		// Warp the lookup so straight texture lines wander, then bumps at two sizes.
		vec2 warp = vec2(fbm(wuv * 0.35 + vec2(3.1, 1.7)), fbm(wuv * 0.35 + vec2(7.3, 5.9))) - 0.5;
		uv += warp * 2.2 * rocky;
		float e = 0.08;
		float h0 = fbm(wuv * 0.9) + 0.45 * fbm(wuv * 3.1);
		float hx = fbm((wuv + vec2(e, 0.0)) * 0.9) + 0.45 * fbm((wuv + vec2(e, 0.0)) * 3.1);
		float hy = fbm((wuv + vec2(0.0, e)) * 0.9) + 0.45 * fbm((wuv + vec2(0.0, e)) * 3.1);
		rock_bump = vec2(hx - h0, hy - h0) / e * 0.9 * rocky;
	}
	uv /= metres_per_tile;
	vec3 col;
	vec3 nm;
	if (tile_shift.x > 0.0) {
		// Noise-shaped areas use another part of the tile, so no blemish lines up along a
		// wall. Two reads only in the narrow seams between areas.
		vec2 gx = dFdx(uv);
		vec2 gy = dFdy(uv);
		float sk = smoothstep(0.47, 0.53, vnoise(wuv * 0.55 + vec2(5.3, 2.9)) * 0.75 + vnoise(wuv * 2.3) * 0.25);
		vec2 uvs = sk >= 0.5 ? uv + tile_shift : uv;
		col = textureGrad(albedo_tex, uvs, gx, gy).rgb;
		nm = textureGrad(normal_tex, uvs, gx, gy).xyz * 2.0 - 1.0;
		if (sk > 0.0 && sk < 1.0) {
			vec2 uvo = sk >= 0.5 ? uv : uv + tile_shift;
			float ok = 0.5 - abs(sk - 0.5);
			col = mix(col, textureGrad(albedo_tex, uvo, gx, gy).rgb, ok);
			nm = mix(nm, textureGrad(normal_tex, uvo, gx, gy).xyz * 2.0 - 1.0, ok);
		}
	} else {
		col = texture(albedo_tex, uv).rgb;
		nm = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	}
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
	// How bright this spot is against the texture's average: drives gloss below.
	float rel = clamp(dot(col, vec3(0.3, 0.5, 0.2)) / tex_mean, 0.0, 2.0);
	col *= (under ? vec3(1.0) : tint.rgb) * COLOR.rgb;
	if (box_vary > 0.0) {
		vec3 shade = vec3(0.86 + 0.28 * box_seed, 0.88 + 0.22 * fract(box_seed * 7.13), 0.9 + 0.18 * fract(box_seed * 3.71));
		col *= mix(vec3(1.0), shade, box_vary);
	}
	// Slow brightness/colour drift so big areas aren't flat.
	float m = fbm(wuv * 0.09);
	col *= mix(1.0, 0.78 + 0.4 * m, macro);
	// Soft stains a metre or two across that never repeat (the textures' own were taken out).
	float stain = smoothstep(0.5, 0.8, vnoise(wuv * 0.42 + vec2(9.1, 4.7)) * 0.7 + vnoise(wuv * 1.9) * 0.3);
	float dirty = min(grime + macro, 1.0) * (world_nrm.y < -0.7 ? 0.2 : 1.0);   // ceilings stay cleaner
	col *= 1.04 - 0.28 * stain * dirty;
	// Grime near the ground on walls, plus streaks running down.
	float wall = 1.0 - smoothstep(0.6, 0.9, n.y);
	float low = 1.0 - smoothstep(0.0, 1.4, world_pos.y);
	float streak = smoothstep(0.55, 0.9, vnoise(vec2(wuv.x * 1.7, world_pos.y * 0.15)));
	col *= 1.0 - grime * wall * (low * 0.45 + streak * 0.18);
	// Rounded, worn edges and dirt at the foot (CSG boxes that surface_wear.gd measured).
	float edge_k = 0.0;
	vec3 round_n = vec3(0.0);
	if (boxed) {
		vec3 d3 = bh - abs(obj_pos);
		vec3 side = sign(obj_pos);
		if (an.x >= an.y && an.x >= an.z) { d3.x = 100.0; }
		else if (an.y >= an.z) { d3.y = 100.0; }
		else { d3.z = 100.0; }
		float d = min(d3.x, min(d3.y, d3.z));
		if (d < 0.7) {
			float fine = 1.0 - smoothstep(0.012, 0.05, px);   // small chips fade out before they can crawl
			float chip = mix(0.5, vnoise(wuv * 6.0) * 0.6 + vnoise(wuv * 17.0) * 0.4, fine);
			// The last few centimetres of each face lean over toward its neighbour, so the
			// edge catches the light like a real rounded corner. Never thinner than about a
			// pixel and a half; gone once that would look fat.
			float w = mix(0.03, 0.08, wear) * mix(1.0, 0.5 + chip, wear);
			w = min(w, 0.4 * min(bh.x, min(bh.y, bh.z)));
			float keep = (1.0 - smoothstep(1.0, 4.0, px / w)) * bevel;
			// Ceilings are often several boxes side by side: no lit seams across them. Floors less so.
			keep *= an.y > 0.5 ? (world_nrm.y < 0.0 ? 0.0 : 0.6) : 1.0;
			w = max(w, px * 1.5);
			vec3 k3 = clamp(1.0 - d3 / w, 0.0, 1.0);
			k3 *= k3;
			round_n = (bx * k3.x * side.x + by * k3.y * side.y + bz * k3.z * side.z) * keep;
			float rim = max(k3.x, max(k3.y, k3.z)) * keep;
			edge_k = (1.0 - smoothstep(0.0, 0.04 + 0.14 * chip, d)) * wear;
			// Lighter, rougher worn stone/paint on the edge, with a dark lip inside it.
			float lip = (1.0 - smoothstep(0.02, 0.16, d)) * (1.0 - edge_k) * wear;
			col = mix(col, col * 1.35 + vec3(0.03), max(edge_k * 0.8, rim * 0.75));
			col *= 1.0 - lip * 0.12;
			edge_k *= fine;
		}
		// Shade and dirt gather where an upright box meets what it stands on.
		if (an.y < 0.5 && by.y > 0.7) {
			float h = max(obj_pos.y + bh.y, 0.0);
			float tall = smoothstep(0.1, 0.5, bh.y);
			float foot = 1.0 - smoothstep(0.0, 0.35 + 0.25 * vnoise(wuv * 2.3), h);
			col *= 1.0 - foot * 0.35 * wear;
			col *= 1.0 - tall * (0.34 * exp(-h * 11.0) + 0.24 * exp(-h * 2.2));
		}
	}
	// Sand settles on upward faces (tops of walls, ledges).
	float settle = 0.0;
	if (cover > 0.0) {
		settle = smoothstep(0.75, 0.95, world_nrm.y) * cover * smoothstep(0.3, 0.6, fbm(wuv * 0.8));
		vec3 sandc = texture(cover_tex, wuv / cover_tile).rgb;
		col = mix(col, sandc, settle);
		nm = mix(nm, vec3(0.0, 0.0, 1.0), settle);
	}
	nm.xy += rock_bump;
	vec3 wn = normalize(normalize(world_nrm + round_n) + (ta * nm.x - tb * nm.y) * bump);
	// Chipped edges catch the light unevenly.
	wn = normalize(wn + (ta * (vnoise(wuv * 23.0) - 0.5) - tb * (vnoise(wuv * 19.0 + 4.0) - 0.5)) * edge_k * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float met = metal * smoothstep(0.35, 0.95, rel) * (1.0 - settle) * (under ? 0.0 : 1.0);
	ALBEDO = col * (1.0 + met * 0.7);   // metal gives up plain brightness for reflections
	METALLIC = met;
	// Cracks and mortar shine less, except where the dark parts are the wet ones.
	SPECULAR = rough_var < 0.0 ? 0.45 : mix(0.2, 0.45, smoothstep(0.1, 0.7, rel));
	float rough = under ? 0.9 : roughness_value - rough_var * (rel - 1.0) * 0.4;
	rough += (0.5 - m) * 0.35 - stain * dirty * 0.1 + edge_k * 0.1;
	// Ridged walls (shutters, corrugated iron) would glitter from far away: duller with distance.
	rough += wall * 0.3 * smoothstep(0.006, 0.03, px);
	ROUGHNESS = clamp(mix(rough, 0.95, settle), 0.3, 1.0);
}
