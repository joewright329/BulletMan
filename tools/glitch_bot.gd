extends Node
## Glitch hunter: a playtest bot that tries to break the map instead of playing it.
## It drives the real player (same physics, jump, crouch-jump, mantle, slide) and,
## from points all over the walkable floor, runs and jumps at every wall and ledge
## in 8 directions. It reports:
##   FELL      left the world (walked off an edge or dropped through a floor)
##   TUNNEL    passed through solid geometry between two physics frames
##   EMBED     ended a move overlapping solid geometry (stuck inside a wall)
##   TRAP      a walkable spot it could not move out of in any direction
##   LEDGE     a spot only reachable by jumping/mantling (not on the walkable floor)
##             marked OOB when it is outside the play area or high above it,
##             with the spawn points it overlooks (spawn camp risk)
## Run (solo host, no fill bots):
##   GLITCH_HUNT=1 godot --headless -- --host --bot --lobby-wait=1 --bot-time=99999 --map=desert --respawn=0.5 --port=N
## Options (env): GLITCH_STEP=grid metres (2.5), GLITCH_MAX=start points (160), GLITCH_DEPTH=ledge hops (1)
## Writes user://glitch_<map>.json and prints GLITCH lines; quits when done.

const Nav := preload("res://scripts/bot_nav.gd")
const DIRS := 8
const TEST_TIME := 1.3

var p: Node
var move := Vector2.ZERO
var _want: Dictionary = {}
var _prev: Dictionary = {}
var _map: Node3D
var _map_id := ""
var _space: PhysicsDirectSpaceState3D
var _cap := CapsuleShape3D.new()

var _phase := "wait"
var _t := 0.0
var _points: Array[Vector3] = []      # start points still to test
var _walk_set: Dictionary = {}         # grid key -> floor height list (walk-reachable floor)
var _tested: Dictionary = {}
var _cur := Vector3.ZERO
var _dir_i := 0
var _variant := 0                      # 0 = sprint jump + mantle, 1 = crouch jump (tuck)
var _moved_max := 0.0
var _prev_pos := Vector3.ZERO
var _test_t := 0.0
var _depth := 0
var _max_depth := 1
var _step := 2.5
var _max_points := 160
var _spawns: Array[Vector3] = []
var _hull: PackedVector2Array
var _max_walk_y := 0.0
var _avoid: Array = []

var findings := {"FELL": [], "TUNNEL": [], "EMBED": [], "TRAP": [], "LEDGE": []}
var _ledges: Dictionary = {}           # grid key -> position
var tests_run := 0
var bad_starts := 0
var deaths := 0
var _started := 0.0


func _ready() -> void:
	p = get_parent()
	_started = Time.get_ticks_msec() / 1000.0
	_step = float(OS.get_environment("GLITCH_STEP")) if OS.has_environment("GLITCH_STEP") else 2.5
	_max_points = int(OS.get_environment("GLITCH_MAX")) if OS.has_environment("GLITCH_MAX") else 160
	_max_depth = int(OS.get_environment("GLITCH_DEPTH")) if OS.has_environment("GLITCH_DEPTH") else 1
	_cap.radius = 0.4
	_cap.height = 1.8


func on_launched(_kind: String) -> void:
	pass


func held(action: String) -> bool:
	return _want.has(action)


func just(action: String) -> bool:
	return _want.has(action) and not _prev.has(action)


func print_report() -> void:
	print("GLITCH REPORT (cut short): tests %d" % tests_run)
	_write()


func think(delta: float) -> void:
	_prev = _want
	_want = {}
	move = Vector2.ZERO
	_t += delta
	if not p.alive:
		return
	match _phase:
		"wait":
			if _t > 3.0:
				_map = p.get_tree().current_scene.get("world").get_node_or_null("Map")
				Nav.ensure(_map)
				_phase = "bake"
		"bake":
			if Nav._ready_now():
				_phase = "settle"
				_t = 0.0
		"settle":
			if _t > 0.5:
				_setup()
		"test":
			_run_test(delta)


