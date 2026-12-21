extends Node
## Dev check: things you can see but walk or jump straight through. Lists every drawn
## mesh (not particles) big enough to look solid, low enough to touch from the floor
## under it (bottom within 3.6 m: head height plus a jump), with no collision
## anywhere along lines through its middle. Prints GHOST lines (biggest first) for a person to judge:
## hanging lanterns and tarps up high are meant to be looks-only; a crate is not.
##   godot --headless --path . res://tools/ghost_check.tscn -- --map=wet_market

const Maps := preload("res://scripts/maps.gd")
const REACH := 3.6


func _ready() -> void:
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	for i in 40:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	var found: Array = []
	var seen := {}
	for n in map.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g is GPUParticles3D or g is CPUParticles3D or g is Label3D or g is Sprite3D:
			continue
		if g.transparency > 0.5 or g.layers == 0:
			continue
		var bb: AABB = g.global_transform * g.get_aabb()
		var sz := bb.size
		var dims := [sz.x, sz.y, sz.z]
		dims.sort()
		if dims[1] < 0.3 or dims[1] * dims[2] < 0.6 or sz.x > 20.0 or sz.z > 20.0 or sz.y > 15.0:
			continue   # poles, wires, little things; a thin tarp or slab still counts
		var path := str(map.get_path_to(g))
		var up: Node = g
		while up != map and up.get_script() == null and not up.has_meta("prop"):
			up = up.get_parent()
		if up.has_meta("prop"):
			path = "[%s] %s" % [up.get_meta("prop"), path]
		elif up != map:
			path = "[%s] %s" % [(up.get_script() as Script).resource_path.get_file(), path]
		if "Pickups/" in path or "Equipment/" in path or "GrenadeSpots/" in path or "Powerups/" in path:
			continue   # pick-ups are meant to be walked through
		var c := bb.get_center()
		# the floor under it (ignoring the thing itself, which has no collision anyway)
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, bb.position.y - 0.05, c.z), Vector3(c.x, bb.position.y - 40.0, c.z), 1))
		var floor_y: float = (down["position"] as Vector3).y if down else bb.position.y
		if bb.position.y - floor_y > REACH:
			continue
		# anything solid inside it? Rays through its middle along each axis (map blocks are
		# hollow trimesh collision, so a shape test inside a solid block finds nothing).
		var solid := false
		for ax in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			var half: Vector3 = ax * (sz * 0.5 + Vector3.ONE * 0.05)
			for off in [Vector3.ZERO, (Vector3.ONE - ax) * sz * 0.2, -(Vector3.ONE - ax) * sz * 0.2]:
				var a: Vector3 = c + off - half
				var b: Vector3 = c + off + half
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)) or space.intersect_ray(PhysicsRayQueryParameters3D.create(b, a, 1)):
					solid = true
					break
			if solid:
				break
		if solid:
			continue
		var key := "%d,%d,%d" % [roundi(c.x * 2), roundi(c.y * 2), roundi(c.z * 2)]
		if seen.has(key):
			continue
		seen[key] = true
		found.append([sz.x * sz.y * sz.z, path, c, sz, bb.position.y - floor_y])
	found.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for f in found:
		var c: Vector3 = f[2]
		var sz: Vector3 = f[3]
		print("GHOST %s vol=%.2f at=(%.1f,%.1f,%.1f) size=(%.1f,%.1f,%.1f) above_floor=%.1f %s" % [id, f[0], c.x, c.y, c.z,
			sz.x, sz.y, sz.z, f[4], f[1].substr(0, 90)])
	print("GHOST %s total=%d" % [id, found.size()])
	get_tree().quit()
