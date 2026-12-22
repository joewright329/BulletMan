extends RefCounted
## What a blast looks like (grenades, rockets, mines, bouncer rounds), on every computer:
## a white-hot flash and a shock ring, a rolling fireball, sparks and embers, spikes of
## dirt and chunks of debris thrown up in the colour of the ground, a dust ring along
## it, smoke that rises and hangs for a few seconds, a cratered scorch mark that glows
## at first, a flickering light and a short camera shake nearby.
##
##   ExplosionFx.play(parent, at, radius)

const Tex := preload("res://scripts/art/fx_tex.gd")
const Bits := preload("res://scripts/art/bits.gd")
const Gfx := preload("res://scripts/gfx.gd")   # effects amount (graphics setting)
const SurfaceFx := preload("res://scripts/art/surface_fx.gd")


static func play(parent: Node, at: Vector3, radius: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var k := clampf(radius / 4.0, 0.6, 1.8)   # frag radius is about 4 m
	var ground := _ground(parent, at)
	var on_ground: bool = not ground.is_empty() and at.y - ground["position"].y < 1.2
	var dirt := Color(0.6, 0.53, 0.43)   # what the ground is made of
	var hard := false
	if on_ground:
		var kind: String = SurfaceFx.kind_of(ground["collider"])
		dirt = SurfaceFx.last_col if SurfaceFx.last_col.a > 0.0 else SurfaceFx.PLAIN.get(kind, dirt)
		hard = kind in ["metal", "glass"]
		if hard:
			dirt = dirt.lerp(Color(0.4, 0.38, 0.36), 0.7)
	_flash(parent, at, k)
	_fireball(parent, at, k)
	_sparks(parent, at, k)
	# The smoke boils up as the fire burns out.
	var ref: WeakRef = weakref(parent)
	parent.get_tree().create_timer(0.3).timeout.connect(func() -> void:
		var pn = ref.get_ref()
		if pn and (pn as Node).is_inside_tree():
			_smoke(pn, at, k))
	_debris(parent, at, k, on_ground, dirt)
	if on_ground:
		if not hard:
			_spikes(parent, ground["position"] + Vector3.UP * 0.1, k, dirt)
		_shock(parent, ground["position"], ground["normal"], k)
		_dust_ring(parent, ground["position"] + Vector3.UP * 0.35, k, dirt)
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
	# The fireball itself: rendered fire-and-soot volumes (assets/fx/fireball.png) that
	# burst out, roll up and burn down to smoke. Many of mixed size, each at its own
	# moment, so they join into one ragged ball instead of a few round ones.
	var f := Tex.burst(parent, at + Vector3.UP * 0.7 * k, Tex.quad(1.0), Tex.flipbook_mat("fireball"), int(13 * k) + 1, 1.3)
	f.lifetime_randomness = 0.35
	f.anim_speed_min = 1.0
	f.anim_speed_max = 1.0
	f.anim_offset_min = 0.03
	f.anim_offset_max = 0.2
	f.direction = Vector3.UP
	f.spread = 95.0
	f.initial_velocity_min = 0.8 * k
	f.initial_velocity_max = 5.0 * k
	f.damping_min = 5.0 * k
	f.damping_max = 7.0 * k
	f.gravity = Vector3(0, 1.4, 0)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.5 * k
	f.scale_amount_min = 1.3 * k
	f.scale_amount_max = 2.9 * k
	f.angle_min = -70.0
	f.angle_max = 70.0
	f.angular_velocity_min = -30.0
	f.angular_velocity_max = 30.0
	f.color_ramp = Tex.ramp([[0.0, Color(2.0, 1.6, 1.2, 1.0)], [0.12, Color(1.5, 1.05, 0.65, 1.0)], [0.4, Color(1.35, 0.95, 0.7, 1.0)], [1.0, Color(1.2, 1.1, 1.0, 1.0)]])


## Sparks that streak out and fall, and a few slow embers that drift.
static func _sparks(parent: Node, at: Vector3, k: float) -> void:
	var p := Tex.burst(parent, at + Vector3.UP * 0.3, Tex.streak(0.035, 0.42), Tex.glow_mat(), int(40 * k), 0.7)
	p.lifetime_randomness = 0.5
	p.particle_flag_align_y = true
	p.direction = Vector3.UP
	p.spread = 100.0
	p.initial_velocity_min = 7.0 * k
	p.initial_velocity_max = 16.0 * k
	p.gravity = Vector3(0, -14, 0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.color_ramp = Tex.ramp([[0.0, Color(3.0, 2.6, 1.7, 1.0)], [0.5, Color(2.4, 1.2, 0.3, 1.0)], [1.0, Color(0.8, 0.2, 0.05, 0.0)]])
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
	var p := Tex.burst(parent, at + Vector3.UP * 1.0, Tex.quad(1.0), Tex.flipbook_mat("smoke", true), int(12 * k) + 1, 7.5)
	p.explosiveness = 0.8
	p.anim_offset_min = 0.1   # already billowing: not a handful of little balls
	p.anim_offset_max = 0.3
	p.lifetime_randomness = 0.3
	p.anim_speed_min = 1.0
	p.anim_speed_max = 1.0
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 0.6 * k
	p.initial_velocity_max = 2.6 * k
	p.damping_min = 0.6
	p.damping_max = 1.0
	p.gravity = Vector3(0.2, 0.35, 0.1)   # rises and drifts a little
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.0 * k
	p.scale_amount_min = 1.7 * k
	p.scale_amount_max = 3.6 * k
	p.scale_amount_curve = Tex.curve([[0.0, 0.6], [1.0, 1.5]])
	p.angle_max = 360.0
	p.angular_velocity_min = -8.0
	p.angular_velocity_max = 8.0
	p.color_ramp = Tex.ramp([[0.0, Color(0.16, 0.14, 0.13, 0.0)], [0.06, Color(0.2, 0.18, 0.17, 1.0)], [0.6, Color(0.38, 0.36, 0.35, 1.0)], [1.0, Color(0.5, 0.49, 0.48, 1.0)]])


## Earth thrown up in spikes round the blast (assets/fx/dirt_jets.png): they shoot out of
## the ground, hang, then sink and thin away. One mesh of cards turned to the camera.
static func _spikes(parent: Node, at: Vector3, k: float, dirt: Color) -> void:
	var cam := parent.get_viewport().get_camera_3d() if parent.get_viewport() else null
	var view := cam.global_position - at if cam else Vector3.BACK
	view.y = 0.0
	view = view.normalized() if view.length() > 0.1 else Vector3.BACK
	var side := Vector3.UP.cross(view).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 5
	for i in n:
		var f := (i + 0.5) / n * 2.0 - 1.0          # -1 left to 1 right
		var tall := randf_range(2.1, 3.1) * (1.0 - 0.35 * absf(f))
		var wide := tall * randf_range(0.6, 0.8)
		var lean := f * 0.75 + randf_range(-0.12, 0.12)
		var up := Vector3.UP * cos(lean) + side * sin(lean)
		var across := side * cos(lean) - Vector3.UP * sin(lean)
		var base := side * f * 0.45 + view * randf_range(-0.35, 0.35) - up * 0.12
		var u0 := (randi() % 3) / 3.0
		var u1 := u0 + 1.0 / 3.0
		if randf() < 0.5:
			var swap := u0
			u0 = u1
			u1 = swap
		var c := [base - across * wide * 0.5, base + across * wide * 0.5, base + across * wide * 0.5 + up * tall, base - across * wide * 0.5 + up * tall]
		var uv := [Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)   # lit like the ground it came from
			st.set_uv(uv[q])
			st.add_vertex(c[q])
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Tex.img("dirt_jets")
	mat.albedo_color = Color(dirt.r * 0.8, dirt.g * 0.78, dirt.b * 0.76, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.roughness = 1.0
	mat.disable_receive_shadows = true
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.25
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = at
	m.scale = Vector3(0.45, 0.12, 0.45) * k
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * k, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw.tween_property(m, "scale", Vector3(1.22, 0.72, 1.22) * k, 0.75).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.65).set_delay(0.1)
	tw.tween_callback(m.queue_free)
	# Clods and grit fly with them.
	var c := Tex.burst(parent, at, Tex.chip(3), Tex.bit_mat(dirt * 0.6), int(26 * k), 1.1)
	c.lifetime_randomness = 0.3
	c.direction = Vector3.UP
	c.spread = 48.0
	c.initial_velocity_min = 3.5 * k
	c.initial_velocity_max = 11.0 * k
	c.gravity = Vector3(0, -14, 0)
	c.particle_flag_align_y = true
	c.scale_amount_min = 0.025
	c.scale_amount_max = 0.1
	c.scale_amount_curve = Tex.curve([[0.0, 1.0], [0.85, 1.0], [1.0, 0.0]])


## The shock front: a pale ring that races out along the ground and is gone.
static func _shock(parent: Node, at: Vector3, normal: Vector3, k: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Tex.quad(1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Tex.ring()
	mat.albedo_color = Color(1.0, 0.9, 0.75, 0.55)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	var up := normal.normalized()
	m.global_position = at + up * 0.08
	m.global_basis = Basis.looking_at(-up, Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT)
	var b := m.global_basis
	m.global_basis = b.scaled_local(Vector3(0.8, 0.8, 1.0) * k)
	var tw := m.create_tween()
	tw.tween_property(m, "global_basis", b.scaled_local(Vector3(9.0 * k, 9.0 * k, 1.0)), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.tween_callback(m.queue_free)


## Chunks of ground, metal and rock that fly out, fall and bounce.
static func _debris(parent: Node, at: Vector3, k: float, on_ground: bool, dirt: Color) -> void:
	var mats := [Tex.bit_mat(dirt * 0.7), Tex.bit_mat(dirt * 0.95), Tex.bit_mat(Color(0.16, 0.16, 0.17), 0.6), Tex.bit_mat(dirt * 0.45)]
	var bits := Bits.spawn(parent)
	var n := Gfx.count(int(14 * k))
	for i in n:
		var sz := randf_range(0.05, 0.17) * k
		var a := randf() * TAU
		var up := randf_range(0.5, 1.4) if on_ground else randf_range(-0.8, 1.2)
		var v := Vector3(cos(a), up, sin(a)).normalized() * randf_range(4.0, 10.0) * k
		var spin := Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
		bits.add(_chunk(i, sz), mats[i % mats.size()], at + Vector3.UP * 0.25, v, spin, randf_range(3.0, 5.0), 0.3)


## A chip mesh at its real size (Bits drives each bit's scale itself as it fades out).
static func _chunk(i: int, size: float) -> Mesh:
	var step := clampi(roundi(size / 0.03), 1, 10)
	var key := i % 5 * 100 + step
	if not _chunks.has(key):
		var st := SurfaceTool.new()
		st.append_from(Tex.chip(i), 0, Transform3D(Basis.from_scale(Vector3.ONE * step * 0.03), Vector3.ZERO))
		_chunks[key] = st.commit()
	return _chunks[key]


static var _chunks := {}


## A ring of dust that rushes out along the ground.
static func _dust_ring(parent: Node, at: Vector3, k: float, dirt: Color) -> void:
	var p := Tex.burst(parent, at, Tex.quad(1.0), Tex.dust_mat(Color(dirt.lerp(Color(0.75, 0.7, 0.63), 0.4), 0.9), 0.15), int(14 * k), 1.6)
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
	p.color_ramp = Tex.ramp([[0.0, Color(1, 1, 1, 1)], [0.5, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0.5)]])


## A burnt mark on the floor that fades after a while.
static func _scorch(parent: Node, at: Vector3, normal: Vector3, k: float) -> void:
	var dc := Decal.new()
	dc.texture_albedo = Tex.img("scorch")
	dc.texture_normal = Tex.img("scorch_n")
	dc.texture_emission = Tex.img("scorch_glow")   # cracks that still glow for a few seconds
	dc.emission_energy = 5.0
	dc.size = Vector3(4.4 * k, 0.9, 4.4 * k)
	dc.upper_fade = 0.3
	dc.lower_fade = 0.3
	dc.normal_fade = 0.6   # floors only, not the sides of walls and crates
	dc.cull_mask = 1   # the world only: not players
	parent.add_child(dc)
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	dc.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), at)
	dc.create_tween().tween_property(dc, "emission_energy", 0.0, 3.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var tw := dc.create_tween()
	tw.tween_interval(20.0)
	tw.tween_property(dc, "modulate:a", 0.0, 4.0)
	tw.tween_callback(dc.queue_free)


## A big orange light that flickers and dies away with the fire.
static func _light(parent: Node, at: Vector3, radius: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.3)
	l.light_energy = 16.0
	l.omni_range = radius * 3.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = at + Vector3.UP * 0.8
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 7.0, 0.08)
	tw.tween_property(l, "light_energy", 9.0, 0.06)
	tw.tween_property(l, "light_energy", 3.0, 0.25)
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
