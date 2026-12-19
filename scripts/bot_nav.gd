extends RefCounted
## Pathfinding for playtest bots. Bakes a navigation mesh from the map's solid
## geometry (physics layer 1) once per map, cuts out the map's BOT_AVOID boxes
## (deep water, molten steel...), and answers "how do I walk from A to B".
## Only built where a bot plays, so normal players never pay for it.
##
## A map whose doors open and shut (Lantern Market's shutters) can offer
## variants: bot_nav_variants() names them, bot_nav_begin(v) / bot_nav_end(tmp)
## set the solid geometry up for one while it is read, and bot_nav_variant()
## says which one is live now. One navmesh is baked per variant and the live
## one is swapped in as the doors change.

static var _map_node: Node3D = null
static var _region: NavigationRegion3D = null
static var _meshes: Dictionary = {}   # variant -> NavigationMesh
static var _live := ""
static var _pending := 0
static var bake_ms := 0
static var polygons := 0
static var _baking := false


static func _new_mesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.3
	nm.agent_height = 1.6
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 48.0
	nm.cell_size = 0.3
	nm.cell_height = 0.1
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	return nm


## Build (or reuse) the navmesh for this map. Call once when a bot starts.
static func ensure(map: Node3D) -> void:
	if map == null or (_map_node == map and (_baking or is_instance_valid(_region))):
		return
	_map_node = map
	_region = null
	_meshes = {}
	_live = ""
	var t0 := Time.get_ticks_msec()
	var variants: Array = map.bot_nav_variants() if map.has_method("bot_nav_variants") else [""]
	# Read the geometry for every variant now (main thread), then bake them all
	# on background threads so a big map doesn't freeze the host; bots keep
	# walking their plain routes until it's ready.
	var jobs: Array = []
	for v in variants:
		var nm := _new_mesh()
		var src := NavigationMeshSourceGeometryData3D.new()
		var tmp: Array = map.bot_nav_begin(v) if v != "" else []
		NavigationServer3D.parse_source_geometry_data(nm, src, map)
		if v != "":
			map.bot_nav_end(tmp)
		_add_avoid(map, src)
		jobs.append([v, nm, src])
	_baking = true
	_pending = jobs.size()
	for j in jobs:
		var v: String = j[0]
		var nm: NavigationMesh = j[1]
		NavigationServer3D.bake_from_source_geometry_data_async(nm, j[2],
			func(): _finish.call_deferred(map, v, nm, t0))


static func _add_avoid(map: Node3D, src: NavigationMeshSourceGeometryData3D) -> void:
	var avoid = map.get("BOT_AVOID")
	if avoid is Array:
		for box in avoid:
			var b: AABB = box
			var outline := PackedVector3Array([
				Vector3(b.position.x, 0, b.position.z), Vector3(b.end.x, 0, b.position.z),
				Vector3(b.end.x, 0, b.end.z), Vector3(b.position.x, 0, b.end.z)])
			src.add_projected_obstruction(outline, b.position.y, b.size.y, true)


static func _finish(map: Node3D, v: String, nm: NavigationMesh, t0: int) -> void:
	if not is_instance_valid(map) or map != _map_node or not map.is_inside_tree():
		return
	_meshes[v] = nm
	_pending -= 1
	if _pending > 0:
		return
	_baking = false
	_region = NavigationRegion3D.new()
	_region.name = "BotNav"
	map.add_child(_region)
	var nav_map := map.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(nav_map, nm.cell_height)
	_sync_variant()
	bake_ms = Time.get_ticks_msec() - t0
	polygons = (_region.navigation_mesh as NavigationMesh).get_polygon_count()
	print("bot navmesh: %d polygons in %d ms (%d variant%s)" % [polygons, bake_ms, _meshes.size(), "" if _meshes.size() == 1 else "s"])


## Doors moved: put the navmesh for the doors as they are now in place.
static func _sync_variant() -> void:
	var v := ""
	if _map_node.has_method("bot_nav_variant"):
		v = str(_map_node.bot_nav_variant())
	if v == _live and _region.navigation_mesh != null:
		return
	if not _meshes.has(v):
		v = _meshes.keys()[0]
	_live = v
	_region.navigation_mesh = _meshes[v]
	NavigationServer3D.map_force_update(_region.get_world_3d().navigation_map)


static func _ready_now() -> bool:
	if _region == null or not is_instance_valid(_region):
		return false
	_sync_variant()
	return true


## Points to walk through from `from` to `to` (empty if there is no navmesh).
static func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not _ready_now():
		return PackedVector3Array()
	var nav_map := _region.get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(nav_map, from, to, true)


## The nearest walkable point to `at` (or `at` itself with no navmesh).
static func snap(at: Vector3) -> Vector3:
	if not _ready_now():
		return at
	return NavigationServer3D.map_get_closest_point(_region.get_world_3d().navigation_map, at)


## Helper for a map's bot_nav_begin: the moving boxes in `movers` stop counting
## as solid while the geometry is read, and invisible blocks stand in for the ones
## that block in this variant. `blocks` is [[CSGBox3D, centre in the map's space]].
## Returns what bot_nav_end hands to stand_in_end.
static func stand_in(map: Node3D, movers: Array, blocks: Array) -> Array:
	for b in movers:
		(b as CSGBox3D).use_collision = false
	var tmp: Array = []
	for pair in blocks:
		var b: CSGBox3D = pair[0]
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b.size
		shape.shape = bs
		body.add_child(shape)
		map.add_child(body)
		body.global_position = map.to_global(pair[1])
		tmp.append(body)
	return tmp


static func stand_in_end(movers: Array, tmp: Array) -> void:
	for n in tmp:
		(n as Node).free()
	for b in movers:
		(b as CSGBox3D).use_collision = true


## Which door set the bots' navmesh is using now ("" on maps without one).
static func live_variant() -> String:
	return _live
