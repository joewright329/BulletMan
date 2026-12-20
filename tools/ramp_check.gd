extends Node
## Dev check: walk the real player up and down every ramp (wedge) on a map, in the
## middle and along both edges, and report any walk that stalls (stuck on the ramp).
## Joe 2026-12-20: "stuck in the ramp in orbital".
##   godot --headless --path . -- --ramp-check --map=space
## Prints RAMP lines and RAMP CHECK PASS / FAIL.

class FakeBot extends Node:
	var move := Vector2.ZERO
	var jump := false
	func think(_d: float) -> void: pass
	func just(a: String) -> bool: return a == "jump" and jump
	func held(a: String) -> bool: return a == "jump" and jump
	func on_launched(_a = null, _b = null) -> void: pass

var main: Node
var me: Node
var fb := FakeBot.new()
var fails := 0


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	await _wait(0.3)
	main._on_host()
	await _wait(1.0)
	if main.has_method("start_match"):
		main.start_match()
		await _wait(2.0)
	me = main.players.get_node_or_null("1")
	while Net.is_frozen():
		await _wait(0.2)
	me._protect_left = 999.0
	add_child(fb)
	me.bot = fb
	var map: Node = main.world.get_node("Map")
	if "--spawn-walk" in OS.get_cmdline_user_args():
		# Every spawn point: stand there and try to walk away in 8 directions.
		var n := 0
		for m in get_tree().get_nodes_in_group("spawn_points"):
			n += 1
			await _pocket((m as Node3D).global_position, "spawn")
		print("RAMP CHECK %s (%d of %d spawns stuck)" % ["PASS" if fails == 0 else "FAIL", fails, n])
		get_tree().quit(1 if fails else 0)
		return
	var ramps: Array = []
	for w in map.find_children("*", "CSGPolygon3D", true, false):
		var poly: CSGPolygon3D = w
		if not poly.use_collision or poly.polygon.size() != 3:
			continue
		var xf := poly.global_transform
		var length := poly.polygon[1].x
		var rise := poly.polygon[2].y
		if rise < 0.5:
			continue
		var low := xf * Vector3(0, 0, -poly.depth / 2.0)
		var high := xf * Vector3(length, rise, -poly.depth / 2.0)
		var side := (xf.basis.z).normalized()
		ramps.append([low, high, side, poly.depth])
	print("RAMP %d ramps on %s" % [ramps.size(), main.map_id])
	for r in ramps:
		var low: Vector3 = r[0]
		var high: Vector3 = r[1]
		var side: Vector3 = r[2]
		var half: float = r[3] / 2.0 - 0.45
		for off in [0.0, -half, half]:
			var o: Vector3 = side * off
			var flat := Vector3(high.x - low.x, 0, high.z - low.z).normalized()
			# start and finish just on the ramp, so walls at either end don't count
			await _walk("up", low + o + flat * 0.4, high + o - flat * 0.3, high.y)
			await _walk("down", high + o - flat * 0.4, low + o + flat * 0.3, low.y)
		# The ground just past the high end (under it, if nothing is there): can you walk out?
		var flat2 := Vector3(high.x - low.x, 0, high.z - low.z).normalized()
		await _pocket(Vector3(high.x, low.y, high.z) + flat2 * 0.7)
	print("RAMP CHECK %s (%d stuck)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails else 0)


func _walk(what: String, from: Vector3, to: Vector3, want_y: float) -> void:
	me.global_position = from + Vector3.UP * 0.3
	me.velocity = Vector3.ZERO
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	me.rotation.y = atan2(-d.x, -d.z)
	await _wait(0.4)
	var start: Vector3 = me.global_position
	fb.move = Vector2(0, -1)
	var t := 0.0
	var stall := 0.0
	var last: Vector3 = me.global_position
	var flat_dist := d.length()
	while t < flat_dist / 3.0 + 3.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var now: Vector3 = me.global_position
		if Vector2(now.x - last.x, now.z - last.z).length() < 0.4 * dt:
			stall += dt
		else:
			stall = 0.0
		last = now
		var gone := Vector2(now.x - start.x, now.z - start.z).length()
		if gone >= flat_dist - 0.3 or stall > 0.6:
			break
	fb.move = Vector2.ZERO
	var end: Vector3 = me.global_position
	var gone2 := Vector2(end.x - start.x, end.z - start.z).length()
	var ok := gone2 >= flat_dist * 0.85
	if not ok:
		fails += 1
		_blocker(end, d.normalized())
	print("RAMP %s %s from %s: went %.1f of %.1f m in %.1f s, ended %s (want y %.1f)" % [
		"OK " if ok else "STUCK", what, from.snapped(Vector3.ONE * 0.1), gone2, flat_dist, t, end.snapped(Vector3.ONE * 0.1), want_y])


func _pocket(at: Vector3, what := "pocket by the top") -> void:
	var ways := 0
	for i in 8:
		me.global_position = at + Vector3.UP * 0.2
		me.velocity = Vector3.ZERO
		me.rotation.y = TAU * i / 8.0
		await get_tree().physics_frame
		fb.move = Vector2(0, -1)
		for k in 45:
			await get_tree().physics_frame
		fb.move = Vector2.ZERO
		var p: Vector3 = me.global_position
		if Vector2(p.x - at.x, p.z - at.z).length() > 1.5:
			ways += 1
	if ways <= 1:
		fails += 1
	print("RAMP %s %s at %s: %d/8 ways out" % ["OK " if ways > 1 else "STUCK", what, at.snapped(Vector3.ONE * 0.1), ways])


## What is in the way just ahead of a stuck walk (and overhead).
func _blocker(at: Vector3, dir: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = me.get_world_3d().direct_space_state
	for h in [0.3, 1.0, 1.7, 2.1]:
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * h, at + Vector3.UP * h + dir * 1.0, 1, [me.get_rid()])
		var hit := space.intersect_ray(q)
		if hit:
			var c: Node = hit["collider"]
			var owner_n: Node = c
			var extra := ""
			if c is CSGBox3D:
				extra = " box size %s centre %s" % [(c as CSGBox3D).size, (c as Node3D).global_position.snapped(Vector3.ONE * 0.05)]
			print("RAMP   blocked at height %.1f by %s (%s, parent %s) at %s%s" % [h, c.name, c.get_class(), c.get_parent().name,
				(hit["position"] as Vector3).snapped(Vector3.ONE * 0.05), extra])
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collision_mask = 1
	sq.exclude = [me.get_rid()]
	sq.transform = Transform3D(Basis.IDENTITY, at + dir * 0.15 + Vector3.UP * 0.95)
	for r in space.intersect_shape(sq, 6):
		var c2: Node = r["collider"]
		var ex := ""
		if c2 is CSGBox3D:
			ex = " box size %s centre %s rot %s" % [(c2 as CSGBox3D).size, (c2 as Node3D).global_position.snapped(Vector3.ONE * 0.05), (c2 as Node3D).global_rotation_degrees.snapped(Vector3.ONE)]
		print("RAMP   overlaps %s (%s, parent %s)%s" % [c2.name, c2.get_class(), c2.get_parent().name, ex])
	var up := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.UP * 3.0, 1, [me.get_rid()])
	var uh := space.intersect_ray(up)
	if uh:
		print("RAMP   ceiling %.2f m above the feet: %s (%s)" % [(uh["position"] as Vector3).y - at.y, uh["collider"].name, uh["collider"].get_parent().name])
