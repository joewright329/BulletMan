shader_type spatial;
// Sunken Base: kelp, sea grass, coral and fish outside the glass. COLOR.a: how much it sways
// (1 = kelp). fish: the piece swims round its own spot; INSTANCE_CUSTOM = radius, speed, start, height.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://shaders/sea_common.gdshaderinc"
uniform bool fish = false;
uniform float sway_h = 9.0;      // height at which the sway is full
uniform float sway_m = 0.7;      // metres it moves there
varying vec3 wp;
varying vec3 wn;
varying vec3 tone;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float s = max(length(MODEL_MATRIX[0].xyz), 0.001);
	if (fish) {
		vec4 c = INSTANCE_CUSTOM;
		float dir = sign(c.y);
		float a = c.z * TAU + TIME * c.y;
		float wig = sin(TIME * (2.0 + 5.0 / s) + VERTEX.z * 5.0 + c.z * 40.0) * 0.07 * (VERTEX.z + 0.5);
		vec3 v = VERTEX + vec3(wig, 0.0, 0.0);
		vec3 out_ = vec3(cos(a), 0.0, sin(a));
		vec3 fwd = vec3(-sin(a), 0.0, cos(a)) * dir;   // nose is -z
		vec3 side = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
		wp = at + out_ * c.x + vec3(0.0, c.w + sin(TIME * 0.4 + c.z * 20.0) * 0.25, 0.0)
			+ (side * v.x + vec3(0.0, 1.0, 0.0) * v.y - fwd * v.z) * s;
		wn = normalize(side * NORMAL.x + vec3(0.0, 1.0, 0.0) * NORMAL.y - fwd * NORMAL.z);
	} else {
		wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
		float k = pow(clamp(VERTEX.y / sway_h, 0.0, 1.2), 1.5) * COLOR.a * sway_m;
		float t = TIME * 0.55 + at.x * 0.23 + at.z * 0.17;
		wp += vec3(sin(t + VERTEX.y * 0.35), 0.0, cos(t * 0.8 + VERTEX.y * 0.3)) * k;
	}
	tone = COLOR.rgb;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(wn);
	if (!FRONT_FACING && !fish) { n = -n; }
	float up = n.y * 0.5 + 0.5;
	vec3 light = mix(vec3(0.16, 0.3, 0.36), vec3(0.95, 1.35, 1.4), up * up);
	// mottled skin and soft bands, so growth close to the glass isn't one flat colour
	float mott = 1.0;
	if (!fish) {
		vec3 q = wp * 17.0;
		mott = 0.72 + 0.28 * sin(q.x + sin(q.y * 1.3)) * sin(q.z * 1.1 + sin(q.x * 0.7)) + 0.16 * sin(wp.y * 46.0 + sin(q.x) * 1.5);
		mott = mix(mott, 0.75, smoothstep(5.0, 16.0, distance(wp, CAMERA_POSITION_WORLD)));
	}
	ALBEDO = sea_fade(tone * light * mott * 0.62, wp - CAMERA_POSITION_WORLD);
}
