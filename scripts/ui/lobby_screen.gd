extends Control
## The lobby screen: who's in (fighter, ping, ready), the host's address to share,
## and the match settings. The host changes settings; everyone else sees them.
## Reads the lobby state from main.gd's "Lobby" node (scripts/lobby.gd) and Net.

signal start_pressed
signal leave_pressed
signal fighter_pressed
signal weapons_pressed(key: String)  # open the start-weapons picker for this setting

const Look := preload("res://scripts/ui/menu_look.gd")
const Maps := preload("res://scripts/maps.gd")
const Packs := preload("res://scripts/packs.gd")
const Playlists := preload("res://scripts/playlists.gd")
const Chars := preload("res://scripts/art/characters.gd")
const LobbyScript := preload("res://scripts/lobby.gd")
const SpeakerIcon := preload("res://scripts/ui/speaker_icon.gd")
const Keybinds := preload("res://scripts/keybinds.gd")

## Fallback when Net has no MODES list yet: id -> label.
const DEFAULT_MODES := {"deathmatch": "Free for All"}

var button_hook: Callable  # menu.gd: click and tick sounds for each button

var _share: Control                # the address card (hidden on a 7-8 player server: no room, and the Join list finds it)
var _rows: Array = []            # player rows: {panel, swatch, voice, name, fighter, ping, state}
var _voice_note: Label
var _voice_overlay: Control
var _settings_box: VBoxContainer
var _setting_buttons: Dictionary = {}  # key -> Button
var _address_title: Label
var _address: Label
var _address_note: Label
var _copy: Button
var _ready_btn: Button
var _start_btn: Button
var _status: Label
var _header_sub: Label
var _map_pic: TextureRect      # the chosen arena's picture, over the settings (Joe 2026-12-20)
var _map_pic_name: Label
var _map_pic_id := ""
var _count: Label
var _my_pack_btn: Button
var _built := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	Net.roster_changed.connect(refresh)
	Net.settings_changed.connect(refresh)


func _lobby() -> Node:
	var main := get_tree().current_scene
	return main.get_node_or_null("Lobby") if main else null


func _host() -> bool:
	var l := _lobby()
	return l != null and l.is_host()


## Can we change the settings and start? The host, or the party leader on a dedicated server.
func _boss() -> bool:
	var l := _lobby()
	return l != null and l.can_control()


# ---------------------------------------------------------------- building

