extends Node
## Dev check: builds every map and prints each weapon spot's gun(s) and each power-up /
## grenade spot, then FAIL lines if a spot still rotates, a map has more than 8 guns,
## a near-twin pair shares a map, or a grenade spot is not floating over floor.
## godot --headless --path . res://tools/fixed_guns_check.tscn

const Maps := preload("res://scripts/maps.gd")
const Loadout := preload("res://scripts/loadout.gd")
const TWINS := [["smg", "hornet"], ["burst", "longhorn"], ["shotgun", "twinbarrel"], ["sniper", "railgun"]]


func _ready() -> void:
	var fails := 0
	for id in Maps.MAPS:
		var map: Node3D = Maps.build(id)
		add_child(map)
		for i in 3:
			await get_tree().physics_frame
		var guns := {}
		var line := []
		for p in get_tree().get_nodes_in_group("pickups"):
			if not map.is_ancestor_of(p):
				continue
			line.append("%s=%s" % [p.name, ",".join(p.pool)])
			for w in p.pool:
				guns[w] = true
			if p.pool.size() != 1:
				print("FAIL %s %s rotates %s" % [id, p.name, p.pool]); fails += 1
		var ups := []
		var space := map.get_world_3d().direct_space_state
		for u in get_tree().get_nodes_in_group("powerups"):
			if not map.is_ancestor_of(u):
				continue
			ups.append("%s=%s" % [u.name, u.kind])
			var g: Vector3 = u.global_position
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 0.5, g + Vector3.DOWN * 1.5, 1))
			if hit.is_empty():
				print("FAIL %s %s no floor under %s" % [id, u.name, g]); fails += 1
		if guns.size() > 8 or guns.size() < 6:
			print("FAIL %s has %d guns" % [id, guns.size()]); fails += 1
		for t in TWINS:
			if guns.has(t[0]) and guns.has(t[1]):
				print("FAIL %s twins %s" % [id, t]); fails += 1
		print("MAP %s guns=%d %s" % [id, guns.size(), " ".join(line)])
		print("UPS %s %s" % [id, " ".join(ups)])
		map.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	print("FIXED_GUNS_CHECK fails=%d" % fails)
	get_tree().quit(1 if fails else 0)
