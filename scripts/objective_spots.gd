extends RefCounted
## Where King of the Hill hills and the oddball go: spots the bots can already
## walk to (the ends of the map's BOT_ROUTES), near the middle first, spread apart.
## Same answer on every peer, so nothing needs sending.

static func pick(map: Node, count: int, min_gap: float) -> Array:
	var ends: Array = []
	var routes = map.get("BOT_ROUTES") if map else null
	if routes is Dictionary:
		var keys: Array = routes.keys()
		keys.sort()
		for k in keys:
			var r: Array = routes[k]
			if not r.is_empty():
				var e: Vector3 = r[-1]
				var dup := false
				for o in ends:
					if (o as Vector3).distance_to(e) < 2.0:
						dup = true
				if not dup:
					ends.append(e)
	if ends.is_empty():
		return [Vector3.ZERO]
	var mid := Vector3.ZERO
	for e in ends:
		mid += e
	mid /= ends.size()
	ends.sort_custom(func(a, b) -> bool:
		var da: float = Vector2(a.x - mid.x, a.z - mid.z).length()
		var db: float = Vector2(b.x - mid.x, b.z - mid.z).length()
		return da < db if absf(da - db) > 0.01 else a.x < b.x)
	var out: Array = []
	for e in ends:
		var ok := true
		for o in out:
			if Vector2(e.x - o.x, e.z - o.z).length() < min_gap:
				ok = false
				break
		if ok:
			out.append(e)
		if out.size() >= count:
			break
	return out


## The floor under a spot (route points can sit a little above it).
static func floor_below(node: Node3D, at: Vector3) -> Vector3:
	var space := node.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 6.0, 1)
	var hit := space.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else at


## A tall see-through beam that shows where to go from anywhere on the map.
static func beam(c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.18
	cyl.height = 30.0
	m.mesh = cyl
	m.position.y = 15.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(c.r, c.g, c.b, 0.35)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Colour for a player (their slot colour) or team.
static func colour_of(id: int) -> Color:
	var t := Net.team_of(id)
	if t >= 0:
		return Net.TEAM_COLORS[t]
	var cols: Array = load("res://scripts/player.gd").COLORS
	return cols[Net.slot_of(id) % cols.size()]