func _build() -> void:
	var head := VBoxContainer.new()
	head.set_anchors_preset(Control.PRESET_CENTER_TOP)
	head.grow_horizontal = Control.GROW_DIRECTION_BOTH
	head.offset_top = 18
	head.add_theme_constant_override("separation", 2)
	add_child(head)
	head.add_child(Look.heading("THE LOBBY", 50))
	_header_sub = Look.caption("", 15, 6)
	head.add_child(_header_sub)

	# Left: players, then the address to share.
	var left := VBoxContainer.new()
	left.position = Vector2(56, 118)
	left.size = Vector2(560, 470)
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	_count = Look.caption("PLAYERS", 17, 6, Look.GOLD, Look.serif())
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(_count)
	for i in Net.SERVER_MAX_PLAYERS:  # rows past this match's max_players stay hidden
		left.add_child(_player_row(i))
	# Voice chat: how your mic is set, and how to mute someone.
	_voice_note = Look.caption("", 12, 2, Look.DUST)
	_voice_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_voice_note.custom_minimum_size = Vector2(0, 16)
	left.add_child(_voice_note)
	Voice.mic_changed.connect(func(_on: bool) -> void: _refresh_voice_note())
	var share := PanelContainer.new()
	share.theme_type_variation = "Card"
	left.add_child(share)
	_share = share
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	share.add_child(sv)
	_address_title = Look.caption("", 14, 3)
	_address_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	sv.add_child(_address_title)
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 12)
	sv.add_child(ar)
	_address = Look.heading("", 32)
	_address.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar.add_child(_address)
	_copy = _button("COPY", func() -> void:
		DisplayServer.clipboard_set(_address.text)
		_copy.text = "COPIED ✓")
	_copy.custom_minimum_size = Vector2(120, 40)
	ar.add_child(_copy)
	_address_note = Look.caption("", 13, 1, Look.BONE)
	_address_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_address_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	_address_note.custom_minimum_size = Vector2(520, 0)
	sv.add_child(_address_note)

	# Right: match settings.
	var right := PanelContainer.new()
	right.theme_type_variation = "Card"
	right.position = Vector2(656, 118)
	right.size = Vector2(568, 470)
	add_child(right)
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 6)
	right.add_child(right_col)
	# The arena's picture (its loading-screen art), with its name across the bottom.
	var pic_frame := Control.new()
	pic_frame.custom_minimum_size = Vector2(540, 168)
	pic_frame.clip_contents = true
	right_col.add_child(pic_frame)
	_map_pic = TextureRect.new()
	_map_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic_frame.add_child(_map_pic)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -34
	pic_frame.add_child(shade)
	_map_pic_name = Look.caption("", 18, 4, Look.GOLD, Look.serif())
	_map_pic_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_map_pic_name.offset_top = -32
	_map_pic_name.offset_left = 12
	_map_pic_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pic_frame.add_child(_map_pic_name)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(540, 272)
	right_col.add_child(scroll)
	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 3)
	_settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_settings_box)
	var st := Look.caption("MATCH SETTINGS", 17, 6, Look.GOLD, Look.serif())
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_settings_box.add_child(st)
	for spec in _setting_specs():
		_settings_box.add_child(_setting_row(spec))
	_my_pack_btn = _setting_row({"key": "_my_pack", "label": "YOUR START WEAPONS"}).get_child(1)
	_settings_box.add_child(_my_pack_btn.get_parent())

	# Bottom: status and buttons.
	_status = Look.caption("", 16, 2, Look.EMBER)
	_status.position = Vector2(56, 596)
	_status.size = Vector2(1168, 24)
	add_child(_status)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.position = Vector2(56, 628)
	bar.size = Vector2(1168, 52)
	add_child(bar)
	_start_btn = _button("START MATCH ▶", func() -> void: start_pressed.emit())
	_start_btn.custom_minimum_size = Vector2(360, 50)
	bar.add_child(_start_btn)
	_ready_btn = _button("READY UP ✓", func() -> void:
		var l := _lobby()
		if l:
			l.set_ready(not l.is_ready(multiplayer.get_unique_id())))
	_ready_btn.custom_minimum_size = Vector2(360, 50)
	bar.add_child(_ready_btn)
	var f := _button("CHANGE FIGHTER", func() -> void: fighter_pressed.emit())
	f.custom_minimum_size = Vector2(260, 50)
	bar.add_child(f)
	var vc := _button("VOICE", func() -> void: _voice_overlay.visible = true)
	vc.custom_minimum_size = Vector2(150, 50)
	bar.add_child(vc)
	var lv := _button("LEAVE", func() -> void: leave_pressed.emit())
	lv.custom_minimum_size = Vector2(180, 50)
	bar.add_child(lv)

	# The Voice chat screen (scripts/ui/voice_panel.gd), over a dark backdrop.
	_voice_overlay = ColorRect.new()
	(_voice_overlay as ColorRect).color = Color(0.03, 0.02, 0.02, 0.94)
	_voice_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_voice_overlay.visible = false
	add_child(_voice_overlay)
	var vcenter := CenterContainer.new()
	vcenter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_voice_overlay.add_child(vcenter)
	var vpanel := preload("res://scripts/ui/voice_panel.gd").new()
	vpanel.closed.connect(func() -> void: _voice_overlay.visible = false)
	vcenter.add_child(vpanel)
	_built = true


## The button to focus first: Start for the host, Ready for everyone else.
func main_button() -> Button:
	return _start_btn if _host() else _ready_btn  # (a server's party leader readies up too)


