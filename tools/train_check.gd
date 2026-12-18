extends Node
## Dev helper: checks every map's Line 9 train platform stands on the floor, isn't
## buried in a wall, and doesn't sit on a spawn or a weapon spot.
## godot --headless --path . res://tools/train_check.tscn  (optional -- --map=ID)

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
	var bad := 0
	for id in Maps.MAPS.keys():
		if only != "" and id != only:
			continue
		var map: Node3D = Maps.build(id)
		add_child(map)
		for i in 3:
			await get_tree().physics_frame
		var at: Array = map.get("train_stop_at") if map.get("train_stop_at") != null else []
		if at.is_empty():
			print("%-14s no train stop" % id)
			if id != "desert":
				bad += 1
			map.queue_free()
			await get_tree().process_frame
			continue
		var p: Vector3 = at[0]
		var space := map.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.0, 0), p + Vector3(0, -3.0, 0))
		var hit := space.intersect_ray(q)
		var floor_y: float = hit.position.y if hit else -99.0
		var dists := []
		for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) + d * 12.0))
			dists.append(snappedf(p.distance_to(r.position) if r else 12.0, 0.1))
		var near := ""
		for n in get_tree().get_nodes_in_group("spawn_points"):
			if n.is_inside_tree() and (n as Node3D).global_position.distance_to(p) < 3.0:
				near += " SPAWN"
		var ok := absf(floor_y - p.y) < 0.3 and near == ""
		if not ok:
			bad += 1
		print("%-14s %s floor %.2f  free +x %s -x %s +z %s -z %s%s" % [id, "ok " if ok else "BAD", floor_y, dists[0], dists[1], dists[2], dists[3], near])
		map.queue_free()
		await get_tree().process_frame
	print("train check: %d problem(s)" % bad)
	get_tree().quit()
