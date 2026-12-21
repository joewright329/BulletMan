extends SceneTree
## Dev helper: prints where set_dressing.gd put every prop (headless, ~1 min a map).
## godot --headless --path . -s tools/dress_dump.gd -- --map=space --dress-log
func _initialize() -> void:
	var Maps = load("res://scripts/maps.gd")
	var m: Node3D = Maps.build(Maps.chosen())
	root.add_child(m)
	for i in 14:
		await physics_frame
	for c in m.get_children():
		if str(c.name).begins_with("SetDressing"):
			var names := {}
			for h in c.get_children():
				if h is Node3D and h.has_meta("prop"):
					var p: Vector3 = h.global_position
					print("%s %s (%.1f, %.1f, %.1f) yaw %.0f" % [c.name, h.get_meta("prop"), p.x, p.y, p.z, h.rotation_degrees.y])
	quit()
