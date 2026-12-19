extends Node
## Dev helper: the post-match screen with made-up stats for 4 players (runs with autoloads).
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/postmatch_shot.tscn -- --out=/tmp/pm.png [--map=casino]

var map_id := "wet_market"
var team := false


func _ready() -> void:
	var out := "/tmp/postmatch.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--map="):
			map_id = a.substr(6)
		elif a == "--team":   # a 2v2 team match won by Red
			team = true
	var me := multiplayer.get_unique_id()
	var people := [[me, "Joe", "chef", 10, 4], [-2, "Bot Biscuit", "ape", 7, 8], [-3, "Bot Gravy", "skeleton", 5, 7], [-4, "Bot Waffles", "chicken", 3, 6]]
	var guns := ["shotgun", "rifle", "sniper", "melee"]
	for i in people.size():
		var p: Array = people[i]
		Net.player_names[p[0]] = p[1]
		Net.characters[p[0]] = p[2]
		Net.kills[p[0]] = p[3]
		Net.deaths[p[0]] = p[4]
		Net.stats.table[p[0]] = {"shots": 120 - i * 20, "hits": 60 - i * 14, "assists": 3 - i, "headshots": 4 - i,
			"medals": 9 - i * 2, "damage": 1400 - i * 300, "best_spree": 5 - i, "melee_kills": i,
			"wk:" + guns[i]: p[3] - 1, "wk:pistol": 1}
	Net.stats.medal_counts[me] = {"Headshot": 3, "Double Kill": 2, "First Blood": 1, "On Fire": 1, "Bonk!": 1, "Long Shot": 1}
	Net.stats.medal_counts[-2] = {"Smackdown": 3, "Revenge": 2}
	Net.stats.medal_counts[-3] = {"Pinned": 2, "Headshot": 1}
	if team:
		Net.settings["mode"] = "team_deathmatch"
		Net.teams = {me: 0, -2: 1, -3: 0, -4: 1}
		Net.team_scores = [15, 10]
	var pm: Control = preload("res://scripts/hud_postmatch.gd").new()
	add_child(pm)
	await get_tree().process_frame
	pm._open("Red team" if team else "Joe")
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