func _setup() -> void:
	_map = p.get_tree().current_scene.get("world").get_node_or_null("Map")
	_map_id = str(Net.settings.get("map", "?"))
	_space = p.get_world_3d().direct_space_state
	for m in p.get_tree().get_nodes_in_group("spawn_points"):
		_spawns.append((m as Node3D).global_position)
	if _map.get("BOT_AVOID") != null:
		_avoid.append_array(_map.BOT_AVOID)
	if _map.has_method("bot_danger_zones"):
		_avoid.append_array(_map.bot_danger_zones())
	# Bounds from spawns, routes and pickups, padded.
	var pts: Array[Vector3] = _spawns.duplicate()
	var routes = _map.get("BOT_ROUTES")
	if routes is Dictionary:
		for k in routes:
			for v in routes[k]:
				pts.append(v)
	for n in p.get_tree().get_nodes_in_group("pickups"):
		pts.append((n as Node3D).global_position)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for v in pts:
		lo = lo.min(v)
		hi = hi.max(v)
	lo -= Vector3(14, 0, 14)
	hi += Vector3(14, 0, 14)
	var floors: Array[Vector3] = []
	var x := lo.x
	while x <= hi.x:
		var z := lo.z
		while z <= hi.z:
			floors.append_array(_floors_at(x, z))
			z += _step
		x += _step
	# Walk-reachable: the navmesh joins it to a spawn point.
	var walk: Array[Vector3] = []
	var hull_pts := PackedVector2Array()
	for f in floors:
		if _in_avoid(f):
			continue
		if _walkable(f):
			walk.append(f)
			hull_pts.append(Vector2(f.x, f.z))
			_walk_set[_key(f)] = true
			_max_walk_y = maxf(_max_walk_y, f.y)
	_hull = Geometry2D.convex_hull(hull_pts)
	walk.shuffle()
	# Keep points near walls first: those are where glitches live.
	walk.sort_custom(func(a: Vector3, b: Vector3) -> bool: return _wall_near(a) > _wall_near(b))
	for i in mini(walk.size(), _max_points):
		_points.append(walk[i])
	if OS.has_environment("GLITCH_PTS"):  # debug: only these start points
		_points.clear()
		for t in OS.get_environment("GLITCH_PTS").split(";"):
			var v := t.split_floats(",")
			_points.append(Vector3(v[0], v[1], v[2]))
	print("GLITCH %s: %d floor samples, %d walkable, testing %d start points" % [_map_id, floors.size(), walk.size(), _points.size()])
	_phase = "test"
	_next_point()


func _floors_at(x: float, z: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var top := 80.0
	for i in 5:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, -40, z), 1)
		var h := _space.intersect_ray(q)
		if h.is_empty():
			break
		var at: Vector3 = h["position"]
		if (h["normal"] as Vector3).y > 0.7 and _room(at):
			out.append(at)
		top = at.y - 0.25
		if top < -39.0:
			break
	return out


func _room(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _cap
	q.transform = Transform3D(Basis(), at + Vector3(0, 0.95, 0))
	q.collision_mask = 1
	return _space.intersect_shape(q, 1).is_empty()


func _embedded(_at: Vector3) -> float:
	# The player's own capsule as it is now (crouched or standing), a little thinner:
	# any overlap with solid geometry means we are inside a wall.
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.3
	c.height = maxf(0.7, p.capsule.height - 0.3)
	q.shape = c
	q.transform = Transform3D(Basis(), p.col_shape.global_position)
	q.collision_mask = 1
	var r := _space.get_rest_info(q)
	if r.is_empty():
		return 0.0
	var o := instance_from_id(int(r["collider_id"]))
	_embed_what = _path_of(o)
	return 1.0


var _embed_what := ""


func _path_of(o: Object) -> String:
	if o is Node:
		var n: Node = o
		var parts: Array[String] = []
		while n and n != _map and parts.size() < 4:
			parts.push_front(str(n.name))
			n = n.get_parent()
		return "/".join(parts)
	return "?"


func _walkable(f: Vector3) -> bool:
	if _spawns.is_empty():
		return true
	var s := Nav.snap(f)
	if s.distance_to(f) > 0.8:
		return false
	var best := INF
	for sp in _spawns:
		best = minf(best, sp.distance_to(f))
	var from: Vector3 = _spawns[0]
	for sp in _spawns:
		if sp.distance_to(f) <= best + 0.01:
			from = sp
	var path := Nav.path(from, f)
	return path.size() > 0 and path[path.size() - 1].distance_to(f) < 1.0


func _in_avoid(at: Vector3) -> bool:
	for z in _avoid:
		if z is AABB and (z as AABB).grow(0.5).has_point(at + Vector3.UP * 0.3):
			return true
	return false


func _wall_near(at: Vector3) -> int:
	var n := 0
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.UP + d * 3.0, 1)
		if not _space.intersect_ray(q).is_empty():
			n += 1
	return n


