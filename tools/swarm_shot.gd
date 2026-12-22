extends Node
## Dev helper: quick fixed-camera pictures of a map on the software renderer. The map loads
## in a tiny window (cheap frames), then only the wanted views are drawn at full size.
##   godot --path . res://tools/swarm_shot.tscn -- --map=mine --gfx=medium --out=DIR
## --only=0,2 picks from the map's look_views; --view=x,y,z,tx,ty,tz adds a camera (repeatable);
## --spawns adds the eye-level view from the first spawn points; --size=1280x720; --fov=80.
## Prints one line per view with its draw calls and triangles.

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var out := "/tmp/shots"
	var size := Vector2i(1280, 720)
	var only := []
	var extra := []
	var spawns := 0
	var fov := 80.0
	var settle := 5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			for k in a.substr(7).split(","):
				only.append(int(k))
		elif a.begins_with("--view="):
			var v := a.substr(7).split_floats(",")
			extra.append(["v%d" % extra.size(), Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5])])
		elif a.begins_with("--spawns"):
			spawns = int(a.get_slice("=", 1)) if "=" in a else 4
		elif a.begins_with("--size="):
			var s := a.substr(7).split("x")
			size = Vector2i(int(s[0]), int(s[1]))
		elif a.begins_with("--fov="):
			fov = float(a.substr(6))
		elif a.begins_with("--settle="):
			settle = int(a.substr(9))
	DirAccess.make_dir_recursive_absolute(out)
	var t0 := Time.get_ticks_msec()
	get_window().size = Vector2i(96, 54)
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	var cam := Camera3D.new()
	cam.fov = fov
	add_child(cam)
	var views := []
	var lv: Array = map.get("look_views") if map.get("look_views") != null else preload("res://tools/look_test.gd").VIEWS
	for i in lv.size():
		if (only.is_empty() and extra.is_empty() and spawns == 0) or i in only:
			views.append([str(i), lv[i][0], lv[i][1]])
	views.append_array(extra)
	print("built %d ms" % (Time.get_ticks_msec() - t0))
	cam.look_at_from_position(lv[0][0], lv[0][1])
	for i in 16:   # passes that wait for physics, batching, reflection probe
		await get_tree().physics_frame
	for i in 14:
		await get_tree().process_frame
	print("settled %d ms" % (Time.get_ticks_msec() - t0))
	if spawns > 0:
		var pts := []
		for n in get_tree().get_nodes_in_group("spawn_points"):
			pts.append((n as Node3D).global_position)
		if pts.is_empty() and map.get("spawns") != null:
			pts = map.get("spawns")
		for i in mini(spawns, pts.size()):
			var eye: Vector3 = pts[i] + Vector3(0, 1.6, 0)
			views.append(["spawn%d" % i, eye, Vector3(0, eye.y, 0.01)])
	get_window().size = size
	for v in views:
		cam.look_at_from_position(v[1], v[2])
		for f in settle:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, Maps.chosen(), v[0]], 0.92)
		print("VIEW %s %s draw=%d prims=%d at %d ms" % [Maps.chosen(), v[0],
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Time.get_ticks_msec() - t0])
	get_tree().quit()
