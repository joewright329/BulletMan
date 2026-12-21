extends Node
## Dev helper: saves a picture of every menu screen (runs with autoloads).
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/menu_shots.tscn -- --out=/tmp/menus [--only=title,join]
## The Join screen is filled with made-up matches (a fake finder), so the list can be judged.

const MenuScript := preload("res://scripts/ui/menu.gd")
const FinderScript := preload("res://scripts/match_finder.gd")

class FakeFinder:
	extends Node
	signal matches_changed
	var tailscale_found := true
	var list: Array = []
	func start_search() -> void: pass
	func stop_search() -> void: pass
	func sorted_matches() -> Array: return list
	func address_of(m: Dictionary) -> String: return FinderScript.address_of(m)


func _ready() -> void:
	var out := "/tmp/menus"
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 720)
	var build := preload("res://scripts/version.gd").BUILD
	var f := FakeFinder.new()
	f.list = [
		_m("Sydney Server", "203.0.113.7", 24680, 5, 0, 8, "casino", "deathmatch", "match", build, true, false, 38),
		_m("Sydney Server 2", "203.0.113.7", 24681, 2, 2, 8, "space", "ctf", "lobby", build, true, false, 41),
		_m("Sydney Server 3", "203.0.113.7", 24682, 0, 0, 8, "mine", "deathmatch", "lobby", build, true, false, 40),   # nobody in: arena and mode blank
		_m("Joe", "100.84.12.9", 24680, 3, 1, 6, "underwater", "team_deathmatch", "lobby", build, false, false, 12, ["Joe", "Biscuit", "Hitari"]),
		_m("Dave", "100.70.3.2", 24680, 2, 0, 6, "steel_mill", "koth", "match", build, false, true, 64, ["Dave", "Sam"]),
		_m("Mia", "100.70.3.9", 24680, 6, 0, 6, "rainforest", "deathmatch", "match", build, false, false, 22),
		_m("Old Copy", "100.70.4.1", 24680, 1, 0, 6, "desert", "deathmatch", "lobby", "abc1234", false, false, 30),
	]
	var menu: Control = MenuScript.new()
	menu.finder = f
	add_child(menu)
	add_child(f)
	await get_tree().process_frame
	var screens := ["title", "join", "chars", "weapons", "profile", "controls", "graphics", "sound", "loading", "loading2", "loading3", "join_empty"]
	for screen in screens:
		if not only.is_empty() and not only.has(screen):
			continue
		if screen == "join_empty":
			f.list = []
			f.tailscale_found = false
			menu.show_screen("title")
			await get_tree().process_frame
			menu.show_screen("join")
		elif screen.begins_with("loading"):
			var map: String = {"loading": "underwater", "loading2": "casino", "loading3": "antarctica"}[screen]
			menu.set_loading_map(map)
			menu.show_loading("BUILDING THE ARENA…", 0.64)
		else:
			menu.show_screen(screen)
		for i in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, screen])
	get_tree().quit()


func _m(n: String, ip: String, port: int, players: int, bots: int, mx: int, map: String, mode: String, phase: String,
		build: String, dedicated: bool, pw: bool, ping: int, names: Array = []) -> Dictionary:
	return {"name": n, "ip": ip, "port": port, "players": players, "bots": bots, "max": mx, "map": map,
		"map_name": FinderScript.map_name(map), "mode": mode,
		"mode_name": str(Net.MODES.get(mode, {}).get("label", "Free for All")), "phase": phase, "build": build,
		"same_build": build == preload("res://scripts/version.gd").BUILD, "password": pw, "dedicated": dedicated,
		"ping": ping, "names": names, "seen": 0.0}
