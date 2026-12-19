extends RefCounted
## Textures and materials shared by the effects (blood, explosions, muzzle flashes, paint).
## All made in code once and cached, so effects cost nothing to load.

const Gfx := preload("res://scripts/gfx.gd")   # effects amount (graphics setting)

static var _cache := {}


static func _noise(seed: int, freq: float, octaves := 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n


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


## A muzzle flash seen from the front: hot centre and 5 to 7 uneven spikes.
static func star(seed := 5) -> Texture2D:
	var key := "star%d" % seed
	if _cache.has(key):
		return _cache[key]
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var spikes := []
	for i in rng.randi_range(5, 7):
		spikes.append([TAU * (i + rng.randf_range(-0.2, 0.2)) / 6.0, rng.randf_range(0.6, 1.0), rng.randf_range(0.12, 0.22)])
	for y in s:
		for x in s:
			var p := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5) / (s * 0.5)
			var r := p.length()
			var a := clampf(1.0 - r * 2.2, 0.0, 1.0)
			var ang := p.angle()
			for sp in spikes:
				var da := absf(wrapf(ang - sp[0], -PI, PI))
				var w: float = sp[2] * (1.0 - r / sp[1])
				if w > 0.0 and da < w:
					a = maxf(a, (1.0 - da / w) * (1.0 - r / sp[1]))
			var hot := clampf(1.0 - r * 3.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.8 + hot * 0.2, 0.5 + hot * 0.5, clampf(a * 1.5, 0.0, 1.0)))
	img.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A muzzle flash seen from the side: a flame tongue, base at the bottom (UV y = 1).
static func tongue(seed := 7) -> Texture2D:
	var key := "tongue%d" % seed
	if _cache.has(key):
		return _cache[key]
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n := _noise(seed, 0.15, 3)
	for y in h:
		for x in w:
			var t := 1.0 - float(y) / h          # 0 at the base, 1 at the tip
			var half := 0.5 * (1.0 - t) * (0.75 + 0.5 * (n.get_noise_2d(x, y) * 0.5 + 0.5))
			var dx := absf(x - w * 0.5 + 0.5) / (w * 0.5)
			var a := clampf((half - dx) * 4.0, 0.0, 1.0)
			var hot := clampf(1.0 - dx * 3.0 - t * 1.2, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.7 + hot * 0.3, 0.35 + hot * 0.65, a))
	img.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A wet splat: a thick blob, ragged lobes, a few flung drops and streaks. Grey, tinted.
## dir_streaks > 0 throws drops one way (shots that hit at an angle).
static func splat(seed := 11, size := 128) -> Texture2D:
	var key := "splat%d_%d" % [seed, size]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := _noise(seed, 3.0 / size * 4.0, 3)
	var c := size * 0.5
	# Blobs: a main body, lobes round it, then flung drops further out.
	var blobs: Array = [[c, c, size * 0.2]]
	for i in 10:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.12, 0.26) * size
		blobs.append([c + cos(a) * d, c + sin(a) * d, rng.randf_range(0.05, 0.1) * size])
	for i in 18:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.3, 0.47) * size
		blobs.append([c + cos(a) * d, c + sin(a) * d, rng.randf_range(0.012, 0.03) * size])
	# Streaks: rows of shrinking drops flung outwards.
	for i in 5:
		var a := rng.randf() * TAU
		var r0 := rng.randf_range(0.18, 0.25) * size
		for k in 6:
			var d := r0 + k * size * 0.035
			blobs.append([c + cos(a) * d, c + sin(a) * d, (0.035 - k * 0.005) * size])
	var field := PackedFloat32Array()
	field.resize(size * size)
	for b in blobs:
		var r: float = b[2]
		for y in range(maxi(0, int(b[1] - r - 1)), mini(size, int(b[1] + r + 2))):
			for x in range(maxi(0, int(b[0] - r - 1)), mini(size, int(b[0] + r + 2))):
				var f: float = 1.0 - Vector2(x - b[0], y - b[1]).length() / r
				if f > field[y * size + x]:
					field[y * size + x] = f
	for y in size:
		for x in size:
			var f0 := field[y * size + x]
			if f0 <= 0.0:
				continue
			var f := f0 + n.get_noise_2d(x, y) * 0.12
			if f <= 0.0:
				continue
			var edge := clampf(f * 6.0, 0.0, 1.0)
			# Thicker (darker) in the middle, a lighter wet rim.
			var shade := 0.72 + 0.28 * clampf(1.0 - f * 1.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(shade, shade, shade, edge))
	img.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## Dark burnt ground with a ragged edge, for where a blast went off.
static func scorch() -> Texture2D:
	if _cache.has("scorch"):
		return _cache["scorch"]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := _noise(21, 0.05, 5)
	for y in s:
		for x in s:
			var p := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5) / (s * 0.5)
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var ang := p.angle()
			var rays := 0.5 + 0.5 * sin(ang * 9.0 + v * 4.0)
			var d := p.length() * (1.25 - v * 0.5) * (1.0 - rays * 0.15)
			var a := clampf((1.0 - d) * 2.0, 0.0, 1.0) * (0.7 + v * 0.3)
			var g := 0.05 + v * 0.08
			img.set_pixel(x, y, Color(g, g * 0.9, g * 0.8, a))
	img.generate_mipmaps()
	_cache["scorch"] = ImageTexture.create_from_image(img)
	return _cache["scorch"]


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


## A thin box, long along Y: with particle_flag_align_y it points the way it flies (streaks).
static func streak(width: float, length: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(width, length, width)
	return b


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
