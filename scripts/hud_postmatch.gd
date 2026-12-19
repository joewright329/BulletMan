extends Control
## Post-match screen: opens by itself when a match ends. Over the arena's picture:
## the winner, the match MVP cheering on a plinth with the camera circling them,
## every player's kills, deaths, K/D, accuracy, best weapon and medals, awards for
## the top stats, your own medals, and a countdown to the lobby (or the rematch).

const Look := preload("res://scripts/ui/menu_look.gd")
const Maps := preload("res://scripts/maps.gd")
const Stage := preload("res://scripts/ui/char_stage.gd")
const Chars := preload("res://scripts/art/characters.gd")
const Weapons := preload("res://scripts/weapons.gd")
## The winners' move: the dance if the characters have it, else the cheer.
const DANCE := ["m/victory", "m/dance", "m/laugh", "m/idle"]   # victory pose, then the dance
const SHOW_FOR := 14.0   # seconds, matches the host's trip back to the lobby
## Kill causes that aren't guns in weapons.gd.
const WEAPON_NAMES := {"melee": "Melee", "grenade": "Frag Grenade", "sticky": "Sticky Grenade",
	"prox": "Proximity Mine", "remote": "Remote Mine", "other": "Other"}

var _ends_at := 0.0
var _winner := ""
const Profile := preload("res://scripts/profile.gd")
const Hats := preload("res://scripts/art/hats.gd")
var _mvp_stage: Control
var _footer: Label
var _frame: Control
var _vote_box: Control
const VoteScript := preload("res://scripts/match_vote.gd")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Net.match_over.connect(_open)
	Net.match_started.connect(func(_m: String) -> void: visible = false)
	_hook_vote.call_deferred()


func _hook_vote() -> void:
	var v := VoteScript.find(get_tree())
	if v:
		v.changed.connect(_draw_vote)


func _open(winner: String) -> void:
	_winner = winner
	_ends_at = Time.get_ticks_msec() / 1000.0 + SHOW_FOR
	visible = true
	# Stats arrive from the host just before match_over; build a moment later to be safe.
	_build.call_deferred()
	get_tree().create_timer(0.6).timeout.connect(_build)
	if OS.has_environment("POSTMATCH_SHOT"):  # testing: picture of this screen
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			get_viewport().get_texture().get_image().save_png(OS.get_environment("POSTMATCH_SHOT")))


func _process(_delta: float) -> void:
	if not visible:
		return
	modulate.a = 0.15 if Input.is_action_pressed("scoreboard") else 1.0
	if _footer:
		var left := maxi(ceili(_ends_at - Time.get_ticks_msec() / 1000.0), 0)
		var again := str(Net.settings.get("after_match", "lobby")) == "again"
		var v := VoteScript.find(get_tree())
		if v and v.is_open():
			_footer.text = "VOTE FOR THE NEXT MATCH: PRESS 1, 2 OR 3  ·  %d" % left
		else:
			_footer.text = ("NEXT MATCH IN %d" if again else "BACK TO THE LOBBY IN %d") % left


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_mvp_stage = null
	var ids := Net.player_names.keys()
	ids.sort_custom(func(a, b) -> bool: return _mvp_score(a) > _mvp_score(b))

	# Backdrop: the arena's painted picture, dimmed, under the menu's ember glow.
	var bg := ColorRect.new()
	bg.color = Look.COAL
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var main := get_tree().current_scene
	var mid = main.get("map_id") if main else null
	var art := Look.cover_image(Look.LOADING_ART % str(mid)) if mid != null else null
	if art:
		art.modulate = Color(0.26, 0.22, 0.2)
		add_child(art)
	var glow := Look.backdrop()
	glow.get_child(0).visible = false  # keep the arena picture, add the glow and grain
	add_child(glow)

	# Everything sits in a 1280 x 720 frame in the middle (the game stretches to fit).
	var f := Control.new()
	f.set_anchors_preset(Control.PRESET_CENTER)
	f.offset_left = -640
	f.offset_right = 640
	f.offset_top = -360
	f.offset_bottom = 360
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(f)

	# Banner.
	var head := VBoxContainer.new()
	head.position = Vector2(0, 22)
	head.size = Vector2(1280, 110)
	head.add_theme_constant_override("separation", 0)
	f.add_child(head)
	var team_win := _winner.ends_with(" team")
	var banner := Look.heading(("%s WINS" % _winner.to_upper()) if not _winner.begins_with("It's a draw") else "IT'S A DRAW", 56)
	if team_win:
		var t := Net.TEAM_NAMES.find(_winner.trim_suffix(" team"))
		if t >= 0:
			banner.add_theme_color_override("font_color", Net.TEAM_COLORS[t])
	head.add_child(banner)
	head.add_child(Look.caption(_subtitle(ids), 16, 5, Look.BONE))

	# Left: the winner dancing on a plinth (a winning team dances in step), the
	# camera circling them.
	if not ids.is_empty():
		f.add_child(_winner_panel(ids))
	# Right: every player's line and the awards, then your own medals.
	var right := VBoxContainer.new()
	right.position = Vector2(460, 140)
	right.size = Vector2(780, 0)
	right.add_theme_constant_override("separation", 14)
	f.add_child(right)
	right.add_child(_table(ids))
	var me := multiplayer.get_unique_id()
	if Net.player_names.has(me):
		right.add_child(_my_medals(me))

	_footer = Look.caption("", 14, 4, Look.DUST)
	_footer.position = Vector2(0, 684)
	_footer.size = Vector2(1280, 24)
	f.add_child(_footer)
	_frame = f
	_vote_box = null
	_draw_vote()


