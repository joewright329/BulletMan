extends Node
## Dev helper: measures a map for layout comparisons (walkable area, sightlines,
## spawn spacing) and dumps the reachable navmesh as JSON.
## godot --headless --path . res://tools/map_measure.tscn -- --map=desert --out=/tmp/m.json

const Maps := preload("res://scripts/maps.gd")
const Nav := preload("res://scripts/bot_nav.gd")
const EYE := 1.6


func _ready() -> void:
	var out := "/tmp/measure.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	var spawns: Array = []
	for m in get_tree().get_nodes_in_group("spawn_points"):
		spawns.append(m.global_position)
	var weapons: Array = []
	for n in get_tree().get_nodes_in_group("pickups"):
		weapons.append({"at": _v(n.global_position), "power": n.is_power()})
	Nav.ensure(map)
	var waited := 0
	while not Nav._ready_now() and waited < 3000:
		await get_tree().physics_frame
		waited += 1
	for i in 10:
		await get_tree().physics_frame
	var nm: NavigationMesh = Nav._region.navigation_mesh
	var verts := nm.get_vertices()
	var starts: Array = []
	for s in spawns:
		starts.append(Nav.snap(s))
	var polys: Array = []
	var pts: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for pi in nm.get_polygon_count():
		var idx := nm.get_polygon(pi)
		var poly: Array = []
		var c := Vector3.ZERO
		for k in idx:
			poly.append(idx[0] * 0 + k)
			c += verts[k]
		c /= float(idx.size())
		var ok := false
		for st in starts:
			var pth := Nav.path(st, c)
			if pth.size() > 0 and pth[pth.size() - 1].distance_to(c) < 0.6:
				ok = true
				break
		polys.append({"i": Array(idx), "ok": ok})
		if ok:
			# area-weighted sample points: centre + a few random points in the fan
			var area := 0.0
			for t in range(1, idx.size() - 1):
				area += (verts[idx[t]] - verts[idx[0]]).cross(verts[idx[t + 1]] - verts[idx[0]]).length() * 0.5
			var n := 1 + int(area / 6.0)
			for j in mini(n, 6):
				var t := rng.randi_range(1, idx.size() - 2)
				var a := rng.randf()
				var b := rng.randf()
				if a + b > 1.0:
					a = 1.0 - a
					b = 1.0 - b
				var p: Vector3 = verts[idx[0]] + (verts[idx[t]] - verts[idx[0]]) * a + (verts[idx[t + 1]] - verts[idx[0]]) * b
				pts.append(p)
	# cap points
	while pts.size() > 700:
		pts.remove_at(rng.randi_range(0, pts.size() - 1))
	# sightlines: for each point, farthest other point visible at eye height
	var far: Array = []
	var longest := 0.0
	var longest_pair := []
	for i in pts.size():
		var best := 0.0
		for j in pts.size():
			if i == j:
				continue
			var a: Vector3 = pts[i] + Vector3.UP * EYE
			var b: Vector3 = pts[j] + Vector3.UP * EYE
			var d := a.distance_to(b)
			if d <= best:
				continue
			var q := PhysicsRayQueryParameters3D.create(a, b, 1)
			if space.intersect_ray(q).is_empty():
				best = d
		far.append(best)
		if best > longest:
			longest = best
	# long-range exposure: of pairs more than 35 m apart (eye height), the share that see each other
	var lv := 0
	var lt := 0
	var mid_v := 0
	var mid_t := 0
	for i in range(0, pts.size(), 3):
		for j in range(i + 3, pts.size(), 3):
			var a: Vector3 = pts[i] + Vector3.UP * EYE
			var b: Vector3 = pts[j] + Vector3.UP * EYE
			var d := a.distance_to(b)
			if d < 20.0:
				continue
			var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()
			if d > 35.0:
				lt += 1
				lv += int(seen)
			else:
				mid_t += 1
				mid_v += int(seen)
	# spawn-to-spawn walking distances
	var sp: Array = []
	for i in starts.size():
		var row: Array = []
		for j in starts.size():
			var pth := Nav.path(starts[i], starts[j])
			var L := 0.0
			for k in range(1, pth.size()):
				L += pth[k].distance_to(pth[k - 1])
			if pth.size() == 0 or pth[pth.size() - 1].distance_to(starts[j]) > 1.0:
				L = -1.0
			row.append(snappedf(L, 0.1))
		sp.append(row)
	var vv: Array = []
	for v in verts:
		vv.append(_v(v))
	var data := {"map": id, "name": Maps.NAMES.get(id, id), "verts": vv, "polys": polys,
		"far": far, "pts": pts.map(func(p): return _v(p)), "spawns": spawns.map(func(p): return _v(p)),
		"spawn_paths": sp, "weapons": weapons, "long_vis": float(lv) / maxf(1, lt), "mid_vis": float(mid_v) / maxf(1, mid_t)}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	print("MEASURE %s pts=%d longest=%.1f long_vis=%.2f mid_vis=%.2f -> %s" % [id, pts.size(), longest, float(lv) / maxf(1, lt), float(mid_v) / maxf(1, mid_t), out])
	get_tree().quit()


func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)]
