extends Control
## Front-end menus in the gritty look Joe picked: title, join, character select,
## game mode, loading. Built in code (no scene file) like the rest of the game.
## main.gd owns hosting and joining: it listens to host_pressed / join_pressed and
## reads name_edit, addr_edit and status.

signal host_pressed
signal join_pressed

const Look := preload("res://scripts/ui/menu_look.gd")
const Stage := preload("res://scripts/ui/char_stage.gd")
const CHARS_PATH := "res://scripts/art/characters.gd"
const MAPS_PATH := "res://scripts/maps.gd"
const FALLBACK_IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken"]
const FALLBACK_NAMES := ["The Chef", "The Sheriff", "The Fish Person", "The Ape",
	"The Businessman", "The Skeleton", "Fat Alien", "Dr Chicken"]

var name_edit: LineEdit
var addr_edit: LineEdit
var status: Label
var buttons: Array[Button] = []

var _screens: Dictionary = {}
var _hosting := true
var _char_ids: Array = []
var _char_names: Array = []
var _picked := 1
var _tiles: Array[Button] = []
var _big_stage: Control
var _big_name: Label
var _loading_title: Label
var _loading_arena: Label
var _loading_bar: ProgressBar
var _loading_note: Label
var _map_ids: Array = []
var _map_names: Array = []
var _map_pick := 0
var _map_buttons: Array[Button] = []
var _loading_art: Control
var _click: AudioStreamPlayer
var _tick: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Look.make_theme()
	_load_character_list()
	_load_map_list()
	_click = _sound(Look.click_sound(), -4.0)
	_tick = _sound(Look.tick_sound(), -14.0)
	add_child(Look.backdrop())
	_screens["title"] = _build_title()
	_screens["join"] = _build_join()
	_screens["chars"] = _build_chars()
	_screens["modes"] = _build_modes()
	_screens["loading"] = _build_loading()
	_screens["controls"] = _build_controls()
	for s in _screens.values():
		add_child(s)
	show_screen("title")


## Shows one screen and hides the rest.
func show_screen(which: String) -> void:
	for k in _screens:
		_screens[k].visible = (k == which)
	if _big_stage:
		_big_stage.set_spinning(which == "chars")
	var first := _first_button(_screens[which])
	if first:
		first.call_deferred("grab_focus")


## Back to the title screen, with an optional message (e.g. "The host ended the match.").
func show_title(message := "") -> void:
	status.text = message
	show_screen("title")


## Loading screen. main.gd calls this before building the map.
func show_loading(note: String, progress: float) -> void:
	_loading_note.text = note
	_loading_bar.value = progress * 100.0
	show_screen("loading")


func set_loading_progress(progress: float) -> void:
	_loading_bar.value = progress * 100.0


## The map id the host picked ("desert", ...).
func picked_map() -> String:
	return _map_ids[_map_pick]


## Shows this map's name and art on the loading screen.
func set_loading_map(id: String) -> void:
	var i := _map_ids.find(id)
	if i < 0:
		return
	_loading_title.text = String(_map_names[i]).to_upper()
	_loading_title.add_theme_font_size_override("font_size", 64 if _loading_title.text.length() <= 8 else 40)
	_loading_arena.text = "ARENA %02d" % (i + 1)
	_loading_art.set_meta("theme", id)
	_loading_art.queue_redraw()


## The character id the local player picked ("sheriff", ...).
func picked_character() -> String:
	return _char_ids[_picked]


# --- screens ---------------------------------------------------------------