## The vote for the next match: three cards along the bottom, with live counts.
func _draw_vote() -> void:
	if _vote_box and is_instance_valid(_vote_box):
		_vote_box.queue_free()
	_vote_box = null
	var v := VoteScript.find(get_tree())
	if v == null or not v.is_open() or _frame == null or not is_instance_valid(_frame):
		return
	var row := HBoxContainer.new()
	row.position = Vector2(460, 588)
	row.size = Vector2(780, 88)
	row.add_theme_constant_override("separation", 12)
	_frame.add_child(row)
	_vote_box = row
	for i in v.options.size():
		var o: Dictionary = v.options[i]
		var mine: bool = v.my_vote == i
		var card := _panel(Look.GOLD if mine else Look.GOLD_DARK, 252, 84)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				v.cast(i))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(box)
		var n: int = int(v.counts[i]) if i < v.counts.size() else 0
		box.add_child(Look.caption("%d  ·  %s" % [i + 1, str(Net.MODES.get(o["mode"], {}).get("label", o["mode"])).to_upper()],
			12, 3, Look.GOLD))
		box.add_child(Look.caption(str(Maps.NAMES.get(o["map"], o["map"])), 19, 1, Color.WHITE if mine else Look.BONE))
		box.add_child(Look.caption("%d vote%s%s" % [n, "" if n == 1 else "s", "  ·  YOUR PICK" if mine else ""], 12, 2, Look.DUST))
		row.add_child(card)


func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k := (e as InputEventKey).keycode
	if k >= KEY_1 and k <= KEY_3:
		var v := VoteScript.find(get_tree())
		if v and v.is_open():
			v.cast(k - KEY_1)
			get_viewport().set_input_as_handled()


## Who dances: the winning team, or the winner (the top player if it's a draw).
func _dancers(ids: Array) -> Array:
	if _winner.ends_with(" team"):
		var t := Net.TEAM_NAMES.find(_winner.trim_suffix(" team"))
		var team := ids.filter(func(id) -> bool: return Net.team_of(id) == t)
		if not team.is_empty():
			return team
	for id in ids:
		if Net.name_of(id) == _winner:
			return [id]
	return [ids[0]]


func _fighter_of(id: int) -> String:
	var ch = Net.character_of(id)
	return str(ch) if ch != null and str(ch) in Chars.IDS else Chars.IDS[absi(Net.slot_of(id)) % Chars.IDS.size()]


