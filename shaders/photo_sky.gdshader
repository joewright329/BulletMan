// Photo skies (next-round upgrade 2, 2026-12-19): a Meshy sky panorama with the map's far
// horizon in it, wrapped round the map. The photo is stored mirrored side by side, so it
// wraps with no seam. horizon_v is where the horizon sits in the photo (0 top, 1 bottom).
shader_type sky;

uniform sampler2D sky_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float horizon_v = 0.5;
uniform float energy = 1.0;
uniform float turns = 1.0;      // how many times the panorama goes round
uniform vec4 tint : source_color = vec4(1.0);

void sky() {
	vec3 d = normalize(EYEDIR);
	float u = atan(d.x, -d.z) / TAU + 0.5;
	float e = asin(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);   // -1 below .. 1 straight up
	float v = e >= 0.0 ? horizon_v * (1.0 - e) : horizon_v + (1.0 - horizon_v) * (-e);
	vec3 c = textureLod(sky_tex, vec2(u * turns, clamp(v, 0.002, 0.998)), 0.0).rgb;
	COLOR = c * tint.rgb * energy;
}
