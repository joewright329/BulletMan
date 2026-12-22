extends Node
## Dev helper: the real in-match HUD with made-up state over a still picture, so
## HUD changes can be checked in seconds without loading a map.
##   godot --path . res://tools/hud_board.tscn -- --bg=/dir/of/jpgs --out=/tmp/hud
##     [--states=fight,hurt,...] [--sizes=1920x1080,1680x1050] [--tag=before]
## --bg: a folder holding <name>.jpg pictures (snow.jpg, dark.jpg, sand.jpg), or none for flat colours.

const STATES := ["fight", "hurt", "team", "dead", "count", "sniper", "marksman", "rail", "board", "nade", "pause"]


class Fake extends CharacterBody3D:
	const MAX_SHIELD := 90.0
	const MAX_HEALTH := 55.0
	const STAMINA_MAX := 3.0
	const WORLD_AND_PLAYERS := 3
	var peer_id := 1
	var alive := true
	var shield := 90.0
	var health := 55.0
	var stamina := 3.0
	var weapons := ["rifle", "shotgun"]
	var active := 0
	var ammo := {}
	var grenades := {"frag": 2, "sticky": 1}
	var grenade_kind := "frag"
	var equipment := ""
	var left_wid := ""
	var left_ammo := {"mag": 12, "reserve": 36}
	var charge := 0.0
	var reload := -1.0
	var ads := 0.0
	var scope := ""
	var crouching := false
	var camera: Camera3D
	var blind_left := 0.0
	var blind_max := 1.0
	var camo_left := 0.0
	var speed_left := 0.0
	var damage_left := 0.0
	var killed_by := 0
	var killed_with := ""
	var dead_at := 0.0
	var tracker_speed := 6.0
	var _reveal_t := 0.0
	var aimed_until := 0.0
	var pickup: Node3D
	const W := preload("res://scripts/weapons.gd")
	func current_weapon_name() -> String: return W.def(weapons[active])["name"]
	func is_reloading() -> bool: return reload >= 0.0
	func is_left_reloading() -> bool: return false
	func reload_progress() -> float: return reload
	func spread_mult(_w: String) -> float: return 1.0
	func red_range(_w: String) -> float: return 40.0
	func scope_kind() -> String: return scope
	func nearby_pickup() -> Node3D: return pickup
	func can_dual(_w: String) -> bool: return true
	func is_local_human() -> bool: return true
	func grenade_total() -> int:
		var n := 0
		for k in grenades: n += int(grenades[k])
		return n


class FakePickup extends Node3D:
	var weapon_id := "smg"
	var available := false
	var secs := 42.0
	var label := "Rocket Launcher"
	func is_power() -> bool: return true
	func display_name() -> String: return label
	func seconds_left() -> float: return secs


class FakeNade extends Node3D:
	var _done := false
	var kind := "frag"
	var _k := {"radius": 6.0, "fuse": 2.2}
	var _t := 0.9


var bg_dir := ""
var stage: Node