func _winner_panel(ids: Array) -> Control:
	var dancers := _dancers(ids)
	var team := dancers.size() > 1 or _winner.ends_with(" team")
	var lead: int = dancers[0]   # sorted by MVP score, so the team's best player
	var col := _colour_of(lead)
	var p := _panel(Look.GOLD, 400, 520)
	p.position = Vector2(40, 140)
	p.size = Vector2(400, 528)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	v.add_child(Look.caption("WINNING TEAM" if team else "WINNER", 16, 8, Look.GOLD, Look.serif()))
	_mvp_stage = Stage.new()
	_mvp_stage.custom_minimum_size = Vector2(376, 316)
	_mvp_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_mvp_stage)
	var models: Array = []
	for id in dancers:
		var m: Node3D = Chars.build(_fighter_of(id), _colour_of(id))
		var pn: Node = Net.player_node(id)   # dancing in the hat they wore
		var look: Node = pn.get_node_or_null("Look") if pn else null
		if look and str(look.get("_hat_id")) != "":
			Hats.put_on(m, str(look.get("_hat_id")))
		models.append(m)
	_mvp_stage.setup_group(models, DANCE)
	_mvp_stage.set_spinning(true)
	if team:
		var names: Array = dancers.map(func(id) -> String: return Net.name_of(id).to_upper())
		var tl := Look.heading(_winner.to_upper(), 30)
		tl.add_theme_color_override("font_color", col.lerp(Look.BONE, 0.35))
		v.add_child(tl)
		var nl := Look.caption("  ·  ".join(names), 12, 3, Look.BONE)
		nl.clip_text = true
		v.add_child(nl)
		lead = ids[0]   # the match MVP's numbers below, whichever team they're on
		v.add_child(Look.caption("MATCH MVP  ·  " + Net.name_of(lead).to_upper(), 12, 4, Look.GOLD))
	else:
		var name_l := Look.heading(Net.name_of(lead).to_upper(), 36)
		name_l.add_theme_color_override("font_color", col.lerp(Look.BONE, 0.55))
		name_l.clip_text = true
		v.add_child(name_l)
		var mvp := "  ·  MATCH MVP" if lead == ids[0] else ""
		v.add_child(Look.caption(str(Chars.NAMES.get(_fighter_of(lead), "")).to_upper() + mvp, 12, 4, Look.DUST))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	v.add_child(row)
	for pair in [["KILLS", str(int(Net.kills.get(lead, 0)))], ["K/D", _kd(lead)], ["ACCURACY", _acc(lead)], ["MEDALS", str(Net.stats.get_stat(lead, "medals"))]]:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", -4)
		cell.add_child(Look.heading(pair[1], 26))
		cell.add_child(Look.caption(pair[0], 10, 3, Look.DUST))
		row.add_child(cell)
	var best := _best_weapon(lead)
	if best != "":
		v.add_child(Look.caption("BEST WEAPON  ·  " + best.to_upper(), 13, 3, Look.BONE))
	return p


