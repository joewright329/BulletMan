shader_type spatial;
// Paper lanterns with a flame inside: hot gold where you look through the middle, deep red
// at the edge, dark ribs and gold caps. Model runs from y = -0.95 to 0.95.

uniform bool has_tex = false;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform float energy = 1.0;
uniform float sway = 0.0;

varying vec3 op;
varying float seed;

void vertex() {
	op = VERTEX;
	seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.99, 78.23))) * 43758.5);
	if (sway > 0.0) {
		float a = sin(TIME * (0.9 + seed * 0.4) + seed * 6.28) * sway;
		VERTEX.x += (VERTEX.y - 0.95) * a;
	}
}

void fragment() {
	vec3 col = has_tex ? texture(skin, UV).rgb : COLOR.rgb;
	float y = op.y / 0.95;
	float paper = has_tex ? smoothstep(0.62, 0.5, abs(y + 0.08)) * step(col.g, col.r * 0.7) : COLOR.a;
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float core = exp(-dot(vec2(1.0 - f, y * 0.9 + 0.12), vec2(1.0 - f, y * 0.9 + 0.12)) * 4.5);
	float ribs = has_tex ? 0.75 + 0.5 * clamp(col.r, 0.0, 1.0) : mix(1.0, 0.62 + 0.38 * smoothstep(0.0, 0.25, abs(fract(y * 7.0) - 0.5)), smoothstep(0.35, 0.05, fwidth(y) * 7.0));
	vec3 glow = mix(vec3(0.55, 0.022, 0.010), vec3(1.75, 0.42, 0.075), core);
	float flick = 0.94 + 0.06 * sin(TIME * (5.0 + seed * 3.0) + seed * 40.0);
	ALBEDO = col * mix(1.0, 0.5, paper);
	ROUGHNESS = 0.6;
	METALLIC = 0.0;
	EMISSION = glow * paper * ribs * energy * flick + col * (1.0 - paper) * 0.12;
}
