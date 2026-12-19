extends RefCounted
## What a blast looks like (grenades, rockets, mines, bouncer rounds), on every computer:
## a white-hot flash, a rolling fireball, sparks and embers, chunks of debris that
## bounce, a dust ring along the ground, smoke that rises and hangs for a few
## seconds, a scorch mark, a flickering light and a short camera shake nearby.
##
##   ExplosionFx.play(parent, at, radius)

const Tex := preload("res://scripts/art/fx_tex.gd")
const Bits := preload("res://scripts/art/bits.gd")
const Gfx := preload("res://scripts/gfx.gd")   # effects amount (graphics setting)

static var _debris_mats: Array = []


static func play(parent: Node, at: Vector3, radius: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var k := clampf(radius / 4.0, 0.6, 1.8)   # frag radius is about 4 m
	var ground := _ground(parent, at)
	var on_ground: bool = not ground.is_empty() and at.y - ground["position"].y < 1.2
	_flash(parent, at, k)
	_fireball(parent, at, k)
	_sparks(parent, at, k)
	# The smoke boils up as the fire burns out.
	var ref: WeakRef = weakref(parent)
	parent.get_tree().create_timer(0.3).timeout.connect(func() -> void:
		var pn = ref.get_ref()
		if pn and (pn as Node).is_inside_tree():
			_smoke(pn, at, k))
	_debris(parent, at, k, on_ground)
	if on_ground:
		_dust_ring(parent, ground["position"] + Vector3.UP * 0.35, k)
		_scorch(parent, ground["position"], ground["normal"], k)
	_light(parent, at, radius)
	_shake(parent, at, radius)


static func _ground(parent: Node, at: Vector3) -> Dictionary:
	var world: World3D = parent.get_viewport().world_3d if parent.get_viewport() else null
	if world == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 2.5)
	q.collision_mask = 1
	return world.direct_space_state.intersect_ray(q)


## A white-hot ball that swells and is gone in a blink.
static func _flash(parent: Node, at: Vector3, k: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Tex.quad(1.0)
	var mat := Tex.particle_mat(Tex.fire(9), false, true).duplicate()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.95, 0.8, 1.0)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = at + Vector3.UP * 0.4
	m.scale = Vector3.ONE * 0.5 * k
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * 4.2 * k, 0.07)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.16).set_delay(0.04)
	tw.tween_callback(m.queue_free)


## The fireball: glowing flame billows that swell, rise and cool from white-hot to
## orange to deep red, with thick soot rolling up out of them as they burn out.
static func _fireball(parent: Node, at: Vector3, k: float) -> void:
	# White-hot core: a quick additive flare in the middle.
	var h := Tex.burst(parent, at + Vector3.UP * 0.5, Tex.quad(1.0), Tex.particle_mat(Tex.fire(5), false, true), int(8 * k), 0.22)
	h.direction = Vector3.UP
	h.spread = 180.0
	h.initial_velocity_min = 0.5 * k
	h.initial_velocity_max = 2.0 * k
	h.damping_min = 8.0
	h.damping_max = 8.0
	h.scale_amount_min = 1.0 * k
	h.scale_amount_max = 1.6 * k
	h.angle_max = 360.0
	h.color_ramp = Tex.ramp([[0.0, Color(1.0, 0.9, 0.7, 0.9)], [1.0, Color(1.0, 0.5, 0.1, 0.0)]])
	# The fireball itself: rendered fire-and-soot volumes (assets/fx/fireball.png)
	# that burst out, roll up and burn down to smoke.
	var f := Tex.burst(parent, at + Vector3.UP * 0.6, Tex.quad(1.0), Tex.flipbook_mat("fireball"), int(7 * k) + 1, 1.5)
	f.lifetime_randomness = 0.25
	f.anim_speed_min = 1.0
	f.anim_speed_max = 1.0
	f.direction = Vector3.UP
	f.spread = 120.0
	f.initial_velocity_min = 0.6 * k
	f.initial_velocity_max = 2.2 * k
	f.damping_min = 2.0
	f.damping_max = 3.0
	f.gravity = Vector3(0, 1.2, 0)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.45 * k
	f.scale_amount_min = 2.6 * k
	f.scale_amount_max = 3.6 * k
	f.angle_max = 360.0
	f.angular_velocity_min = -20.0
	f.angular_velocity_max = 20.0
	f.color_ramp = Tex.ramp([[0.0, Color(1.8, 1.6, 1.4, 1.0)], [0.35, Color(1.2, 1.1, 1.0, 1.0)], [1.0, Color(1.0, 1.0, 1.0, 1.0)]])


