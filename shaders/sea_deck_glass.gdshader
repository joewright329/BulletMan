shader_type spatial;
// Sunken Base: thick glass blocks set in the observation deck, lit from the hub below.
uniform vec4 glow : source_color = vec4(0.2, 0.62, 0.66, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 v = normalize(wp - CAMERA_POSITION_WORLD);
	vec2 cell = abs(fract(wp.xz * 2.0) - 0.5) * 2.0;
	float px = length(fwidth(wp.xz)) * 4.0;
	float gap = smoothstep(0.86 - px, 0.94, max(cell.x, cell.y)) * (1.0 - smoothstep(0.3, 1.2, px));
	vec2 deep = wp.xz + v.xz / max(-v.y, 0.2) * 1.6;      // the lit well under the glass
	float well = exp(-dot(deep, deep) * 0.07);
	float beams = smoothstep(0.12, 0.2, min(abs(deep.x), abs(deep.y)));
	ALBEDO = mix(vec3(0.05, 0.1, 0.11), vec3(0.02), gap);
	EMISSION = glow.rgb * (0.03 + 0.2 * well * (0.45 + 0.55 * beams)) * (1.0 - gap * 0.85);
	ROUGHNESS = mix(0.22, 0.8, gap);
	SPECULAR = 0.5;
}
