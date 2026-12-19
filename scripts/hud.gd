extends CanvasLayer

const Weapons := preload("res://scripts/weapons.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
## Local player's HUD: shield and health, ammo, crosshair, scores, kill feed, pause menu.

var player: Node
var shield_bar: ProgressBar
var health_bar: ProgressBar
var stamina_bar: ProgressBar
var ammo_label: Label
var crosshair: Label
var feed_label: Label
var score_label: Label
var center_label: Label
var prompt_label: Label
var pause_panel: PanelContainer
var controls_overlay: Control
var graphics_overlay: Control   # the Graphics screen, opened from the pause menu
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

	shield_bar = _bar(Color(0.3, 0.75, 1.0), player.MAX_SHIELD)
	shield_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	shield_bar.position = Vector2(-160, 20)
	shield_bar.size = Vector2(320, 14)
	root.add_child(shield_bar)
	health_bar = _bar(Color(0.95, 0.3, 0.25), player.MAX_HEALTH)
	health_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	health_bar.position = Vector2(-160, 38)
	health_bar.size = Vector2(320, 6)
	root.add_child(health_bar)
	stamina_bar = _bar(Color(1.0, 0.85, 0.3), player.STAMINA_MAX)
	stamina_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	stamina_bar.position = Vector2(-80, 50)
	stamina_bar.size = Vector2(160, 4)
	root.add_child(stamina_bar)

	crosshair = _label("+", 28)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.position = Vector2(-20, -20)
	crosshair.size = Vector2(40, 40)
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

	feed_label = _label("", 18)
	feed_label.position = Vector2(20, 20)
	feed_label.size = Vector2(500, 160)
	root.add_child(feed_label)

	score_label = _label("", 18)
	score_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label.position = Vector2(-320, 20)
	score_label.size = Vector2(300, 360)
	root.add_child(score_label)

	center_label = _label("", 34)
	center_label.set_anchors_preset(Control.PRESET_CENTER)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.position = Vector2(-400, -120)
	center_label.size = Vector2(800, 60)
	root.add_child(center_label)

	count_label = _label("", 96)
	count_label.set_anchors_preset(Control.PRESET_CENTER)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_label.position = Vector2(-400, -200)
	count_label.size = Vector2(800, 130)
	root.add_child(count_label)

	prompt_label = _label("", 20)
	prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.position = Vector2(-300, 60)
	prompt_label.size = Vector2(600, 30)
	root.add_child(prompt_label)

	# Combat feedback, medals, power timers, scoreboard (each in its own file).
	var combat := preload("res://scripts/hud_combat.gd").new()
	combat.player = player
	root.add_child(combat)
	var tracker := preload("res://scripts/hud_tracker.gd").new()
	tracker.player = player
	root.add_child(tracker)
	root.add_child(preload("res://scripts/hud_timers.gd").new())
	root.add_child(preload("res://scripts/hud_medals.gd").new())
	root.add_child(preload("res://scripts/hud_postmatch.gd").new())
	root.add_child(preload("res://scripts/hud_scoreboard.gd").new())
	root.add_child(preload("res://scripts/hud_confirm.gd").new())  # "KILLED ..." under the crosshair

	_build_pause(root)

	Net.kill_feed.connect(_on_feed)
	Net.hit_confirmed.connect(func() -> void: _hit_timer = 0.15)


func _process(delta: float) -> void:
	_update_countdown(delta)
	# Overshield: the bar stretches and turns gold.
	shield_bar.max_value = maxf(player.MAX_SHIELD, player.shield)
	shield_bar.value = player.shield
	# Shield gone: the empty bar blinks until it starts to refill.
	shield_bar.modulate.a = 0.35 + 0.65 * absf(sin(Time.get_ticks_msec() * 0.008)) if player.shield <= 0.0 and player.alive else 1.0
	var over: bool = player.shield > player.MAX_SHIELD
	(shield_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(1.0, 0.8, 0.3) if over else Color(0.3, 0.75, 1.0)
	health_bar.value = player.health
	stamina_bar.value = player.stamina
	stamina_bar.visible = player.stamina < player.STAMINA_MAX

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
	if _hit_timer > 0.0:
		crosshair.modulate = Color(1, 0.25, 0.2)
	elif on_enemy:
		crosshair.modulate = Color(1, 0.3, 0.25, 0.95)
	else:
		crosshair.modulate = Color(1, 1, 1, 0.85)
	# The crosshair grows with your current spread.
	var grow := clampf(player.spread_mult(wid), 0.4, 2.2)
	crosshair.scale = Vector2.ONE * lerpf(0.85, 1.35, (grow - 0.4) / 1.8)
	crosshair.pivot_offset = crosshair.size * 0.5
	crosshair.visible = not scope_view.visible  # the scope has its own reticle

	_feed_timer -= delta
	if _feed_timer <= 0.0 and not _feed.is_empty():
		_feed.pop_front()
		_feed_timer = 4.0
		feed_label.text = "\n".join(_feed)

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
	if Net.time_left > 0.0:
		head += "   %d:%02d" % [int(Net.time_left) / 60, int(Net.time_left) % 60]
	var lines: Array[String] = [head]
	if Net.is_team_mode():
		var mine := Net.team_of(multiplayer.get_unique_id())
		for t in 2:
			lines.append("%s%s  %d" % [Net.TEAM_NAMES[t], " (you)" if t == mine else "", int(Net.team_scores[t])])
		for c in get_tree().get_nodes_in_group("ctf"):
			for t in 2:
				lines.append(c.status_text(t))
	for c in get_tree().get_nodes_in_group("objective"):
		lines.append(c.status_text())
	if Net.is_team_mode() or Net.is_points_mode():
		lines.append("")
	var ffa_points := Net.is_points_mode() and not Net.is_team_mode()
	for id in ids:
		lines.append("%s%s  %d%s" % ["[%s] " % Net.TEAM_NAMES[Net.team_of(id)] if Net.team_of(id) >= 0 else "",
			Net.name_of(id), int(Net.points.get(id, 0)) if ffa_points else int(Net.kills[id]),
			" pts" if ffa_points else ""])
	score_label.text = "\n".join(lines)

	_center_timer -= delta
	if not player.alive:
		var k := int(player.killed_by)
		var wait := float(Net.settings.get("respawn_time", 3.0)) - (Time.get_ticks_msec() / 1000.0 - float(player.dead_at))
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
	prompt_label.text = ""
	if p:
		prompt_label.text = "%s pick up %s" % [Keybinds.hint("interact"), Weapons.def(p.weapon_id)["name"]]
		if player.can_dual(p.weapon_id):
			prompt_label.text += "   ·   hold %s to dual-wield" % Keybinds.hint("interact")

	var paused := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Net.bot
	if not paused:
		controls_overlay.visible = false
		graphics_overlay.visible = false
	pause_panel.visible = paused and not controls_overlay.visible and not graphics_overlay.visible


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


func is_pause_click(pos: Vector2) -> bool:
	return controls_overlay.visible or graphics_overlay.visible or (pause_panel.visible and pause_panel.get_global_rect().has_point(pos))


func _on_feed(text: String) -> void:
	_feed.append(text)
	while _feed.size() > 5:
		_feed.pop_front()
	_feed_timer = 4.0
	feed_label.text = "\n".join(_feed)


func _show_center(text: String, seconds: float) -> void:
	center_label.text = text
	_center_timer = seconds


func _build_pause(root: Control) -> void:
	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.position = Vector2(-150, -70)
	pause_panel.size = Vector2(300, 140)
	root.add_child(pause_panel)
	var box := VBoxContainer.new()
	pause_panel.add_child(box)
	box.add_child(_label("Paused (click the game to resume)", 16))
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
		pause_panel.size.y += 36
	var controls := Button.new()
	controls.text = "Controls"
	controls.pressed.connect(func() -> void: controls_overlay.visible = true)
	box.add_child(controls)
	pause_panel.size.y += 36
	var graphics := Button.new()
	graphics.text = "Graphics"
	graphics.pressed.connect(func() -> void: graphics_overlay.visible = true)
	box.add_child(graphics)
	pause_panel.size.y += 36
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
