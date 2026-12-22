// The view out of the Head Office windows (graphics swarm, 2026-12-22): the same sky and city
// panorama the roof sees (assets/textures/sky/office.jpg), looked up by the direction you look
// in, so the city stays far away behind the glass and slides past the frames as you walk.
// mirror: the outside face of a window: dark glass with the sky reflected in it.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;

uniform sampler2D view_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float energy = 1.6;
uniform float base_y = 1.4;        // bottom of the lowest window strip
uniform float strip_h = 1.6;       // height of a window strip
uniform float level_h = 4.5;       // floor-to-floor height (strips repeat upstairs)
uniform bool mirror = false;

varying vec3 wp;
varying vec3 wn;

vec2 dir_uv(vec3 d) {
	float e = asin(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);
	return vec2(atan(d.x, -d.z) / TAU + 0.5, clamp(0.5 - 0.5 * e, 0.01, 0.99));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 d = normalize(wp - CAMERA_POSITION_WORLD);
	float along = abs(wn.x) > 0.5 ? wp.z : wp.x;
	float local = clamp(mod(wp.y - base_y, level_h) / strip_h, 0.0, 1.0);
	float facing = abs(dot(d, wn));
	if (mirror) {
		float pane = floor(along / 1.5);
		vec3 tilt = vec3(fract(pane * 0.37) - 0.5, fract(pane * 0.61) - 0.5, fract(pane * 0.83) - 0.5) * 0.05;
		vec3 r = normalize(reflect(d, wn) + tilt);
		vec3 c = textureLod(view_tex, dir_uv(r), 1.5).rgb;
		ALBEDO = c * mix(0.32, 0.85, pow(1.0 - facing, 3.0)) * vec3(0.86, 0.95, 1.0) + vec3(0.012, 0.016, 0.02);
	} else {
		// atan jumps once round the back: take the mip level by hand so no seam line shows
		float px = length(fwidth(d));
		vec3 c = textureLod(view_tex, dir_uv(d), clamp(log2(max(px * 4096.0 / TAU, 1.0)), 0.0, 6.0)).rgb;
		float dust = smoothstep(0.30, 0.0, local) * 0.14 + 0.02;
		c = mix(c, vec3(0.62, 0.63, 0.62), dust);
		ALBEDO = c * energy * mix(0.72, 1.0, smoothstep(0.02, 0.35, facing));
	}
}
