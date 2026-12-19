extends Control
## Front-end menus in the gritty look Joe picked: title, join, character select,
## lobby, loading. Built in code (no scene file) like the rest of the game.
## main.gd owns hosting and joining: it listens to host_pressed / join_pressed /
## start_pressed / leave_pressed and reads name_edit, addr_edit and status.
## The lobby screen (arena, mode and match settings) is scripts/ui/lobby_screen.gd.

signal host_pressed
signal join_pressed
signal start_pressed                  # host: start the match from the lobby
signal leave_pressed                  # leave (or close) the lobby
signal fighter_changed(id: String)    # picked a new fighter from the lobby

const Look := preload("res://scripts/ui/menu_look.gd")
const Stage := preload("res://scripts/ui/char_stage.gd")
const LobbyScreen := preload("res://scripts/ui/lobby_screen.gd")
const Version := preload("res://scripts/version.gd")
const Packs := preload("res://scripts/packs.gd")
const GUNS_PATH := "res://scripts/art/weapon_models.gd"
const CHARS_PATH := "res://scripts/art/characters.gd"
const FALLBACK_IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken", "hitari", "wizard"]
const FALLBACK_NAMES := ["Chef", "Sheriff", "Fish Person", "Ape",
	"Businessman", "Skeleton", "Fat Alien", "Dr Chicken", "Hitari-san", "Wizard"]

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
var _from_lobby := false  # picking a new fighter from the lobby
var lobby_screen: Control
var _loading_art: Control
var _loading_pic: TextureRect   # the map's painted picture, when there is one
var _loading_bg: TextureRect
var _pack_ids: Array = []
var _pack_picked := 0
var _pack_key := "_my_pack"   # which lobby setting the weapons screen is choosing
var _pack_tiles: Array[Button] = []
var _gun_stage: Control
var _gun_name: Label
var _gun_list: Label
var _gun_sub: Label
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
	_screens["weapons"] = _build_weapons()
	lobby_screen = LobbyScreen.new()
	lobby_screen.start_pressed.connect(func() -> void: start_pressed.emit())
	lobby_screen.leave_pressed.connect(func() -> void: leave_pressed.emit())
	lobby_screen.fighter_pressed.connect(func() -> void:
		_from_lobby = true
		show_screen("chars"))
	lobby_screen.weapons_pressed.connect(_open_weapons)
	lobby_screen.button_hook = _wire_sounds
	_screens["lobby"] = lobby_screen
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
	if _gun_stage:
		_gun_stage.set_spinning(which == "weapons")
	if which == "lobby":
		lobby_screen.refresh()
	var first: Button = lobby_screen.main_button() if which == "lobby" else _first_button(_screens[which])
	if which == "chars" and _picked < _tiles.size():
		first = _tiles[_picked]   # keep the fighter you had, not the first tile
	elif which == "weapons" and _pack_picked < _pack_tiles.size():
		first = _pack_tiles[_pack_picked]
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


## The lobby (after hosting or joining).
func show_lobby() -> void:
	show_screen("lobby")


func is_showing(which: String) -> bool:
	return visible and _screens.has(which) and _screens[which].visible


## Pre-selects a fighter (the one you picked last time).
func select_character(id: String) -> void:
	var i := _char_ids.find(id)
	if i >= 0:
		_pick(i, false)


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
	var path := Look.LOADING_ART % id
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_loading_pic.texture = tex
	_loading_pic.visible = tex != null
	_loading_bg.texture = tex


## The character id the local player picked ("sheriff", ...).
func picked_character() -> String:
	return _char_ids[_picked]


# --- screens ---------------------------------------------------------------

