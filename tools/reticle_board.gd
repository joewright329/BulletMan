extends Node
## Dev helper: every crosshair style, normal and on an enemy, on one picture.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/reticle_board.tscn -- --out=/tmp/reticles.png

func _ready() -> void:
	var out := "/tmp/reticles.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	get_window().size = Vector2i(760, 220)
	var bg := ColorRect.new()
	bg.color = Color(0.45, 0.38, 0.3)
	bg.size = Vector2(760, 220)
	add_child(bg)
	var guns := ["rifle", "shotgun", "pistol", "sniper", "rocket", "machete"]
	for i in guns.size():
		for row in 2:
			var holder := Control.new()
			holder.position = Vector2(20 + i * 122, 20 + row * 100)
			holder.size = Vector2(100, 80)
			add_child(holder)
			var r: Control = preload("res://scripts/hud_reticle.gd").new()
			r.weapon = guns[i]
			r.on_enemy = row == 1
			holder.add_child(r)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
