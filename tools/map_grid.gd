extends Node
## Dev helper: a top-down height grid of a map, plus where its spawns, weapon spots,
## power-ups and flag bases are, as JSON (for playtest heatmaps drawn in Python).
## godot --headless --path . res://tools/map_grid.tscn -- --map=desert --out=/tmp/desert_grid.json

const Maps := preload("res://scripts/maps.gd")
const STEP := 0.5
const Nav := preload("res://scripts/bot_nav.gd")


func _ready() -> void:
	var out := "/tmp/grid.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	var pts: Array[Vector3] = []
	var marks := {"spawns": [], "weapons": [], "powerups": [], "flags": [], "launchers": []}
	for m in get_tree().get_nodes_in_group("spawn_points"):
		pts.append(m.global_position)
		marks["spawns"].append(_v(m.global_position))
	for n in get_tree().get_nodes_in_group("pickups"):
		pts.append(n.global_position)
		marks["weapons"].append({"at": _v(n.global_position), "power": n.is_power(), "name": str(n.name)})
	for n in get_tree().get_nodes_in_group("powerups"):
		marks["powerups"].append({"at": _v(n.global_position), "name": str(n.name)})
	marks["equipment"] = []
	for n in get_tree().get_nodes_in_group("equipment_pickups"):
		marks["equipment"].append({"at": _v(n.global_position), "kind": str(n.kind)})
	if map.get("FLAG_BASES") != null:
		for f in map.FLAG_BASES:
			marks["flags"].append(_v(f))
	for k in ["JUMP_PADS", "TELEPORTERS"]:
		if map.get(k) != null:
			for pair in map.get(k):
				marks["launchers"].append({"kind": k, "from": _v(pair[0]), "to": _v(pair[1])})
	var routes = map.get("BOT_ROUTES")
	if routes is Dictionary:
		for r in routes:
			for v in routes[r]:
				pts.append(v)
	var lo := Vector3(INF, 0, INF)
	var hi := Vector3(-INF, 0, -INF)
	for v in pts:
		lo = Vector3(minf(lo.x, v.x), 0, minf(lo.z, v.z))
		hi = Vector3(maxf(hi.x, v.x), 0, maxf(hi.z, v.z))
	lo -= Vector3(8, 0, 8)
	hi += Vector3(8, 0, 8)
	var nx := int((hi.x - lo.x) / STEP) + 1
	var nz := int((hi.z - lo.z) / STEP) + 1
	var top := PackedFloat32Array()   # highest solid surface (NaN-free: -99 = nothing)
	var low := PackedFloat32Array()   # lowest floor with standing room (the ground level)
	for iz in nz:
		for ix in nx:
			var x := lo.x + ix * STEP
			var z := lo.z + iz * STEP
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -40, z), 1)
			var h := space.intersect_ray(q)
			top.append(float(h["position"].y) if not h.is_empty() else -99.0)
			var y := -99.0
			var from := 60.0
			for k in 6:
				var q2 := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -40, z), 1)
				var h2 := space.intersect_ray(q2)
				if h2.is_empty():
					break
				y = h2["position"].y
				from = y - 0.3
			low.append(y)
	# Walkable floor: the bot navmesh, keeping only polygons a player can reach
	# from a spawn (rock tops and closed-off roofs drop out).
	Nav.ensure(map)
	var waited := 0
	while not Nav._ready_now() and waited < 3000:
		await get_tree().physics_frame
		waited += 1
	for i in 10:
		await get_tree().physics_frame
	var navpolys: Array = []
	if Nav._ready_now():
		var nm: NavigationMesh = Nav._region.navigation_mesh
		var verts := nm.get_vertices()
		var starts: Array = []
		for s in marks["spawns"]:
			starts.append(Nav.snap(Vector3(s[0], s[1], s[2])))
		for pi in nm.get_polygon_count():
			var idx := nm.get_polygon(pi)
			var poly: Array = []
			var c := Vector3.ZERO
			for k in idx:
				poly.append([snappedf(verts[k].x, 0.05), snappedf(verts[k].y, 0.05), snappedf(verts[k].z, 0.05)])
				c += verts[k]
			c /= float(idx.size())
			var ok := false
			for st in starts:
				var pth := Nav.path(st, c)
				if pth.size() > 0 and pth[pth.size() - 1].distance_to(c) < 0.6:
					ok = true
					break
			navpolys.append({"p": poly, "ok": ok})
	var data := {"map": id, "nav": navpolys, "name": Maps.NAMES.get(id, id), "x0": lo.x, "z0": lo.z, "step": STEP, "nx": nx, "nz": nz,
		"top": Array(top), "low": Array(low), "marks": marks}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	print("GRID %s %dx%d -> %s" % [id, nx, nz, out])
	get_tree().quit()


func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)]
