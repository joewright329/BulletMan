shader_type spatial;
// The planet hologram in Orbital Station's atrium: a globe of light with land, a grid,
// bright edges and slow scan bands. You can see through it as before.
render_mode blend_add, depth_draw_never, cull_back, unshaded, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.3, 0.8, 1.0);
varying vec3 dir;

float n3(vec3 p) {
	return sin(p.x * 2.1 + 1.3 * sin(p.y * 2.7 + 0.8)) * sin(p.y * 2.9 + 1.1 * sin(p.z * 2.3)) + 0.5 * sin(p.z * 5.1 + p.x * 3.7) * sin(p.y * 6.3 - p.x * 2.2) + 0.25 * sin(p.x * 11.0 + p.z * 9.0) * sin(p.y * 12.0);
}

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	float a = TIME * 0.12;
	vec3 d = normalize(dir);
	vec3 r = vec3(d.x * cos(a) - d.z * sin(a), d.y, d.x * sin(a) + d.z * cos(a));
	float px = length(fwidth(r)) + 0.0005;
	float lat = asin(clamp(d.y, -1.0, 1.0));
	float lon = atan(r.z, r.x);
	float gl = abs(fract(lat / 0.349 + 0.5) - 0.5) * 0.349;
	float gm = abs(fract(lon / 0.5236 + 0.5) - 0.5) * 0.5236 * cos(lat);
	float g = 1.0 - smoothstep(0.004, 0.004 + px * 1.5, min(gl, gm));
	float h = n3(r * 1.6);
	float land = smoothstep(0.12, 0.12 + px * 3.0 + 0.02, h);
	float coast = 1.0 - smoothstep(0.015, 0.05 + px * 3.0, abs(h - 0.13));
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	float scan = 0.88 + 0.12 * sin(d.y * 90.0 - TIME * 3.0) * (1.0 - smoothstep(0.02, 0.05, px));
	float band = smoothstep(0.96, 1.0, fract(d.y * 0.4 - TIME * 0.11));
	ALBEDO = color * (0.05 + 0.22 * land + 0.55 * coast + 0.22 * g + 0.75 * rim + 0.25 * band) * scan;
}
