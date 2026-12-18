extends Control
## Post-match screen: opens by itself when a match ends. Winner banner, the top
## three players with the MVP, award cards, your own match in one line, and a
## countdown to the lobby (or the rematch). Hold Tab for the full table.

const Look := preload("res://scripts/ui/menu_look.gd")
const Maps := preload("res://scripts/maps.gd")
const SHOW_FOR := 14.0   # seconds, matches the host's trip back to the lobby

var _ends_at := 0.0
var _winner := ""
var _box: VBoxContainer
var _footer: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Net.match_over.connect(_open)
	Net.match_started.connect(func(_m: String) -> void: visible = false)


func _open(winner: String) -> void:
	_winner = winner
	_ends_at = Time.get_ticks_msec() / 1000.0 + SHOW_FOR
	visible = true
	# Stats arrive from the host just before match_over; build a moment later to be safe.
	_build.call_deferred()
	get_tree().create_timer(0.6).timeout.connect(_build)
	if OS.has_environment("POSTMATCH_SHOT"):  # testing: picture of this screen
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			get_viewport().get_texture().get_image().save_png(OS.get_environment("POSTMATCH_SHOT")))


func _process(_delta: float) -> void:
	if not visible:
		return
	modulate.a = 0.15 if Input.is_action_pressed("scoreboard") else 1.0
	if _footer:
		var left := maxi(ceili(_ends_at - Time.get_ticks_msec() / 1000.0), 0)
		var again := str(Net.settings.get("after_match", "lobby")) == "again"
		_footer.text = ("NEXT MATCH IN %d" if again else "BACK TO THE LOBBY IN %d") % left \
			+ "      ·      HOLD TAB FOR THE FULL TABLE"


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(Look.COAL, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_box = VBoxContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box.offset_top = 40
	_box.offset_bottom = -30
	_box.add_theme_constant_override("separation", 16)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)

	var ids := Net.player_names.keys()
	ids.sort_custom(func(a, b) -> bool: return _mvp_score(a) > _mvp_score(b))

	# Banner.
	var team_win := _winner.ends_with(" team")
	var banner := Look.heading(("%s WINS!" % _winner.to_upper()) if not _winner.begins_with("It's a draw") else "IT'S A DRAW!", 64)
	if team_win:
		var t := Net.TEAM_NAMES.find(_winner.trim_suffix(" team"))
		if t >= 0:
			banner.add_theme_color_override("font_color", Net.TEAM_COLORS[t])
	_box.add_child(banner)
	_box.add_child(Look.caption(_subtitle(ids), 20, 3, Look.BONE))

	# Podium: top three, the first is the MVP.
	var podium := HBoxContainer.new()
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.add_theme_constant_override("separation", 18)
	_box.add_child(podium)
	for i in mini(3, ids.size()):
		podium.add_child(_player_card(ids[i], i))

	# Awards.
	var awards := GridContainer.new()
	awards.columns = 3
	awards.add_theme_constant_override("h_separation", 14)
	awards.add_theme_constant_override("v_separation", 10)
	var center := CenterContainer.new()
	center.add_child(awards)
	_box.add_child(center)
	for a in _awards(ids):
		awards.add_child(_award_card(a[0], a[1], a[2]))

	# You.
	var me := multiplayer.get_unique_id()
	if Net.player_names.has(me):
		_box.add_child(Look.caption(_my_line(me), 18, 2, Look.GOLD))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(spacer)
	_footer = Look.caption("", 15, 4, Look.DUST)
	_box.add_child(_footer)


func _subtitle(ids: Array) -> String:
	var map_name := ""
	var main := get_tree().current_scene
	var mid = main.get("map_id")
	if mid != null:
		map_name = str(Maps.NAMES.get(str(mid), mid))
	var mode_label := str(Net.MODES.get(Net.mode(), {}).get("label", "Free for All"))
	var score := ""
	if Net.is_team_mode():
		score = "RED %d  :  %d BLUE" % [int(Net.team_scores[0]), int(Net.team_scores[1])]
	elif not ids.is_empty():
		var best := 0
		for id in ids:
			best = maxi(best, int(Net.kills.get(id, 0)))
		score = "%d KILLS TO WIN IT" % best
	return "   ·   ".join([mode_label.to_upper(), map_name.to_upper(), score].filter(func(x) -> bool: return x != ""))


