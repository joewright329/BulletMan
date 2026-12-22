extends CanvasLayer

const Weapons := preload("res://scripts/weapons.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
const Style := preload("res://scripts/hud_style.gd")
const GunGame := preload("res://scripts/gun_game.gd")
## Local player's HUD: shield and health, ammo, crosshair, scores, kill feed, pause menu.

var player: Node
var ammo_label: Label
var crosshair: Control           # hud_reticle.gd
var feed_box: Control             # hud_feed.gd
var score_rows: Control           # hud_score.gd
var score_panel: PanelContainer
var board: Control                # hud_scoreboard.gd
var medals: Control               # hud_medals.gd, kept just under the score panel
var score_head: Label
var score_clock: Label
var center_label: Label
var prompt: Control               # hud_prompt.gd
var pause_panel: PanelContainer
var controls_overlay: Control
var graphics_overlay: Control   # the Graphics screen, opened from the pause menu
var sound_overlay: Control      # the Sound screen (music on/off, volumes), from the pause menu
var voice_overlay: Control       # the Voice chat screen, opened from the pause menu
var scope_view: Control         # hud_scope.gd   # the Controls screen, opened from the pause menu
var _feed: Array[String] = []
var _feed_timer := 0.0
var _hit_timer := 0.0
var _center_timer := 0.0
var count_label: Label
var _last_count := -1
var _go_t := 0.0


func _ready() -> void:
	player = get_parent()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# Scope view first, so the rest of the HUD stays on top of it.
	scope_view = preload("res://scripts/hud_scope.gd").new()
	scope_view.player = player
	root.add_child(scope_view)
	# Hit markers, damage arrows and the washes round the edges: under the panels, so those stay readable.
	var combat := preload("res://scripts/hud_combat.gd").new()
	combat.player = player
	root.add_child(combat)

	# Shield, health and stamina: one plate, top centre (hud_vitals.gd).
	var vitals := preload("res://scripts/hud_vitals.gd").new()
	vitals.player = player
	root.add_child(vitals)
	crosshair = preload("res://scripts/hud_reticle.gd").new()
	root.add_child(crosshair)

	ammo_label = _label("", 22)
	ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.position = Vector2(-620, -90)
	ammo_label.size = Vector2(600, 70)
	root.add_child(ammo_label)
	ammo_label.visible = false  # replaced by the ammo counter (hud_ammo.gd)
	var ammo_counter := preload("res://scripts/hud_ammo.gd").new()
	ammo_counter.player = player
	root.add_child(ammo_counter)

	# Kill feed, top left: newest at the bottom (hud_feed.gd).
	feed_box = preload("res://scripts/hud_feed.gd").new()
	root.add_child(feed_box)

	# Score, top right: the goal and clock, then the standings.
	score_panel = PanelContainer.new()
	score_panel.add_theme_stylebox_override("panel", Style.plate_box(Style.EDGE))
	score_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	score_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	score_panel.offset_left = -250
	score_panel.offset_right = -22
	score_panel.offset_top = 18
	score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(score_panel)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 0)
	score_panel.add_child(sv)
	score_head = Style.label(13, Style.GOLD, Style.title_font(), 2)
	score_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sv.add_child(score_head)
	score_clock = Style.label(32, Style.TEXT, Style.num_font(), 3)
	score_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sv.add_child(score_clock)
	score_rows = preload("res://scripts/hud_score.gd").new()
	sv.add_child(score_rows)

	center_label = Style.label(28, Style.TEXT, Style.title_font(), 5)
	center_label.set_anchors_preset(Control.PRESET_CENTER)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.position = Vector2(-400, -120)
	center_label.size = Vector2(800, 60)
	var band := Control.new()   # a soft dark band behind the words
	band.show_behind_parent = true
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.draw.connect(func() -> void:
		if center_label.text != "":
			Style.strip(band, Rect2(60, -8, band.size.x - 120, band.size.y + 16), Color(0.04, 0.03, 0.03, 0.6), 0.38, 0.38))
	center_label.add_child(band)
	center_label.draw.connect(band.queue_redraw)
	root.add_child(center_label)

	count_label = Style.label(110, Style.GOLD, Style.title_font(), 8)
	count_label.set_anchors_preset(Control.PRESET_CENTER)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_label.position = Vector2(-400, -200)
	count_label.size = Vector2(800, 130)
	root.add_child(count_label)

	prompt = preload("res://scripts/hud_prompt.gd").new()
	root.add_child(prompt)

	# Medals, power timers, scoreboard (each in its own file).
	var tracker := preload("res://scripts/hud_tracker.gd").new()
	tracker.player = player
	root.add_child(tracker)
	var nade_warn := preload("res://scripts/hud_grenade_warn.gd").new()   # red marker on grenades near you
	nade_warn.player = player
	root.add_child(nade_warn)
	root.add_child(preload("res://scripts/hud_timers.gd").new())
	medals = preload("res://scripts/hud_medals.gd").new()
	root.add_child(medals)
	root.add_child(preload("res://scripts/hud_postmatch.gd").new())
	board = preload("res://scripts/hud_scoreboard.gd").new()
	root.add_child(board)
	root.add_child(preload("res://scripts/hud_confirm.gd").new())  # "KILLED ..." under the crosshair
	root.add_child(preload("res://scripts/hud_voice.gd").new())    # who's talking, mic on / off

	_build_pause(root)

	Net.kill_feed.connect(_on_feed)
	Audio.music_toggled.connect(func(on: bool) -> void:
		if player and player.is_local_human():
			_show_center("MUSIC ON" if on else "MUSIC OFF  ·  SOUND EFFECTS STAY ON", 1.6))
	if OS.has_environment("HUD_FEED_TEST"):  # screenshots: a few made-up kill feed lines
		for line in ["Bot Biscuit killed Bot Noodle", "%s killed Bot Pickles" % Net.local_name, "Bot Noodle killed %s" % Net.local_name]:
			_on_feed(line)
		_feed_timer = 600.0
	Net.hit_confirmed.connect(func() -> void: _hit_timer = 0.15)
	Net.hit_predicted.connect(func() -> void: _hit_timer = 0.15)


