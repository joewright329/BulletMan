extends Node
## Dev check: what each spawn point looks at. For every spawn it picks the way the
## player will face (same rule as player.spawn_yaw), then measures how far you can
## see that way: to the nearest solid thing (physics) and to the nearest thing drawn
## (any mesh box, solid or looks-only). Prints SPAWNVIEW lines; "BAD" when something
## is drawn within 2.5 m of your eyes.
##   godot --headless --path . res://tools/spawn_view.tscn -- --map=wet_market

const Maps := preload("res://scripts/maps.gd")
const Player := preload("res://scripts/player.gd")


func _ready() -> void:
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	for i in int(OS.get_environment("SV_WAIT") if OS.has_environment("SV_WAIT") else "40"):
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	var vis: Array = []
	for n in map.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g is GPUParticles3D or g is CPUParticles3D:
			continue
		var bb: AABB = g.global_transform * g.get_aabb()
		if bb.size.x > 30.0 or bb.size.z > 30.0 or bb.size.length() < 0.25:
			continue
		vis.append([bb, g])
	var bad := 0
	var pts := get_tree().get_nodes_in_group("spawn_points")
	for sp in pts:
		var pos: Vector3 = sp.global_position
		var eye := pos + Vector3.UP * Player.EYE_HEIGHT
		var yaw := _yaw(space, pos, eye)
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * 25.0, 1)
		var hit := space.intersect_ray(q)
		var solid := 25.0 if hit.is_empty() else eye.distance_to(hit["position"])
		var drawn := 25.0
		var what := ""
		for pair in vis:
			var bb: AABB = pair[0]
			if bb.has_point(eye):
				continue
			var h = bb.intersects_segment(eye, eye + dir * 25.0)
			if h == null or eye.distance_to(h) >= drawn:
				continue
			var d := _mesh_hit(pair[1], eye, eye + dir * 25.0)   # the box is only a hint: test the triangles
			if d < drawn:
				drawn = d
				what = str(map.get_path_to(pair[1]))
		var flag := "BAD" if drawn < 2.5 else ""
		if flag != "":
			bad += 1
		print("SPAWNVIEW %s %.1f %.1f %.1f yaw=%d solid=%.1f drawn=%.1f %s %s" % [id, pos.x, pos.y, pos.z,
			int(rad_to_deg(yaw)), solid, drawn, flag, what.substr(0, 70)])
	print("SPAWNVIEW %s total=%d bad=%d" % [id, pts.size(), bad])
	get_tree().quit()


## Distance along the segment to the first triangle of g's mesh (INF if none).
func _mesh_hit(g: GeometryInstance3D, a: Vector3, b: Vector3) -> float:
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is CSGShape3D:
		var arr: Array = (g as CSGShape3D).get_meshes()
		mesh = arr[1] if arr.size() > 1 else null
	elif g is MultiMeshInstance3D:
		return a.distance_to((g.global_transform * g.get_aabb()).intersects_segment(a, b))
	if mesh == null:
		return INF
	var tm := mesh.generate_triangle_mesh()
	if tm == null:
		return INF
	var inv := g.global_transform.affine_inverse()
	var r := tm.intersect_segment(inv * a, inv * b)
	if r.is_empty():
		return INF
	return a.distance_to(g.global_transform * (r["position"] as Vector3))


func _yaw(space: PhysicsDirectSpaceState3D, pos: Vector3, eye: Vector3) -> float:
	var to_mid := Vector3(-pos.x, 0.0, -pos.z)
	to_mid = to_mid.normalized() if to_mid.length() > 1.0 else Vector3.ZERO
	var best := 0.0
	var best_score := -INF
	for i in 16:
		var yaw := TAU * i / 16.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 25.0, 1))
		var clear := 25.0 if hit.is_empty() else eye.distance_to(hit["position"])
		var score := clear + 6.0 * dir.dot(to_mid)
		if clear < 3.0:
			score -= 20.0
		if score > best_score:
			best_score = score
			best = yaw
	return best
