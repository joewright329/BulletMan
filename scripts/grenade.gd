extends RigidBody3D
## A thrown grenade. Every peer simulates its own copy for looks;
## only the host's copy deals damage.

const FUSE := 2.2
const RADIUS := 5.5
const MAX_DAMAGE := 110.0

var thrower := 0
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
		var space := get_world_3d().direct_space_state
		for p in get_tree().get_nodes_in_group("players"):
			if not p.alive:
				continue
			var center: Vector3 = p.global_position + Vector3.UP * 0.9
			var dist := global_position.distance_to(center)
			if dist > RADIUS:
				continue
			# Walls block the blast.
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.2, center, 1)
			if not space.intersect_ray(q).is_empty():
				continue
			p.server_take_damage(MAX_DAMAGE * (1.0 - dist / RADIUS), thrower)
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = RADIUS * 0.5
	sm.height = RADIUS
	sm.radial_segments = 8
	sm.rings = 4
	flash.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.7, 0.3, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.material_override = m
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.4)
	light.light_energy = 4.0
	light.omni_range = RADIUS * 2.0
	get_parent().add_child(flash)
	flash.global_position = global_position
	flash.add_child(light)
	get_tree().create_timer(0.15).timeout.connect(flash.queue_free)
	queue_free()
