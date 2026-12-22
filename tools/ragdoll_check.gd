extends Node
## Dev check: kills every fighter in every death style, in the open and tight
## against walls, steps and slopes, and measures how far any bone is pulled off
## the one it hangs from. A body that stretches or flies away fails.
## godot --headless --path . --fixed-fps 60 res://tools/ragdoll_check.tscn
##   [-- --rounds=3 --verbose --places=ledge,wall]
## --map=desert: kills them all round a real map's spawn points instead
## (--at=x,0,z: round that one spot).
## --shots=DIR: pictures of one row of deaths (needs a display, not --headless).
const Look := preload("res://scripts/art/player_look.gd")
const Chars := preload("res://scripts/art/characters.gd")
const Maps := preload("res://scripts/maps.gd")
const FakeSrc := """
extends Node3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var head: Node3D
var weapons := ["rifle"]
var active := 0
var alive := true
var peer_id := 1
var crouching := false
var sprinting := false
func body_height() -> float: return 1.8
func is_local_human() -> bool: return false
"""
const CASES := [["stagger", false], ["spin", false], ["crumple", false], ["ragdoll", false], ["ragdoll", true]]
var PLACES := ["open", "wall", "corner", "slope", "steps", "ledge"]
const MAX_STRETCH := 0.15   # metres a bone may sit away from where it belongs
const MAX_BACK := 60.0       # degrees a knee or elbow may be knocked the wrong way for a moment
const MAX_FLY := 7.5        # metres a body may travel
var rounds := 1
var verbose := false
var on_map := false
var near := Vector3.INF
var script_src: GDScript
var jobs: Array = []   # {look, tag, body, stretch, fly, at}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rounds="): rounds = int(a.substr(9))
		elif a == "--verbose": verbose = true
		elif a.begins_with("--at="):
			var v := a.substr(5).split_floats(",")
			near = Vector3(v[0], v[1], v[2])
		elif a.begins_with("--places="): PLACES = Array(a.substr(9).split(","))
	script_src = GDScript.new()
	script_src.source_code = FakeSrc
	script_src.reload()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			await _pictures(a.substr(8))
			get_tree().quit()
			return
		if a.begins_with("--map="):
			on_map = true
			var map := Maps.build(Maps.chosen())
			map.add_to_group("keep")
			add_child(map)
			for i in 10:
				await get_tree().physics_frame
	var bad := 0
	var total := 0
	for r in rounds:
		for id in Chars.IDS:
			await _batch(id, r)
			for j in jobs:
				total += 1
				var fail: bool = j.stretch > MAX_STRETCH or j.fly > MAX_FLY or j.back > MAX_BACK or j.body == null
				bad += int(fail)
				if fail or verbose:
					print("%s %s: stretch %.2f m (%s, %.2f s) moved %.2f m top speed %.1f (%s) backwards %.0f shut %.0f deg" % ["BAD" if fail else "ok ", j.tag, j.stretch, j.bone, j.when, j.fly, j.speed, j.fast, j.back, j.shut])
			for c in get_children():
				if not c.is_in_group("keep"):
					c.queue_free()
			jobs.clear()
			await get_tree().process_frame
	print("RAGDOLLS %d of %d bad" % [bad, total])
	get_tree().quit(1 if bad else 0)


func _box(at: Vector3, size: Vector3, tilt := 0.0) -> void:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = size
	b.add_child(s)
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = size
	b.add_child(m)
	add_child(b)
	b.position = at
	b.rotation.x = tilt


func _batch(id: String, r: int) -> void:
	if on_map:
		await _on_map(id)
		return
	_box(Vector3(80, -0.5, 0), Vector3(400, 1, 200))
	var n := 0
	for c in CASES:
		for place in PLACES:
			var at := Vector3(n * 8.0, 0, 0)
			n += 1
			var dir := Vector3(0.15, -0.05, 1).normalized()   # knocked towards +Z
			match place:
				"wall": _box(at + Vector3(0, 1.5, 0.95), Vector3(4, 3, 1))
				"corner":
					_box(at + Vector3(0, 1.5, 0.95), Vector3(4, 3, 1))
					_box(at + Vector3(0.95, 1.5, 0), Vector3(1, 3, 4))
				"slope": _box(at + Vector3(0, -0.5, 0), Vector3(4, 1, 8), 0.4)
				"steps":
					for k in 5:
						_box(at + Vector3(0, 0.1 * (k + 1), 0.7 + 0.35 * k), Vector3(3, 0.2 * (k + 1), 0.35))
			if place == "ledge":   # knocked off a 5 m drop
				_box(at + Vector3(0, 2.5, -1.8), Vector3(4, 5, 4))
				at.y = 5.0
			_fighter(id, at, dir, c, "%s %s%s %s" % [id, c[0], "+head" if c[1] else "", place], ["rifle", "minigun", "pistol", "rocket", "sniper"][(n + r) % 5], r % 3 == 2)
	await _kill_all(240)