func _build_title() -> Control:
	var s := _screen()
	var col := _vbox(s, 10, Vector2(0, 24))
	col.add_child(Look.star_rule())
	var logo := Look.heading("BULLETMAN", 112)
	col.add_child(logo)
	col.add_child(Look.caption("FOUR ENTER  ·  ONE WALKS OUT", 18, 14))
	name_edit = LineEdit.new()
	name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_edit.placeholder_text = "YOUR NAME"
	name_edit.max_length = 16
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.custom_minimum_size = Vector2(400, 48)
	col.add_child(name_edit)
	_menu_button(col, "HOST A MATCH", func() -> void:
		_hosting = true
		show_screen("chars"))
	_menu_button(col, "JOIN A MATCH", func() -> void: show_screen("join"))
	_menu_button(col, "CHARACTERS", func() -> void:
		_hosting = false
		show_screen("chars"))
	_menu_button(col, "CONTROLS", func() -> void: show_screen("controls"))
	_menu_button(col, "QUIT", func() -> void: get_tree().quit())
	status = Look.caption("", 16, 1, Look.EMBER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	status.custom_minimum_size = Vector2(700, 0)
	col.add_child(status)
	_footer(s, "ENTER SELECT  ·  ESC BACK", "v0.1")
	return s


func _build_join() -> Control:
	var s := _screen()
	_header(s, "JOIN A MATCH", "ASK THE HOST FOR THEIR ADDRESS")
	var col := _vbox(s, 14, Vector2(0, 230))
	col.add_child(Look.caption("HOST'S ADDRESS (TAILSCALE IP, E.G. 100.101.102.103)", 16, 3))
	addr_edit = LineEdit.new()
	addr_edit.placeholder_text = "100.x.x.x"
	addr_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	addr_edit.custom_minimum_size = Vector2(460, 52)
	addr_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(addr_edit)
	_menu_button(col, "PICK FIGHTER ▶", func() -> void:
		_hosting = false
		_join_after_pick = true
		show_screen("chars"))
	_menu_button(col, "BACK", func() -> void: show_screen("title"))
	_footer(s, "ENTER SELECT  ·  ESC BACK", "")
	return s


var _join_after_pick := false


func _build_chars() -> Control:
	var s := _screen()
	_header(s, "CHOOSE YOUR SHOOTER", "FREE FOR ALL")
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 16)
	grid.alignment = BoxContainer.ALIGNMENT_CENTER
	grid.set_anchors_preset(Control.PRESET_TOP_WIDE)
	grid.offset_top = 140
	grid.offset_bottom = 300
	s.add_child(grid)
	for i in _char_ids.size():
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		grid.add_child(cell)
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(128, 128)
		tile.toggle_mode = true
		tile.theme_type_variation = "Tile"
		tile.tooltip_text = _char_names[i]
		var face: Control = Stage.new()
		face.setup(_make_model(i), true)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.offset_left = 4
		face.offset_top = 4
		face.offset_right = -4
		face.offset_bottom = -4
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(face)
		var idx := i
		tile.pressed.connect(func() -> void: _pick(idx))
		tile.focus_entered.connect(func() -> void: _pick(idx, false))
		cell.add_child(tile)
		_tiles.append(tile)
		var lbl := Look.caption(_char_names[i].to_upper(), 13, 1, Look.BONE, Look.serif())
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size = Vector2(128, 0)
		cell.add_child(lbl)
	# Big panel: the picked fighter, slowly turning.
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Card"
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -250
	panel.offset_right = 250
	panel.offset_top = -404
	panel.offset_bottom = -76
	s.add_child(panel)
	var pv := VBoxContainer.new()
	panel.add_child(pv)
	_big_stage = Stage.new()
	_big_stage.custom_minimum_size = Vector2(480, 250)
	_big_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(_big_stage)
	_big_name = Look.heading("", 30)
	pv.add_child(_big_name)
	var lock := _menu_button(pv, "LOCK IN ▶", _lock_in)
	lock.size_flags_horizontal = Control.SIZE_FILL
	_footer(s, "ARROWS TO PICK  ·  ENTER TO LOCK IN  ·  ESC BACK", "")
	_pick(_picked, false)
	return s


