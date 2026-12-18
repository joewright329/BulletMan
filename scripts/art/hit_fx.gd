extends RefCounted
## Hit effects: red splatter when a player is hit (Joe's pick), sparks/dust on walls.
## All effects clean themselves up.
##
##   var Fx = preload("res://scripts/art/hit_fx.gd")
##   Fx.blood(get_tree().current_scene, hit_point, shot_direction)        # body hit
##   Fx.blood(get_tree().current_scene, hit_point, shot_direction, 2.0)   # headshot / kill: bigger
##   Fx.impact(get_tree().current_scene, hit_point, surface_normal)       # wall hit

static var _splat_tex: Texture2D
static var _drop_mat: StandardMaterial3D
static var _mist_mat: StandardMaterial3D
static var _dust_mat: StandardMaterial3D

const RED := Color(0.55, 0.03, 0.04)
## Blood colour per character (Joe): the Fat Alien bleeds blue, the Fish Person yellow.
const BLOOD := {"alien": Color(0.08, 0.22, 0.85), "fish": Color(0.88, 0.72, 0.06)}
static var _tinted := {}   # [kind, colour] -> material


static func blood_color(char_id: String) -> Color:
	return BLOOD.get(char_id, RED)


static func _tint(base: StandardMaterial3D, kind: String, col: Color) -> StandardMaterial3D:
	var k := kind + col.to_html()
	if not _tinted.has(k):
		var m: StandardMaterial3D = base.duplicate()
		m.albedo_color = Color(col, base.albedo_color.a)
		_tinted[k] = m
	return _tinted[k]


static func _splat_texture() -> Texture2D:
	if _splat_tex:
		return _splat_tex
	# A chunky pixel splat: a blob with a few drips, 32x32, red with darker spots.
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var blobs := [[16.0, 16.0, 8.0]]
	for i in 9:
		var a := rng.randf() * TAU
		var d := rng.randf_range(6, 13)
		blobs.append([16 + cos(a) * d, 16 + sin(a) * d, rng.randf_range(1.5, 3.5)])
	for y in size:
		for x in size:
			for b in blobs:
				if Vector2(x - b[0], y - b[1]).length() < b[2]:
					var shade := 0.38 + 0.15 * rng.randf()
					var g := shade / 0.53   # grey, tinted per character (red, alien blue, fish yellow)
					img.set_pixel(x, y, Color(g, g, g, 0.95))
					break
	img.generate_mipmaps()
	_splat_tex = ImageTexture.create_from_image(img)
	return _splat_tex


static func _mats() -> void:
	if _drop_mat:
		return
	_drop_mat = StandardMaterial3D.new()
	_drop_mat.albedo_color = Color(0.62, 0.02, 0.03)
	_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_mat.vertex_color_use_as_albedo = true
	_mist_mat = StandardMaterial3D.new()
	_mist_mat.albedo_color = Color(0.7, 0.05, 0.06, 0.55)
	_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mist_mat.vertex_color_use_as_albedo = true
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	_mist_mat.albedo_texture = puff
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.albedo_color = Color(0.75, 0.66, 0.52, 0.7)
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.albedo_texture = _mist_mat.albedo_texture


static func _burst(parent: Node, pos: Vector3, dir: Vector3, mat: Material, mesh: Mesh, count: int,
		speed: float, gravity: float, life: float, spread: float, scale_min: float, scale_max: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = life
	p.mesh = mesh
	p.material_override = mat
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -gravity, 0)
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)
	return p


## Red splatter at a body hit. dir: the direction the shot was travelling.
static func blood(parent: Node, pos: Vector3, dir: Vector3, amount := 1.0, col := RED) -> void:
	_mats()
	var drop := BoxMesh.new()
	drop.size = Vector3.ONE * 0.05
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 0.35)
	# Droplets fly out the far side and a little back towards the shooter.
	var drop_m := _tint(_drop_mat, "drop", col * 1.1)
	var mist_m := _tint(_mist_mat, "mist", col * 1.25)
	_burst(parent, pos, dir, drop_m, drop, int(14 * amount), 4.5, 12.0, 0.7, 35.0, 0.6, 1.3)
	_burst(parent, pos, -dir, drop_m, drop, int(5 * amount), 2.0, 12.0, 0.5, 50.0, 0.5, 1.0)
	_burst(parent, pos, dir, mist_m, quad, int(4 * amount), 0.8, 0.5, 0.35, 60.0, 0.8 * amount, 1.6 * amount)
	_splat_on_world(parent, pos, dir, amount, col)


static var _stain_mat: StandardMaterial3D
static var _chunk_mat: StandardMaterial3D


