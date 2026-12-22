// Clear partition glass for Head Office (graphics swarm, 2026-12-22): nearly invisible face on,
// picking up the sky and windows at a slant, with fine joints between the sheets and two thin
// etched lines close up, so you can tell a pane is there. Never tints or hides a fighter behind it.
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D view_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float base_y = 1.2;
uniform float level_h = 4.5;
uniform float line_a = 0.30;    // etched lines, metres above the sill
uniform float line_b = 0.34;
uniform float sheet_w = 1.5;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hair(float x, float w, float px) {
	float ww = max(w, px);
	return (1.0 - smoothstep(ww * 0.5, ww * 0.5 + px, abs(x))) * w / ww;
}

void fragment() {
	vec3 d = normalize(wp - CAMERA_POSITION_WORLD);
	float along = abs(wn.x) > 0.5 ? wp.z : wp.x;
	float h = mod(wp.y - base_y, level_h);
	float facing = abs(dot(d, wn));
	float fres = 0.03 + 0.55 * pow(1.0 - facing, 4.0);
	vec3 r = reflect(d, wn);
	float e = asin(clamp(r.y, -1.0, 1.0)) / (PI * 0.5);
	vec3 sky = textureLod(view_tex, vec2(atan(r.x, -r.z) / TAU + 0.5, clamp(0.5 - 0.5 * e, 0.01, 0.99)), 5.0).rgb;
	// a broad soft sheen that slides over the pane as you move
	float s = along * 0.35 + h * 0.5 + d.x * 1.3 + d.z * 1.3;
	float sheen = smoothstep(0.75, 1.0, sin(s * 2.2)) * 0.05;
	float px = length(fwidth(wp)) * 0.7;
	float j = abs(fract(along / sheet_w) - 0.5) * sheet_w - 0.5 * sheet_w;
	float joint = hair(j, 0.008, px);
	float etched = hair(h - line_a, 0.012, px) + hair(h - line_b, 0.012, px);
	float fade = 1.0 - smoothstep(4.0, 11.0, distance(wp, CAMERA_POSITION_WORLD));
	vec3 c = sky * vec3(0.55, 0.60, 0.60);
	float a = min(fres + sheen, 0.5);
	c = mix(c, vec3(0.62, 0.68, 0.68), etched * 0.8 * fade);
	a = mix(a, 0.15, etched * fade);
	c = mix(c, vec3(0.12, 0.20, 0.19), joint * fade);
	a = mix(a, 0.4, joint * fade);
	ALBEDO = c;
	ALPHA = a;
}
