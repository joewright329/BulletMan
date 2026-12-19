// Film-style finish for the 3D view (scripts/art/film_fx.gd puts it on the camera):
// sharpening, subtle film grain, a soft vignette and optional camera motion blur.
// A full-screen quad drawn last; the HUD is a CanvasLayer, so it stays crisp.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, skip_vertex_transform, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform float sharpen = 0.2;      // 0 = off
uniform float grain = 0.03;       // 0 = off
uniform float vignette = 0.15;    // 0 = off
uniform float blur = 0.0;         // camera motion blur: share of the frame's movement, 0 = off
uniform int blur_samples = 8;
uniform mat4 prev_view;           // last frame's world -> view (camera transform, inverted)
uniform float seed = 0.0;         // changes every frame, so the grain moves

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);   // QuadMesh 2 x 2: covers the screen at the near plane
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 col = texture(screen_tex, uv).rgb;

	// Camera motion blur: rebuild each pixel's world position from depth, see where it was
	// on screen last frame, and smear along that path. Skips anything under 1.2 m away,
	// so the first-person gun and hands stay sharp.
	if (blur > 0.0) {
		float depth = texture(depth_tex, uv).r;
		vec4 view = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, depth, 1.0);
		view.xyz /= view.w;
		if (-view.z > 1.2) {
			vec4 world = INV_VIEW_MATRIX * vec4(view.xyz, 1.0);
			vec4 clip = PROJECTION_MATRIX * (prev_view * world);
			vec2 prev_uv = (clip.xy / clip.w) * 0.5 + 0.5;
			vec2 vel = (uv - prev_uv) * blur;
			float len = length(vel);
			if (len > 0.04) {
				vel *= 0.04 / len;   // cap the smear (fast flicks, respawns)
			}
			if (len * VIEWPORT_SIZE.x > 1.0) {
				vec3 acc = col;
				float jitter = hash(FRAGCOORD.xy + seed) - 0.5;
				for (int i = 1; i <= blur_samples; i++) {
					float t = (float(i) + jitter) / float(blur_samples) - 0.5;
					acc += texture(screen_tex, clamp(uv + vel * t, vec2(0.0), vec2(1.0))).rgb;
				}
				col = acc / float(blur_samples + 1);
			}
		}
	}

	// Sharpen: lift each pixel away from the average of its neighbours (soft unsharp mask).
	if (sharpen > 0.0) {
		vec3 n = texture(screen_tex, uv + vec2(0.0, -px.y)).rgb;
		vec3 s = texture(screen_tex, uv + vec2(0.0, px.y)).rgb;
		vec3 e = texture(screen_tex, uv + vec2(px.x, 0.0)).rgb;
		vec3 w = texture(screen_tex, uv + vec2(-px.x, 0.0)).rgb;
		vec3 avg = (n + s + e + w) * 0.25;
		col = max(col + (col - avg) * sharpen, vec3(0.0));
	}

	// Vignette: corners slightly darker.
	float r = length((uv - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0));
	col *= 1.0 - vignette * smoothstep(0.45, 1.1, r);

	// Film grain: fine, moving, strongest in the mid-tones, faint in blacks and highlights.
	if (grain > 0.0) {
		float l = clamp(dot(col, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
		float g = hash(FRAGCOORD.xy + fract(seed) * 517.0) - 0.5;
		col += g * grain * (0.35 + 4.0 * l * (1.0 - l));
	}

	ALBEDO = col;
}
