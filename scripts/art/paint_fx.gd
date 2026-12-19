extends RefCounted
## Paintball modifier: every shot bursts into the shooter's colour.
##   On a wall or floor: a glossy splat that sticks to the surface, with drips
##   running down walls, and a spray of droplets.
##   On a player: a burst of paint and a splat that stays on them until respawn
##   (instead of blood).
## The oldest splats go first past MAX, and all fade after LIFE seconds.
##
##   PaintFx.hit(shooter, start, end, colour)

const Tex := preload("res://scripts/art/fx_tex.gd")
const Look := preload("res://scripts/art/player_look.gd")

const MAX := 220
const LIFE := 45.0

static var _drop_mats := {}
static var _orm: Texture2D
static var _drip_tex: Texture2D
static var _live: Array = []


static func hit(shooter: Node3D, start: Vector3, end: Vector3, col: Color) -> void:
	var root: Node = shooter.get_tree().current_scene
	var w = root.get("world")
	var parent: Node = w if w != null else root
	var dir := (end - start).normalized()
	for other in shooter.get_tree().get_nodes_in_group("players"):
		if Look._on_body(other, end):
			_spray(parent, end, -dir, col, 1.2, false)
			var look: Node = other.get_node_or_null("Look")
			if look and look.has_method("add_stain"):
				look.add_stain(end, dir, col)
			return
	var normal := -dir
	var world: World3D = parent.get_viewport().world_3d if parent.get_viewport() else null
	if world:
		var q := PhysicsRayQueryParameters3D.create(end - dir * 0.3, end + dir * 0.3)
		q.collision_mask = 1
		var h := world.direct_space_state.intersect_ray(q)
		if not h.is_empty():
			normal = h.normal
			end = h.position
	_spray(parent, end + normal * 0.03, normal, col, 1.0, true)
	_splat(parent, end, normal, col)


## Droplets flung out from the impact; on a surface they fan out along it.
static func _spray(parent: Node, pos: Vector3, out: Vector3, col: Color, amount: float, flat: bool) -> void:
	var p := Tex.burst(parent, pos, Tex.streak(0.03, 0.08), _drop_mat(col), int(12 * amount), 0.55)
	p.lifetime_randomness = 0.4
	p.particle_flag_align_y = true
	p.direction = out
	p.spread = 80.0 if flat else 50.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var m := Tex.burst(parent, pos, Tex.quad(0.25), Tex.particle_mat(Tex.puff(14), true), int(3 * amount), 0.3)
	m.direction = out
	m.spread = 60.0
	m.initial_velocity_min = 0.3
	m.initial_velocity_max = 1.0
	m.scale_amount_curve = Tex.curve([[0.0, 0.5], [1.0, 1.5]])
	m.color_ramp = Tex.ramp([[0.0, Color(col, 0.7)], [1.0, Color(col, 0.0)]])


static func _drop_mat(col: Color) -> StandardMaterial3D:
	var k := col.to_html()
	if not _drop_mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.2
		m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		_drop_mats[k] = m
	return _drop_mats[k]


## A splat that sticks to the surface and, on a wall, runs down in drips.
static func _splat(parent: Node, pos: Vector3, normal: Vector3, col: Color) -> void:
	var sz := randf_range(0.42, 0.75)
	var dc := _decal(parent, pos, normal, Vector3(sz, 0.3, sz), Tex.splat(41 + randi() % 4), col, randf() * TAU)
	_track(dc)
	if absf(normal.y) < 0.5:   # a wall: drips run down from the splat
		var dl := randf_range(0.45, 0.9)
		var drip := _decal(parent, pos + Vector3.DOWN * dl * 0.5, normal, Vector3(sz * 0.8, 0.3, dl), _drips(), col, -1.0)
		drip.scale = Vector3(1, 1, 0.01)
		drip.position += Vector3.UP * dl * 0.5
		var tw := drip.create_tween()   # the paint runs down over a second or so
		tw.tween_property(drip, "scale", Vector3.ONE, 1.4).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(drip, "position", drip.position - Vector3.UP * dl * 0.5, 1.4).set_ease(Tween.EASE_OUT)
		_track(drip)


## A decal. spin < 0 means "keep the texture's top pointing up" (drips).
static func _decal(parent: Node, pos: Vector3, normal: Vector3, size: Vector3, tex: Texture2D, col: Color, spin: float) -> Decal:
	var dc := Decal.new()
	dc.texture_albedo = tex
	dc.texture_orm = _gloss()
	dc.modulate = col
	dc.size = size
	dc.upper_fade = 0.1
	dc.lower_fade = 0.1
	dc.add_to_group("paint")
	parent.add_child(dc)
	var up := normal.normalized()
	var basis: Basis
	if spin < 0.0:
		# Decal's -Z (texture top) points up the wall, so the drips hang downwards.
		var z := (Vector3.DOWN - up * up.dot(Vector3.DOWN)).normalized()
		basis = Basis(up.cross(z).normalized(), up, z)
	else:
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		basis = Basis(side, up, side.cross(up)).rotated(up, spin)
	dc.global_transform = Transform3D(basis, pos)
	var tw := dc.create_tween()
	tw.tween_interval(LIFE)
	tw.tween_property(dc, "modulate:a", 0.0, 3.0)
	tw.tween_callback(dc.queue_free)
	return dc


static func _track(dc: Decal) -> void:
	_live.append(dc)
	while _live.size() > MAX:
		var old = _live.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Wet gloss for paint: low roughness, no metal.
static func _gloss() -> Texture2D:
	if _orm == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.fill(Color(1.0, 0.12, 0.0))
		_orm = ImageTexture.create_from_image(img)
	return _orm


## Drips: a few runs of paint from the top edge, uneven lengths with round ends.
static func _drips() -> Texture2D:
	if _drip_tex:
		return _drip_tex
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 6:
		var x0 := rng.randf_range(8, w - 8)
		var r := rng.randf_range(2.0, 4.5)
		var length := rng.randf_range(0.3, 0.95) * h
		for y in int(length):
			var rr := r * (1.0 - 0.3 * float(y) / length)
			for x in range(int(x0 - rr - 1), int(x0 + rr + 2)):
				if x >= 0 and x < w and absf(x - x0) <= rr:
					img.set_pixel(x, y, Color(0.85, 0.85, 0.85, 1.0))
		# A round bead at the end.
		var by := int(length)
		for y in range(by - int(r * 1.6), by + int(r * 1.6)):
			for x in range(int(x0 - r * 1.6), int(x0 + r * 1.6) + 1):
				if x >= 0 and x < w and y >= 0 and y < h and Vector2(x - x0, y - by).length() <= r * 1.4:
					img.set_pixel(x, y, Color(0.8, 0.8, 0.8, 1.0))
	img.generate_mipmaps()
	_drip_tex = ImageTexture.create_from_image(img)
	return _drip_tex