## Sparks that streak out and fall, and a few slow embers that drift.
static func _sparks(parent: Node, at: Vector3, k: float) -> void:
	var p := Tex.burst(parent, at + Vector3.UP * 0.3, Tex.streak(0.016, 0.16), Tex.glow_mat(), int(40 * k), 0.7)
	p.lifetime_randomness = 0.5
	p.particle_flag_align_y = true
	p.direction = Vector3.UP
	p.spread = 100.0
	p.initial_velocity_min = 7.0 * k
	p.initial_velocity_max = 16.0 * k
	p.gravity = Vector3(0, -14, 0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.color_ramp = Tex.ramp([[0.0, Color(1.0, 0.95, 0.7, 1.0)], [0.5, Color(1.0, 0.6, 0.15, 1.0)], [1.0, Color(0.8, 0.2, 0.05, 0.0)]])
	var e := Tex.burst(parent, at + Vector3.UP * 0.5, Tex.quad(0.06), Tex.particle_mat(Tex.puff(4), false, true), int(18 * k), 2.6)
	e.lifetime_randomness = 0.5
	e.direction = Vector3.UP
	e.spread = 70.0
	e.initial_velocity_min = 1.0
	e.initial_velocity_max = 4.0 * k
	e.gravity = Vector3(0, 0.4, 0)
	e.damping_min = 1.5
	e.damping_max = 2.5
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.8 * k
	e.color_ramp = Tex.ramp([[0.0, Color(1.0, 0.8, 0.4, 1.0)], [0.6, Color(1.0, 0.45, 0.1, 0.9)], [1.0, Color(0.6, 0.1, 0.0, 0.0)]])


## Smoke: rendered smoke puffs (assets/fx/smoke.png) that boil up out of the
## fireball, spread, drift and hang for a few seconds.
static func _smoke(parent: Node, at: Vector3, k: float) -> void:
	var p := Tex.burst(parent, at + Vector3.UP * 1.0, Tex.quad(1.0), Tex.flipbook_mat("smoke", true), int(9 * k) + 1, 6.0)
	p.explosiveness = 0.7
	p.lifetime_randomness = 0.3
	p.anim_speed_min = 1.0
	p.anim_speed_max = 1.0
	p.direction = Vector3.UP
	p.spread = 45.0
	p.initial_velocity_min = 1.0 * k
	p.initial_velocity_max = 2.4 * k
	p.damping_min = 0.6
	p.damping_max = 1.0
	p.gravity = Vector3(0.2, 0.35, 0.1)   # rises and drifts a little
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6 * k
	p.scale_amount_min = 3.0 * k
	p.scale_amount_max = 4.2 * k
	p.scale_amount_curve = Tex.curve([[0.0, 0.6], [1.0, 1.5]])
	p.angle_max = 360.0
	p.angular_velocity_min = -8.0
	p.angular_velocity_max = 8.0
	p.color_ramp = Tex.ramp([[0.0, Color(0.22, 0.2, 0.19, 1.0)], [0.6, Color(0.38, 0.36, 0.35, 1.0)], [1.0, Color(0.5, 0.49, 0.48, 1.0)]])


## Chunks of rock, metal and dirt that fly out, fall and bounce.
static func _debris(parent: Node, at: Vector3, k: float, on_ground: bool) -> void:
	if _debris_mats.is_empty():
		for c in [Color(0.24, 0.21, 0.18), Color(0.36, 0.31, 0.25), Color(0.16, 0.16, 0.17), Color(0.45, 0.38, 0.3)]:
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.roughness = 0.9
			_debris_mats.append(m)
	var bits := Bits.spawn(parent)
	var n := Gfx.count(int(14 * k))
	for i in n:
		var sz := randf_range(0.04, 0.13) * k
		var box := BoxMesh.new()
		box.size = Vector3(sz * randf_range(0.6, 1.4), sz * randf_range(0.5, 1.0), sz * randf_range(0.6, 1.4))
		var a := randf() * TAU
		var up := randf_range(0.5, 1.4) if on_ground else randf_range(-0.8, 1.2)
		var v := Vector3(cos(a), up, sin(a)).normalized() * randf_range(4.0, 10.0) * k
		var spin := Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
		bits.add(box, _debris_mats[i % _debris_mats.size()], at + Vector3.UP * 0.25, v, spin, randf_range(3.0, 5.0), 0.3)
	# A trail of smoke behind a few of the bigger chunks would cost too much; dust kicks instead.


## A ring of dust that rushes out along the ground.
static func _dust_ring(parent: Node, at: Vector3, k: float) -> void:
	var p := Tex.burst(parent, at, Tex.quad(1.0), Tex.flipbook_mat("smoke", true), int(14 * k), 1.6)
	p.anim_speed_min = 1.0
	p.anim_speed_max = 1.0
	p.lifetime_randomness = 0.3
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.4 * k
	p.emission_ring_inner_radius = 0.2 * k
	p.emission_ring_height = 0.05
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 1.0
	p.initial_velocity_min = 5.0 * k
	p.initial_velocity_max = 8.0 * k
	p.damping_min = 6.0
	p.damping_max = 9.0
	p.gravity = Vector3(0, 0.4, 0)
	p.scale_amount_min = 1.2 * k
	p.scale_amount_max = 1.9 * k
	p.scale_amount_curve = Tex.curve([[0.0, 0.6], [1.0, 1.6]])
	p.angle_max = 360.0
	p.color_ramp = Tex.ramp([[0.0, Color(0.75, 0.66, 0.53, 0.9)], [1.0, Color(0.78, 0.7, 0.6, 0.9)]])


## A burnt mark on the floor that fades after a while.
static func _scorch(parent: Node, at: Vector3, normal: Vector3, k: float) -> void:
	var dc := Decal.new()
	dc.texture_albedo = Tex.scorch()
	dc.size = Vector3(3.2 * k, 0.5, 3.2 * k)
	dc.upper_fade = 0.3
	dc.lower_fade = 0.3
	dc.normal_fade = 0.6   # floors only, not the sides of walls and crates
	dc.cull_mask = 1   # the world only: not players
	parent.add_child(dc)
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	dc.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), at)
	var tw := dc.create_tween()
	tw.tween_interval(20.0)
	tw.tween_property(dc, "modulate:a", 0.0, 4.0)
	tw.tween_callback(dc.queue_free)


