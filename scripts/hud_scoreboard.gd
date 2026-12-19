extends PanelContainer
## Scoreboard: hold Tab during a match. At the end of a match it opens by itself
## as the post-match screen, with the winner and a few awards.

const Stats := preload("res://scripts/match_stats.gd")
const SpeakerIcon := preload("res://scripts/ui/speaker_icon.gd")
const COLUMNS := [["Kills", "kills"], ["Deaths", "deaths"], ["Assists", "assists"], ["K/D", ""],
	["Accuracy", ""], ["Headshots", "headshots"], ["Best spree", "best_spree"], ["Damage", "damage"], ["Medals", "medals"]]

var post_match := false
var winner := ""
var _title: Label
var _grid: GridContainer
var _awards: Label


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -430
	offset_right = 430
	offset_top = -200
	offset_bottom = 200
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.05, 0.88)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	_title = _cell("", 28, Color(0.95, 0.75, 0.45))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS.size() + 1
	_grid.add_theme_constant_override("h_separation", 22)
	_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(_grid)
	_awards = _cell("", 16, Color(0.85, 0.8, 0.7))
	_awards.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_awards)
	visible = false
	Net.stats_changed.connect(_rebuild)
	Net.roster_changed.connect(_rebuild)
	Net.match_over.connect(func(w: String) -> void:
		winner = w
		post_match = true
		_rebuild())
	Net.match_started.connect(func(_m: String) -> void:
		post_match = false
		_rebuild())


func _process(_delta: float) -> void:
	visible = Input.is_action_pressed("scoreboard") and not Net.bot  # post-match: hud_postmatch.gd


func _rebuild() -> void:
	_title.text = ("%s wins!  Match stats" % winner) if post_match else "Scoreboard  (%s)" % Net.match_goal_text()
	for c in _grid.get_children():
		c.queue_free()
	_grid.add_child(_cell("Player", 16, Color(0.7, 0.65, 0.6)))
	for col in COLUMNS:
		_grid.add_child(_cell(col[0], 16, Color(0.7, 0.65, 0.6)))
	var ids := Net.player_names.keys()
	ids.sort_custom(func(a, b) -> bool:
		if Net.team_of(a) != Net.team_of(b):
			return Net.team_of(a) < Net.team_of(b)
		return int(Net.kills.get(a, 0)) > int(Net.kills.get(b, 0)))
	if Net.is_team_mode():
		_title.text += "   Red %d : %d Blue" % [int(Net.team_scores[0]), int(Net.team_scores[1])]
	for id in ids:
		var me: bool = id == multiplayer.get_unique_id()
		var col := Color(1, 0.9, 0.6) if me else Color.WHITE
		if Net.team_of(id) >= 0:
			col = Net.team_color(id).lerp(Color.WHITE, 0.45 if me else 0.2)
		var who := HBoxContainer.new()  # speaker (talking / muted) and name
		who.add_theme_constant_override("separation", 4)
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var spk: Control = SpeakerIcon.new()
		spk.peer_id = id if int(id) > 0 and not Voice.others_online().is_empty() else 0
		spk.tint = col
		spk.custom_minimum_size = Vector2(22, 20)
		spk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		who.add_child(spk)
		who.add_child(_cell(Net.name_of(id), 18, col))
		_grid.add_child(who)
		for c in COLUMNS:
			_grid.add_child(_cell(_value(id, c[0], c[1]), 18, col))
	_awards.text = _award_text(ids) if post_match else "Hold Tab to see this during a match."


func _value(id: int, title: String, field: String) -> String:
	var s: Node = Net.stats
	if field == "kills":
		return str(int(Net.kills.get(id, 0)))
	if field == "deaths":
		return str(int(Net.deaths.get(id, 0)))
	if title == "K/D":
		return "%.2f" % (float(Net.kills.get(id, 0)) / maxf(1.0, float(Net.deaths.get(id, 0))))
	if title == "Accuracy":
		var shots: int = s.get_stat(id, "shots")
		return "-" if shots == 0 else "%d%%" % roundi(100.0 * s.get_stat(id, "hits") / shots)
	return str(s.get_stat(id, field))


## A few fun awards for the post-match screen.
func _award_text(ids: Array) -> String:
	var s: Node = Net.stats
	var lines: Array[String] = []
	for a in [["Sharpshooter (best accuracy)", "acc"], ["Medal hoarder", "medals"],
			["Demolitions (grenade kills)", "grenade_kills"], ["Brawler (melee kills)", "melee_kills"],
			["Team player (assists)", "assists"], ["Damage dealer", "damage"]]:
		var best_id := -1
		var best := 0.0
		for id in ids:
			var v := 0.0
			if a[1] == "acc":
				var shots: int = s.get_stat(id, "shots")
				v = 0.0 if shots < 10 else float(s.get_stat(id, "hits")) / shots
			else:
				v = float(s.get_stat(id, a[1]))
			if v > best:
				best = v
				best_id = id
		if best_id != -1:
			lines.append("%s: %s" % [a[0], Net.name_of(best_id)])
	# Each player's most-earned medal.
	for id in ids:
		var mc: Dictionary = s.medal_counts.get(id, {})
		if mc.is_empty():
			continue
		var top := ""
		for m in mc.keys():
			if top == "" or int(mc[m]) > int(mc[top]):
				top = m
		lines.append("%s's favourite medal: %s x%d" % [Net.name_of(id), top, int(mc[top])])
	return "   ·   ".join(lines.slice(0, 6)) + ("\n" + "\n".join(lines.slice(6)) if lines.size() > 6 else "") \
		+ "\n\nNext match starts in a few seconds."


func _cell(text: String, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	return l
