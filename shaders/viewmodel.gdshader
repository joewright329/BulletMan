// The first-person gun and gloves (scripts/art/fp_view.gd). The painted textures alone read
// as flat black metal and shiny plastic at this distance, so on top of the map's own lights:
//  - bare bright metal where outer edges rub (wear map, baked by tools/gun_wear.py)
//  - dark corners, and a soft shadow where a hand meets the gun
//  - a quiet studio reflection (overhead panel, two side strips, rim) that slides over the
//    metal as you turn and keeps the gun readable in dark rooms
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D mr_tex : filter_linear_mipmap_anisotropic, hint_default_white;   // G roughness, B metal
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D wear_tex : filter_linear_mipmap_anisotropic, hint_default_white; // R edge, G ambient occlusion, B patches
uniform bool has_wear = false;
uniform bool point_paint = false;        // colour from the mesh itself, alpha = metal (gauntlet)
uniform bool plain_cloth = false;        // no roughness/metal map: rough cloth
uniform vec3 tint = vec3(1.0);
uniform vec3 lift = vec3(0.0);
uniform float edge_amount = 1.0;
uniform vec3 room_tint = vec3(1.0);     // colour of the room's ambient light, softened
uniform float room_light = 0.5;         // strength of the studio reflection (over the map's exposure)
uniform mat4 to_local = mat4(1.0);      // mesh space -> gun (or hand) space, metres
uniform vec4 touch_a[3];                // capsules that shade what is near: end + radius of the shadow
uniform vec4 touch_b[3];                // other end + strength

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = (to_local * vec4(VERTEX, 1.0)).xyz;
	ln = normalize(mat3(to_local) * NORMAL);
}

void fragment() {
	vec3 paint = texture(albedo_tex, UV).rgb * tint + lift;
	vec4 mr = texture(mr_tex, UV);
	if (point_paint) {
		paint = COLOR.rgb;
		mr = vec4(1.0, 0.55, COLOR.a, 1.0);
	}
	if (plain_cloth) {
		mr = vec4(1.0, 0.75, 0.0, 1.0);
	}
	vec3 wear = has_wear ? texture(wear_tex, UV).rgb : vec3(0.0, 1.0, 0.5);
	vec3 nt = texture(normal_tex, UV).xyz * 2.0 - 1.0;
	vec3 n = normalize(NORMAL + (TANGENT * nt.x + BINORMAL * nt.y) * 1.4);
	NORMAL = n;

	float metal = smoothstep(0.08, 0.32, mr.b);
	float ao = mix(0.22, 1.0, smoothstep(0.05, 0.85, wear.g));
	float contact = 1.0;
	vec3 lnn = normalize(ln);
	for (int i = 0; i < 3; i++) {
		if (touch_b[i].w <= 0.0) {
			continue;
		}
		vec3 ab = touch_b[i].xyz - touch_a[i].xyz;
		float t = clamp(dot(lp - touch_a[i].xyz, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		vec3 d = touch_a[i].xyz + ab * t - lp;
		float dist = length(d);
		float faces = smoothstep(-0.35, 0.7, dot(lnn, d / max(dist, 1e-4)));
		contact *= 1.0 - touch_b[i].w * faces * (1.0 - smoothstep(touch_a[i].w * 0.35, touch_a[i].w, dist));
	}

	// paint: grime sits in the corners, varnish and leather break up into duller patches
	vec3 col = paint * 0.8 * mix(vec3(0.42, 0.38, 0.33), vec3(1.0), ao) * mix(0.72, 1.08, wear.b);
	vec3 gunmetal = paint * 1.35 + vec3(0.024, 0.025, 0.027);
	col = mix(col, gunmetal * mix(0.8, 1.1, wear.b), metal);
	float rough = mix(clamp(mr.g * 1.25 + 0.12, 0.45, 0.95) + (0.5 - wear.b) * 0.12, mr.g * 0.85 + (0.5 - wear.b) * 0.16, metal);
	// edges: bare steel on metal, pale scuffs on wood and polymer
	float e = smoothstep(0.24, 0.8, wear.r * mix(0.55, 1.35, wear.b)) * edge_amount;
	col = mix(col, mix(col * 1.35 + 0.015, vec3(0.38, 0.37, 0.35), metal), e * mix(0.5, 0.68, metal));
	rough = mix(rough, 0.3, e * metal);

	// parts right under the eye (the stock) fall into shadow, so the sights lead
	float depth = -VERTEX.z;
	float near_dim = mix(0.35, 1.0, smoothstep(0.15, 0.52, depth));
	ALBEDO = col * near_dim * contact;
	METALLIC = metal * 0.85;
	ROUGHNESS = clamp(rough, 0.18, 1.0);
	SPECULAR = 0.4;
	AO = ao * contact;
	AO_LIGHT_AFFECT = 0.55;

	vec3 r = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	vec3 wn = mat3(INV_VIEW_MATRIX) * n;
	float az = atan(r.x, r.z);
	float sharp = mix(1.0, 0.25, ROUGHNESS);
	float panel = smoothstep(0.55 - 0.35 * ROUGHNESS, 0.8, r.y);
	float strips = pow(0.5 + 0.5 * cos(az * 2.0 + 0.9), mix(4.0, 26.0, sharp)) * smoothstep(-0.35, 0.15, r.y) * (1.0 - smoothstep(0.45, 0.8, r.y));
	float base = mix(0.08, 0.27, smoothstep(-0.7, 0.8, r.y));
	float shine = base + panel * 0.6 + strips * 0.7;
	float nv = clamp(dot(n, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - nv, 3.0) * smoothstep(-0.5, 0.7, wn.y + n.x * -0.35);
	vec3 f0 = mix(vec3(0.045), col, metal);
	vec3 fres = f0 + (vec3(1.0) - f0) * pow(1.0 - nv, 5.0) * (1.0 - ROUGHNESS) * 0.6;
	vec3 lit = fres * shine * mix(0.55, 1.5, metal);
	lit += col * (1.0 - metal) * mix(0.1, 0.34, smoothstep(-0.6, 0.9, wn.y));   // soft fill on wood and cloth
	lit += mix(col * 0.6 + 0.02, col + 0.06, metal) * rim * 0.9;
	EMISSION = lit * room_tint * room_light * near_dim * ao * contact;
}
