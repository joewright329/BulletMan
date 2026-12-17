extends SceneTree
## Dev helper: renders the desert from fixed camera spots and saves PNGs.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/look_test.gd -- --mood=sunset --out=/tmp/shots

const Map := preload("res://scripts/desert_greybox.gd")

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


func _initialize() -> void:
	var out := "/tmp/shots"
	var mood := "midday"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--mood="):
			mood = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var map: Node3D = Map.new()
	root.add_child(map)
	var cam := Camera3D.new()
	cam.fov = 80
	root.add_child(cam)
	for i in VIEWS.size():
		cam.look_at_from_position(VIEWS[i][0], VIEWS[i][1])
		for f in 12:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, mood, i])
	quit()
