extends RefCounted
## Textures and materials shared by the effects (blood, explosions, muzzle flashes, paint).
## Made in code once and cached, or small pictures in assets/fx made by
## tools/fx_flipbooks/combat_textures.py.

const Gfx := preload("res://scripts/gfx.gd")   # effects amount (graphics setting)

static var _cache := {}


static func _noise(seed: int, freq: float, octaves := 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n


## A picture from assets/fx, by name.
static func img(name: String) -> Texture2D:
	return load("res://assets/fx/%s.png" % name)


## A soft round puff with a ragged, cloudy edge (smoke, dust, mist). White, alpha only.
static func puff(seed := 1) -> Texture2D:
	var key := "puff%d" % seed
	if _cache.has(key):
		return _cache[key]
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := _noise(seed, 0.09)
	for y in s:
		for x in s:
			var d := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5).length() / (s * 0.5)
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf(1.0 - d * (1.05 - v * 0.45), 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			var shade := 0.78 + v * 0.22
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	img.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A billowing flame ball: big soft lumps, bright folds and gentle creases, soft edge.
## Grey-scale, so the particles' colour ramp gives it its colour.
static func fire(seed := 3) -> Texture2D:
	var key := "fire%d" % seed
	if _cache.has(key):
		return _cache[key]
	var s := 96
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := _noise(seed, 0.035, 4)
	for y in s:
		for x in s:
			var p := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5) / (s * 0.5)
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var d := p.length() * (1.25 - v * 0.5)
			var a := clampf((1.0 - d) * 1.8, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			var b := clampf(0.62 + (v - 0.5) * 0.9 + (1.0 - d) * 0.25, 0.0, 1.0)
			img.set_pixel(x, y, Color(b, b, b, a))
	img.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A wet splat: a thick blob, arms that end in beads, flung drops. Grey, tinted by its
## user. splat_n is the same splat's surface, so it catches the light like liquid.
static func splat(seed := 11, _size := 128) -> Texture2D:
	return img("splat%d" % (seed % 4))


static func splat_n(seed := 11) -> Texture2D:
	return img("splat%d_n" % (seed % 4))


## Wet or glossy, for decals: low roughness, no metal.
static func gloss(rough := 0.16) -> Texture2D:
	var key := "gloss%.2f" % rough
	if not _cache.has(key):
		var g := Image.create(4, 4, false, Image.FORMAT_RGB8)
		g.fill(Color(1.0, rough, 0.0))
		_cache[key] = ImageTexture.create_from_image(g)
	return _cache[key]


## Dresses a decal as a wet splat: thick edges that catch the light.
static func wet(dc: Decal, pick: int) -> void:
	dc.texture_albedo = splat(pick)
	dc.texture_normal = splat_n(pick)
	dc.texture_orm = gloss(0.5)   # damp; any shinier and the sky washes its colour out
	dc.normal_fade = 0.25   # the surface it landed on, not smeared down the sides of things


## A thin bright ring with a soft tail inside it: a blast's shock front.
static func ring() -> Texture2D:
	if _cache.has("ring"):
		return _cache["ring"]
	var s := 128
	var im := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := _noise(31, 0.05)
	for y in s:
		for x in s:
			var r := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5).length() / (s * 0.5)
			var a := smoothstep(0.5, 0.9, r) * (1.0 - smoothstep(0.9, 0.98, r))
			im.set_pixel(x, y, Color(1, 1, 1, a * a * (0.75 + 0.5 * n.get_noise_2d(x, y))))
	im.generate_mipmaps()
	_cache["ring"] = ImageTexture.create_from_image(im)
	return _cache["ring"]


## A billboard material for particles: unshaded (fire, flashes) or lit (smoke, dust).
## additive for glowing things.
static func particle_mat(tex: Texture2D, lit := false, additive := false) -> StandardMaterial3D:
	var key := "pm%d_%s_%s" % [tex.get_instance_id(), lit, additive]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if lit:
		m.roughness = 1.0
		m.disable_receive_shadows = true
		m.proximity_fade_enabled = true   # soft where a puff meets a wall or the floor
		m.proximity_fade_distance = 0.2
	_cache[key] = m
	return m


## Dust, dirt or grey gun smoke: the smoke flipbook in one colour (alpha = how thick),
## lit by the map. glow lifts it a little so it stays the colour of what it came off.
static func dust_mat(col: Color, glow := 0.48) -> StandardMaterial3D:
	col = Color(snappedf(col.r, 0.04), snappedf(col.g, 0.04), snappedf(col.b, 0.04), snappedf(col.a, 0.05))
	var key := "dust%s_%.2f" % [col.to_html(), glow]
	if _cache.has(key):
		return _cache[key]
	var m: StandardMaterial3D = flipbook_mat("smoke", true).duplicate()
	m.albedo_color = col
	m.proximity_fade_distance = 0.2
	m.backlight = Color(col.r, col.g, col.b) * 0.3
	m.emission_enabled = glow > 0.0
	m.emission = Color(col.r, col.g, col.b) * glow
	_cache[key] = m
	return m


## Solid lit bits in one colour (stone chips, splinters, clods of dirt).
static func bit_mat(col: Color, rough := 0.9) -> StandardMaterial3D:
	col = Color(snappedf(col.r, 0.04), snappedf(col.g, 0.04), snappedf(col.b, 0.04))
	var key := "bit%s_%.1f" % [col.to_html(), rough]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	_cache[key] = m
	return m


