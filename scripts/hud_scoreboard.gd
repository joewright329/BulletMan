extends PanelContainer
## Scoreboard: hold Tab during a match. At the end of a match it opens by itself
## as the post-match screen, with the winner and a few awards.

const Stats := preload("res://scripts/match_stats.gd")
const SpeakerIcon := preload("res://scripts/ui/speaker_icon.gd")
const Style := preload("res://scripts/hud_style.gd")
const NAME_W := 216.0
const COL_W := 74.0
const COLUMNS := [["Kills", "kills"], ["Deaths", "deaths"], ["Assists", "assists"], ["K/D", ""],
	["Accuracy", ""], ["Headshots", "headshots"], ["Best spree", "best_spree"], ["Damage", "damage"], ["Medals", "medals"]]

var post_match := false
var winner := ""
var _title: Label
var _score: Label
var _grid: VBoxContainer
var _awards: Label


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -430
	offset_right = 430
	offset_top = 0
	offset_bottom = 0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := Style.plate_box(Style.EDGE)
	sb.bg_color = Color(0.05, 0.04, 0.035, 0.93)
	sb.corner_radius_top_left = 18
	sb.corner_radius_bottom_right = 18
	sb.shadow_size = 16
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_title = Style.label(24, Style.GOLD, Style.title_font(), 2)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_score = Style.label(24, Style.TEXT, Style.num_font(), 2)
	head.add_child(_score)
	_grid = VBoxContainer.new()
	_grid.add_theme_constant_override("separation", 3)
	box.add_child(_grid)
	_awards = Style.label(13, Color(Style.TEXT, 0.6), Style.num_font(), 2)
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
	_title.text = ("%s WINS" % winner.to_upper()) if post_match else "SCOREBOARD"
	_score.text = "" if post_match else Net.match_goal_text().to_upper()
	for c in _grid.get_children():
		c.queue_free()
	var top := _row(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	top.add_child(_cell("PLAYER", 12, Style.GOLD, NAME_W))
	for col in COLUMNS:
		top.add_child(_cell(str(col[0]).to_upper(), 12, Style.GOLD, COL_W))
	var ids := Net.player_names.keys()
	ids.sort_custom(func(a, b) -> bool:
		if Net.team_of(a) != Net.team_of(b):
			return Net.team_of(a) < Net.team_of(b)
		return int(Net.kills.get(a, 0)) > int(Net.kills.get(b, 0)))
	if Net.is_team_mode():
		_score.text = "RED %d  :  %d BLUE" % [int(Net.team_scores[0]), int(Net.team_scores[1])]
	var n := 0
	for id in ids:
		var me: bool = id == multiplayer.get_unique_id()
		var col := Style.GOLD.lightened(0.35) if me else Style.TEXT
		var edge := Style.GOLD if me else Color(Style.EDGE, 0.3)
		if Net.team_of(id) >= 0:
			col = Net.team_color(id).lerp(Color.WHITE, 0.75 if me else 0.5)
			edge = Net.team_color(id)
		var row := _row(Color(edge, 0.24) if me else Color(1, 0.95, 0.85, 0.07 if n % 2 == 0 else 0.03), edge)
		n += 1
		var who := HBoxContainer.new()  # speaker (talking / muted) and name
		who.add_theme_constant_override("separation", 4)
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var spk: Control = SpeakerIcon.new()
		spk.peer_id = id if int(id) > 0 and not Voice.others_online().is_empty() else 0
		spk.tint = col
		spk.custom_minimum_size = Vector2(22, 20)
		spk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		who.add_child(spk)
		who.custom_minimum_size = Vector2(NAME_W, 0)
		who.add_child(_cell(Net.name_of(id), 17, col, NAME_W - 26.0))
		row.add_child(who)
		for c in COLUMNS:
			row.add_child(_cell(_value(id, c[0], c[1]), 17, col if c[0] == "Kills" else Color(col, 0.85), COL_W))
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


## One line of the table: a faint band with a coloured left edge. Returns the box its cells go in.
func _row(fill: Color, edge: Color) -> HBoxContainer:
	var line := PanelContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.border_width_left = 3
	sb.content_margin_left = 12
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	line.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(h)
	_grid.add_child(line)
	return h


func _cell(text: String, size_px: int, col: Color, w: float) -> Label:
	var l := Style.label(size_px, col, Style.num_font(), 2)
	l.text = text
	l.custom_minimum_size = Vector2(w, 0)
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if w == COL_W else HORIZONTAL_ALIGNMENT_LEFT
	return l
