extends Node
## Dev check: on every map with teleporters, is each teleporter end (and each jump
## pad landing) clear for a player? Puts a player-sized capsule where the teleporter
## drops you and tries to walk 1.5 m in 8 directions. Prints TELE lines and
## TELE CHECK PASS / FAIL. Joe 2026-12-20: "went into purple thing and sort of got stuck".
## godot --headless --path . res://tools/tele_check.tscn

const Maps := preload("res://scripts/maps.gd")
const RADIUS := 0.4
const HEIGHT := 1.8

var bad := 0


func _ready() -> void:
	for id in Maps.MAPS.keys():
		var map: Node3D = Maps.build(id)
		add_child(map)
		for i in 12:
			await get_tree().physics_frame
		var teles = map.get("TELEPORTERS")
		var pads = map.get("JUMP_PADS")
		if teles is Array:
			for pair in teles:
				for end in pair:
					_check(map, id, "teleporter", end)
		if pads is Array:
			for pair in pads:
				_check(map, id, "pad landing", pair[1])
		map.queue_free()
		await get_tree().process_frame
	print("TELE CHECK %s (%d blocked)" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit()


func _check(map: Node3D, id: String, what: String, at: Vector3) -> void:
	var body := CharacterBody3D.new()
	body.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HEIGHT
	cs.shape = cap
	cs.position.y = HEIGHT / 2.0
	body.add_child(cs)
	map.add_child(body)
	body.global_position = at + Vector3.UP * 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (0.15 + HEIGHT / 2.0))
	q.exclude = [body.get_rid()]
	var inside := map.get_world_3d().direct_space_state.intersect_shape(q, 8)
	var free := 0
	for i in 8:
		var a := TAU * i / 8.0
		var mv := Vector3(sin(a), 0.0, cos(a)) * 1.5
		if not body.test_move(body.global_transform.translated(Vector3.UP * 0.05), mv):
			free += 1
	var names := []
	for h in inside:
		names.append(str(h["collider"].name) if h["collider"] else "?")
	var ok := inside.is_empty() and free >= 1
	if not ok:
		bad += 1
	print("TELE %s %s %s at %s: %s, %d/8 ways out %s" % ["OK " if ok else "BAD", id, what, at,
		"clear" if inside.is_empty() else "INSIDE " + ",".join(names), free, ""])
	body.queue_free()
