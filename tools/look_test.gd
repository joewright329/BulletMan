extends Node
## Dev helper: renders the desert from fixed camera spots and saves PNGs.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/look_test.tscn -- --map=underwater --out=/tmp/shots

const Maps := preload("res://scripts/maps.gd")

const VIEWS := [
	[Vector3(-34, 1.7, 0), Vector3(0, 3, 0)],       # west spawn towards the ruin
	[Vector3(-30, 8.7, -30), Vector3(10, 0, 10)],   # sniper tower overlook
	[Vector3(-10, 1.7, 32), Vector3(-24, 2, 16)],   # towards a ruined room
	[Vector3(0, 4.7, 4), Vector3(30, 7, 30)],       # from the central ruin
	[Vector3(-12, 1.7, 0.5), Vector3(0, 1.4, 0)],   # looking into the tunnel
	[Vector3(-4.5, 4.7, 5), Vector3(-22, 5.5, 12)], # along the west bridge
	[Vector3(-23, 6.2, 13), Vector3(0, 3, 0)],      # from the west room roof
	[Vector3(12, 8, -30), Vector3(22, 3, -16)],     # east room, roof and back ramp
	[Vector3(-45, 30, 45), Vector3(0, 0, 0)],       # overview
	[Vector3(-36, 3, 4), Vector3(-30, 2, 14)],      # west room side ramp
]


func _ready() -> void:
	var out := "/tmp/shots"
	var mood := "midday"
	var launch := false
	var train := false
	var extra_views := []
	var only := []
	var fx := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--mood="):
			mood = a.substr(7)
		elif a == "--launchers":   # close-ups of the map's jump pads and teleporters
			launch = true
		elif a.begins_with("--view="):   # one extra camera: --view=x,y,z,tx,ty,tz (repeatable)
			var v := a.substr(7).split_floats(",")
			extra_views.append([Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5])])
		elif a == "--fx":   # fire a spread of shots at the world in each view (surface_fx test)
			fx = true
		elif a.begins_with("--only="):   # render just these look_views, e.g. --only=0,2
			for k in a.substr(7).split(","):
				only.append(int(k))
		elif a == "--train":   # the Line 9 train platform, close and from a distance
			train = true
	DirAccess.make_dir_recursive_absolute(out)
	var map: Node3D = Maps.build(Maps.chosen())
	var views: Array = map.get("look_views") if map.get("look_views") != null else VIEWS
	add_child(map)
	if not only.is_empty():
		var keep := []
		for k in only:
			if k < views.size():
				keep.append(views[k])
		views = keep
	if launch:
		var pads: Array = map.get("JUMP_PADS") if map.get("JUMP_PADS") != null else []
		var teles: Array = map.get("TELEPORTERS") if map.get("TELEPORTERS") != null else []
		var l: Node3D = preload("res://scripts/launchers.gd").new()
		map.add_child(l)
		l.setup(pads, teles)
		views = []
		for jp in pads:
			var d: Vector3 = (jp[0] - jp[1]) * Vector3(1, 0, 1)
			var side := d.normalized().cross(Vector3.UP)
			views.append([jp[0] + d.normalized() * 3.0 + side * 2.5 + Vector3(0, 2.2, 0), jp[0].lerp(jp[1], 0.25) + Vector3(0, 0.3, 0)])
		for t in teles:
			views.append([t[0] + Vector3(3.2, 2.2, 3.2), t[0] + Vector3(0, 0.8, 0)])
		map.set("phases", [])
	if train:
		var at: Array = map.get("train_stop_at") if map.get("train_stop_at") != null else []
		if at.is_empty():   # the desert keeps its own (scripts/art/desert_life.gd)
			at = [Vector3(-37.2, 0, -8), 0.0]
		var front := Vector3(1, 0, 0).rotated(Vector3.UP, deg_to_rad(at[1]))
		var back := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(at[1]))   # the bench side
		views = [[at[0] + front * 3.6 + back * 1.0 + Vector3(0, 1.9, 0), at[0] + back * 1.0 + Vector3(0, 1.1, 0)],
			[at[0] + front * 6.5 - back * 2.5 + Vector3(0, 2.4, 0), at[0] + back * 0.8 + Vector3(0, 1.2, 0)]]
		map.set("phases", [])
	if not extra_views.is_empty():
		views = extra_views
		map.set("phases", [])
	var cam := Camera3D.new()
	cam.fov = 80
	add_child(cam)
	for i in views.size():
		cam.look_at_from_position(views[i][0], views[i][1])
		for f in 12:
			await get_tree().process_frame
		if fx:
			var SFx = load("res://scripts/art/surface_fx.gd")
			var space := cam.get_world_3d().direct_space_state
			var vs := get_viewport().get_visible_rect().size
			for gy in 3:
				for gx in 5:
					var sp := Vector2(vs.x * (0.15 + 0.175 * gx), vs.y * (0.3 + 0.22 * gy))
					var o := cam.project_ray_origin(sp)
					var q := PhysicsRayQueryParameters3D.create(o, o + cam.project_ray_normal(sp) * 60.0)
					q.collision_mask = 1
					var h := space.intersect_ray(q)
					if not h.is_empty():
						SFx.hit(self, o, h.position)
			for f in 5:
				await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out, Maps.chosen(), mood, i])
	if not only.is_empty():   # quick look: just the chosen views
		get_tree().quit()
		return
	if map.get("phases") and not map.phases.is_empty() and not map.has_method("debug_flood"):
		# a map can list the phases worth a picture in look_phases ([[phase, view index], ...])
		var shots: Array = map.get("look_phases") if map.get("look_phases") != null else []
		if shots.is_empty():
			var alt: String = map.phases[2][0] if map.phases.size() > 2 else map.phases[-1][0]
			shots = [[alt, 0], [alt, 2]]
		for sh in shots:
			map.debug_phase(sh[0])
			var i: int = sh[1]
			cam.look_at_from_position(views[i][0], views[i][1])
			for f in 8:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out, Maps.chosen(), sh[0], i])
	if map.has_method("debug_flood") and not train:
		map.debug_flood()
		for i in [0, 4]:
			cam.look_at_from_position(views[i][0], views[i][1])
			for f in 6:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s_flooded_%d.png" % [out, Maps.chosen(), i])
	get_tree().quit()