func _process(delta: float) -> void:
	_update_countdown(delta)
	var wid: String = player.weapons[player.active]
	var st: Dictionary = player.ammo[wid]
	var other: String = Weapons.def(player.weapons[1 - player.active])["name"]
	var reload := "  RELOADING" if player.is_reloading() else ""
	var count := "%d / %d" % [int(st["mag"]), int(st["reserve"])]
	if Weapons.unlimited(wid):
		count = ""
	elif Weapons.is_melee(wid):
		count = "%d swings" % int(st["mag"])
	var d := Weapons.def(wid)
	if d.has("charge") and player.charge > 0.0:
		var pct := clampf(player.charge / float(d["charge"]), 0.0, 1.0)
		reload = "  CHARGE " + "|".repeat(int(pct * 10)) + (" READY" if pct >= 1.0 else "")
	# Grenades: the selected kind first, then any others you carry (X picks the next).
	var nades: Array[String] = []
	for k in Weapons.GRENADES.keys():
		var n := int(player.grenades.get(k, 0))
		var label := "%s %d" % [Weapons.GRENADES[k]["name"], n]
		if k == player.grenade_kind:
			nades.push_front(Keybinds.hint("grenade") + " " + label)
		elif n > 0:
			nades.append(label)
	var main_line := "%s  %s%s" % [player.current_weapon_name(), count, reload]
	if player.left_wid != "":
		var la: Dictionary = player.left_ammo
		main_line = "%s  %d / %d%s   +   %s  %s%s" % [Weapons.def(player.left_wid)["name"], int(la["mag"]), int(la["reserve"]),
			"  RELOADING" if player.is_left_reloading() else "", player.current_weapon_name(), count, reload]
	ammo_label.text = "%s\n%s   %s %s" % [
		main_line, "  ".join(nades) + ("  %s next" % Keybinds.hint("grenade_switch") if nades.size() > 1 else ""),
		Keybinds.hint("swap_weapon"), other]

	_hit_timer -= delta
	# Halo's red reticle: red while an enemy is under it and within the gun's range.
	var on_enemy := _enemy_in_sights(wid)
	var aimed: Node = _aimed_player(400.0)
	if aimed:
		aimed.aimed_until = Time.get_ticks_msec() / 1000.0 + 0.6  # show their name tag
	crosshair.weapon = wid
	crosshair.on_enemy = on_enemy or _hit_timer > 0.0
	# The crosshair grows with your current spread.
	var grow := clampf(player.spread_mult(wid), 0.4, 2.2)
	crosshair.spread = lerpf(0.85, 1.35, (grow - 0.4) / 1.8)
	# The scope has its own reticle; the scoreboard covers this one and the short standings.
	crosshair.visible = player.alive and not scope_view.visible and not board.visible
	score_panel.visible = not board.visible
	medals.visible = not board.visible

	_feed_timer -= delta
	if _feed_timer <= 0.0 and not _feed.is_empty():
		_feed.pop_front()
		_feed_timer = 4.0
		feed_box.show_lines(_feed, false)

	var ids := Net.kills.keys()
	ids.sort_custom(func(a, b) -> bool: return int(Net.kills[a]) > int(Net.kills[b]))
	var head := "First to %d" % Net.kills_to_win() if Net.kills_to_win() > 0 else "Most kills"
	if Net.mode() == "ctf":
		head = "First to %d captures" % int(Net.settings.get("captures_to_win", 3))
	elif Net.is_points_mode():
		head = "%s: first to %d" % [Net.MODES[Net.mode()]["label"], Net.points_to_win()] if Net.points_to_win() > 0 \
			else "%s: most points" % Net.MODES[Net.mode()]["label"]
		if not Net.is_team_mode():
			ids.sort_custom(func(a, b) -> bool: return int(Net.points.get(a, 0)) > int(Net.points.get(b, 0)))
	elif Net.is_gun_game():
		head = "Gun Game: %d weapons" % GunGame.steps()
		ids.sort_custom(func(a, b) -> bool: return Net.gg_level_of(a) > Net.gg_level_of(b))
	score_head.text = head.to_upper()
	score_clock.text = "%d:%02d" % [int(Net.time_left) / 60, int(Net.time_left) % 60] if Net.time_left > 0.0 else ""
	score_clock.visible = Net.time_left > 0.0
	var rows: Array = []    # see hud_score.gd
	var my_id := multiplayer.get_unique_id()
	var dim := Color(Style.TEXT, 0.72)
	if Net.is_team_mode():
		var mine := Net.team_of(my_id)
		for t in 2:
			rows.append({"l": Net.TEAM_NAMES[t].to_upper() + ("  (YOU)" if t == mine else ""), "r": str(int(Net.team_scores[t])),
				"col": Net.TEAM_COLORS[t], "big": true, "me": t == mine})
		for c in get_tree().get_nodes_in_group("ctf"):
			for t in 2:
				rows.append({"l": str(c.status_text(t)), "r": "", "col": Net.TEAM_COLORS[t].lerp(Color.WHITE, 0.55)})
	for c in get_tree().get_nodes_in_group("objective"):
		rows.append({"l": str(c.status_text()), "r": "", "col": dim})
	if not rows.is_empty():
		rows.append({})
	var ffa_points := Net.is_points_mode() and not Net.is_team_mode()
	if Net.is_gun_game():
		var lvl := Net.gg_level_of(my_id)
		rows.append({"l": str(Weapons.def(Net.gg_weapon(my_id))["name"]).to_upper(), "r": "%d/%d" % [lvl + 1, GunGame.steps()], "col": Style.GOLD})
		if lvl + 1 < GunGame.steps():
			rows.append({"l": "NEXT: " + str(Weapons.def(GunGame.weapon_at(lvl + 1))["name"]).to_upper(), "r": "", "col": dim})
		rows.append({})
	for id in ids:
		var row := {"l": Net.name_of(id), "r": str(int(Net.kills[id])), "me": int(id) == my_id}
		if Net.is_gun_game():
			row["r"] = "%d/%d" % [Net.gg_level_of(id) + 1, GunGame.steps()]
		elif ffa_points:
			row["r"] = "%d PTS" % int(Net.points.get(id, 0))
		if Net.team_of(id) >= 0:
			row["dot"] = Net.team_color(id)
		rows.append(row)
	score_rows.set_rows(rows)
	medals.offset_top = score_panel.offset_top + score_panel.size.y + 12.0
	medals.offset_bottom = medals.offset_top + 200.0

	_center_timer -= delta
	if not player.alive:
		var k := int(player.killed_by)
		var wait := float(Net.settings.get("respawn_time", 5.0)) - (Time.get_ticks_msec() / 1000.0 - float(player.dead_at))
		var line := "Respawning in %d" % maxi(ceili(wait), 0) if wait > 0.0 else "Respawning..."
		if k != 0 and k != player.peer_id and Net.player_names.has(k):
			var how := String(player.killed_with)
			var wname := str(Weapons.def(how).get("name", "")) if Weapons.has(how) else ""
			center_label.text = "Killed by %s%s\n%s" % [Net.name_of(k), " (%s)" % wname if wname != "" else "", line]
		else:
			center_label.text = line
	elif _center_timer <= 0.0:
		center_label.text = ""

	var p: Node3D = player.nearby_pickup() if player.alive else null
	var say: Array = []
	if p:
		say.append([Keybinds.hint("interact"), "PICK UP " + str(Weapons.def(p.weapon_id)["name"]).to_upper()])
		if player.can_dual(p.weapon_id):
			say.append(["HOLD " + Keybinds.hint("interact").trim_prefix("[").trim_suffix("]"), "DUAL-WIELD"])
	prompt.parts = say

	var paused := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Net.bot
	if not paused:
		controls_overlay.visible = false
		graphics_overlay.visible = false
		sound_overlay.visible = false
		voice_overlay.visible = false
	pause_panel.visible = paused and not controls_overlay.visible and not graphics_overlay.visible \
			and not sound_overlay.visible and not voice_overlay.visible