func _player_row(i: int) -> Control:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Look.SOOT
	box.border_color = Look.IRON
	box.set_border_width_all(3)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(560, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	panel.add_child(h)
	var sw := ColorRect.new()
	sw.custom_minimum_size = Vector2(10, 26)
	sw.color = Look.PLAYER_COLOURS[i % Look.PLAYER_COLOURS.size()]
	h.add_child(sw)
	var spk: Control = SpeakerIcon.new()
	spk.clickable = true
	spk.custom_minimum_size = Vector2(28, 26)
	spk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(spk)
	var n := Look.heading("", 20 if Net.MAX_PLAYERS > 4 else 22)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	n.clip_text = true
	n.custom_minimum_size = Vector2(170, 0)
	h.add_child(n)
	var fighter := Look.caption("", 12, 3)
	fighter.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	fighter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fighter.clip_text = true
	h.add_child(fighter)
	var ping := Look.caption("", 13, 2)
	ping.custom_minimum_size = Vector2(60, 0)
	ping.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(ping)
	var state := Look.caption("", 13, 2)
	state.custom_minimum_size = Vector2(100, 0)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(state)
	_rows.append({"panel": panel, "swatch": sw, "voice": spk, "name": n, "fighter": fighter, "ping": ping, "state": state})
	return panel


## One "LABEL     ◀ VALUE ▶" line. Click or → for the next choice, right-click or ← for the one before.
func _setting_row(spec: Dictionary) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := Look.caption(spec["label"], 13, 2, Look.BONE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var b := Button.new()
	b.custom_minimum_size = Vector2(270, 26)
	b.add_theme_font_size_override("font_size", 15)
	b.clip_text = true
	var key: String = spec["key"]
	if key in ["start_pack", "_my_pack"]:
		# Start weapons get their own screen with the guns on show.
		b.pressed.connect(func() -> void:
			if key == "_my_pack" or _boss():
				weapons_pressed.emit(key))
	else:
		b.pressed.connect(func() -> void: _cycle(key, 1))
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			_cycle(key, -1)
			b.accept_event()
		elif e.is_action_pressed("ui_right"):
			_cycle(key, 1)
			b.accept_event()
		elif e.is_action_pressed("ui_left"):
			_cycle(key, -1)
			b.accept_event())
	if button_hook.is_valid():
		button_hook.call(b)
	h.add_child(b)
	_setting_buttons[key] = b
	return h


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	if button_hook.is_valid():
		button_hook.call(b)
	return b


# ---------------------------------------------------------------- settings

## Every setting the host can change: key, label and choices [value, text].
func _setting_specs() -> Array:
	var maps: Array = []
	for id in Maps.MAPS.keys():
		maps.append([id, Maps.NAMES.get(id, id)])
	var modes: Array = []
	var mode_list = Net.get("MODES")
	if not mode_list is Dictionary or mode_list.is_empty():
		mode_list = DEFAULT_MODES
	for id in mode_list.keys():
		var v = mode_list[id]
		modes.append([id, str(v.get("label", id)) if v is Dictionary else str(v)])
	var map_packs: Array = []
	for id in Packs.MAP_PACKS.keys():
		map_packs.append([id, Packs.MAP_PACKS[id]["label"]])
	var start_packs: Array = []
	for id in Packs.START_PACKS.keys():
		start_packs.append([id, Packs.START_PACKS[id]["label"]])
	var on_off := [[true, "On"], [false, "Off"]]
	var playlists: Array = []
	for id in Playlists.PLAYLISTS.keys():
		playlists.append([id, Playlists.PLAYLISTS[id]["label"]])
	var specs := [
		{"key": "playlist", "label": "PLAYLIST", "choices": playlists, "default": "custom"},
		# Bots near the top, so a solo player finds them (Joe 2026-12-20).
		# Off, or how many players bots fill up to (Joe 2026-12-21: any number, up to every slot).
		{"key": "bots", "label": "BOTS FILL EMPTY SLOTS", "choices": _bot_choices()},
		{"key": "bot_skill", "label": "BOT SKILL", "choices": [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]]},
		{"key": "map", "label": "ARENA", "choices": maps},
		{"key": "mode", "label": "MODE", "choices": modes},
		{"key": "captures_to_win", "label": "CAPTURES TO WIN", "only_mode": "ctf", "default": 3,
			"choices": [[1, "1"], [3, "3"], [5, "5"]]},
		{"key": "points_to_win", "label": "POINTS TO WIN", "only_mode": ["koth", "team_koth", "oddball", "team_oddball"], "default": 60,
			"choices": [[30, "30"], [60, "60"], [100, "100"], [150, "150"], [200, "200"], [0, "No limit"]]},
		{"key": "kills_to_win", "label": "KILLS TO WIN", "choices": [[5, "5"], [10, "10"], [15, "15"], [20, "20"], [25, "25"], [30, "30"], [0, "No limit"]]},
		{"key": "time_limit", "label": "TIME LIMIT", "choices": [[0, "None"], [3, "3 minutes"], [5, "5 minutes"], [10, "10 minutes"], [15, "15 minutes"], [20, "20 minutes"]]},
		{"key": "respawn_time", "label": "RESPAWN WAIT", "choices": [[1.0, "1 second"], [3.0, "3 seconds"], [5.0, "5 seconds"], [8.0, "8 seconds"]]},
		{"key": "map_pack", "label": "WEAPONS ON THE MAP", "choices": map_packs},
		{"key": "start_pack", "label": "START WEAPONS", "choices": start_packs},
		{"key": "player_packs", "label": "PLAYERS PICK START WEAPONS", "choices": [[false, "Off"], [true, "On"]]},
		{"key": "powerups", "label": "POWER-UPS", "choices": on_off},
		{"key": "equipment", "label": "EQUIPMENT", "choices": on_off},
		{"key": "grenades", "label": "GRENADES", "choices": on_off},
		{"key": "motion_tracker", "label": "MOTION TRACKER", "choices": on_off},
		{"key": "weather", "label": "WEATHER AND EVENTS", "choices": on_off},
	]
	for m in Packs.MODIFIERS.keys():
		specs.append({"key": "mod:" + m, "label": String(Packs.MODIFIERS[m]["label"]).to_upper(), "choices": [[false, "Off"], [true, "On"]]})
	specs.append({"key": "after_match", "label": "AFTER EACH MATCH", "choices": [["lobby", "Back to the lobby"], ["again", "Rematch, same arena"], ["vote", "Everyone votes on the arena"]]})
	return specs


