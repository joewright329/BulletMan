extends RefCounted
## Makes BulletMan's small pixel-art textures in code, from a few palette colours.
## Every texture is our own (no outside assets) and costs nothing to download.
## Usage: var PT = preload("res://scripts/art/pixel_tex.gd"); PT.sand(colours, seed)

const SIZE := 32

const WorldShader := preload("res://shaders/retro_world.gdshader")


## House style: true = rich (smooth, bump-mapped, Joe's pick 2026-12-18),
## false = the original crisp pixel look.
const RICH := true
const RichShader := preload("res://shaders/rich_world.gdshader")
static var _rich_cache := {}


## A world material: texture mapped in world space, with an optional tint.
static func material(tex: Texture2D, metres_per_tile := 2.0, tint := Color.WHITE, rim := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if RICH:
		var pair := rich(tex)
		m.shader = RichShader
		m.set_shader_parameter("albedo_tex", pair[0])
		m.set_shader_parameter("normal_tex", pair[1])
	else:
		m.shader = WorldShader
		m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("metres_per_tile", metres_per_tile)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("rim_strength", rim)
	return m


## The rich version of a small texture: upscaled smoothly, with fine grain
## added, plus a bump (normal) map made from it. Cached per texture.
static func rich(tex: Texture2D) -> Array:
	var key := tex.get_instance_id()
	if _rich_cache.has(key):
		return _rich_cache[key]
	var img: Image = tex.get_image().duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width() * 4
	var h: int = img.get_height() * 4
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	for y in h:
		for x in w:
			var c: Color = img.get_pixel(x, y)
			var g := rng.randf_range(-0.035, 0.035)
			img.set_pixel(x, y, Color(c.r + g, c.g + g, c.b + g, c.a))
	var nimg: Image = img.duplicate()
	nimg.bump_map_to_normal_map(5.0)
	nimg.generate_mipmaps()
	img.generate_mipmaps()
	var pair := [ImageTexture.create_from_image(img), ImageTexture.create_from_image(nimg)]
	_rich_cache[key] = pair
	return pair


static func _finish(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _pick(cols: Array, t: float) -> Color:
	var i := clampi(int(t * cols.size()), 0, cols.size() - 1)
	return cols[i]


## Rippled sand: soft wind lines plus speckle. cols: dark to light.
static func sand(cols: Array, seed := 1) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var ripple := 0.5 + 0.5 * sin((y + 2.0 * sin(x * TAU / SIZE)) * TAU / 8.0)
			var t := 0.3 + 0.35 * ripple + rng.randf_range(-0.12, 0.12)
			img.set_pixel(x, y, _pick(cols, clampf(t, 0.0, 0.999)))
	return _finish(img)


## Sandstone blocks: staggered courses with dark mortar and chipped faces.
static func blocks(cols: Array, mortar: Color, seed := 2) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var course := 8
	var length := 16
	for y in SIZE:
		var row := y / course
		var offset := (length / 2) * (row % 2)
		for x in SIZE:
			var bx := (x + offset) % length
			var by := y % course
			if by == 0 or bx == 0:
				img.set_pixel(x, y, mortar)
				continue
			# Light from top-left: brighter top edge, darker bottom edge.
			var t := 0.5 + rng.randf_range(-0.1, 0.1)
			if by == 1:
				t += 0.25
			elif by == course - 1:
				t -= 0.25
			# Each block gets its own slight shade.
			var block_id := row * 7 + (x + offset) / length
			t += 0.15 * sin(block_id * 12.9898)
			img.set_pixel(x, y, _pick(cols, clampf(t, 0.0, 0.999)))
	return _finish(img)


## Rough plaster or packed earth: blotchy, with a few cracks.
static func plaster(cols: Array, crack: Color, seed := 3) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.12
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			# Sample on a torus so the texture tiles without seams.
			var a := x * TAU / SIZE
			var b := y * TAU / SIZE
			var n := noise.get_noise_3d(cos(a) * 5.0, sin(a) * 5.0, b * 5.0 / TAU * 6.0)
			var t := 0.5 + 0.45 * n + rng.randf_range(-0.06, 0.06)
			img.set_pixel(x, y, _pick(cols, clampf(t, 0.0, 0.999)))
	# A couple of wandering cracks.
	for c in 1:
		var p := Vector2i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
		for step in 14:
			img.set_pixelv(Vector2i(posmod(p.x, SIZE), posmod(p.y, SIZE)), crack)
			p += Vector2i(rng.randi_range(-1, 1), 1)
	return _finish(img)


## Weathered wooden planks (vertical boards).
static func planks(cols: Array, gap: Color, seed := 4) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var board := x / 8
			if x % 8 == 0:
				img.set_pixel(x, y, gap)
				continue
			var grain := 0.5 + 0.3 * sin((y * 0.6 + board * 3.1) + 1.5 * sin(x * 0.9))
			var t := grain + 0.1 * sin(board * 4.7) + rng.randf_range(-0.08, 0.08)
			img.set_pixel(x, y, _pick(cols, clampf(t, 0.0, 0.999)))
	return _finish(img)


## Painted metal with rivets along the edges.
static func metal(cols: Array, rivet: Color, seed := 5) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var t := 0.55 + rng.randf_range(-0.12, 0.12)
			if x % 16 == 0 or y % 16 == 0:
				t = 0.1
			elif x % 16 == 1 or y % 16 == 1:
				t += 0.3
			img.set_pixel(x, y, _pick(cols, clampf(t, 0.0, 0.999)))
	for y in [3, 12, 19, 28]:
		for x in [3, 12, 19, 28]:
			if (x % 16 == 3 or x % 16 == 12) and (y % 16 == 3 or y % 16 == 12):
				img.set_pixel(x, y, rivet)
	return _finish(img)


## Metal floor grating: a grid of dark holes in a lighter frame.
static func grate(cols: Array, hole: Color, seed := 6) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			if x % 4 != 0 and y % 4 != 0 and (x % 4 != 3 and y % 4 != 3):
				img.set_pixel(x, y, hole)
			else:
				var t := 0.55 + rng.randf_range(-0.2, 0.2)
				img.set_pixel(x, y, _pick(cols, clampf(t, 0.0, 0.999)))
	return _finish(img)


## Riveted hull panels with rust streaks running down from the seams.
static func hull(cols: Array, rust: Color, seed := 7) -> ImageTexture:
	var img := metal(cols, cols[0].darkened(0.4), seed).get_image()
	img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for streak in 5:
		var x := rng.randi_range(0, SIZE - 1)
		var y0: int = [2, 18][rng.randi() % 2]
		for y in range(y0, mini(y0 + rng.randi_range(4, 12), SIZE)):
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(rust, 0.6))
	return _finish(img)


## Black and yellow hazard stripes.
static func hazard(seed := 8) -> ImageTexture:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			img.set_pixel(x, y, Color("d8a81c") if ((x + y) / 8) % 2 == 0 else Color("1c1c1c"))
	return _finish(img)