## Match start: "WAITING FOR PLAYERS", then 3, 2, 1, GO! with a tick each second.
func _update_countdown(delta: float) -> void:
	var text := ""
	if Net.waiting_for_players:
		text = "WAITING FOR PLAYERS…"
		count_label.add_theme_font_size_override("font_size", 40)
	elif Net.countdown_left > 0.0:
		var n := ceili(Net.countdown_left)
		text = str(n)
		count_label.add_theme_font_size_override("font_size", 96)
		if n != _last_count:
			_last_count = n
			Net.countdown_tick.emit(n)  # audio.gd: beep or announcer
		_go_t = 0.8
	elif _go_t > 0.0:
		_go_t -= delta
		text = "GO!"
		if _last_count != 0:
			_last_count = 0
			Net.countdown_tick.emit(0)
	count_label.text = text
	count_label.visible = text != ""


func _enemy_in_sights(wid: String) -> bool:
	var other: Node = _aimed_player(float(player.red_range(wid)))
	return other != null and not Net.same_team(player.peer_id, other.peer_id)


## The living player under your crosshair within this distance, or null.
func _aimed_player(dist: float) -> Node:
	if not player.alive or player.camera == null:
		return null
	var cam: Camera3D = player.camera
	var from := cam.global_position
	var to: Vector3 = from - cam.global_transform.basis.z * dist
	var q := PhysicsRayQueryParameters3D.create(from, to, player.WORLD_AND_PLAYERS, [player.get_rid()])
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit["collider"].has_method("server_take_damage") or not hit["collider"].alive:
		return null
	return hit["collider"]


