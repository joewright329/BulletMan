extends Node3D
## A fired projectile: a rocket (explodes on contact) or a crossbow bolt (flies in a
## slight arc, sticks into whatever it hits, then pops a second later).
## Every peer flies its own copy for looks. The host decides hits and explosions and
## tells everyone (same node name on every peer, so the RPCs below line up).

const Weapons := preload("res://scripts/weapons.gd")
const Explosion := preload("res://scripts/explosion.gd")
const MAX_LIFE := 6.0

var wid := "rocket"
var shooter := 0
var shooter_rid := RID()
var velocity := Vector3.ZERO
var _d: Dictionary
var _start := Vector3.ZERO
var _t := 0.0
var _stuck := false
var _stuck_to: Node3D = null
var _offset := Vector3.ZERO
var _done := false


func _ready() -> void:
	_d = Weapons.def(wid)
	_start = global_position
	add_to_group("projectiles")
	_build_look()
	_face(velocity)


# ---- looks only: the body, and for a rocket its flame, light and smoke trail

const Tex := preload("res://scripts/art/fx_tex.gd")
const TRAIL_LIFE := 0.95
var _trail: CPUParticles3D = null


func _build_look() -> void:
	if Weapons.type_of(wid) == "bolt":
		_part(0.009, 0.013, 0.56, 0.0, Color(0.16, 0.15, 0.14), 0.4)      # carbon shaft
		_part(0.0, 0.024, 0.09, -0.32, Color(0.6, 0.6, 0.62), 0.25, 0.9)   # broadhead
		for i in 3:   # fletching
			var fin := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.004, 0.05, 0.12)
			fin.mesh = bm
			fin.material_override = Tex.bit_mat(Color(0.75, 0.22, 0.12))
			add_child(fin)
			fin.rotation.z = TAU * i / 3.0
			fin.position = Basis(Vector3.BACK, TAU * i / 3.0) * Vector3(0, 0.03, 0) + Vector3(0, 0, 0.22)
		return
	_part(0.055, 0.055, 0.34, 0.0, Color(0.3, 0.33, 0.24), 0.5)            # olive body
	_part(0.0, 0.058, 0.16, -0.25, Color(0.17, 0.17, 0.18), 0.35, 0.5)     # nose
	_part(0.06, 0.06, 0.03, -0.12, Color(0.75, 0.5, 0.12), 0.5)            # brass band
	_part(0.045, 0.06, 0.07, 0.2, Color(0.12, 0.12, 0.13), 0.4, 0.7)       # nozzle
	for i in 2:   # crossed tail fins
		var f := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.24, 0.008, 0.11)
		f.mesh = fm
		f.material_override = Tex.bit_mat(Color(0.2, 0.21, 0.2), 0.5)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f)
		f.rotation.z = PI * 0.25 + PI * 0.5 * i
		f.position.z = 0.17
	# The motor: a jet of flame out of the back and a hot glow round it.
	for i in 2:
		var q := QuadMesh.new()
		q.size = Vector2(0.34, 0.85)
		var t := MeshInstance3D.new()
		t.mesh = q
		t.material_override = Tex.flash_mat("flash_side%d" % i, Color(1.7, 1.45, 1.15), false)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		t.basis = Basis(Vector3.BACK, PI * 0.5 * i) * Basis(Vector3.RIGHT, PI * 0.5)   # the tip points back
		t.position.z = 0.6
	var glow := MeshInstance3D.new()
	glow.mesh = Tex.quad(0.5)
	glow.material_override = Tex.flash_mat("flash_front1", Color(1.3, 1.1, 0.9), true)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)
	glow.position.z = 0.26
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.65, 0.32)
	l.light_energy = 2.5
	l.omni_range = 5.0
	l.shadow_enabled = false
	add_child(l)
	l.position.z = 0.5
	_trail = CPUParticles3D.new()
	_trail.amount = Tex.Gfx.count(64)
	_trail.lifetime = TRAIL_LIFE
	_trail.local_coords = false
	_trail.fract_delta = true
	_trail.mesh = Tex.quad(0.95)
	_trail.material_override = Tex.particle_mat(Tex.puff(8), true)   # soft: the puffs join into one line
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_trail.emission_box_extents = Vector3(0.03, 0.03, 0.3)   # fills the gaps between frames
	_trail.direction = Vector3.BACK
	_trail.spread = 20.0
	_trail.initial_velocity_min = 0.3
	_trail.initial_velocity_max = 1.2
	_trail.gravity = Vector3(0, 0.4, 0)
	_trail.angle_max = 360.0
	_trail.scale_amount_min = 0.7
	_trail.scale_amount_max = 1.2
	_trail.scale_amount_curve = Tex.curve([[0.0, 0.65], [0.2, 1.0], [1.0, 1.7]])
	_trail.color_ramp = Tex.ramp([[0.0, Color(2.0, 1.3, 0.7, 0.7)], [0.08, Color(0.9, 0.88, 0.86, 0.5)], [0.5, Color(0.88, 0.87, 0.86, 0.3)], [1.0, Color(0.85, 0.85, 0.85, 0.0)]])
	add_child(_trail)
	_trail.position.z = 0.4


