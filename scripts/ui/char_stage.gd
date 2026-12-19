extends SubViewportContainer
## A small 3D stage for menus under dramatic ember lighting.
## Face close-ups render once (cheap). The big fighter panel and the weapon panel
## keep rendering: the camera orbits a full 360° around the subject on a dark
## plinth, the fighter plays their laugh (or idle) clip, and you can drag to spin.

enum Mode { FACE, FIGHTER, WEAPONS }

const ORBIT_SPEED := 0.55      # radians a second: one lap in about 11 s
const FIGHTER_LOOK := ["m/laugh", "m/idle", "m/idle_gun"]  # first clip found plays

var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _floor: Node3D
var _key: DirectionalLight3D
var _fill: OmniLight3D
var _mode := Mode.FACE
var _spin := false
var _angle := 0.4
var _t := 0.0
var _radius := 3.7
var _height := 1.3
var _target := Vector3(0, 1.0, 0)
var _drag := false
var _swing := false  # a group: sway across the front instead of a full lap (they'd hide each other side-on)
var _float: Node3D  # weapons bob gently


func _init() -> void:
	stretch = true
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.3, 0.28)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	# Warm key light from high front-left, like a brazier. The lights stay put
	# while the camera orbits, so the fighter's lit and shadowed sides come round in turn.
	_key = DirectionalLight3D.new()
	_key.light_color = Color(1.0, 0.7, 0.42)
	_key.light_energy = 1.6
	_key.rotation_degrees = Vector3(-30, -38, 0)
	_vp.add_child(_key)
	# Cold rim light from behind-right to cut the silhouette out of the dark.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.55, 0.65, 1.0)
	rim.light_energy = 1.1
	rim.rotation_degrees = Vector3(-20, 150, 0)
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.fov = 35
	_vp.add_child(_cam)
	# Soft fill that travels with the camera, so the side facing you is never black.
	_fill = OmniLight3D.new()
	_fill.light_color = Color(1.0, 0.85, 0.7)
	_fill.light_energy = 0.0
	_fill.omni_range = 8.0
	_fill.position = Vector3(0.4, 0.5, 0)
	_cam.add_child(_fill)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	mouse_filter = Control.MOUSE_FILTER_PASS


## Shows this character model. closeup = head and shoulders, rendered once.
## moves = clips to try in order (the first the model has plays, looping).
func setup(model: Node3D, closeup: bool, moves: Array = FIGHTER_LOOK) -> void:
	if closeup:
		_clear()
		_mode = Mode.FACE
		model.rotation_degrees.y = 180  # models face -Z; the camera starts on +Z
		_holder.add_child(model)
		var face_y := _face_height(model)
		_cam.look_at_from_position(Vector3(0.0, face_y + 0.04, 1.1), Vector3(0.0, face_y, 0.0))
		_holder.rotation_degrees.y = -18
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_hold_still(model)
		return
	setup_group([model], moves)


## Several fighters side by side on one long plinth, all doing the same move in
## step (a winning team's dance). One fighter is the same as setup(model, false).
func setup_group(models: Array, moves: Array = FIGHTER_LOOK) -> void:
	_clear()
	_mode = Mode.FIGHTER
	_key.shadow_enabled = true
	_fill.light_energy = 0.5
	var n := models.size()
	var gap := 1.05
	_add_plinth(0.8 + gap * 0.5 * (n - 1))
	for i in n:
		var m: Node3D = models[i]
		m.rotation_degrees.y = 180
		m.position.x = (i - (n - 1) * 0.5) * gap
		_holder.add_child(m)
		_play_look(m, moves)
	_swing = n > 1
	_radius = 4.0 + 1.3 * (n - 1)   # room for arms thrown up in a cheer or dance
	_height = 1.35 + 0.15 * (n - 1)
	_target = Vector3(0, 0.92, 0)
	for m in models:   # the really big top hat needs the camera further back
		if str(m.get_meta("hat_id", "")) == "tophat":
			_radius += 1.5
			_height += 0.45
			_target.y += 0.5
			break
	_place_camera()
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