func _ready() -> void:
	var out := "/tmp/hud"
	var tag := ""
	var states := STATES
	var sizes := ["1920x1080"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--bg="): bg_dir = a.substr(5)
		elif a.begins_with("--tag="): tag = a.substr(6) + "_"
		elif a.begins_with("--states="): states = Array(a.substr(9).split(","))
		elif a.begins_with("--sizes="): sizes = Array(a.substr(8).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	Net.bot = true   # no pause menu while the mouse is free
	for sz in sizes:
		var p: PackedStringArray = str(sz).split("x")
		get_window().size = Vector2i(int(p[0]), int(p[1]))
		await get_tree().create_timer(0.2).timeout
		for st in states:
			await _shoot(str(st), "%s/%s%s_%s.png" % [out, tag, st, sz])
	get_tree().quit()


func _shoot(st: String, path: String) -> void:
	stage = Node.new()
	add_child(stage)
	_backdrop({"fight": "snow", "hurt": "dark", "team": "sand", "dead": "sand", "count": "snow", "board": "dark",
		"nade": "snow", "sniper": "snow", "marksman": "sand", "rail": "dark"}.get(st, "snow"))
	Net.settings["mode"] = "team_deathmatch" if st in ["team", "board"] else "deathmatch"
	Net.time_left = 372.0
	Net.countdown_left = 0.0
	Net.waiting_for_players = false
	Net.match_running = true
	Net.local_name = "Joe"
	var people := [[1, "Joe", 14, 6], [-2, "Bot Biscuit", 11, 9], [-3, "Bot Noodle", 9, 10], [-4, "Bot Waffles", 8, 8],
		[-5, "Bot Pickles", 6, 11], [-6, "Bot Gravy", 4, 12]]
	Net.player_names = {}
	Net.kills = {}
	Net.teams = {}
	Net.team_scores = [29, 23]
	for i in people.size():
		var d: Array = people[i]
		Net.player_names[d[0]] = d[1]
		Net.kills[d[0]] = d[2]
		Net.deaths[d[0]] = d[3]
		if Net.is_team_mode():
			Net.teams[d[0]] = i % 2
		Net.stats.table[d[0]] = {"shots": 220 - i * 20, "hits": 90 - i * 12, "assists": 5 - i, "headshots": 6 - i,
			"medals": 9 - i, "damage": 2400 - i * 300, "best_spree": 6 - i}
	var me := Fake.new()
	for w in ["rifle", "shotgun", "pistol", "sniper", "longhorn", "railgun", "rocket", "minigun"]:
		var def: Dictionary = preload("res://scripts/weapons.gd").def(w)
		me.ammo[w] = {"mag": int(def.get("mag", 0) * 0.65), "reserve": int(def.get("reserve", 0))}
	me.camera = Camera3D.new()
	me.camera.position.y = 1.6
	me.add_child(me.camera)
	for i in 5:   # others on the motion tracker, near a mate or far enemies
		var f := Fake.new()
		f.peer_id = -2 - i
		f.position = [Vector3(6, 0, -9), Vector3(-12, 0, -6), Vector3(9, 5, 8), Vector3(-5, 0, 14), Vector3(17, 0, 3)][i]
		f.add_to_group("players")
		stage.add_child(f)
	var pick := FakePickup.new()
	pick.add_to_group("pickups")
	stage.add_child(pick)
	var pick2 := FakePickup.new()
	pick2.label = "Sniper Rifle"
	pick2.secs = 78.0
	pick2.add_to_group("pickups")
	stage.add_child(pick2)
	match st:
		"fight":
			me.shield = 50.0
			me.pickup = pick
			me.stamina = 1.9
		"hurt":
			me.shield = 0.0
			me.health = 11.0
			me.weapons = ["shotgun", "rifle"]
			me.ammo["shotgun"]["mag"] = 1
			me.equipment = "jammer"
			me.camo_left = 12.0
		"team":
			me.shield = 140.0
			me.weapons = ["pistol", "rocket"]
			me.left_wid = "smg"
			me.equipment = "regen"
			me.reload = 0.6
		"dead":
			me.alive = false
			me.shield = 0.0
			me.health = 0.0
			me.killed_by = -2
			me.killed_with = "shotgun"
			me.dead_at = Time.get_ticks_msec() / 1000.0 - 1.5
		"count":
			Net.countdown_left = 2.6
			me.weapons = ["minigun", "pistol"]
		"sniper", "marksman", "rail":
			me.scope = st
			me.ads = 1.0
			me.weapons = [{"sniper": "sniper", "marksman": "longhorn", "rail": "railgun"}[st], "pistol"]
			me.charge = 0.6 if st == "rail" else 0.0
		"nade":
			me.weapons = ["rocket", "pistol"]
			for at in [Vector3(1.6, 0.2, -4.5), Vector3(-3, 0.2, 3)]:
				var n := FakeNade.new()
				n.position = at
				n.add_to_group("grenades")
				stage.add_child(n)
	stage.add_child(me)
	var hud := preload("res://scripts/hud.gd").new()
	me.add_child(hud)
	await get_tree().create_timer(0.3).timeout
	for line in ["Bot Biscuit killed Bot Noodle", "Joe killed Bot Pickles", "Bot Noodle killed Joe"]:
		Net.kill_feed.emit(line)
	if st in ["fight", "team"]:
		for m in ["Double Kill", "On Fire", "Bonk!", "Headshot"]:
			Net.medal_earned.emit(m)
	if st == "team":
		for id in [-2, -3]:
			Voice.talking_changed.emit(id, true)
	if st == "fight":
		Net.kill_detail.emit(-5, "head")
	if st == "pause":
		hud.set_process(false)
		hud.pause_panel.visible = true
	if st == "board":
		for c in hud.get_child(0).get_children():
			if c.get_script() == preload("res://scripts/hud_scoreboard.gd"):
				c._rebuild()
				c.set_process(false)
				c.visible = true
	await get_tree().create_timer(0.45).timeout
	if st in ["fight", "hurt"]:
		Net.damage_taken.emit(Vector3(9, 0, -5))
		Net.damage_taken.emit(Vector3(-6, 0, 7))
	if st == "fight":
		Net.hit_landed.emit("shield")
		Net.hit_confirmed.emit()
	if st == "team":
		Net.kill_confirmed.emit()
	if st == "hurt":
		Net.shield_broken.emit(1)
	if st == "fight":   # slow machines: hold the marker for the picture
		for c in hud.get_child(0).get_children():
			if c.get_script() == preload("res://scripts/hud_combat.gd"):
				c._hit_t = 0.6
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("VIEW ", path)
	stage.free()
	await get_tree().process_frame


func _backdrop(name_: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	stage.add_child(layer)
	var img := Image.load_from_file("%s/%s.jpg" % [bg_dir, name_]) if bg_dir != "" else null
	if img:
		var t := TextureRect.new()
		t.texture = ImageTexture.create_from_image(img)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(t)
	else:
		var c := ColorRect.new()
		c.color = {"snow": Color(0.8, 0.86, 0.93), "dark": Color(0.05, 0.05, 0.06)}.get(name_, Color(0.6, 0.48, 0.33))
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(c)