## A round part of the body, its axis along the flight: front radius, back radius, length, where.
func _part(front: float, back: float, length: float, z: float, col: Color, rough: float, metal := 0.0) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = front
	cm.bottom_radius = back
	cm.height = length
	cm.radial_segments = 10
	cm.rings = 0
	var m := MeshInstance3D.new()
	m.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	m.material_override = mat
	m.rotation_degrees.x = -90
	m.position.z = z
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


## The smoke outlives the rocket: it stays in the air behind the blast and thins away.
func _leave_trail() -> void:
	if _trail == null or not is_inside_tree():
		return
	var t := _trail
	_trail = null
	t.reparent(get_parent())
	t.emitting = false
	t.get_tree().create_timer(TRAIL_LIFE + 0.2).timeout.connect(t.queue_free)


func _face(v: Vector3) -> void:
	if v.length() > 0.01:
		look_at(global_position + v, Vector3.UP if absf(v.normalized().y) < 0.99 else Vector3.RIGHT)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _stuck:
		if _stuck_to and is_instance_valid(_stuck_to):
			global_position = _stuck_to.global_position + _offset
		if _t > MAX_LIFE + 3.0:
			queue_free()  # never heard from the host: tidy up
		return
	velocity.y -= float(_d.get("gravity", 0.0)) * delta
	var from := global_position
	var to := from + velocity * delta
	var host := multiplayer.is_server()
	# The host checks players too; other peers only stop at walls (for looks).
	var mask := (1 | 2) if host else 1
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, [shooter_rid] if _t < 0.25 else [])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		var at: Vector3 = hit["position"] - velocity.normalized() * 0.1
		global_position = at
		if host:
			_server_hit(at, hit["collider"])
		else:
			_stuck = true  # wait for the host to say what happened
	elif _t > MAX_LIFE:
		if host:
			_server_explode(to)
		else:
			queue_free()
	else:
		global_position = to
		_face(velocity)


func _server_hit(at: Vector3, collider: Object) -> void:
	if Weapons.type_of(wid) == "bolt":
		var target_id := 0
		var offset := at
		if collider and collider.has_method("server_take_damage"):
			target_id = collider.peer_id
			offset = at - collider.global_position
			collider.server_take_damage(float(_d["damage"]), shooter, {"w": wid, "from": _start,
				"dist": _start.distance_to(at), "stuck": true})
		_stick.rpc(target_id, offset, at)
		get_tree().create_timer(float(_d["fuse"])).timeout.connect(func() -> void:
			if is_inside_tree():
				_server_explode(global_position))
	else:
		_server_explode(at)


func _server_explode(at: Vector3) -> void:
	if _done:
		return
	Explosion.server_blast(get_tree(), get_world_3d().direct_space_state, at, float(_d["blast_radius"]),
		float(_d["blast_damage"]), shooter, wid, _start)
	_boom.rpc(at)


@rpc("authority", "call_local", "reliable")
func _stick(target_id: int, offset: Vector3, at: Vector3) -> void:
	_stuck = true
	_stuck_to = Net.player_node(target_id) if target_id != 0 else null
	_offset = offset
	global_position = _stuck_to.global_position + offset if _stuck_to else at


@rpc("authority", "call_local", "reliable")
func _boom(at: Vector3) -> void:
	_done = true
	_leave_trail()
	Explosion.flash(get_parent(), at, float(_d["blast_radius"]))
	queue_free()
