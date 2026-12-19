extends RefCounted
## Shared blast logic for grenades, rockets and mines.

static var _next_blast := 0
const PUSH := 9.0      # m/s sideways at the centre of a blast
const PUSH_UP := 5.5   # m/s upwards at the centre


## A fresh id that groups all the kills of one blast or one railgun beam.
static func new_blast_id() -> int:
	_next_blast += 1
	return _next_blast


## Host only: hurt every living player in range that a wall does not shield.
## Damage falls off with distance. All kills from one blast share a blast id
## (used for multi-kill medals).
static func server_blast(tree: SceneTree, space: PhysicsDirectSpaceState3D, at: Vector3, radius: float,
		max_damage: float, attacker: int, weapon: String, thrown_from: Vector3) -> void:
	_next_blast += 1
	for p in tree.get_nodes_in_group("players"):
		if not p.alive:
			continue
		var center: Vector3 = p.global_position + Vector3.UP * 0.9
		var dist := at.distance_to(center)
		if dist > radius:
			continue
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, center, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		p.server_take_damage(max_damage * (1.0 - dist / radius), attacker, {
			"w": weapon, "from": at, "blast": _next_blast,
			"dist": thrown_from.distance_to(center)})
		# Knockback: blasts shove you away and up (grenade jumps, rocket knockback).
		if p.alive and p.has_method("server_push"):
			var k := 1.0 - dist / radius
			var away := (center - at)
			away.y = 0.0
			p.server_push((away.normalized() if away.length() > 0.05 else Vector3.ZERO) * PUSH * k + Vector3.UP * PUSH_UP * k)


## Everyone: flash and light.
static func flash(parent: Node, at: Vector3, radius: float) -> void:
	var fl := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius * 0.5
	sm.height = radius
	sm.radial_segments = 8
	sm.rings = 4
	fl.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.7, 0.3, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl.material_override = m
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.4)
	light.light_energy = 4.0
	light.omni_range = radius * 2.0
	Net.explosion.emit(at)
	parent.add_child(fl)
	fl.global_position = at
	fl.add_child(light)
	parent.get_tree().create_timer(0.15).timeout.connect(fl.queue_free)
