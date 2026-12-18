extends Node
## Dev helper: suggests jump pad pairs (low floor -> higher floor) and teleporter
## pairs for a map. Prints them; a person picks and pastes them in.
## godot --headless --path . res://tools/launch_finder.tscn -- --map=desert

const Maps := preload("res://scripts/maps.gd")

var space: PhysicsDirectSpaceState3D
var q := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	for i in 3:
		await get_tree().physics_frame
	space = map.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	q.shape = cap
	q.collision_mask = 1 | 2
	var avoid: Array[Vector3] = []
	for m in get_tree().get_nodes_in_group("spawn_points"):
		avoid.append(m.global_position)
	if map.get("FLAG_BASES") != null:
		for f in map.FLAG_BASES:
			avoid.append(f)
	var danger: Array = []
	if map.get("BOT_AVOID") != null:
		danger.append_array(map.BOT_AVOID)
	var floors: Array[Vector3] = []
	var flat := {}
	var x := -46.0
	while x <= 46.0:
		var z := -46.0
		while z <= 46.0:
			var y := 40.0
			for n in 6:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y, z), Vector3(x, -6, z), 1))
				if not hit:
					break
				var p: Vector3 = hit.position
				if hit.normal.y > 0.7 and _clear(p):
					var bad := false
					for d in danger:
						if (d as AABB).grow(1.0).has_point(p):
							bad = true
					for a in avoid:
						if Vector2(a.x - p.x, a.z - p.z).length() < 3.0 and absf(a.y - p.y) < 2.0:
							bad = true
					floors.append(p)
					if not bad and hit.normal.y > 0.95:
						flat[p] = true
				y = p.y - 0.3
			z += 2.0
		x += 2.0
	# keep floor reachable on foot from a spawn (neighbours within 1.1 m height, no wall between)
	var spawns: Array[Vector3] = []
	for m in get_tree().get_nodes_in_group("spawn_points"):
		spawns.append(m.global_position)
	var cells := {}
	for f in floors:
		var k := Vector2i(roundi(f.x / 2.0), roundi(f.z / 2.0))
		if not cells.has(k):
			cells[k] = []
		cells[k].append(f)
	var seen := {}
	var queue: Array[Vector3] = []
	for sp in spawns:
		var bestf = null
		var bd0 := 3.5
		for f in floors:
			var d := f.distance_to(sp)
			if d < bd0:
				bd0 = d
				bestf = f
		if bestf != null and not seen.has(bestf):
			seen[bestf] = true
			queue.append(bestf)
	while not queue.is_empty():
		var a: Vector3 = queue.pop_back()
		var ka := Vector2i(roundi(a.x / 2.0), roundi(a.z / 2.0))
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for b in cells.get(ka + off, []):
				if seen.has(b) or absf(b.y - a.y) > 1.6:
					continue
				var hi := maxf(a.y, b.y) + 0.9
				var r := PhysicsRayQueryParameters3D.create(Vector3(a.x, hi, a.z), Vector3(b.x, hi, b.z), 1 | 2)
				if space.intersect_ray(r).is_empty():
					seen[b] = true
					queue.append(b)
	floors = floors.filter(func(f): return seen.has(f) and flat.has(f))
	# jump pads: rise 2.5..9 m over 6..16 m, clear arc
	var pads := []
	for a in floors:
		for b in floors:
			var rise: float = b.y - a.y
			if rise < 2.5 or rise > 9.0:
				continue
			var h := Vector2(b.x - a.x, b.z - a.z).length()
			if h < 6.0 or h > 16.0:
				continue
			if not _arc_clear(a, b):
				continue
			pads.append([rise * 2.0 - absf(h - 10.0) * 0.3, a, b])
	pads.sort_custom(func(u, v): return u[0] > v[0])
	var picked := []
	for p in pads:
		var ok := true
		for k in picked:
			if (k[1] as Vector3).distance_to(p[1]) < 14.0 or (k[2] as Vector3).distance_to(p[2]) < 14.0:
				ok = false
		if ok:
			picked.append(p)
		if picked.size() >= 6:
			break
	var out := []
	for p in picked:
		out.append("[%s, %s] rise %.1f" % [_v(p[1]), _v(p[2]), (p[2] as Vector3).y - (p[1] as Vector3).y])
	print("PADS %s (%d floor pts, %d pairs):\n  %s" % [id, floors.size(), pads.size(), "\n  ".join(out)])
	# teleporters: two ground-level points far apart, near the edges, opposite sides
	var ground := floors.filter(func(p): return p.y < 1.0)
	var best := []
	var bd := 0.0
	for i in range(0, ground.size(), 3):
		for j in range(i + 1, ground.size(), 3):
			var a: Vector3 = ground[i]
			var b: Vector3 = ground[j]
			var d := a.distance_to(b)
			var edge := minf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length())
			var fl := 99.0
			if map.get("FLAG_BASES") != null:
				for f in map.FLAG_BASES:
					fl = minf(fl, minf(a.distance_to(f), b.distance_to(f)))
			var sc := d + edge * 0.5 + minf(fl, 20.0) * 2.0
			if d > 30.0 and fl > 12.0 and sc > bd:
				bd = sc
				best = [a, b]
	if not best.is_empty():
		print("TELE %s: [%s, %s]" % [id, _v(best[0]), _v(best[1])])
	get_tree().quit()


func _clear(p: Vector3) -> bool:
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.15, 0))
	return space.intersect_shape(q, 1).is_empty()


func _arc_clear(a: Vector3, b: Vector3) -> bool:
	var top: float = maxf(a.y, b.y) + 2.5
	var prev := a + Vector3(0, 1.0, 0)
	for i in range(1, 13):
		var t := i / 12.0
		var p := a.lerp(b, t)
		# two-piece parabola up to the peak (at 60 % of the way) then down
		var peak_t := 0.6
		var y: float
		if t < peak_t:
			var u := t / peak_t
			y = lerpf(a.y, top, 1.0 - (1.0 - u) * (1.0 - u))
		else:
			var u := (t - peak_t) / (1.0 - peak_t)
			y = lerpf(top, b.y, u * u)
		p.y = y + 1.0
		for off in [Vector3.ZERO, Vector3(0, 0.8, 0), Vector3(0, -0.8, 0)]:
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(prev + off, p + off, 1 | 2)).is_empty():
				return false
		prev = p
	return true


func _v(p: Vector3) -> String:
	return "Vector3(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