## Shows weapons floating over the plinth: ids[0] big in front, ids[1] (if any) behind.
## dual = a second copy of the main weapon, as when you spawn dual-wielding.
## icon = just the main weapon side-on, rendered once (for picker tiles).
func setup_weapons(ids: Array, dual := false, builder: Script = null, icon := false) -> void:
	_clear()
	_mode = Mode.FACE if icon else Mode.WEAPONS
	if icon:
		ids = ids.slice(0, 1)
		dual = false
	else:
		_key.shadow_enabled = true
		_fill.light_energy = 1.2
		_add_plinth(0.5)
	_float = Node3D.new()
	_holder.add_child(_float)
	var shown: Array = ids.duplicate()
	if dual and not shown.is_empty():
		shown.insert(1, shown[0])
	for i in mini(shown.size(), 3):
		var g: Node3D = _weapon(str(shown[i]), builder)
		var fit := 0.95 if i == 0 else 0.7
		_fit(g, fit)
		var slot := Node3D.new()
		# Main gun side-on to the camera's start, the second crossed under it at a
		# right angle, so one of them always shows its full length as the camera circles.
		slot.rotation_degrees = [Vector3(0, -90, 0), Vector3(0, 0, 0), Vector3(0, 0, 0)][i]
		slot.position = [Vector3(0, 0.62, 0), Vector3(0, 0.3, 0), Vector3(0, 0.3, 0)][i]
		if dual and i == 1:   # the twin of the main gun, just under it and turned a little
			slot.rotation_degrees = Vector3(0, -70, 0)
			slot.position = Vector3(0, 0.46, 0)
		slot.add_child(g)
		_float.add_child(slot)
	if icon:
		_angle = 0.0
		_t = 0.0
		_fill.light_energy = 0.8
		_radius = 1.75
		_height = 0.7
		_target = Vector3(0, 0.62, 0)
		_place_camera()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	_radius = 1.75
	_height = 0.8
	_target = Vector3(0, 0.44, 0)
	_place_camera()
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func set_spinning(on: bool) -> void:
	_spin = on and _mode != Mode.FACE


func _process(delta: float) -> void:
	if not _spin:
		return
	_t += delta
	if _swing:
		_angle = sin(_t * 0.35) * 0.75
	elif not _drag:
		_angle += delta * ORBIT_SPEED
		# A controller's right stick swings the camera round, like dragging.
		for dev in Input.get_connected_joypads():
			var rx := Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X)
			if absf(rx) > 0.2:
				_angle -= rx * delta * 3.0
	if _float:
		_float.position.y = sin(_t * 1.6) * 0.04
		_float.rotation.z = sin(_t * 0.9) * 0.05
	_place_camera()


## Drag left/right with the mouse to swing the camera round faster or back.
func _gui_input(event: InputEvent) -> void:
	if _mode == Mode.FACE:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
	elif event is InputEventMouseMotion and _drag:
		_angle -= event.relative.x * 0.012


## Circles the subject: a slow full lap with a gentle rise and fall, always looking at it.
func _place_camera() -> void:
	var h := _height + sin(_t * 0.45) * 0.18
	var r := _radius + sin(_t * 0.3) * 0.12
	var pos := Vector3(sin(_angle) * r, h, cos(_angle) * r)
	_cam.look_at_from_position(pos, _target)


func _clear() -> void:
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	_holder.rotation = Vector3.ZERO
	_swing = false
	_float = null
	_floor = null
	_key.shadow_enabled = false
	_fill.light_energy = 0.0


