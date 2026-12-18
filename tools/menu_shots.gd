extends SceneTree
## Dev helper: saves a picture of every menu screen.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/menu_shots.gd -- --out=/tmp/menus

const MenuScript := preload("res://scripts/ui/menu.gd")


func _initialize() -> void:
	var out := "/tmp/menus"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var menu: Control = MenuScript.new()
	root.add_child(menu)
	await process_frame
	for screen in ["title", "join", "chars", "modes", "controls", "loading"]:
		if screen == "loading":
			menu.set_loading_map("underwater")
			menu.show_loading("BUILDING THE ARENA…", 0.64)
		else:
			menu.show_screen(screen)
		for f in 20:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, screen])
	quit()
