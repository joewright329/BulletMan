extends Node3D
## A rocket. Every peer flies its own copy for looks; only the host's copy hurts.
## Flies straight and explodes on the first thing it touches (or after MAX_LIFE).

const Explosion := preload("res://scripts/explosion.gd")
const MAX_LIFE := 5.0

var shooter := 0
var shooter_rid := RID()
var velocity := Vector3.ZERO
var blast_damage := 160.0
var blast_radius := 5.0
var _start := Vector3.ZERO
var _t := 0.0


func _ready() -> void:
	_start = global_position
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.09
	cm.height = 0.5
	cm.radial_segments = 6
	mesh.mesh = cm
	mesh.rotation_degrees.x = -90
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.5, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.2)
	mesh.material_override = m
	add_child(mesh)
	if velocity.length() > 0.01:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.99 else Vector3.RIGHT)


func _physics_process(delta: float) -> void:
	_t += delta
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2, [shooter_rid] if _t < 0.25 else [])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		_explode(hit["position"] - velocity.normalized() * 0.2)
	elif _t > MAX_LIFE:
		_explode(to)
	else:
		global_position = to


func _explode(at: Vector3) -> void:
	set_physics_process(false)
	if multiplayer.is_server():
		Explosion.server_blast(get_tree(), get_world_3d().direct_space_state, at, blast_radius,
			blast_damage, shooter, "rocket", _start)
	Explosion.flash(get_parent(), at, blast_radius)
	queue_free()
