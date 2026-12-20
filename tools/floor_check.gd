extends Node
## Dev check: "floors" you can see but not stand on. On each map, every visible,
## flat, wide mesh (top face 0.3 m+ above the map's lowest ground) is sampled on a
## grid; where a ray straight down from just above its top finds no collision within
## 0.4 m, a player would fall through what looks like floor (Joe 2026-12-20: Polar
## "falling through gaps", Foundry "fell through the floor").
##   godot --headless --path . res://tools/floor_check.tscn [-- --map=ID]

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
	for id in Maps.MAPS.keys():
		if only != "" and id != only:
			continue
		var map: Node3D = Maps.build(id)
		add_child(map)
		for i in 8:
			await get_tree().physics_frame
		var space := get_viewport().get_world_3d().direct_space_state
		var bad := 0
		var seen := {}
		for mi in map.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			var ab: AABB = mi.global_transform * mi.mesh.get_aabb()
			if ab.size.y > 0.8 or ab.size.x < 1.2 or ab.size.z < 1.2 or ab.size.x > 60 or ab.size.z > 60:
				continue
			var top := ab.end.y
			var holes := 0
			var tests := 0
			var where := Vector3.ZERO
			var sx := maxi(2, int(ab.size.x / 0.8))
			var sz := maxi(2, int(ab.size.z / 0.8))
			for ix in sx:
				for iz in sz:
					var p := Vector3(ab.position.x + (ix + 0.5) * ab.size.x / sx, top, ab.position.z + (iz + 0.5) * ab.size.z / sz)
					# only where the mesh really has a top face here
					var vis := _hits_mesh(mi, p)
					if not vis:
						continue
					tests += 1
					var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p - Vector3.UP * 0.4, 1)
					if space.intersect_ray(q).is_empty():
						# anything below to stand on within a short drop? then it's just a thin skin
						var q2 := PhysicsRayQueryParameters3D.create(p, p - Vector3.UP * 1.2, 1)
						if space.intersect_ray(q2).is_empty():
							holes += 1
							where = p
			if tests > 0 and holes > 0:
				var key := "%s %s" % [mi.name, where.snapped(Vector3.ONE)]
				if seen.has(key):
					continue
				seen[key] = true
				bad += 1
				print("FLOOR HOLE %s %s at %s: %d of %d points have no collision under them" % [id, mi.get_path().get_concatenated_names().right(60), where.snapped(Vector3.ONE * 0.1), holes, tests])
		print("FLOOR MAP %s holes %d" % [id, bad])
		map.queue_free()
		await get_tree().process_frame
	get_tree().quit()


## A ray down through the mesh's own triangles (top face under this x,z?).
func _hits_mesh(mi: MeshInstance3D, p: Vector3) -> bool:
	var tm: TriangleMesh = mi.get_meta("_tm") if mi.has_meta("_tm") else null
	if tm == null:
		tm = mi.mesh.generate_triangle_mesh()
		mi.set_meta("_tm", tm)
	if tm == null:
		return false
	var inv := mi.global_transform.affine_inverse()
	var from := inv * (p + Vector3.UP * 0.05)
	var dir := (inv.basis * Vector3.DOWN).normalized()
	var r: Dictionary = tm.intersect_ray(from, dir)
	if r.is_empty():
		return false
	var hit: Vector3 = mi.global_transform * r["position"]
	return absf(hit.y - p.y) < 0.15
