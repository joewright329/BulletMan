shader_type spatial;
// Deep Shaft crystals (graphics swarm wave 2): cut facets with light held inside: deep blue
// in the body, a bright heart near the root, pale edges, each facet a little different.

uniform vec3 deep : source_color = vec3(0.02, 0.10, 0.34);
uniform vec3 heart : source_color = vec3(0.10, 0.48, 1.0);
uniform vec3 edge : source_color = vec3(0.62, 0.90, 1.0);
uniform float power = 1.0;
uniform float y0 = 0.0;      // bottom and height of the model in its own space
uniform float height = 1.0;
uniform bool use_uv = false; // UV.y = how far up the crystal

varying float up;
varying vec3 wp;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	up = use_uv ? UV.y : clamp((VERTEX.y - y0) / height, 0.0, 1.0);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 fn = normalize(cross(dFdy(wp), dFdx(wp)));   // flat facets whatever the model's smoothing
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - wp);
	fn *= sign(dot(fn, to_eye));
	float rim = pow(1.0 - clamp(dot(fn, to_eye), 0.0, 1.0), 2.5);
	float cut = 0.5 + 0.5 * sin(dot(fn, vec3(5.1, 3.7, 6.3)));   // each facet its own shade
	// clouds of light seen a little way inside
	vec3 inside = wp - to_eye * 0.12 + refract(-to_eye, fn, 0.7) * 0.18;
	float cloud = n3(inside * vec3(6.0, 2.6, 6.0));
	float glow = mix(1.0, 0.22, smoothstep(0.0, 0.75, up)) * (0.45 + 0.9 * cloud);
	vec3 c = mix(deep, heart, clamp(glow * (0.35 + 0.75 * cut), 0.0, 1.0));
	c = mix(c, edge, clamp(rim * 0.45 + smoothstep(0.86, 1.0, up) * 0.18 * cut, 0.0, 0.8));
	ALBEDO = c * 0.5;
	EMISSION = c * power * (0.35 + 0.65 * cut);
	NORMAL = normalize((VIEW_MATRIX * vec4(fn, 0.0)).xyz);
	ROUGHNESS = 0.38;   // sharper than this and each lamp burns a white dot into a facet
	SPECULAR = 0.35;
}
