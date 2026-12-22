// The fighters' own surface (scripts/art/characters.gd): their painted texture plus a baked
// map per fighter (tools/fighter_masks.py) that says what each part is, so cloth is dull,
// skin has a soft sheen, leather and shoes shine, eyes are wet, and folds are darker and dirtier.
// A faint edge light in the colour of the map's own air keeps the outline readable in dark
// rooms; it is scaled by that map's ambient light, so it never glows.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear_mipmap_anisotropic, repeat_enable;   // R folds, G roughness, B armband, A cloth
uniform vec3 team : source_color = vec3(0.8, 0.1, 0.1);
uniform float band_on = 1.0;                       // 0 = no armband (first-person arms)
uniform float tone = 0.86;                         // Meshy's whites are too white for lit cloth
uniform vec3 air = vec3(0.16, 0.17, 0.19);         // the map's ambient light (linear)
uniform vec3 dust : source_color = vec3(0.42, 0.35, 0.27);

varying float up_h;   // metres above the feet

void vertex() {
	up_h = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y;
}

void fragment() {
	vec4 m = texture(mask_tex, UV);
	vec3 a = texture(albedo_tex, UV).rgb * tone;
	float eye = 1.0 - smoothstep(0.08, 0.2, m.g);
	// Painted blacks reflect almost nothing, so a dark suit was a hole in the picture.
	// Real black cloth reflects a few percent: lift only the very darkest, mostly in their own hue.
	float l = dot(a, vec3(0.2126, 0.7152, 0.0722));
	float want = sqrt(l * l + 0.015 * 0.015);
	a += (want - l) * mix(vec3(1.0), clamp(a / max(l, 0.0005), 0.0, 2.2), 0.6) * (1.0 - eye);
	// Folds hold dirt; trouser legs and boots pick up dust.
	float fold = 1.0 - m.r;
	a *= mix(1.0, 0.58, smoothstep(0.08, 0.75, fold));
	float low = 1.0 - smoothstep(0.02, 0.42, up_h);
	a = mix(a, dust * 0.55, low * (0.16 + 0.5 * smoothstep(0.05, 0.4, fold)) * (1.0 - eye));
	float rough = m.g;
	// Armband: a strip of dyed cloth with darker hems, following the sleeve itself.
	float b = m.b * band_on;
	float on = smoothstep(0.25, 0.45, b);
	vec3 dyed = mix(vec3(dot(team, vec3(0.33))), team, 0.85) * 0.5 * mix(0.3, 1.0, smoothstep(0.55, 0.9, b)) * mix(0.3, 1.0, m.r * m.r);
	a = mix(a, dyed, on);
	rough = mix(rough, 0.8, on);

	ALBEDO = a;
	ROUGHNESS = rough;
	SPECULAR = mix(0.5, 0.35, m.a) + eye * 0.35;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.35;
	AO = m.r;
	AO_LIGHT_AFFECT = 0.35;

	// Slivers where the mesh folds onto itself have no usable normal (not a number): lamps
	// ignore that, but a glow would turn it into black specks. Written so NaN fails the test.
	vec3 n = NORMAL;
	if (!(dot(n, n) > 0.5 && dot(n, n) < 2.0)) {
		n = VIEW;
	}
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float up = 0.5 + 0.5 * dot(n, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float side = 1.0 - facing;
	float edge = side * side * side * (0.35 + 0.65 * up) * m.r;
	vec3 e = air * edge * 0.3;                    // edge light
	e += a * air * (0.35 + 0.65 * up) * m.r * 0.55; // a little fill, like light bounced off the room
	// Wet eyes: a small catch-light, up and to the left.
	float glint = pow(max(dot(reflect(-VIEW, n), normalize(vec3(-0.35, 0.55, 0.75))), 0.0), 90.0);
	e += eye * glint * air * 2.6;
	EMISSION = (e.r + e.g + e.b >= 0.0) ? e : vec3(0.0);
}
