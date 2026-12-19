extends Node
## Dev helper: the title and loading screens with their painted art (runs with autoloads).
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/art_shots.tscn -- --out=/tmp/art [--maps]

func _ready() -> void:
	var out := "/tmp/art"
	var all_maps := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--maps":
			all_maps = true
	DirAccess.make_dir_recursive_absolute(out)
	var menu: Control = preload("res://scripts/ui/menu.gd").new()
	add_child(menu)
	await get_tree().process_frame
	menu.show_screen("title")
	for f in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/title.png")
	var maps: Array = Array(preload("res://scripts/maps.gd").MAPS.keys()) if all_maps else ["desert"]
	for id in maps:
		menu.set_loading_map(id)
		menu.show_loading("BUILDING THE ARENA…", 0.64)
		for f in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/loading_%s.png" % [out, id])
	get_tree().quit()
