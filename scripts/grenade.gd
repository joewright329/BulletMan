extends RigidBody3D
## A thrown grenade. Every peer simulates its own copy for looks;
## only the host's copy deals damage.

const Explosion := preload("res://scripts/explosion.gd")
const FUSE := 2.2
const RADIUS := 5.5
const MAX_DAMAGE := 110.0

var thrower := 0
var thrown_from := Vector3.ZERO
var _t := 0.0


func _init() -> void:
	collision_layer = 4
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.3
	mat.friction = 0.8
	physics_material_override = mat
	var shape := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.12
	shape.shape = s
	add_child(shape)
	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	mesh.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.35, 0.2)
	mesh.material_override = m
	add_child(mesh)


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= FUSE:
		_explode()


func _explode() -> void:
	set_physics_process(false)
	if multiplayer.is_server():
		Explosion.server_blast(get_tree(), get_world_3d().direct_space_state, global_position, RADIUS,
			MAX_DAMAGE, thrower, "grenade", thrown_from)
	Explosion.flash(get_parent(), global_position, RADIUS)
	queue_free()
