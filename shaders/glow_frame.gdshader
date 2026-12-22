shader_type spatial;
// Metal frames and channels round lit parts (scripts/art/screens.gd). CUSTOM0.xyz = how far to
// sink out of the way at a distance: a channel a few cm wide is smaller than a pixel there,
// and would chop the light it holds into crawling dots.
render_mode cull_back;

varying vec3 world;

void vertex() {
	world = VERTEX;
	VERTEX += CUSTOM0.xyz * smoothstep(7.0, 13.0, distance(CAMERA_POSITION_WORLD, VERTEX));
}

void fragment() {
	float n = sin(world.x * 7.1 + world.y * 5.3) * sin(world.z * 6.3 - world.y * 3.7);
	ALBEDO = vec3(0.17, 0.176, 0.19) * (0.92 + 0.12 * n);
	METALLIC = 0.35;
	ROUGHNESS = 0.5 + 0.08 * n;
	SPECULAR = 0.4;
}