func _key(v: Vector3) -> String:
	return "%d,%d,%d" % [roundi(v.x / 2.0), roundi(v.y / 1.5), roundi(v.z / 2.0)]


func _next_point() -> void:
	while not _points.is_empty():
		_cur = _points.pop_back()
		if _tested.has(_key(_cur)):
			continue
		_tested[_key(_cur)] = true
		_dir_i = 0
		_variant = 0
		_moved_max = 0.0
		_start_test()
		return
	if _depth < _max_depth and not _ledges.is_empty():
		_depth += 1
		for k in _ledges:
			if not _tested.has(k):
				_points.append(_ledges[k])
		if not _points.is_empty():
			print("GLITCH %s: hop %d from %d ledge spots" % [_map_id, _depth, _points.size()])
			_next_point()
			return
	_finish()


func _start_test() -> void:
	p.global_position = _cur + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO
	p.rotation.y = TAU * _dir_i / DIRS
	p.head.rotation.x = 0.0
	_prev_pos = p.global_position
	_test_t = -0.12   # stand still a moment first: a start the physics pushes us out of doesn't count
	tests_run += 1


func _run_test(delta: float) -> void:
	if not p.alive:
		return
	_test_t += delta
	var pos: Vector3 = p.global_position
	if _test_t < 0.0:
		_prev_pos = pos
		if pos.distance_to(_cur) > 0.25:  # not a fair start point (inside or against something)
			bad_starts += 1
			_dir_i = DIRS
			_variant = 0
			_moved_max = 99.0
			_end_test(pos, true)
		return
	# Moved through solid geometry since the last frame?
	if _test_t > 0.05 and _prev_pos.distance_to(pos) > 0.05 and _prev_pos.distance_to(pos) < 3.0:
		for h in [0.5, 1.2]:
			var q := PhysicsRayQueryParameters3D.create(_prev_pos + Vector3.UP * h, pos + Vector3.UP * h, 1)
			var hit := _space.intersect_ray(q)
			if not hit.is_empty() and (hit["normal"] as Vector3).dot((pos - _prev_pos).normalized()) < -0.2:
				# Rays from inside a convex shape don't hit it, so also check the way back.
				var back := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * h, _prev_pos + Vector3.UP * h, 1)
				if not _space.intersect_ray(back).is_empty():
					_add("TUNNEL", pos, {"from": _prev_pos, "collider": _path_of(hit["collider"])})
					break
	if OS.has_environment("GLITCH_TRACE"):
		var cols := []
		for ci in p.get_slide_collision_count():
			var cc: KinematicCollision3D = p.get_slide_collision(ci)
			var co = cc.get_collider()
			cols.append("%s n%s at %s size %s y%.3f" % [_path_of(co), str(cc.get_normal()), str(co.global_position) if co is Node3D else "", str(co.get("size")), cc.get_position().y])
		print("TRACE d%d v%d t%.2f pos %s vel %s floor %s wall %s ceil %s %s" % [_dir_i, _variant, _test_t, str(pos), str(p.velocity), p.is_on_floor(), p.is_on_wall(), p.is_on_ceiling(), str(cols)])
	_prev_pos = pos
	if p.is_on_floor() and pos.y > _cur.y + 0.6:
		var fl := _floor_under(pos)
		if fl.x != INF:
			var k := _key(fl)
			if not _walk_set.has(k) and not _ledges.has(k) and not _in_avoid(fl) and not _walkable(fl):
				_ledges[k] = fl
				_add_ledge(fl)
	if pos.y < -25.0:
		_add("FELL", _cur, {"dir": _dir_i, "variant": _variant, "last": pos})
		_end_test(pos, true)
		return
	# Inputs: sprint forward and jump; then hold jump + forward to mantle; variant 1 tucks.
	move = Vector2(0, -1)
	_want["sprint"] = true
	if _test_t < 0.1 or (_test_t > 0.45 and _test_t < 0.6):
		_want["jump"] = true
	elif _test_t >= 0.1:
		_want["jump"] = true  # held: mantle needs jump held in the air
	if _variant == 1 and _test_t > 0.25:
		_want["crouch"] = true
	if _test_t >= TEST_TIME:
		_end_test(pos, false)


