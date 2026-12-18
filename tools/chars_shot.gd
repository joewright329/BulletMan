extends Node
## Dev helper: saves a picture of the character-select screen (runs with autoloads).
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/chars_shot.tscn -- --out=/tmp/menus

func _ready() -> void:
	var out := "/tmp/menus"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var menu: Control = preload("res://scripts/ui/menu.gd").new()
	add_child(menu)
	await get_tree().process_frame
	menu.show_screen("chars")
	for f in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/chars.png")
	get_tree().quit()
