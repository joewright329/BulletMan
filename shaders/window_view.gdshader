// The view out of the Head Office windows (levelling pass, 2026-12-19): a hazy grey city
// photo (Meshy) mapped in world space along the window strips, in place of blank white glow.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D view_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile_w = 7.0;        // metres of window per copy of the photo
uniform float base_y = 1.4;        // bottom of the lowest window strip
uniform float strip_h = 1.6;       // height of a window strip
uniform float level_h = 4.5;       // floor-to-floor height (strips repeat upstairs)
uniform float v_from = 0.22;       // part of the photo shown, top to bottom
uniform float v_to = 0.92;
uniform float energy = 0.95;
uniform vec4 dirt : source_color = vec4(0.86, 0.88, 0.84, 1.0);

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float along = abs(wn.x) > 0.5 ? wp.z : wp.x;
	float local = clamp(mod(wp.y - base_y, level_h) / strip_h, 0.0, 1.0);
	vec2 uv = vec2(along / tile_w, mix(v_to, v_from, local));
	vec3 c = texture(view_tex, uv).rgb;
	// grime gathers low on the glass
	float g = smoothstep(0.35, 0.0, local) * 0.25;
	ALBEDO = c * dirt.rgb * energy * (1.0 - g);
}