func _end_test(pos: Vector3, fell: bool) -> void:
	if not fell:
		_moved_max = maxf(_moved_max, Vector2(pos.x - _cur.x, pos.z - _cur.z).length())
		if _embedded(pos) > 0.0 and _room(_cur):
			_add("EMBED", pos, {"start": _cur, "dir": _dir_i, "variant": _variant, "in": _embed_what})
	_variant += 1
	if _variant > 1:
		_variant = 0
		_dir_i += 1
	if _dir_i >= DIRS:
		if _moved_max < 0.4:
			_add("TRAP", _cur, {})
		_next_point()
	else:
		_start_test()


func _floor_under(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.6, 1)
	var h := _space.intersect_ray(q)
	return h["position"] if not h.is_empty() else Vector3(INF, INF, INF)


func _add_ledge(at: Vector3) -> void:
	var outside := not _hull.is_empty() and not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), _hull)
	var high := at.y > _max_walk_y + 2.0
	var sees: Array = []
	for sp in _spawns:
		if sp.distance_to(at) < 35.0:
			var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.6, sp + Vector3.UP * 1.2, 1)
			if _space.intersect_ray(q).is_empty():
				sees.append(sp)
	_add("LEDGE", at, {"from": _cur, "oob": outside or high, "outside": outside, "high": high,
		"height_above_start": at.y - _cur.y, "spawns_seen": sees.size()})


func _add(kind: String, at: Vector3, info: Dictionary) -> void:
	# One finding per 1.5 m spot per kind.
	for f in findings[kind]:
		if (f["at"] as Vector3).distance_to(at) < 1.5:
			return
	var e := {"at": at}
	e.merge(info)
	findings[kind].append(e)
	print("GLITCH %s %s at (%.1f, %.1f, %.1f) %s" % [_map_id, kind, at.x, at.y, at.z, str(info)])


func _finish() -> void:
	_phase = "done"
	var secs := Time.get_ticks_msec() / 1000.0 - _started
	var counts := []
	for k in findings:
		counts.append("%s %d" % [k, findings[k].size()])
	var oob := 0
	for l in findings["LEDGE"]:
		if l["oob"]:
			oob += 1
	print("GLITCH REPORT %s: %d tests in %.0f s, unfair starts skipped %d; %s; out of bounds ledges %d" % [
		_map_id, tests_run, secs, bad_starts, ", ".join(counts), oob])
	_write()
	p.get_tree().current_scene.quit_game()


func _write() -> void:
	var out := {}
	for k in findings:
		var arr := []
		for f in findings[k]:
			var d := {}
			for kk in f:
				var v = f[kk]
				d[kk] = [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)] if v is Vector3 else v
			arr.append(d)
		out[k] = arr
	var path := OS.get_environment("GLITCH_OUT") if OS.has_environment("GLITCH_OUT") else "user://glitch_%s.json" % _map_id
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, " "))