func _build_title() -> Control:
	var s := _screen()
	var art := Look.cover_image(Look.TITLE_ART)
	if art:
		s.add_child(art)
		s.add_child(Look.art_shade())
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
	_footer(s, "ENTER SELECT  ·  ESC BACK", "BUILD " + Version.BUILD.to_upper())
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
	grid.add_theme_constant_override("separation", 16 if _char_ids.size() <= 8 else 12)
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
		var tsz := 128 if _char_ids.size() <= 8 else (116 if _char_ids.size() == 9 else 104)   # all tiles fit a 1280-wide window
		tile.custom_minimum_size = Vector2(tsz, tsz)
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
		lbl.custom_minimum_size = Vector2(tile.custom_minimum_size.x, 0)
		cell.add_child(lbl)
	# Big panel: the picked fighter, laughing, with the camera circling round them.
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Card"
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -330
	panel.offset_right = 330
	panel.offset_top = -424
	panel.offset_bottom = -56
	s.add_child(panel)
	var pv := VBoxContainer.new()
	panel.add_child(pv)
	_big_stage = Stage.new()
	_big_stage.custom_minimum_size = Vector2(640, 250)
	_big_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(_big_stage)
	_big_name = Look.heading("", 30)
	pv.add_child(_big_name)
	var lock := _menu_button(pv, "LOCK IN ▶", _lock_in)
	lock.size_flags_horizontal = Control.SIZE_FILL
	_footer(s, "ARROWS TO PICK  ·  DRAG TO SPIN  ·  ENTER TO LOCK IN  ·  ESC BACK", "")
	_pick(_picked, false)
	return s