## A billboard material that plays a rendered flipbook (assets/fx/<name>.png, 6 x 6
## frames, made by tools/fx_flipbooks/volume_flipbook.py) once over each particle's
## life. Set the particles' anim_speed_min/max to 1.0. lit: takes the scene's light (smoke).
static func flipbook_mat(name: String, lit := false) -> StandardMaterial3D:
	var key := "fb_%s_%s" % [name, lit]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/fx/%s.png" % name)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.particles_anim_h_frames = 6
	m.particles_anim_v_frames = 6
	m.particles_anim_loop = false
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.proximity_fade_enabled = true   # soft where it meets floors and walls, no hard cut lines
	m.proximity_fade_distance = 0.8
	if lit:
		m.roughness = 1.0
		m.disable_receive_shadows = true
		m.backlight_enabled = true   # light through the thin edges of the smoke
		m.backlight = Color(0.35, 0.35, 0.35)
	_cache[key] = m
	return m


## An additive picture that lights up the screen for a blink (muzzle flashes, glints).
static func flash_mat(name: String, col: Color, billboard: bool) -> StandardMaterial3D:
	var key := "flash%s_%s_%s" % [name, col, billboard]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = img(name)
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_cache[key] = m
	return m


## The same pictures without their fire colours: white-hot in the middle, col outside.
static func shield_mat(name: String, col: Color) -> StandardMaterial3D:
	var key := "shield%s_%s" % [name, col]
	if not _cache.has(key):
		var im := img(name).get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		var glow := Color(col.r, col.g, col.b)
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)   # red is how hot it is
				var hot := glow.lerp(Color.WHITE, c.b)
				im.set_pixel(x, y, Color(hot.r, hot.g, hot.b, c.a * c.r))
		var m: StandardMaterial3D = flash_mat(name, Color.WHITE, true).duplicate()
		m.albedo_texture = ImageTexture.create_from_image(im)
		_cache[key] = m
	return _cache[key]


## A solid, unshaded, vertex-coloured material (sparks, embers, glowing bits).
static func glow_mat() -> StandardMaterial3D:
	if _cache.has("glow"):
		return _cache["glow"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cache["glow"] = m
	return m


## A colour ramp from a list of [offset, colour] pairs.
static func ramp(stops: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s): return float(s[0])))
	g.colors = PackedColorArray(stops.map(func(s): return s[1]))
	return g


## A size curve from [offset, value] pairs.
static func curve(points: Array) -> Curve:
	var c := Curve.new()
	for pt in points:
		c.add_point(Vector2(pt[0], pt[1]))
	return c


## A one-shot particle burst that frees itself. Returns it so callers can tweak it
## before it starts (it starts on the next frame).
static func burst(parent: Node, pos: Vector3, mesh: Mesh, mat: Material, count: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = Gfx.count(count)
	p.lifetime = life
	p.mesh = mesh
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	parent.add_child(p)
	p.global_position = pos
	p.set_deferred("emitting", true)
	p.get_tree().create_timer(life * 1.6 + 0.3).timeout.connect(p.queue_free)
	return p


static func quad(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	return q


## A spark: a needle, long along Y and pointed at both ends; with particle_flag_align_y
## it points the way it flies. The fat end leads.
static func streak(width: float, length: float) -> Mesh:
	var key := "streak%.3f_%.3f" % [width, length]
	if not _cache.has(key):
		var w := width * 0.5
		_cache[key] = _gem([Vector3(0, length * 0.5, 0), Vector3(0, -length * 0.5, 0)],
				[Vector3(w, length * 0.2, 0), Vector3(0, length * 0.2, w), Vector3(-w, length * 0.2, 0), Vector3(0, length * 0.2, -w)])
	return _cache[key]


## A broken chip about 1 m across (scale it down): uneven corners and flat faces, not a cube.
static func chip(seed := 0) -> Mesh:
	var key := "chip%d" % (seed % 5)
	if not _cache.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 40 + seed % 5
		var belt := []
		for i in 5:
			var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 5.0
			belt.append(Vector3(cos(a), rng.randf_range(-0.25, 0.25), sin(a) * 0.75) * rng.randf_range(0.36, 0.55))
		belt.reverse()
		_cache[key] = _gem([Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.2, 0.4), 0.05), Vector3(0.05, rng.randf_range(-0.35, -0.2), rng.randf_range(-0.2, 0.2))], belt)
	return _cache[key]


## Two points joined to a belt of corners, with flat faces.
static func _gem(tips: Array, belt: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in belt.size():
		var a: Vector3 = belt[i]
		var b: Vector3 = belt[(i + 1) % belt.size()]
		for tri in [[tips[0], a, b], [tips[1], b, a]]:
			var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			if n.dot((tri[0] + tri[1] + tri[2]) / 3.0) < 0.0:
				n = -n
				tri.reverse()
			for v in tri:
				st.set_normal(n)
				st.add_vertex(v)
	return st.commit()


## A drop of liquid, long along Y (stretched with speed when particle_flag_align_y is on).
static func drop(width: float, length: float) -> Mesh:
	var key := "drop%.3f_%.3f" % [width, length]
	if _cache.has(key):
		return _cache[key]
	var c := CapsuleMesh.new()
	c.radius = width * 0.5
	c.height = maxf(length, width * 1.01)
	c.radial_segments = 6
	c.rings = 2
	_cache[key] = c
	return c