## A big orange light that flickers and dies away with the fire.
static func _light(parent: Node, at: Vector3, radius: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.3)
	l.light_energy = 9.0
	l.omni_range = radius * 3.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = at + Vector3.UP * 0.8
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 5.0, 0.08)
	tw.tween_property(l, "light_energy", 6.5, 0.06)
	tw.tween_property(l, "light_energy", 2.0, 0.25)
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.tween_callback(l.queue_free)


## Shakes the camera of anyone close enough to feel it (stronger the closer).
static func _shake(parent: Node, at: Vector3, radius: float) -> void:
	var cam := parent.get_viewport().get_camera_3d() if parent.get_viewport() else null
	if cam == null:
		return
	var d := cam.global_position.distance_to(at)
	var reach := radius * 3.5
	if d > reach:
		return
	var amt := 0.09 * (1.0 - d / reach)
	if cam.has_meta("shaking"):
		return
	cam.set_meta("shaking", true)
	var tw := cam.create_tween()
	for i in 8:
		var f := amt * (1.0 - i / 8.0)
		tw.tween_property(cam, "h_offset", randf_range(-f, f), 0.03)
		tw.parallel().tween_property(cam, "v_offset", randf_range(-f, f), 0.03)
	tw.tween_property(cam, "h_offset", 0.0, 0.04)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.04)
	tw.tween_callback(func() -> void: cam.remove_meta("shaking"))