## Off, then "Up to 2 players" ... "All 8 slots" (6 when you host, the server's count on a server).
## 0 means bots fill every slot, so the top choice keeps working if the player count changes.
func _bot_choices() -> Array:
	var out: Array = [[-1, "Off"]]
	for n in range(2, Net.max_players):
		out.append([n, "Up to %d players" % n])
	out.append([0, "All %d slots" % Net.max_players])
	return out


func _spec(key: String) -> Dictionary:
	for s in _setting_specs():
		if s["key"] == key:
			return s
	return {}


## The current value of a setting row.
func _value(key: String) -> Variant:
	if key == "grenades":
		return bool(Net.settings.get("grenade_pickups", true)) or int(Net.settings.get("start_grenades", 2)) > 0
	if key.begins_with("mod:"):
		return key.substr(4) in Net.settings.get("modifiers", [])
	if key == "_my_pack":
		return Net.my_pack
	if key == "bots":
		if not bool(Net.settings.get("bot_fill", false)):
			return -1
		var n := int(Net.settings.get("bots_fill_to", 0))
		return 0 if n <= 0 or n >= Net.max_players else maxi(n, 2)
	return Net.settings.get(key, null)


func _choices(key: String) -> Array:
	if key == "_my_pack":
		var out: Array = []
		for id in Packs.START_PACKS.keys():
			out.append([id, Packs.START_PACKS[id]["label"]])
		return out
	return _spec(key).get("choices", [])


