extends Node
## Dev helper: is a spot free for a player? Prints overlap and room to move in 8 directions.
## godot --headless --path . res://tools/spot_check.tscn -- --map=office --pts="-17.5,0.2,-6;-15,0.2,-6"

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var pts: Array[Vector3] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pts="):
			for t in a.substr(6).split(";"):
				var v := t.split_floats(",")
				pts.append(Vector3(v[0], v[1], v[2]))
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	for i in 3:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	if "--spawns" in OS.get_cmdline_user_args():   # check every spawn point of the map
		for m in get_tree().get_nodes_in_group("spawn_points"):
			pts.append((m as Node3D).global_position)
	for p in pts:
		var sh := CapsuleShape3D.new()
		sh.radius = 0.45
		sh.height = 1.8
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform = Transform3D(Basis(), p + Vector3(0, 1.0, 0))
		q.collision_mask = 1
		var hits := space.intersect_shape(q, 4).size()
		# clearance: rays from 4 m out toward the spot (they start outside walls, so a spot
		# buried in a thin wall shows ~0), the smallest at knee and head height
		var room := []
		for k in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			var best := 4.0
			for hy in [0.4, 1.5]:
				var c := p + Vector3(0, hy, 0)
				var r := PhysicsRayQueryParameters3D.create(c + d * 4.0, c, 1)
				r.hit_back_faces = true
				var h := space.intersect_ray(r)
				if not h.is_empty():
					best = minf(best, (h.position - c).length())
			room.append(snappedf(best, 0.1))
		if "--grid" in OS.get_cmdline_user_args():
			var mn: float = room.min()
			if mn < 0.7 or hits > 0:
				continue
		var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.1, 0), p + Vector3(0, 2.2, 0), 1))
		print("SPOT %s overlaps=%d up_blocked=%s room(N,NW,W,SW,S,SE,E,NE)=%s" % [p, hits, not up.is_empty(), room])
	get_tree().quit()