## Start weapons: one tile per start pack, and the picked pack's guns floating on a
## plinth with the camera circling them. Opened from the lobby's start weapons rows.
func _build_weapons() -> Control:
	var s := _screen()
	_header(s, "CHOOSE YOUR WEAPONS", "WHAT YOU SPAWN WITH")
	_gun_sub = s.get_child(0).get_child(1) as Label
	_pack_ids = Array(Packs.START_PACKS.keys())
	var guns: Script = load(GUNS_PATH) if ResourceLoader.exists(GUNS_PATH) else null
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 16)
	grid.alignment = BoxContainer.ALIGNMENT_CENTER
	grid.set_anchors_preset(Control.PRESET_TOP_WIDE)
	grid.offset_top = 140
	grid.offset_bottom = 300
	s.add_child(grid)
	for i in _pack_ids.size():
		var pack: Dictionary = Packs.START_PACKS[_pack_ids[i]]
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		grid.add_child(cell)
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(128, 128)
		tile.toggle_mode = true
		tile.theme_type_variation = "Tile"
		tile.tooltip_text = pack["label"]
		var icon: Control = Stage.new()
		icon.setup_weapons(pack["weapons"], false, guns, true)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 4
		icon.offset_top = 4
		icon.offset_right = -4
		icon.offset_bottom = -4
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(icon)
		var idx := i
		tile.pressed.connect(func() -> void: _pick_pack(idx))
		tile.focus_entered.connect(func() -> void: _pick_pack(idx, false))
		cell.add_child(tile)
		_pack_tiles.append(tile)
		var lbl := Look.caption(String(pack["label"]).to_upper(), 13, 1, Look.BONE, Look.serif())
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size = Vector2(128, 0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		cell.add_child(lbl)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Card"
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -330
	panel.offset_right = 330
	panel.offset_top = -404
	panel.offset_bottom = -56
	s.add_child(panel)
	var pv := VBoxContainer.new()
	panel.add_child(pv)
	_gun_stage = Stage.new()
	_gun_stage.custom_minimum_size = Vector2(640, 205)
	_gun_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_gun_stage.set_meta("guns", guns)
	pv.add_child(_gun_stage)
	_gun_name = Look.heading("", 30)
	pv.add_child(_gun_name)
	_gun_list = Look.caption("", 14, 3, Look.BONE)
	pv.add_child(_gun_list)
	var lock := _menu_button(pv, "LOCK IN ▶", _lock_weapons)
	lock.size_flags_horizontal = Control.SIZE_FILL
	_footer(s, "ARROWS TO PICK  ·  DRAG TO SPIN  ·  ENTER TO LOCK IN  ·  ESC BACK", "")
	_pick_pack(0, false)
	return s


func _build_controls() -> Control:
	var s := _screen()
	_header(s, "CONTROLS", "SET YOUR OWN KEYS  ·  SAVED ON THIS COMPUTER")
	var col := _vbox(s, 2, Vector2(0, 130))
	var panel := preload("res://scripts/ui/controls_panel.gd").new()
	panel.closed.connect(func() -> void: show_screen("title"))
	col.add_child(panel)
	return s


func _build_loading() -> Control:
	var s := _screen()
	# The arena's picture, dimmed behind everything (set per map in set_loading_map).
	_loading_bg = TextureRect.new()
	_loading_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_loading_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_loading_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_bg.modulate = Color(0.32, 0.27, 0.24)
	_loading_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(_loading_bg)
	var shot := PanelContainer.new()
	shot.theme_type_variation = "Card"
	shot.position = Vector2(64, 64)
	shot.size = Vector2(760, 428)
	s.add_child(shot)
	_loading_art = Look.arena_card()
	shot.add_child(_loading_art)
	_loading_pic = TextureRect.new()
	_loading_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_loading_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_loading_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot.add_child(_loading_pic)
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


## Lobby: opens the weapons screen for "start_pack" (host, everyone's) or "_my_pack" (yours).
func _open_weapons(key: String) -> void:
	_pack_key = key
	_gun_sub.text = "EVERYONE SPAWNS WITH" if key == "start_pack" else "WHAT YOU SPAWN WITH"
	var i := _pack_ids.find(str(lobby_screen.current(key)))
	_pick_pack(maxi(i, 0), false)
	show_screen("weapons")


func _pick_pack(i: int, play_sound := true) -> void:
	if _pack_picked == i and _gun_name and _gun_name.text != "" and not play_sound:
		return
	_pack_picked = i
	for t in _pack_tiles.size():
		_pack_tiles[t].set_pressed_no_signal(t == i)
	var pack: Dictionary = Packs.START_PACKS[_pack_ids[i]]
	var dual := bool(pack.get("dual", false))
	if _gun_stage:
		_gun_stage.setup_weapons(pack["weapons"], dual, _gun_stage.get_meta("guns"))
		_gun_stage.set_spinning(is_showing("weapons"))
	if _gun_name:
		_gun_name.text = String(pack["label"]).to_upper()
	if _gun_list:
		var names: Array = []
		for w in pack["weapons"]:
			names.append(_weapon_name(str(w)).to_upper())
		if dual and not names.is_empty():
			names[0] = "TWO " + names[0] + "S"
		_gun_list.text = "  ·  ".join(names)
	if play_sound:
		_click.play()


func _weapon_name(id: String) -> String:
	var w: Script = load("res://scripts/weapons.gd")
	return str(w.def(id).get("name", id)) if w.has(id) else id.capitalize()


func _lock_weapons() -> void:
	lobby_screen.set_choice(_pack_key, _pack_ids[_pack_picked])
	show_screen("lobby")


func _lock_in() -> void:
	var net := get_node_or_null("/root/Net")
	if net:
		net.set_meta("character", picked_character())  # gameplay can read this when spawning
	if _from_lobby:
		_from_lobby = false
		fighter_changed.emit(picked_character())
		show_screen("lobby")
	elif _join_after_pick:
		_join_after_pick = false
		show_loading("CONNECTING…", 0.2)
		join_pressed.emit()
	elif _hosting:
		host_pressed.emit()
	else:
		show_screen("title")


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if _screens["weapons"].visible:
		show_screen("lobby")
		accept_event()
	elif _screens["chars"].visible and _from_lobby:
		_from_lobby = false
		show_screen("lobby")
		accept_event()
	elif _screens["join"].visible or _screens["chars"].visible or _screens["controls"].visible:
		_join_after_pick = false
		show_screen("title")
		accept_event()


# --- helpers ---------------------------------------------------------------

func _kills_to_win() -> int:
	var net := get_node_or_null("/root/Net")
	return int(net.kills_to_win()) if net else 10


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
	var maps: Script = load("res://scripts/maps.gd")
	_map_ids = Array(maps.MAPS.keys())
	for id in _map_ids:
		_map_names.append(maps.NAMES.get(id, String(id).capitalize()))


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
		r.offset_left = -300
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
