shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The light over a pad (graphics swarm, 2026-12-22): a soft column that joins the pad to
// what floats over it, thin rings climbing it, and a halo on the pad. One mesh, one draw
// call, only adds light (never hides anyone), and fades out as the camera walks into it.
// UV = around / across, UV2.x = 0 column, 1 climbing ring, 2 flat halo, UV2.y = ring phase.

uniform sampler2D wear_noise : filter_linear_mipmap, repeat_enable;
// per pad, so that every pad shares one material and the renderer can draw them together
instance uniform vec3 tint : source_color = vec3(0.7, 0.9, 1.0);
instance uniform float strength = 1.0;
instance uniform float power = 1.0;
uniform float climb = 1.0;       // metres the rings climb
uniform float speed = 0.28;
uniform float wrap = 2.0;        // noise repeats round the column
uniform float swirl = 0.0;
uniform float soft_edge = 1.0;   // 1 = the column's sides melt away
uniform float near_fade = 1.0;
uniform float far_reach = 0.0;   // 1 = seen from further off (objectives, teleporters)

varying float kind;
varying float t;

void vertex() {
	kind = UV2.x;
	t = fract(TIME * speed + UV2.y);
	if (kind > 0.5 && kind < 1.5) { VERTEX.y += t * climb; }
}

void fragment() {
	float a = 0.0;
	if (kind < 0.5) {
		float facing = abs(dot(normalize(NORMAL), VIEW));
		float side = mix(1.0, facing * facing, soft_edge);
		float s1 = texture(wear_noise, vec2(UV.x * wrap + UV.y * swirl, UV.y * 0.35 - TIME * speed * 0.6)).r;
		float s2 = texture(wear_noise, vec2(UV.x * wrap * 2.0 - UV.y * swirl, UV.y * 0.2 - TIME * speed * 1.1 + 0.4)).g;
		a = side * pow(max(0.0, 1.0 - UV.y), 1.6) * (0.25 + 1.1 * s1 * s2);
	} else if (kind < 1.5) {
		float x = max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0));
		a = x * x * 1.6 * smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.45, 1.0, t));
	} else {
		float arc = 0.55 + 0.45 * smoothstep(0.2, 0.8, sin(UV.x * 18.85 + TIME * 1.6));
		float x = max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0));
		a = x * x * arc;
	}
	float d = length(VERTEX);
	a *= mix(1.0, smoothstep(0.5, 2.2, d), near_fade) * (1.0 - smoothstep(18.0, mix(35.0, 60.0, step(1.0, far_reach)), d));
	ALBEDO = tint * strength * power * a;
}
