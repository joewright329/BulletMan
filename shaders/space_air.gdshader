shader_type spatial;
// The planet's thin glowing air, seen edge-on outside Orbital Station: brightest right at the
// planet's rim on the day side, gone a little way out. In the eclipse it is a red-gold ring.
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;

uniform float radius = 380.0;      // the planet's
uniform float shell = 1.06;        // this ball's radius over the planet's
uniform vec3 to_sun = vec3(-0.8, 0.6, -0.25);
uniform float eclipse : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 1.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 centre = NODE_POSITION_WORLD;
	vec3 d = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 near = CAMERA_POSITION_WORLD + d * dot(centre - CAMERA_POSITION_WORLD, d);
	vec3 off = near - centre;
	float b = length(off) / radius;    // how close this line of sight passes to the middle
	float up = max(b - 1.0, 0.0) / (shell - 1.0);
	float a = b < 1.0 ? exp((b - 1.0) * 26.0) : exp(-up * 5.0) * (1.0 - smoothstep(0.6, 1.0, up));
	float sunny = smoothstep(-0.45, 0.5, dot(off / (b * radius), normalize(to_sun)));
	vec3 c = mix(vec3(0.30, 0.62, 1.0), vec3(0.12, 0.30, 1.0), smoothstep(0.0, 0.6, up)) * sunny * 1.1;
	vec3 ring = mix(vec3(1.0, 0.62, 0.30), vec3(0.9, 0.16, 0.05), smoothstep(0.0, 0.35, up)) * 1.2 * (b < 1.0 ? 0.5 : 1.0);
	ALBEDO = mix(c, ring, eclipse) * a * energy;
}