func _build_modes() -> Control:
	var s := _screen()
	_header(s, "CHOOSE YOUR BATTLE", "HOST")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 136
	row.offset_bottom = 326
	s.add_child(row)
	var modes := [
		["FREE FOR ALL", "First to %d kills wins" % _kills_to_win(), true],
		["TEAM BATTLE", "Coming soon", false],
		["TIMED", "Coming soon", false],
		["CAPTURE THE FLAG", "Coming soon", false],
	]
	for m in modes:
		var b := Button.new()
		b.theme_type_variation = "ModeCard"
		b.custom_minimum_size = Vector2(270, 190)
		b.disabled = not m[2]
		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.add_theme_constant_override("separation", 10)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(inner)
		var big := Look.heading(m[0], 26)
		big.autowrap_mode = TextServer.AUTOWRAP_WORD
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(big)
		var small := Look.caption(m[1].to_upper(), 15, 2, Look.BONE if m[2] else Color("6a5e50"))
		small.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(small)
		if not m[2]:
			big.modulate = Color(1, 1, 1, 0.35)
		b.pressed.connect(func() -> void:
			if not _map_buttons.is_empty():
				_map_buttons[_map_pick].grab_focus())
		_wire_sounds(b)
		row.add_child(b)
	var map_col := _vbox(s, 10, Vector2(0, 346))
	map_col.add_child(Look.caption("CHOOSE THE ARENA", 18, 6, Look.GOLD, Look.serif()))
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 16)
	map_row.alignment = BoxContainer.ALIGNMENT_CENTER
	map_col.add_child(map_row)
	for i in _map_ids.size():
		var mb := Button.new()
		mb.text = String(_map_names[i]).to_upper()
		mb.toggle_mode = true
		mb.theme_type_variation = "MapPick"
		mb.custom_minimum_size = Vector2(280, 56)
		var idx := i
		mb.pressed.connect(func() -> void: _pick_map(idx))
		_wire_sounds(mb)
		map_row.add_child(mb)
		_map_buttons.append(mb)
	_pick_map(_map_pick)
	var col := _vbox(s, 12, Vector2(0, 478))
	col.add_child(Look.caption("MODIFIERS (ONE-HIT, MELEE ONLY, PAINTBALL, BIG HEAD) COMING SOON", 16, 3))
	_menu_button(col, "FIGHT ▶", _start_host)
	_menu_button(col, "BACK", func() -> void: show_screen("chars"))
	_footer(s, "ENTER SELECT  ·  ESC BACK", "")
	return s


func _build_controls() -> Control:
	var s := _screen()
	_header(s, "CONTROLS", "UP TO 4 PLAYERS  ·  FIRST TO %d KILLS" % _kills_to_win())
	var col := _vbox(s, 2, Vector2(0, 140))
	for line in [
		"WASD or arrow keys  ·  move", "Space  ·  jump", "Shift  ·  sprint", "C or Ctrl  ·  crouch (while sprinting: slide)",
		"Mouse  ·  aim and fire", "Hold right mouse  ·  zoom", "Q  ·  swap weapon",
		"R  ·  reload", "V or F  ·  melee", "G  ·  grenade", "E  ·  pick up", "Tab  ·  scores", "Esc  ·  pause"]:
		col.add_child(Look.caption(line.to_upper(), 18, 3, Look.BONE))
	_menu_button(col, "BACK", func() -> void: show_screen("title"))
	return s


func _build_loading() -> Control:
	var s := _screen()
	var shot := PanelContainer.new()
	shot.theme_type_variation = "Card"
	shot.position = Vector2(64, 64)
	shot.size = Vector2(760, 428)
	s.add_child(shot)
	_loading_art = Look.arena_card()
	shot.add_child(_loading_art)
	var side := VBoxContainer.new()
	side.position = Vector2(868, 64)
	side.size = Vector2(350, 400)
	side.add_theme_constant_override("separation", 10)
	s.add_child(side)
	_loading_arena = Look.caption("ARENA 01", 16, 8)
	_loading_arena.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	side.add_child(_loading_arena)
	_loading_title = Look.heading("DESERT", 64)
	_loading_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	_loading_title.custom_minimum_size = Vector2(350, 0)
	_loading_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	side.add_child(_loading_title)
	var rule := Look.caption("FREE FOR ALL  ·  FIRST TO %d" % _kills_to_win(), 18, 3, Look.BONE)
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	side.add_child(rule)
	var tip := Look.caption("TIP  Hold Shift to sprint, but watch your stamina.", 20, 1, Look.BONE)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tip.position = Vector2(64, 520)
	tip.size = Vector2(760, 40)
	s.add_child(tip)
	_loading_note = Look.caption("PREPARE TO FIGHT", 16, 8)
	_loading_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_loading_note.position = Vector2(64, 600)
	_loading_note.size = Vector2(1152, 24)
	s.add_child(_loading_note)
	_loading_bar = ProgressBar.new()
	_loading_bar.show_percentage = false
	_loading_bar.position = Vector2(64, 634)
	_loading_bar.size = Vector2(1152, 20)
	s.add_child(_loading_bar)
	return s


