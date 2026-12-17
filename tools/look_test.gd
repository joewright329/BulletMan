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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--mood="):
			mood = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	var map: Node3D = Maps.build(Maps.chosen())
	var views: Array = map.get("look_views") if map.get("look_views") != null else VIEWS
	add_child(map)
	var cam := Camera3D.new()
	cam.fov = 80
	add_child(cam)
	for i in views.size():
		cam.look_at_from_position(views[i][0], views[i][1])
		for f in 12:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out, Maps.chosen(), mood, i])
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
	if map.has_method("debug_flood"):
		map.debug_flood()
		for i in [0, 4]:
			cam.look_at_from_position(views[i][0], views[i][1])
			for f in 6:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s_flooded_%d.png" % [out, Maps.chosen(), i])
	get_tree().quit()