func _cycle(key: String, step: int) -> void:
	var choices := _choices(key)
	if choices.is_empty():
		return
	if key != "_my_pack" and not _boss():
		return
	var i := 0
	var cur = _value(key)
	if cur == null:
		cur = _spec(key).get("default")
	for j in choices.size():
		if _same(choices[j][0], cur):
			i = j
	set_choice(key, choices[posmod(i + step, choices.size())][0])


## The current choice for a setting row (menus read this for the weapons picker).
func current(key: String) -> Variant:
	var cur = _value(key)
	return cur if cur != null else _spec(key).get("default")


## Sets one setting row to this value (the host's settings, or your own start pack).
func set_choice(key: String, v: Variant) -> void:
	if key != "_my_pack" and not _boss():
		return
	if key == "_my_pack":
		Net.submit_pack(str(v))
		refresh()
		return
	var change := {}
	if key == "grenades":
		change = {"grenade_pickups": v, "start_grenades": 2 if v else 0}
	elif key == "bots":
		change = {"bot_fill": int(v) >= 0, "bots_fill_to": maxi(int(v), 0)}
	elif key.begins_with("mod:"):
		var mods: Array = Array(Net.settings.get("modifiers", [])).duplicate()
		var m := key.substr(4)
		if v and not m in mods:
			mods.append(m)
		elif not v:
			mods.erase(m)
		change = {"modifiers": mods}
	else:
		change = {key: v}
	if not _host():  # the party leader on a server: the server applies it and tells everyone
		var l := _lobby()
		if key == "mode":
			change = Net.with_mode_defaults(change)
		l.request_settings(change)
		return
	Net.apply_settings(change)
	refresh()


func _same(a: Variant, b: Variant) -> bool:
	if a is float or b is float:
		return b != null and is_equal_approx(float(a), float(b))
	if a is int and b != null:
		return int(a) == int(b)
	return a == b


func _label_for(key: String) -> String:
	var cur = _value(key)
	if cur == null:
		cur = _spec(key).get("default")
	for c in _choices(key):
		if _same(c[0], cur):
			return str(c[1])
	return str(cur)


# ---------------------------------------------------------------- refresh