## Who played best: kills count most, then objective play, assists and damage.
func _mvp_score(id: int) -> float:
	var s: Node = Net.stats
	return int(Net.kills.get(id, 0)) * 100.0 - int(Net.deaths.get(id, 0)) * 25.0 \
		+ s.get_stat(id, "assists") * 40.0 + s.get_stat(id, "captures") * 300.0 \
		+ s.get_stat(id, "flag_returns") * 80.0 + s.get_stat(id, "damage") * 0.1


func _colour_of(id: int) -> Color:
	if Net.team_of(id) >= 0:
		return Net.team_color(id)
	var cols: Array = preload("res://scripts/player.gd").COLORS
	return cols[Net.slot_of(id) % cols.size()]


func _panel(col: Color, w: int, h: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.SOOT, 0.95)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.border_width_top = 6
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(w, h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _player_card(id: int, place: int) -> Control:
	var col := _colour_of(id)
	var card := _panel(col, 300 if place == 0 else 240, 170 if place == 0 else 140)
	card.size_flags_vertical = Control.SIZE_SHRINK_END
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	v.add_child(Look.caption(["MVP", "2ND", "3RD"][place], 16 if place == 0 else 13, 5, Look.GOLD if place == 0 else Look.DUST))
	var name_l := Look.heading(Net.name_of(id), 34 if place == 0 else 26)
	name_l.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.25))
	v.add_child(name_l)
	var s: Node = Net.stats
	var line := "%d KILLS  ·  %d DEATHS  ·  %d ASSISTS" % [int(Net.kills.get(id, 0)), int(Net.deaths.get(id, 0)), s.get_stat(id, "assists")]
	v.add_child(Look.caption(line, 13, 1, Look.BONE))
	if Net.mode() == "ctf":
		v.add_child(Look.caption("%d CAPTURES  ·  %d RETURNS" % [s.get_stat(id, "captures"), s.get_stat(id, "flag_returns")], 13, 1, Look.BONE))
	return card


func _award_card(title: String, who: int, value: String) -> Control:
	var card := _panel(Look.GOLD_DARK, 250, 74)
	var v := VBoxContainer.new()
	card.add_child(v)
	v.add_child(Look.caption(title.to_upper(), 12, 3, Look.GOLD))
	var n := Look.caption("%s  ·  %s" % [Net.name_of(who), value], 17, 1, _colour_of(who).lerp(Color.WHITE, 0.4))
	v.add_child(n)
	return card


## [title, player id, value text] for each award someone earned.
func _awards(ids: Array) -> Array:
	var s: Node = Net.stats
	var out: Array = []
	var picks := [
		["Sharpshooter", "acc", "%d%% accuracy"], ["Headhunter", "headshots", "%d headshots"],
		["Medal hoarder", "medals", "%d medals"], ["Demolitions", "grenade_kills", "%d grenade kills"],
		["Brawler", "melee_kills", "%d melee kills"], ["Team player", "assists", "%d assists"],
		["Damage dealer", "damage", "%d damage"], ["On a roll", "best_spree", "%d kill spree"],
		["Flag runner", "captures", "%d captures"]]
	for a in picks:
		var best_id := 0
		var best := 0.0
		for id in ids:
			var v := 0.0
			if a[1] == "acc":
				var shots: int = s.get_stat(id, "shots")
				v = 0.0 if shots < 10 else 100.0 * s.get_stat(id, "hits") / shots
			else:
				v = float(s.get_stat(id, a[1]))
			if v > best:
				best = v
				best_id = id
		if best_id != 0 and best >= 1.0:
			out.append([a[0], best_id, a[2] % int(round(best))])
		if out.size() >= 6:
			break
	return out


func _my_line(me: int) -> String:
	var s: Node = Net.stats
	var shots: int = s.get_stat(me, "shots")
	var acc := "-" if shots == 0 else "%d%%" % roundi(100.0 * s.get_stat(me, "hits") / shots)
	var fav := ""
	var mc: Dictionary = s.medal_counts.get(me, {})
	for m in mc.keys():
		if fav == "" or int(mc[m]) > int(mc[fav]):
			fav = m
	var parts := ["YOU: %d KILLS" % int(Net.kills.get(me, 0)), "%d DEATHS" % int(Net.deaths.get(me, 0)),
		"%s ACCURACY" % acc, "%d MEDALS" % s.get_stat(me, "medals")]
	if fav != "":
		parts.append("FAVOURITE: %s" % fav.to_upper())
	return "  ·  ".join(parts)
