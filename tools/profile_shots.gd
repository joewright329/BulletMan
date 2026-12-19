extends Node
## Dev helper: pictures of the Profile & Hats screen and the character select
## wearing a hat, with a made-up profile (nothing is saved).
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/profile_shots.tscn -- --out=/tmp/profile [--hat=tophat]

const Profile := preload("res://scripts/profile.gd")


func _ready() -> void:
	var out := "/tmp/profile"
	var hat := "tophat"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--hat="): hat = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	Profile._loaded = true
	Profile._data = {"stats": {"kills": 214, "deaths": 151, "assists": 63, "shots": 9120, "hits": 3410,
		"headshots": 58, "melee_kills": 23, "grenade_kills": 19, "power_kills": 31, "damage": 0, "medals": 160},
		"weapons": {"assault_rifle": 88, "shotgun": 41, "sniper": 22, "pan": 6},
		"medals": {"Double Kill": 31, "Headshot": 40, "First Blood": 7, "Hot Potato": 2, "Bonk!": 6,
			"Triple Kill": 5, "On Fire": 9, "Long Shot": 12, "Stuck!": 8, "Close Call": 14, "From the Grave": 3,
			"Rocket Science": 6, "Smackdown": 17},
		"xp": 1650, "hat": hat, "matches": 14, "wins": 6, "best_spree": 11}
	var menu: Control = preload("res://scripts/ui/menu.gd").new()
	add_child(menu)
	await get_tree().process_frame
	menu.show_screen("title")
	await get_tree().create_timer(1.0).timeout
	_save(out + "/title.png")
	menu.show_screen("profile")
	for i in 2:
		await get_tree().create_timer(2.5).timeout
		_save("%s/profile_%d.png" % [out, i])
	menu._profile_screen._try("crown", false)   # a locked hat, tried on
	await get_tree().create_timer(2.0).timeout
	_save(out + "/profile_locked.png")
	menu._profile_screen.close()
	menu.select_character("businessman")
	menu.show_screen("chars")
	await get_tree().create_timer(2.5).timeout
	_save(out + "/chars.png")
	get_tree().quit()


func _save(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