## The scoreboard: rank, name, K, D, K/D, accuracy, best weapon, medals.
func _table(ids: Array) -> Control:
	var p := _panel(Look.IRON, 780, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var cols := [["", 34], ["PLAYER", 190], ["K", 44], ["D", 44], ["K/D", 58], ["ACC", 58], ["BEST WEAPON", 170], ["MEDALS", 120]]
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 6)
	for c in cols:
		var l := Look.caption(c[0], 11, 3, Look.GOLD)
		l.custom_minimum_size = Vector2(c[1], 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if c[0] in ["PLAYER", "BEST WEAPON", "MEDALS"] else HORIZONTAL_ALIGNMENT_CENTER
		hr.add_child(l)
	v.add_child(hr)
	var me := multiplayer.get_unique_id()
	for i in ids.size():
		var id: int = ids[i]
		var col := _colour_of(id)
		var line := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col.darkened(0.6), 0.55) if id == me else Color(0, 0, 0, 0.25)
		sb.border_color = col
		sb.border_width_left = 5
		sb.set_content_margin_all(4)
		line.add_theme_stylebox_override("panel", sb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		line.add_child(h)
		var cells := [str(i + 1), Net.name_of(id).to_upper() + ("  (YOU)" if id == me else ""),
			str(int(Net.kills.get(id, 0))), str(int(Net.deaths.get(id, 0))), _kd(id), _acc(id),
			_best_weapon(id).to_upper(), _medal_summary(id)]
		for c in cells.size():
			var l: Label
			if c == 1:
				l = Look.heading(cells[c], 19)
				l.add_theme_color_override("font_color", col.lerp(Look.BONE, 0.6))
				l.clip_text = true
			else:
				l = Look.caption(cells[c], 14 if c != 0 else 18, 1, Look.GOLD if c == 0 else Look.BONE,
					Look.serif() if c == 0 else null)
			l.custom_minimum_size = Vector2(cols[c][1], 0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if c in [1, 6, 7] else HORIZONTAL_ALIGNMENT_CENTER
			h.add_child(l)
		v.add_child(line)
	# Awards under the table: who topped each stat.
	var aw := _awards(ids)
	if not aw.is_empty():
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 6)
		v.add_child(gap)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		v.add_child(grid)
		for a in aw.slice(0, 3):
			grid.add_child(_award_card(a[0], a[1], a[2]))
	return p


## Your own medals from this match, biggest haul first.
func _my_medals(me: int) -> Control:
	var p := _panel(Look.GOLD_DARK, 780, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var head := "YOUR MEDALS  ·  %d KILLS  ·  K/D %s  ·  %s ACCURACY" % [int(Net.kills.get(me, 0)), _kd(me), _acc(me)]
	var bw := _best_weapon(me)
	if bw != "":
		head += "  ·  BEST WITH THE " + bw.to_upper()
	var hl := Look.caption(head, 12, 3, Look.GOLD)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(hl)
	# What this match did for your profile: XP, a new rank, new hats.
	var res: Dictionary = Profile.record_match(Net, _winner)
	if not res.is_empty():
		var bits := ["+%d XP" % int(res["xp"])]
		if int(res["rank"]) > int(res["rank_before"]):
			bits.append("RANK UP!  RANK %d · %s" % [int(res["rank"]), Profile.rank_name(int(res["rank"])).to_upper()])
		else:
			bits.append("RANK %d · %d XP TO GO" % [int(res["rank"]), Profile.xp_to_next()])
		for h in res["new_hats"]:
			bits.append("NEW HAT: " + str(Hats.NAMES.get(h, h)).to_upper())
		var xl := Look.caption("  ·  ".join(bits), 13, 3, Color("8fd07a") if res["new_hats"].size() > 0 or int(res["rank"]) > int(res["rank_before"]) else Look.BONE)
		xl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(xl)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	v.add_child(flow)
	var mc: Dictionary = Net.stats.medal_counts.get(me, {})
	var names := mc.keys()
	names.sort_custom(func(a, b) -> bool: return int(mc[a]) > int(mc[b]))
	if names.is_empty():
		var none := Look.caption("NO MEDALS THIS TIME. NEXT MATCH.", 14, 2, Look.DUST)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		flow.add_child(none)
	for m in names.slice(0, 12):
		flow.add_child(_medal_chip(str(m), int(mc[m])))
	return p


func _medal_chip(medal: String, n: int) -> Control:
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.13, 0.06, 0.95)
	sb.border_color = Look.GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", sb)
	chip.add_child(Look.caption("★ " + medal.to_upper() + ("  ×%d" % n if n > 1 else ""), 13, 2, Look.BONE))
	return chip


func _kd(id: int) -> String:
	var k := int(Net.kills.get(id, 0))
	var d := int(Net.deaths.get(id, 0))
	return "%.1f" % (float(k) / maxi(d, 1))


func _acc(id: int) -> String:
	var shots: int = Net.stats.get_stat(id, "shots")
	return "-" if shots == 0 else "%d%%" % roundi(100.0 * Net.stats.get_stat(id, "hits") / shots)


## The weapon this player got the most kills with, as a name ("" if no kills).
func _best_weapon(id: int) -> String:
	var row: Dictionary = Net.stats.table.get(id, {})
	var best := ""
	var most := 0
	for k in row.keys():
		if str(k).begins_with("wk:") and int(row[k]) > most:
			most = int(row[k])
			best = str(k).substr(3)
	if best == "":
		return ""
	return WEAPON_NAMES.get(best, Weapons.def(best).get("name", best) if Weapons.has(best) else best.capitalize())


func _medal_summary(id: int) -> String:
	var mc: Dictionary = Net.stats.medal_counts.get(id, {})
	var total: int = Net.stats.get_stat(id, "medals")
	if total == 0:
		return "-"
	var top := ""
	for m in mc.keys():
		if top == "" or int(mc[m]) > int(mc[top]):
			top = m
	return str(total) if top == "" else "%d  ·  %s" % [total, str(top).to_upper()]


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


func _award_card(title: String, who: int, value: String) -> Control:
	var card := _panel(Look.GOLD_DARK, 248, 64)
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