## A wet blood splat that sticks to a character until they respawn (Joe: blood stays on).
static func stain(col := RED) -> MeshInstance3D:
	if _stain_mat == null:
		_stain_mat = StandardMaterial3D.new()
		_stain_mat.albedo_texture = _splat_texture()
		_stain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_stain_mat.alpha_scissor_threshold = 0.5
		_stain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_stain_mat.roughness = 0.25
		_stain_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var q := QuadMesh.new()
	var sz := randf_range(0.12, 0.22)
	q.size = Vector2(sz, sz)
	var m := MeshInstance3D.new()
	m.mesh = q
	m.material_override = _tint(_stain_mat, "stain", col)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## A kill: a big spray, a few chunks and a pool on the floor that stays for a while.
static func gore_death(parent: Node, pos: Vector3, dir: Vector3, col := RED) -> void:
	_mats()
	if _chunk_mat == null:
		_chunk_mat = StandardMaterial3D.new()
		_chunk_mat.albedo_color = Color(0.45, 0.03, 0.04)
		_chunk_mat.roughness = 0.3
		_chunk_mat.vertex_color_use_as_albedo = true
	var d := dir if dir.length() > 0.1 else Vector3.UP
	blood(parent, pos, d, 2.5, col)
	blood(parent, pos + Vector3(0, 0.4, 0), Vector3.UP, 1.5, col)
	var chunk := BoxMesh.new()
	chunk.size = Vector3.ONE * 0.09
	_burst(parent, pos, (d + Vector3.UP).normalized(), _tint(_chunk_mat, "chunk", col * 0.8), chunk, 10, 5.0, 14.0, 1.1, 70.0, 0.7, 1.5)
	# Pool on the floor under the body.
	var world: World3D = parent.get_viewport().world_3d if parent.get_viewport() else null
	if world == null:
		return
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 3.0)
	q.collision_mask = 1
	var hit := world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var pool := stain(col)
	(pool.mesh as QuadMesh).size = Vector2(1.4, 1.4)
	parent.add_child(pool)
	pool.global_position = hit.position + hit.normal * 0.02
	pool.global_basis = Basis.looking_at(-hit.normal, Vector3.FORWARD if absf(hit.normal.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).rotated(hit.normal, randf() * TAU)
	pool.scale = Vector3(0.2, 0.2, 1.0)
	var tw := pool.create_tween()
	tw.tween_property(pool, "scale", Vector3.ONE, 1.5).set_ease(Tween.EASE_OUT)
	tw.tween_interval(25.0)
	tw.tween_property(pool, "scale", Vector3(0.01, 0.01, 1.0), 3.0)
	tw.tween_callback(pool.queue_free)


## Leaves a splat on whatever is just behind the target (wall) or under it (floor).
static func _splat_on_world(parent: Node, pos: Vector3, dir: Vector3, amount: float, col := RED) -> void:
	var world: World3D = parent.get_viewport().world_3d if parent.get_viewport() else null
	if world == null:
		return
	var space := world.direct_space_state
	var d := dir.normalized()
	for ray in [d * 3.0, (d * 0.6 + Vector3.DOWN).normalized() * 3.0]:
		var q := PhysicsRayQueryParameters3D.create(pos + d * 0.5, pos + d * 0.5 + ray)
		q.collision_mask = 1  # world geometry only
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		_decal(parent, hit.position, hit.normal, 0.8 * amount, col)
		return


static func _decal(parent: Node, pos: Vector3, normal: Vector3, size: float, col := RED) -> void:
	var dc := Decal.new()
	dc.texture_albedo = _splat_texture()
	dc.modulate = col
	dc.size = Vector3(size, 0.3, size)
	dc.upper_fade = 0.1
	dc.lower_fade = 0.1
	parent.add_child(dc)
	# A decal projects along its local -Y, so point its Y axis out of the surface.
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	dc.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), pos)
	# Fade out after a while so the map stays clean.
	var tw := dc.create_tween()
	tw.tween_interval(12.0)
	tw.tween_property(dc, "modulate:a", 0.0, 3.0)
	tw.tween_callback(dc.queue_free)


## Dust puff and a few chips where a bullet hits the world.
static func impact(parent: Node, pos: Vector3, normal: Vector3) -> void:
	_mats()
	var chip := BoxMesh.new()
	chip.size = Vector3.ONE * 0.035
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	_burst(parent, pos, normal, _dust_mat, quad, 4, 0.8, 0.3, 0.5, 40.0, 0.7, 1.4)
	_burst(parent, pos, normal, _chip_mat(), chip, 6, 3.0, 9.0, 0.5, 45.0, 0.6, 1.2)


static var _chip: StandardMaterial3D


static func _chip_mat() -> StandardMaterial3D:
	if not _chip:
		_chip = StandardMaterial3D.new()
		_chip.albedo_color = Color(0.55, 0.45, 0.33)
	return _chip
