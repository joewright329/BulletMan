shader_type sky;
// Black space with crisp pixel stars and a faint band of galaxy.

uniform float star_density = 0.0025;
uniform vec3 galaxy_tint : source_color = vec3(0.25, 0.18, 0.35);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 cell = floor(d * 400.0);
	float h = hash(cell);
	float star = step(1.0 - star_density, h);
	float bright = 0.5 + 0.5 * hash(cell + 7.0);
	float band = exp(-pow(d.y * 3.0 + d.x * 0.8, 2.0) * 2.0);
	COLOR = galaxy_tint * band * 0.35 + vec3(star * bright * 1.6);
}
