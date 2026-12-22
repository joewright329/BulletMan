shader_type spatial;
// Painted metal for pads, stands and signs (graphics swarm, 2026-12-22): chipped paint
// on the edges, a few scuffs, rust runs and dirt at the foot, all from one noise texture.
// Meshes come from scripts/art/mesh_kit.gd: COLOR = paint (a = shade), UV = place on the
// face in metres, UV2 = face size (0 = no edge that way), CUSTOM0 = glow, bare, edge, -.
// The fine bits fade with distance so nothing crawls on Medium.

uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;
uniform float wear : hint_range(0.0, 1.5) = 0.7;
uniform float rust : hint_range(0.0, 1.0) = 0.25;
uniform float dirt : hint_range(0.0, 1.0) = 0.45;
uniform vec3 dirt_color : source_color = vec3(0.20, 0.16, 0.12);
uniform vec3 chip_color : source_color = vec3(0.40, 0.40, 0.40);
uniform float metal : hint_range(0.0, 1.0) = 0.25;
uniform float rough : hint_range(0.0, 1.0) = 0.5;
uniform float lift = 0.0;           // share of its own colour a pad gives off, so it reads in the dark
uniform float cut : hint_range(0.0, 1.0) = 0.0;   // floor paint: worn right through in patches
instance uniform vec3 glow_color : source_color = vec3(0.7, 0.9, 1.0);
uniform float glow_energy = 3.0;
instance uniform float power : hint_range(0.0, 2.0) = 1.0; // 1 = live, 0 = idle

varying vec3 lp;
varying vec3 ln;
varying vec4 cu;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	cu = CUSTOM0;
}

void fragment() {
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(7.0, 22.0, dist);
	vec2 p = abs(ln.y) > 0.7 ? lp.xz : (abs(ln.x) > abs(ln.z) ? lp.zy : lp.xy);
	vec3 big = texture(wear_noise, p * 0.9 + 0.13).rgb;
	vec3 fine = texture(wear_noise, p * 3.7).rgb;
	float n = mix(big.r, mix(big.r, fine.g, 0.45), near);
	// how far to the nearest edge of this face
	float e = 1.0;
	if (UV2.x > 0.0) { e = min(e, min(UV.x, UV2.x - UV.x)); }
	if (UV2.y > 0.0) { e = min(e, min(UV.y, UV2.y - UV.y)); }
	float edge = max(cu.b, 1.0 - smoothstep(0.0, 0.035, e));
	float chip = smoothstep(0.62, 0.72, edge * 0.42 * wear + n * 0.62 * wear + 0.02);
	chip = max(chip, cu.g);
	if (cut > 0.0 && n * 0.8 + edge * 0.25 > 1.0 - cut * 0.5) { discard; }
	// thin run marks down upright faces, scuffs across flat ones
	float runs = texture(wear_noise, vec2(p.y * 0.16, p.x * 1.6)).b;
	float up = abs(ln.y);
	vec3 paint = COLOR.rgb * (0.88 + 0.22 * big.g) * mix(1.0, 0.90 + 0.2 * fine.b, near);
	vec3 bare = chip_color * (0.75 + 0.5 * fine.b);
	vec3 rusty = mix(vec3(0.24, 0.095, 0.035), vec3(0.40, 0.19, 0.07), fine.g);
	float r = rust * smoothstep(0.55, 0.95, runs) * (1.0 - up) * 0.8;
	r = max(r, rust * smoothstep(0.35, 0.62, edge * 0.5 + big.r * 0.4) * (1.0 - chip) * 0.8);
	bare = mix(bare, rusty, clamp(rust * 1.1 * big.g, 0.0, 1.0) * (1.0 - cu.g));
	vec3 col = mix(paint, bare, chip);
	col = mix(col, rusty, r);
	float d = dirt * clamp(0.65 * smoothstep(0.35, 0.9, big.r) + up * 0.25, 0.0, 1.0);
	col = mix(col, dirt_color, d * (1.0 - chip * 0.5));
	ALBEDO = col * COLOR.a;
	METALLIC = mix(metal, 0.75, chip) * (1.0 - r);
	ROUGHNESS = clamp(rough + 0.25 * d + 0.15 * (big.g - 0.5) - 0.12 * chip + 0.3 * r, 0.2, 1.0);
	SPECULAR = 0.5;
	float idle = 0.10 + 0.05 * sin(TIME * 1.4);
	float live = 0.92 + 0.08 * sin(TIME * 2.6 + lp.x);
	EMISSION = glow_color * cu.r * cu.r * glow_energy * mix(idle, live, min(power, 1.0)) * max(power, 1.0)
		+ col * COLOR.a * lift * mix(0.6, 1.0, min(power, 1.0));
	AO = COLOR.a;
}
