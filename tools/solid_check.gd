extends Node
## Dev helper: prints what is solid on a map as rays see it, so two versions of the game (or a
## headless server and a player's screen) can be compared line by line after an art change.
##   godot --path . res://tools/solid_check.tscn -- --map=mine --out=/tmp/a.txt [--step=1.5]
## Every line is one ray: start, direction, and where it hit (or "-").

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var out := "/tmp/solid.txt"
	var step := 1.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--step="):
			step = float(a.substr(7))
	get_window().size = Vector2i(96, 54)
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 60, 0), Vector3(0, 100, 1))   # sky: nothing to draw
	for i in 30:
		await get_tree().physics_frame
	for i in 6:
		await get_tree().process_frame
	var space := map.get_world_3d().direct_space_state
	var lines: PackedStringArray = []
	var half := 50.0
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			for y: float in [30.0, 8.0, 3.8]:
				lines.append(_ray(space, Vector3(x, y, z), Vector3.DOWN, 40.0))
			for y: float in [0.5, 1.4, 5.0]:
				lines.append(_ray(space, Vector3(x, y, z), Vector3(1, 0, 0), 6.0))
				lines.append(_ray(space, Vector3(x, y, z), Vector3(0, 0, 1), 6.0))
			z += step
		x += step
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	print("SOLID %s %d rays" % [Maps.chosen(), lines.size()])
	get_tree().quit()


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, far: float) -> String:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * far, 1)
	var h := space.intersect_ray(q)
	return "%.2v %v %s" % [from, dir, "-" if h.is_empty() else "%.2f" % from.distance_to(h.position)]