## Controller B: close the open screen, or leave the pause menu.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton) or not event.is_action_pressed("ui_cancel"):
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Net.bot:
		return
	if controls_overlay.visible or graphics_overlay.visible or sound_overlay.visible or voice_overlay.visible:
		controls_overlay.visible = false
		graphics_overlay.visible = false
		sound_overlay.visible = false
		voice_overlay.visible = false
	elif pause_panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		return
	get_viewport().set_input_as_handled()


func is_pause_click(pos: Vector2) -> bool:
	return controls_overlay.visible or graphics_overlay.visible or sound_overlay.visible or voice_overlay.visible or (pause_panel.visible and pause_panel.get_global_rect().has_point(pos))


func _on_feed(text: String) -> void:
	_feed.append(text)
	while _feed.size() > 5:
		_feed.pop_front()
	_feed_timer = 4.0
	feed_box.show_lines(_feed, true)


func _show_center(text: String, seconds: float) -> void:
	center_label.text = text
	_center_timer = seconds


func _build_pause(root: Control) -> void:
	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	# The same iron buttons and card as the menus.
	pause_panel.theme = Style.Look.make_theme()
	pause_panel.theme_type_variation = "Card"
	pause_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pause_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	pause_panel.custom_minimum_size = Vector2(380, 0)
	root.add_child(pause_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	pause_panel.add_child(box)
	box.add_child(Style.Look.heading("PAUSED", 34))
	box.add_child(Style.Look.caption("CLICK OR PRESS START TO RESUME", 12, 3, Style.Look.DUST))
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(func() -> void: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	box.add_child(resume)
	var leave := Button.new()
	leave.text = "Leave match"
	leave.pressed.connect(func() -> void: get_tree().current_scene.leave_match("You left the match."))
	if multiplayer.is_server() and get_tree().current_scene.has_method("back_to_lobby"):
		var lobby := Button.new()  # host only: end the match for everyone
		lobby.text = "End match: everyone back to lobby"
		lobby.pressed.connect(func() -> void: get_tree().current_scene.back_to_lobby())
		box.add_child(lobby)
	var controls := Button.new()
	controls.text = "Controls"
	controls.pressed.connect(func() -> void: controls_overlay.visible = true)
	box.add_child(controls)
	var graphics := Button.new()
	graphics.text = "Graphics"
	graphics.pressed.connect(func() -> void: graphics_overlay.visible = true)
	box.add_child(graphics)
	var music := Button.new()   # one click: music off, sound effects and voice chat stay on
	var music_text := func() -> String:
		return "Music: %s  (click, or press %s)" % ["ON" if Audio.music_on else "OFF", Keybinds.hint("music_toggle")]
	music.text = music_text.call()
	music.pressed.connect(func() -> void:
		Audio.set_music_on(not Audio.music_on))
	Audio.settings_changed.connect(func() -> void:
		if is_instance_valid(music):
			music.text = music_text.call())
	box.add_child(music)
	var sound := Button.new()
	sound.text = "Sound volumes"
	sound.pressed.connect(func() -> void: sound_overlay.visible = true)
	box.add_child(sound)
	var voice := Button.new()
	voice.text = "Voice chat"
	voice.pressed.connect(func() -> void: voice_overlay.visible = true)
	box.add_child(voice)
	box.add_child(leave)
	pause_panel.visible = false
	# The Controls screen, over a dark backdrop.
	controls_overlay = ColorRect.new()
	(controls_overlay as ColorRect).color = Color(0.03, 0.02, 0.02, 0.92)
	controls_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls_overlay.visible = false
	root.add_child(controls_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls_overlay.add_child(center)
	var panel := preload("res://scripts/ui/controls_panel.gd").new()
	panel.closed.connect(func() -> void: controls_overlay.visible = false)
	center.add_child(panel)
	# The Graphics screen, the same way.
	graphics_overlay = ColorRect.new()
	(graphics_overlay as ColorRect).color = Color(0.03, 0.02, 0.02, 0.92)
	graphics_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	graphics_overlay.visible = false
	root.add_child(graphics_overlay)
	var gcenter := CenterContainer.new()
	gcenter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	graphics_overlay.add_child(gcenter)
	var gpanel := preload("res://scripts/ui/graphics_panel.gd").new()
	gpanel.closed.connect(func() -> void: graphics_overlay.visible = false)
	gcenter.add_child(gpanel)
	# The Sound screen, the same way.
	sound_overlay = ColorRect.new()
	(sound_overlay as ColorRect).color = Color(0.03, 0.02, 0.02, 0.92)
	sound_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sound_overlay.visible = false
	root.add_child(sound_overlay)
	var scenter := CenterContainer.new()
	scenter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sound_overlay.add_child(scenter)
	var spanel := preload("res://scripts/ui/sound_panel.gd").new()
	spanel.closed.connect(func() -> void: sound_overlay.visible = false)
	scenter.add_child(spanel)
	# The Voice chat screen, the same way.
	voice_overlay = ColorRect.new()
	(voice_overlay as ColorRect).color = Color(0.03, 0.02, 0.02, 0.92)
	voice_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voice_overlay.visible = false
	root.add_child(voice_overlay)
	var vcenter := CenterContainer.new()
	vcenter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voice_overlay.add_child(vcenter)
	var vpanel := preload("res://scripts/ui/voice_panel.gd").new()
	vpanel.closed.connect(func() -> void: voice_overlay.visible = false)
	vcenter.add_child(vpanel)


func _bar(color: Color, max_value: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_value
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	b.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	b.add_theme_stylebox_override("background", bg)
	return b


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l
