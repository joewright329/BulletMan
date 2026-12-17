extends SubViewportContainer
## A small 3D stage for menus: one character model under dramatic ember lighting.
## Face close-ups render once (cheap); the big panel keeps rendering and turns slowly.

var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _closeup := false
var _spin := false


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
	# Warm key light from low front-left, like firelight.
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.7, 0.42)
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-12, -38, 0)
	_vp.add_child(key)
	# Cold rim light from behind-right to cut the silhouette out of the dark.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.55, 0.65, 1.0)
	rim.light_energy = 1.1
	rim.rotation_degrees = Vector3(-20, 150, 0)
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.fov = 35
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)


## Shows this model. closeup = head and shoulders, rendered once.
func setup(model: Node3D, closeup: bool) -> void:
	_closeup = closeup
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	_holder.rotation = Vector3.ZERO
	model.rotation_degrees.y = 180  # models face -Z; the camera is on +Z
	_holder.add_child(model)
	if closeup:
		var face_y := _face_height(model)
		_cam.look_at_from_position(Vector3(0.0, face_y + 0.04, 1.1), Vector3(0.0, face_y, 0.0))
		_holder.rotation_degrees.y = -18
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		_cam.look_at_from_position(Vector3(0.0, 1.15, 3.7), Vector3(0.0, 1.05, 0.0))
		_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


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


func set_spinning(on: bool) -> void:
	_spin = on and not _closeup


func _process(delta: float) -> void:
	if _spin:
		_holder.rotation.y += delta * 0.6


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
