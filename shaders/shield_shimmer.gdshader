// Halo-style shield hit: an energy skin that hugs the fighter's own outline (a pass on
// its materials, pushed out a hair along the normals). Bright at the silhouette edge,
// with hexagon cells lit round the spot that was hit and a ripple running out from it.
// A pop floods the whole body, then the shell swells off it and burns away in cells;
// a refill sweeps up it.
shader_type spatial;
render_mode cull_back, unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform float hit : hint_range(0.0, 1.0) = 0.0;     // fades after each hit
uniform float pop : hint_range(0.0, 1.0) = 0.0;     // shield broke
uniform float sweep : hint_range(-0.2, 1.2) = -0.2; // refill band, 0 feet -> 1 head
uniform vec3 hit_at = vec3(0.0, 1.0, 0.0);          // fighter space, metres from the feet
uniform vec4 tint : source_color = vec4(0.45, 0.8, 1.0, 1.0);
uniform float height = 1.8;

varying vec3 lp;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = w - NODE_POSITION_WORLD;
	vec3 ax = normalize(MODEL_MATRIX[0].xyz);
	vec3 ay = normalize(MODEL_MATRIX[1].xyz);
	vec3 az = normalize(MODEL_MATRIX[2].xyz);
	lp = vec3(dot(d, ax), dot(d, ay), dot(d, az));
	// Push out ~1.5 cm (mesh units can be centimetres: divide by the scale).
	float s = length(MODEL_MATRIX[0].xyz);
	// A broken shield swells off the body as it goes.
	float out_by = 0.015 + (pop > 0.001 ? (1.0 - pop) * 0.09 : 0.0);
	VERTEX += NORMAL * (out_by / max(s, 0.0001));
}

// Hexagon grid: x = 0 in the middle of a cell to 1 at its edge, y = a random number per cell.
vec2 hex(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 0.8660254)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	bool first = dot(h.xy, h.xy) < dot(h.zw, h.zw);
	vec2 q = abs(first ? h.xy : h.zw);
	vec2 id = first ? c.xy : c.zw + 0.5;
	return vec2(max(dot(q, s * 0.5), q.x) * 2.0, fract(sin(dot(id, vec2(27.17, 91.31))) * 4375.5));
}

void fragment() {
	float on = max(max(hit, pop), step(-0.1, sweep) * step(sweep, 1.1));
	if (on <= 0.001) {
		discard;
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float t = TIME * 6.0;
	float n = noise(lp * 9.0 + vec3(0.0, t * 0.35, t * 0.2));
	float crackle = smoothstep(0.07, 0.0, abs(n - 0.5));
	vec2 cell = hex(vec2(atan(lp.x, lp.z) * 0.4, lp.y) * 11.0);
	float lines = smoothstep(0.78, 0.98, cell.x);
	float d = distance(lp, hit_at);
	float near = smoothstep(0.6, 0.0, d);
	float ripple = smoothstep(0.13, 0.0, abs(d - (1.0 - hit) * 1.3));
	float h = clamp(lp.y / max(height, 0.5), 0.0, 1.0);
	float band = smoothstep(0.1, 0.0, abs(h - sweep)) * step(-0.1, sweep);
	float trail = smoothstep(0.35, 0.0, sweep - h) * step(h, sweep) * step(-0.1, sweep) * step(sweep, 1.1);
	// The broken shell burns away cell by cell.
	float left = smoothstep(0.0, 0.25, pop * 1.35 - cell.y * 0.8 - 0.1);
	float a = hit * (rim * 0.85 + near * 0.5 + lines * (near * 0.9 + 0.1) + crackle * (0.12 + near * 0.4) + ripple * 0.5)
		+ pop * left * (0.3 + rim * 0.7 + lines * 0.5 + crackle * 0.5)
		+ band * (0.55 + lines * 0.5) + trail * (lines * 0.45 + rim * 0.3);
	a = clamp(a, 0.0, 1.0);
	ALBEDO = mix(tint.rgb * 1.35, vec3(1.7), a * a * a * 0.45);
	ALPHA = a * 0.9;
}
