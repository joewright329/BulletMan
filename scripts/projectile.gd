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
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	var bolt := Weapons.type_of(wid) == "bolt"
	cm.top_radius = 0.02 if bolt else 0.05
	cm.bottom_radius = 0.03 if bolt else 0.09
	cm.height = 0.6 if bolt else 0.5
	cm.radial_segments = 6
	mesh.mesh = cm
	mesh.rotation_degrees.x = -90
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.35, 0.2) if bolt else Color(0.9, 0.5, 0.2)
	m.emission_enabled = not bolt
	m.emission = Color(1.0, 0.6, 0.2)
	mesh.material_override = m
	add_child(mesh)
	_face(velocity)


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
	Explosion.flash(get_parent(), at, float(_d["blast_radius"]))
	queue_free()