## A round dark stone plinth with a glowing ember ring, so the orbit reads as the
## camera moving round the fighter (not the fighter spinning on the spot).
func _add_plinth(radius: float) -> void:
	_floor = Node3D.new()
	_holder.add_child(_floor)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.13, 0.11, 0.1)
	stone.roughness = 0.95
	var top := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius + 0.08
	cyl.height = 0.12
	cyl.radial_segments = 48
	top.mesh = cyl
	top.position.y = -0.06
	top.material_override = stone
	_floor.add_child(top)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.9, 0.42, 0.16)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.45, 0.15)
	glow.emission_energy_multiplier = 2.2
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = radius - 0.035
	tor.outer_radius = radius + 0.005
	tor.rings = 64
	ring.mesh = tor
	ring.position.y = 0.005
	ring.material_override = glow
	_floor.add_child(ring)
	# Four little ember studs on the rim mark the turn as the camera passes them.
	for i in 4:
		var stud := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.09, 0.05, 0.09)
		stud.mesh = b
		var a := TAU * i / 4.0 + PI / 4.0
		stud.position = Vector3(sin(a) * (radius + 0.02), 0.01, cos(a) * (radius + 0.02))
		stud.rotation.y = a
		stud.material_override = glow
		_floor.add_child(stud)
	# Embers drifting up around the plinth.
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = 3.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius + 0.15
	p.emission_ring_inner_radius = radius - 0.2
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 0.12, 0)
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.45
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var em := glow.duplicate() as StandardMaterial3D
	em.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.vertex_color_use_as_albedo = true
	q.material = em
	p.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 0.6, 0.3, 1))
	fade.set_color(1, Color(1, 0.3, 0.1, 0))
	p.color_ramp = fade
	p.preprocess = 3.0
	_floor.add_child(p)


## Plays the first of these clips the model has, on loop, from the start (so
## fighters set up together move in step).
func _play_look(model: Node3D, moves: Array) -> void:
	var ap: AnimationPlayer = model.get_meta("anim") if model.has_meta("anim") else null
	if ap == null:
		return
	var intro := ""
	if moves.size() > 1 and moves[0] == "m/victory" and ap.has_animation("m/victory"):
		intro = "m/victory"   # a one-off pose first, then the first loop found below
		moves = moves.slice(1)
	for clip in moves:
		if ap.has_animation(clip):
			var a := ap.get_animation(clip)
			if intro != "":
				ap.get_animation(intro).loop_mode = Animation.LOOP_NONE
				a.loop_mode = Animation.LOOP_LINEAR
				ap.play(intro)
				ap.seek(0.0, true)
				ap.queue(clip)
				return
			a.loop_mode = Animation.LOOP_LINEAR
			ap.play(clip)
			ap.seek(0.0, true)
			return


## Face tiles are rendered once: make sure no clip moves them first.
func _hold_still(model: Node3D) -> void:
	var ap: AnimationPlayer = model.get_meta("anim") if model.has_meta("anim") else null
	if ap:
		ap.stop()


func _weapon(id: String, builder: Script) -> Node3D:
	if builder:
		return builder.build(id)
	var g := Node3D.new()
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.08, 0.12, 0.7)
	mi.mesh = b
	g.add_child(mi)
	return g


## Scales a weapon so its longest side is `length` metres and centres it on its slot.
func _fit(g: Node3D, length: float) -> void:
	var found: Array = []
	_meshes(g, Transform3D.IDENTITY, found)
	if found.is_empty():
		return
	var bb := AABB()
	for i in found.size():
		var b: AABB = found[i][1] * (found[i][0] as MeshInstance3D).get_aabb()
		bb = b if i == 0 else bb.merge(b)
	var k := length / maxf(bb.get_longest_axis_size(), 0.01)
	g.scale = Vector3.ONE * k
	g.position = -bb.get_center() * k


func _meshes(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			out.append([c, cx])
		_meshes(c, cx, out)


## Height of the face: the model's Head pivot plus a little, or a sensible default.
func _face_height(model: Node3D) -> float:
	var head := model.find_child("Head", true, false) as Node3D
	if head == null:
		return 1.62
	var y := 0.0
	var n: Node = head
	while n != null and n != model:
		if n is Node3D:
			y += (n as Node3D).position.y
		n = n.get_parent()
	return y + 0.15


## Stand-in figure for when the character models are not in this build.
static func placeholder_model(i: int) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.from_hsv(float(i) / 8.0, 0.45, 0.75)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.4
	body.mesh = cap
	body.position.y = 0.7
	body.material_override = mat
	root.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.2
	sph.height = 0.4
	head.mesh = sph
	head.position.y = 1.62
	head.material_override = mat
	root.add_child(head)
	return root
