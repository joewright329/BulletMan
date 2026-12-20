extends Node
## Dev helper: suggests extra spawn points for a map, far from the existing
## ones, on open floor, clear of hazards. Prints them; a person pastes them in.
## godot --headless --path . res://tools/spawn_finder.tscn -- --map=desert --want=4

const Maps := preload("res://scripts/maps.gd")

func _ready() -> void:
	var want := 4
	var item_mode := false
	var max_r := 99.0   # --max-r=N: only spots within N m of the middle (equipment: stay in play)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--max-r="):
			max_r = float(a.substr(8))
		if a == "--items":
			item_mode = true
		if a.begins_with("--want="):
			want = int(a.substr(7))
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	for i in 3:
		await get_tree().physics_frame
	var existing: Array[Vector3] = []
	var levels := {}
	for m in get_tree().get_nodes_in_group("spawn_points"):
		existing.append(m.global_position)
		levels[snappedf(m.global_position.y - 0.2, 0.1)] = true
	var danger: Array = []
	if map.get("BOT_AVOID") != null:
		danger.append_array(map.BOT_AVOID)
	if map.has_method("bot_danger_zones"):
		if map.get("phases") and not map.phases.is_empty():
			for p in map.phases:
				map.debug_phase(p[0])
				var z: Array = map.bot_danger_zones()
				if z.size() <= 20:   # skip map-wide weather (Polar Outpost's whiteout)
					danger.append_array(z)
		elif map.has_method("_set_phase") and map.get("CYCLE") != null:
			for i in map.CYCLE.size():
				map._set_phase(i, 0.0)
				danger.append_array(map.bot_danger_zones())
	var items: Array[Vector3] = []
	for n in map.find_children("*", "Node3D", true, false):
		var sc: Script = n.get_script()
		if sc and (sc.resource_path.contains("pickup") or sc.resource_path.contains("powerup")):
			items.append(n.global_position)
	var space := map.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.5
	cap.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1 | 2
	var cands: Array[Vector3] = []
	for lvl in levels.keys():
		var x := -44.0
		while x <= 44.0:
			var z := -44.0
			while z <= 44.0:
				var top := Vector3(x, lvl + 1.2, z)
				var r := PhysicsRayQueryParameters3D.create(top, Vector3(x, lvl - 0.4, z), 1)
				var hit := space.intersect_ray(r)
				if hit and absf(hit.position.y - lvl) < 0.25 and hit.normal.y > 0.9:
					var p: Vector3 = hit.position + Vector3(0, 0.2, 0)
					q.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
					if space.intersect_shape(q, 1).is_empty():
						var bad := false
						for d in danger:
							if (d as AABB).grow(1.0).has_point(p):
								bad = true
						for it in items:
							if it.distance_to(p) < 6.0:
								bad = true

						if Vector2(p.x, p.z).length() < 9.0 or absf(p.x) > max_r or absf(p.z) > max_r:
							bad = true
						if not bad:
							cands.append(p)
				z += 1.5
			x += 1.5
	# keep only floor you can walk to from an existing spawn (same level, no wall between)
	var key := func(v: Vector3) -> Vector3i: return Vector3i(roundi(v.x / 1.5), roundi(v.y * 10.0), roundi(v.z / 1.5))
	var grid := {}
	for c in cands:
		grid[key.call(c)] = c
	var seen := {}
	var queue: Array[Vector3i] = []
	for e in existing:
		var best_k = null
		var best_d := 3.0
		for k in grid.keys():
			var d: float = (grid[k] as Vector3).distance_to(e)
			if d < best_d:
				best_d = d
				best_k = k
		if best_k != null and not seen.has(best_k):
			seen[best_k] = true
			queue.append(best_k)
	while not queue.is_empty():
		var k: Vector3i = queue.pop_back()
		var a: Vector3 = grid[k]
		for off in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
			var k2: Vector3i = k + off
			if seen.has(k2) or not grid.has(k2):
				continue
			var b: Vector3 = grid[k2]
			var r := PhysicsRayQueryParameters3D.create(a + Vector3(0, 0.9, 0), b + Vector3(0, 0.9, 0), 1 | 2)
			if space.intersect_ray(r).is_empty():
				seen[k2] = true
				queue.append(k2)
	var reach: Array[Vector3] = []
	for k in seen.keys():
		reach.append(grid[k])
	cands = reach
	if item_mode:
		cands = cands.filter(func(c): return existing.all(func(e): return e.distance_to(c) >= 4.0))
	var chosen: Array[Vector3] = []
	var pool := existing.duplicate()
	if item_mode:   # weapon spots: far from other pickups, may sit near spawns
		pool = items.duplicate()
	for k in want:
		var best := Vector3.ZERO
		var best_d := -1.0
		for c in cands:
			var dmin := 1e9
			for e in pool:
				dmin = minf(dmin, c.distance_to(e) + absf(c.y - e.y) * 2.0)
			# prefer ground floor a little
			dmin -= c.y * 0.5
			if dmin > best_d:
				best_d = dmin
				best = c
		if best_d < 0:
			break
		chosen.append(best)
		pool.append(best)
	var out := []
	for c in chosen:
		out.append("Vector3(%.1f, %.1f, %.1f)" % [c.x, c.y, c.z])
	print("SPAWNS %s (%d candidates, %d existing, %d items): %s" % [id, cands.size(), existing.size(), items.size(), ", ".join(out)])
	get_tree().quit()
