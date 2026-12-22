shader_type spatial;
// The planet and moon outside Orbital Station (wave 2, 2026-12-22): lit by their own sun
// direction (so there is always a day side, a soft dusk line and a night side), with clouds
// held under white. eclipse 0..1 follows the map's twist: the day side goes out.
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D map_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 map_scale = vec2(1.0);
uniform vec3 to_sun = vec3(-0.8, 0.6, -0.25);
uniform float energy = 0.8;
uniform float eclipse : hint_range(0.0, 1.0) = 0.0;
uniform float air : hint_range(0.0, 1.0) = 1.0;   // 0 for the airless moon
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 wn;
varying vec3 wp;

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 l = normalize(to_sun);
	vec3 c = texture(map_tex, UV * map_scale).rgb;
	float lum = dot(c, vec3(0.3, 0.5, 0.2));
	// finer cloud texture from the same picture, only where it is already cloudy
	float fine = dot(texture(map_tex, UV * map_scale * 6.0 + vec2(0.37, 0.11)).rgb, vec3(0.33));
	c *= mix(1.0, 0.7 + fine * 0.9, smoothstep(0.15, 0.7, lum) * 0.6 * air);
	c = mix(c, c / (1.0 + 0.9 * lum), air);                  // white clouds keep their shape
	c += vec3(0.010, 0.028, 0.065) * air * (1.0 - smoothstep(0.02, 0.2, lum));   // blue seas
	float nl = dot(n, l);
	float day = smoothstep(-0.06, 0.55, nl) * (1.0 - eclipse);
	vec3 dusk = mix(vec3(1.0, 0.45, 0.22), vec3(1.0), smoothstep(0.0, 0.35, nl));
	float edge = 1.0 - max(dot(n, v), 0.0);
	c = c * tint * day * mix(vec3(1.0), dusk, air) * energy;
	c = mix(c, vec3(0.22, 0.48, 1.0) * day * 0.75, air * pow(edge, 3.0) * 0.8);
	ALBEDO = c + vec3(0.002, 0.004, 0.009);
}
