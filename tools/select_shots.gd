extends Node
## Dev helper: frames of the character and weapon select screens as the camera
## orbits (runs with autoloads).
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/select_shots.tscn -- --out=/tmp/select

func _ready() -> void:
	var out := "/tmp/select"
	var who := "chef"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--char="):
			who = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	var menu: Control = preload("res://scripts/ui/menu.gd").new()
	add_child(menu)
	await get_tree().process_frame
	menu.select_character(who)
	menu.show_screen("chars")
	for shot in 4:
		await get_tree().create_timer(2.6).timeout
		get_viewport().get_texture().get_image().save_png("%s/chars_%d.png" % [out, shot])
	menu._open_weapons("_my_pack")
	for shot in 4:
		await get_tree().create_timer(2.6).timeout
		get_viewport().get_texture().get_image().save_png("%s/weapons_%d.png" % [out, shot])
	menu._pick_pack(3, false)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("%s/weapons_dual.png" % out)
	get_tree().quit()
