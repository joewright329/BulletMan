extends SceneTree
## Dev helper: saves a picture of the Voice chat screen.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/voice_shot.gd -- --out=/tmp/voice.png
## Add --hud=/path/to/game_shot.png to draw the HUD's "who's talking" list over a game picture instead.

const Look := preload("res://scripts/ui/menu_look.gd")


func _initialize() -> void:
	var out := "/tmp/voice.png"
	var hud := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--hud="):
			hud = a.substr(6)
	root.size = Vector2i(1280, 720)
	await process_frame
	if hud != "":
		var pic := TextureRect.new()
		pic.texture = ImageTexture.create_from_image(Image.load_from_file(hud))
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(pic)
		var layer := Control.new()
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(layer)
		var nv: Node = root.get_node("Net")
		nv.player_names = {1: "Ana", 2: "Ben", 3: "Cal"}
		nv.settings["mode"] = "team_deathmatch"
		nv.teams = {1: 0, 2: 1, 3: 0}
		var list: Control = load("res://scripts/hud_voice.gd").new()
		layer.add_child(list)
		await process_frame
		var v: Node = root.get_node("Voice")
		v._talkers[3] = {"heard": 9999.0, "buf": PackedVector2Array(), "started": false}  # stays "talking"
		v._set_talking(3, true)
		for f in 20:
			await process_frame
		root.get_texture().get_image().save_png(out)
		quit()
		return
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.02)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var panel: Control = load("res://scripts/ui/voice_panel.gd").new()
	center.add_child(panel)
	for f in 20:
		await process_frame
	root.get_texture().get_image().save_png(out)
	quit()
