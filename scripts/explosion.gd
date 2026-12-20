extends RefCounted
## Shared blast logic for grenades, rockets and mines.

const ExplosionFx := preload("res://scripts/art/explosion_fx.gd")
const Equipment := preload("res://scripts/equipment.gd")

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
		if Equipment.bubble_blocks(tree, at, center) != null:
			continue   # a bubble shield between: no damage, no shove
		p.server_take_damage(max_damage * (1.0 - dist / radius), attacker, {
			"w": weapon, "from": at, "blast": _next_blast,
			"dist": thrown_from.distance_to(center)})
		# Knockback: blasts shove you away and up (grenade jumps, rocket knockback).
		if p.alive and p.has_method("server_push"):
			var k := 1.0 - dist / radius
			var away := (center - at)
			away.y = 0.0
			p.server_push((away.normalized() if away.length() > 0.05 else Vector3.ZERO) * PUSH * k + Vector3.UP * PUSH_UP * k)
	# Explosive barrels and glass in range (scripts/breakables.gd): one blast can set off the next.
	for b in tree.get_nodes_in_group("breakables"):
		b.server_blast(at, radius, attacker)


## Everyone: fire, smoke, debris and light (scripts/art/explosion_fx.gd).
static func flash(parent: Node, at: Vector3, radius: float) -> void:
	Net.explosion.emit(at)
	ExplosionFx.play(parent, at, radius)
