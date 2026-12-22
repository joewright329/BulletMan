shader_type spatial;
// A soft shaft of light in water: always turned to the camera about its own axis, fading at
// both ends, at its edges, with distance, and when the camera is close or inside it.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.45, 0.85, 0.85);
uniform float strength = 0.11;
varying flat float seed;
varying float cam_d;

void vertex() {
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	seed = fract(at.x * 0.137 + at.z * 0.071);
	vec3 p = at + MODEL_MATRIX[1].xyz * VERTEX.y;
	vec3 side = normalize(cross(up, CAMERA_POSITION_WORLD - p) + vec3(0.0001));
	p += side * VERTEX.x * 1.5;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	cam_d = distance(at.xz, CAMERA_POSITION_WORLD.xz);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float edge = pow(max(0.0, 1.0 - x * x), 2.5);
	float a = x * 5.0 + seed * 40.0;
	float streak = 0.62 + 0.24 * sin(a + TIME * 0.23) + 0.14 * sin(a * 2.7 - TIME * 0.31);
	float ends = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.35, UV.y);
	float far = 1.0 - smoothstep(45.0, 110.0, cam_d);
	ALBEDO = color * strength * edge * streak * ends * far * smoothstep(3.0, 14.0, cam_d);
}
