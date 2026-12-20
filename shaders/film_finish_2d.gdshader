// Film-style finish drawn over the finished 3D view (scripts/art/film_fx.gd puts it on a
// CanvasLayer under the HUD): sharpening, subtle film grain and a soft vignette.
// A screen shader on the 2D side, because a 3D screen quad only sees the screen as it was
// before see-through things (smoke, dust, splashes, water) were drawn, and painted over them.
// Camera motion blur needs depth, so it stays on the 3D quad (film_finish.gdshader).
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

uniform float sharpen = 0.2;      // 0 = off
uniform float grain = 0.03;       // 0 = off
uniform float vignette = 0.15;    // 0 = off
uniform float seed = 0.0;         // changes every frame, so the grain moves

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 col = texture(screen_tex, uv).rgb;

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
	float r = length((uv - 0.5) * vec2(px.y / px.x, 1.0));
	col *= 1.0 - vignette * smoothstep(0.45, 1.1, r);

	// Film grain: fine, moving, strongest in the mid-tones, faint in blacks and highlights.
	if (grain > 0.0) {
		float l = clamp(dot(col, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
		float g = hash(FRAGCOORD.xy + fract(seed) * 517.0) - 0.5;
		col += g * grain * (0.35 + 4.0 * l * (1.0 - l));
	}

	COLOR = vec4(col, 1.0);
}