## Spots a player could stand on within a few metres of each spawn point, some of
## them right up against whatever is there.
func _on_map(id: String) -> void:
	var space := get_viewport().world_3d.direct_space_state
	var pts := get_tree().get_nodes_in_group("spawn_points")
	var n := 0
	if near.is_finite():   # --at=x,y,z: all round one spot
		for i in 25:
			var c: Array = CASES[i % CASES.size()]
			var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			_fighter(id, near + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), way, c, "%s %s%s" % [id, c[0], "+head" if c[1] else ""], "rifle", false)
		await _kill_all(180)
		return
	for tries in 400:
		if n >= 25 or pts.is_empty():
			break
		var from: Vector3 = (pts.pick_random() as Node3D).global_position + Vector3.UP * 0.9
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * randf_range(1.0, 8.0), 1))
		var at: Vector3 = hit.position - way * 0.45 if not hit.is_empty() else from + way * 1.0
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.0, 1))
		if down.is_empty():
			continue
		var c: Array = CASES[n % CASES.size()]
		n += 1
		_fighter(id, down.position, (way + Vector3.UP * randf_range(-0.2, 0.2)).normalized(), c, "%s %s%s at %s" % [id, c[0], "+head" if c[1] else "", down.position.snapped(Vector3.ONE * 0.1)], "rifle", false)
	await _kill_all(180)


func _pictures(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.6, 6.2), Vector3(0, 0.7, -0.6))
	_box(Vector3(2.2, 1.0, -1.4), Vector3(6.6, 2, 1))   # the right-hand ones fall against a wall
	var ids := ["chef", "ape", "skeleton", "wizard", "chicken"]
	for i in 5:
		_fighter(ids[i], Vector3((i - 2) * 2.2, 0, 0), Vector3(0.15, -0.05, -1).normalized(), CASES[i], ids[i], "rifle", false)
	await _kill_all(200, dir)


func _fighter(id: String, at: Vector3, dir: Vector3, c: Array, tag: String, gun: String, low: bool) -> void:
	var f: Node3D = script_src.new()
	f.set_meta("character", id)
	f.set_meta("hat", "none")
	add_child(f)
	f.global_position = at
	f.rotation.y = randf() * TAU
	f.body_mesh = MeshInstance3D.new(); f.body_mesh.position.y = 0.9; f.add_child(f.body_mesh)
	f.visor = MeshInstance3D.new(); f.add_child(f.visor)
	f.head = Node3D.new(); f.head.position.y = 1.6; f.head.rotation.x = randf_range(-0.6, 0.6); f.add_child(f.head)
	f.gun_mesh = MeshInstance3D.new(); f.gun_mesh.position = Vector3(0.22, -0.2, -0.42); f.head.add_child(f.gun_mesh)
	f.weapons = [gun]
	f.crouching = low
	var look := Look.attach(f)
	look.death_style = c[0]
	jobs.append({"look": look, "head": c[1], "dir": dir, "at": at, "tag": tag, "body": null, "stretch": 0.0, "bone": "", "when": 0.0, "fly": 0.0, "speed": 0.0, "fast": "", "back": 0.0, "shut": 0.0, "t": 0.0})


func _kill_all(steps: int, shots := "") -> void:
	for i in 20:
		await get_tree().process_frame
	for j in jobs:
		var before := get_tree().get_nodes_in_group("corpses")
		j.look._last_hit_dir = j.dir
		j.look._last_hit_head = j.head
		j.look.p.alive = false
		j.look._track_life()
		j.look.p.visible = false
		for b in get_tree().get_nodes_in_group("corpses"):
			if not b in before:
				j.body = b
	for i in steps:
		await get_tree().physics_frame
		if shots != "" and i in [20, 60, 100, 180]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%03d.png" % [shots, i])
		for j in jobs:
			_measure(j)


func _measure(j: Dictionary) -> void:
	j.t += 1.0 / Engine.physics_ticks_per_second
	if j.body == null or not is_instance_valid(j.body):
		return
	var sk: Skeleton3D = j.body.get_meta("skeleton")
	var sim: Node = sk.get_node_or_null("Ragdoll")
	if sim == null:
		return
	# Read the physics bodies: the skeleton's own pose doesn't include them.
	var where := {}
	for pb in sim.get_children():
		if pb is PhysicalBone3D:
			where[pb.bone_name] = pb.global_transform * pb.body_offset.affine_inverse()
			if pb.linear_velocity.length() > j.speed:
				j.speed = pb.linear_velocity.length()
				j.fast = "%s %.2f s" % [pb.bone_name, j.t]
	for pair in [["LeftUpLeg", "LeftLeg"], ["RightUpLeg", "RightLeg"], ["LeftArm", "LeftForeArm"], ["RightArm", "RightForeArm"]]:
		if where.has(pair[0]) and where.has(pair[1]):   # knees and elbows: how far they fold the wrong way
			var lower: PhysicalBone3D = sim.get_node("PB_" + pair[1])
			var axis: Vector3 = (lower.global_basis * lower.joint_offset.basis).z
			var bend: float = where[pair[0]].basis.y.signed_angle_to(where[pair[1]].basis.y, axis)
			j.back = maxf(j.back, rad_to_deg(-bend))
			j.shut = maxf(j.shut, rad_to_deg(bend))
	for bn in where:
		var here: Vector3 = where[bn].origin
		j.fly = maxf(j.fly, here.distance_to(j.at) if here.is_finite() else 9999.0)
		# Where the nearest simulated bone above says this one should hang.
		var b := sk.find_bone(bn)
		var up := sk.get_bone_parent(b)
		var rel := sk.get_bone_pose(b)
		while up >= 0 and not where.has(sk.get_bone_name(up)):
			rel = sk.get_bone_pose(up) * rel
			up = sk.get_bone_parent(up)
		if up < 0:
			continue
		var off: float = (where[sk.get_bone_name(up)] * rel).origin.distance_to(here)
		if off > j.stretch or not is_finite(off):
			j.stretch = off if is_finite(off) else 9999.0
			j.bone = bn
			j.when = j.t