func refresh() -> void:
	if not _built or not is_inside_tree():
		return
	var l := _lobby()
	if l == null:
		return
	var host := _host()
	var me := multiplayer.get_unique_id()
	var ids: Array = l.member_ids()
	_count.text = "PLAYERS  %d / %d" % [ids.size(), Net.max_players]
	var host_name := Net.name_of(1).to_upper()
	var boss := _boss()
	var server: bool = l.dedicated
	if server:
		host_name = (l.server_name if l.server_name != "" else "the server").to_upper()
		_header_sub.text = host_name + "  ·  " + _label_for("map").to_upper()
	else:
		_header_sub.text = ("YOU ARE HOSTING" if host else "HOSTED BY " + host_name) + "  ·  " + _label_for("map").to_upper()
	_show_map_pic()
	var fill := Net.bots_fill_to()
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		r["panel"].visible = i < maxi(Net.max_players, ids.size())
	_share.visible = Net.max_players <= Net.MAX_PLAYERS
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		if i < ids.size():
			var id: int = ids[i]
			r["panel"].modulate = Color.WHITE
			r["voice"].peer_id = id if ids.size() > 1 else 0  # voice chat only with someone to talk to
			r["swatch"].color = Look.PLAYER_COLOURS[Net.slot_of(id) % Look.PLAYER_COLOURS.size()]
			r["name"].text = Net.name_of(id).to_upper() + ("  (YOU)" if id == me else "")
			var ch = Net.character_of(id)
			r["fighter"].text = str(Chars.NAMES.get(ch, "")).to_upper() if ch != null else ""
			if l.has_method("rank_of") and l.rank_of(id) > 0:   # rank from their profile
				r["fighter"].text = "RANK %d  ·  %s" % [l.rank_of(id), r["fighter"].text]
			if id == 1:
				r["ping"].text = ""
			else:
				var ms := int(l.pings.get(id, -1))
				r["ping"].text = "" if ms < 0 else "%d MS" % ms
				r["ping"].add_theme_color_override("font_color",
					Look.DUST if ms < 80 else (Look.GOLD if ms < 150 else Look.EMBER))
			# Team games: the swatch shows the team (Net.team_of, when the game has teams).
			if str(Net.settings.get("mode", "deathmatch")) != "deathmatch" and Net.has_method("team_of"):
				var t := int(Net.team_of(id))
				var tc = Net.get("TEAM_COLORS")
				var tn = Net.get("TEAM_NAMES")
				if tc is Array and t >= 0 and t < tc.size():
					r["swatch"].color = tc[t]
				if tn is Array and t >= 0 and t < tn.size():
					r["fighter"].text = str(tn[t]).to_upper() + " TEAM  ·  " + r["fighter"].text
			if id == 1:
				_state(r, "HOST", Look.GOLD)
			elif server and id == l.leader_id:
				_state(r, "LEADER ✓" if l.is_ready(id) else "LEADER", Look.GOLD)
			elif l.is_ready(id):
				_state(r, "READY ✓", Color("8fd07a"))
			else:
				_state(r, "NOT READY", Look.EMBER)
		else:
			r["panel"].modulate = Color(1, 1, 1, 0.45)
			r["voice"].peer_id = 0
			r["swatch"].color = Look.IRON
			var bot_here: bool = i < fill
			r["name"].text = "BOT" if bot_here else "OPEN SLOT"
			r["fighter"].text = "FILLS THIS SLOT" if bot_here else "WAITING…"
			r["ping"].text = ""
			_state(r, "", Look.DUST)
	_refresh_address(host)
	_refresh_voice_note()
	for key in _setting_buttons.keys():
		var b: Button = _setting_buttons[key]
		var txt := _label_for(key).to_upper()
		var editable: bool = boss or key == "_my_pack"
		b.text = ("◀  " + txt + "  ▶") if editable else txt
		b.disabled = not editable
		b.focus_mode = Control.FOCUS_ALL if editable else Control.FOCUS_NONE
	_my_pack_btn.get_parent().visible = bool(Net.settings.get("player_packs", false))
	var mode := str(Net.settings.get("mode", "deathmatch"))
	for spec in _setting_specs():
		var row: Control = _setting_buttons[spec["key"]].get_parent()
		var only = spec.get("only_mode", null)
		row.visible = only == null or (mode in only if only is Array else only == mode)
		if spec["key"] == "kills_to_win" and (Net.MODES.get(mode, {}).has("points") or mode == "gungame"):
			row.visible = false  # won on points, or by climbing the Gun Game ladder
		if spec["key"] == "after_match" and Playlists.is_party(str(Net.settings.get("playlist", "custom"))):
			row.visible = false  # party playlists always vote on the next match
		if spec["key"] == "kills_to_win":
			(row.get_child(0) as Label).text = "TEAM KILLS TO WIN" if bool(Net.MODES.get(mode, {}).get("teams", false)) else "KILLS TO WIN"
	# Buttons and status line.
	_start_btn.visible = boss
	_ready_btn.visible = not host
	var both := _start_btn.visible and _ready_btn.visible  # a server's party leader gets both: make room
	_start_btn.custom_minimum_size.x = 250 if both else 360
	_ready_btn.custom_minimum_size.x = 220 if both else 360
	var waiting: Array = l.waiting_on()
	if server:
		var ready: bool = l.is_ready(me)
		_ready_btn.text = "NOT READY ✗" if ready else "READY UP ✓"
		_start_btn.text = "START MATCH ▶" if waiting.is_empty() else "START ANYWAY ▶"
		if l.auto_start_in >= 0.0:
			_status.text = "EVERYONE'S READY  ·  STARTING IN %d" % ceili(l.auto_start_in)
		elif boss:
			_status.text = "YOU'RE THE PARTY LEADER: PICK THE SETTINGS, THEN START (OR EVERYONE READIES UP)"
		else:
			_status.text = ("READY UP: THE MATCH STARTS WHEN EVERYONE'S READY, OR WHEN %s STARTS IT" % Net.name_of(l.leader_id).to_upper()) \
				if not ready else "WAITING FOR %s" % (", ".join(waiting).to_upper() if not waiting.is_empty() else "THE MATCH")
	elif host:
		if ids.size() <= 1:
			_status.text = "FRIENDS SEE YOUR MATCH ON THEIR JOIN SCREEN. OR START NOW TO PLAY" + (" AGAINST BOTS" if fill > 0 else " ON YOUR OWN")
		elif waiting.is_empty():
			_status.text = "EVERYONE'S READY. START WHEN YOU LIKE."
		else:
			_status.text = "WAITING FOR %s TO READY UP (YOU CAN START ANYWAY)" % ", ".join(waiting).to_upper()
		_start_btn.text = "START MATCH ▶" if waiting.is_empty() else "START ANYWAY ▶"
	else:
		var ready: bool = l.is_ready(me)
		_ready_btn.text = "NOT READY ✗" if ready else "READY UP ✓"
		_status.text = "WAITING FOR %s TO START THE MATCH" % host_name if ready else "PRESS READY UP WHEN YOU'RE SET"


