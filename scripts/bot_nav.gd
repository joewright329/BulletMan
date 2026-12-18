extends RefCounted
## Pathfinding for playtest bots. Bakes a navigation mesh from the map's solid
## geometry (physics layer 1) once per map, cuts out the map's BOT_AVOID boxes
## (deep water, molten steel...), and answers "how do I walk from A to B".
## Only built where a bot plays, so normal players never pay for it.

static var _map_node: Node3D = null
static var _region: NavigationRegion3D = null
static var bake_ms := 0
static var polygons := 0
static var _baking := false


## Build (or reuse) the navmesh for this map. Call once when a bot starts.
static func ensure(map: Node3D) -> void:
	if map == null or (_map_node == map and (_baking or is_instance_valid(_region))):
		return
	_map_node = map
	_region = null
	var t0 := Time.get_ticks_msec()
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.3
	nm.agent_height = 1.6
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 48.0
	nm.cell_size = 0.3
	nm.cell_height = 0.1
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, map)
	var avoid = map.get("BOT_AVOID")
	if avoid is Array:
		for box in avoid:
			var b: AABB = box
			var outline := PackedVector3Array([
				Vector3(b.position.x, 0, b.position.z), Vector3(b.end.x, 0, b.position.z),
				Vector3(b.end.x, 0, b.end.z), Vector3(b.position.x, 0, b.end.z)])
			src.add_projected_obstruction(outline, b.position.y, b.size.y, true)
	# Bake on a background thread so a big map (Orbital Station) doesn't freeze
	# the host; bots keep walking their plain routes until it's ready.
	_baking = true
	NavigationServer3D.bake_from_source_geometry_data_async(nm, src,
		func(): _finish.call_deferred(map, nm, t0))


static func _finish(map: Node3D, nm: NavigationMesh, t0: int) -> void:
	_baking = false
	if not is_instance_valid(map) or map != _map_node or not map.is_inside_tree():
		return
	_region = NavigationRegion3D.new()
	_region.name = "BotNav"
	_region.navigation_mesh = nm
	map.add_child(_region)
	var nav_map := map.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(nav_map, nm.cell_height)
	NavigationServer3D.map_force_update(nav_map)
	bake_ms = Time.get_ticks_msec() - t0
	polygons = nm.get_polygon_count()
	print("bot navmesh: %d polygons in %d ms" % [polygons, bake_ms])


## Points to walk through from `from` to `to` (empty if there is no navmesh).
static func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if _region == null or not is_instance_valid(_region):
		return PackedVector3Array()
	var nav_map := _region.get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(nav_map, from, to, true)


## The nearest walkable point to `at` (or `at` itself with no navmesh).
static func snap(at: Vector3) -> Vector3:
	if _region == null or not is_instance_valid(_region):
		return at
	return NavigationServer3D.map_get_closest_point(_region.get_world_3d().navigation_map, at)