# --- actions ---------------------------------------------------------------

func _pick(i: int, play_sound := true) -> void:
	_picked = i
	for t in _tiles.size():
		_tiles[t].set_pressed_no_signal(t == i)
	if _big_stage:
		_big_stage.setup(_make_model(i), false)
	if _big_name:
		_big_name.text = _char_names[i].to_upper()
	if play_sound:
		_click.play()


func _pick_map(i: int) -> void:
	_map_pick = i
	for b in _map_buttons.size():
		_map_buttons[b].set_pressed_no_signal(b == i)


func _lock_in() -> void:
	var net := get_node_or_null("/root/Net")
	if net:
		net.set_meta("character", picked_character())  # gameplay can read this when spawning
	if _join_after_pick:
		_join_after_pick = false
		show_loading("CONNECTING…", 0.2)
		join_pressed.emit()
	elif _hosting:
		show_screen("modes")
	else:
		show_screen("title")


func _start_host() -> void:
	set_loading_map(picked_map())
	show_loading("BUILDING THE ARENA…", 0.3)
	host_pressed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if _screens["join"].visible or _screens["chars"].visible or _screens["controls"].visible:
		_join_after_pick = false
		show_screen("title")
		accept_event()
	elif _screens["modes"].visible:
		show_screen("chars")
		accept_event()


# --- helpers ---------------------------------------------------------------

func _kills_to_win() -> int:
	var net := get_node_or_null("/root/Net")
	return int(net.KILLS_TO_WIN) if net else 15


func _load_character_list() -> void:
	if ResourceLoader.exists(CHARS_PATH):
		var chars: Script = load(CHARS_PATH)
		_char_ids = Array(chars.IDS)
		for id in _char_ids:
			_char_names.append(chars.NAMES.get(id, String(id).capitalize()))
	else:
		_char_ids = FALLBACK_IDS.duplicate()
		_char_names = FALLBACK_NAMES.duplicate()


func _load_map_list() -> void:
	if ResourceLoader.exists(MAPS_PATH):
		var maps: Script = load(MAPS_PATH)
		_map_ids = Array(maps.MAPS.keys())
		for id in _map_ids:
			_map_names.append(maps.NAMES.get(id, String(id).capitalize()))
		_map_pick = maxi(0, _map_ids.find(maps.chosen()))
	else:
		_map_ids = ["desert"]
		_map_names = ["Desert"]


func _make_model(i: int) -> Node3D:
	var accent: Color = Look.PLAYER_COLOURS[0]
	if ResourceLoader.exists(CHARS_PATH):
		var chars: Script = load(CHARS_PATH)
		return chars.build(_char_ids[i], accent)
	return Stage.placeholder_model(i)


func _screen() -> Control:
	var s := Control.new()
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return s


func _vbox(parent: Control, gap: int, top_left: Vector2) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", gap)
	col.set_anchors_preset(Control.PRESET_CENTER_TOP)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.offset_top = top_left.y
	parent.add_child(col)
	return col


func _header(s: Control, title: String, sub: String) -> void:
	var col := _vbox(s, 4, Vector2(0, 22))
	col.add_child(Look.heading(title, 54))
	col.add_child(Look.caption(sub, 16, 8))


func _footer(s: Control, left: String, right: String) -> void:
	var l := Look.caption(left, 14, 4)
	l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	l.offset_left = 40
	l.offset_top = -40
	s.add_child(l)
	if right != "":
		var r := Look.caption(right, 14, 4)
		r.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		r.offset_left = -120
		r.offset_right = -40
		r.offset_top = -40
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s.add_child(r)


func _menu_button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(400, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action)
	_wire_sounds(b)
	parent.add_child(b)
	buttons.append(b)
	return b


func _wire_sounds(b: Button) -> void:
	b.pressed.connect(func() -> void: _click.play())
	b.focus_entered.connect(func() -> void: _tick.play())
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())


func _first_button(n: Node) -> Button:
	for c in n.get_children():
		if c is Button and c.visible and not c.disabled and c.focus_mode != Control.FOCUS_NONE:
			return c
		var deeper := _first_button(c)
		if deeper:
			return deeper
	return null


func _sound(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p