func _refresh_voice_note() -> void:
	if _voice_note == null:
		return
	var key := Keybinds.hint("voice_mic")
	_voice_note.text = ("VOICE CHAT: MIC ON  ·  %s TURNS IT OFF  ·  CLICK A SPEAKER TO MUTE SOMEONE" % key) if Voice.mic_on \
		else ("VOICE CHAT: MIC OFF  ·  %s TURNS IT ON  ·  CLICK A SPEAKER TO MUTE SOMEONE" % key)
	_voice_note.add_theme_color_override("font_color", Look.DUST if Voice.mic_on else Look.EMBER)


func _state(r: Dictionary, text: String, colour: Color) -> void:
	r["state"].text = text
	r["state"].add_theme_color_override("font_color", colour)


func _refresh_address(host: bool) -> void:
	_copy.text = "COPY"
	if not host:
		_address_title.text = "YOU'RE CONNECTED TO"
		var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		var addr := ""
		if enet and enet.get_peer(1):
			addr = enet.get_peer(1).get_remote_address()
		_address.text = addr if addr != "" else Net.name_of(1)
		var ms := int(_lobby().pings.get(multiplayer.get_unique_id(), -1))
		if _lobby().dedicated:
			_address_title.text = "YOU'RE ON THE SERVER"
		_address_note.text = "" if ms < 0 else ("YOUR PING TO THE %s: %d MS" % ["SERVER" if _lobby().dedicated else "HOST", ms]
			+ ("  (GOOD)" if ms < 80 else ("  (OK)" if ms < 150 else "  (LAGGY: EXPECT HICCUPS)")))
		_copy.visible = false
		return
	_copy.visible = true
	var ts: Array = LobbyScript.tailscale_addresses()
	var lan: Array = LobbyScript.lan_addresses()
	if not ts.is_empty():
		_address_title.text = "FRIENDS JOIN WITH YOUR ADDRESS"
		_address.text = ts[0]
		_address_note.text = "Friends see your match listed under JOIN A MATCH. If it isn't listed, send them this address to type in."
	elif not lan.is_empty():
		_address_title.text = "FRIENDS ON YOUR WI-FI JOIN WITH"
		_address.text = lan[0]
		_address_note.text = "Friends on your Wi-Fi can join with this address."
	else:
		_address_title.text = "NO NETWORK FOUND"
		_address.text = "127.0.0.1"
		_address_note.text = "Only this computer can join. Connect to the internet so friends can join."


## The chosen arena's picture over the settings (its loading-screen art).
func _show_map_pic() -> void:
	var id := str(Net.settings.get("map", ""))
	if id == _map_pic_id or _map_pic == null:
		return
	_map_pic_id = id
	var path := "res://assets/ui/loading/%s.jpg" % id
	_map_pic.texture = load(path) if ResourceLoader.exists(path) else null
	_map_pic_name.text = str(Maps.NAMES.get(id, id)).to_upper()
