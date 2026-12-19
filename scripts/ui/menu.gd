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
const ServerConfig := preload("res://scripts/server_config.gd")
const Packs := preload("res://scripts/packs.gd")
const Profile := preload("res://scripts/profile.gd")
const Hats := preload("res://scripts/art/hats.gd")
const ProfileScreen := preload("res://scripts/ui/profile_screen.gd")
const GUNS_PATH := "res://scripts/art/weapon_models.gd"
const CHARS_PATH := "res://scripts/art/characters.gd"
const FALLBACK_IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken", "hitari", "wizard"]
const FALLBACK_NAMES := ["Chef", "Sheriff Joe", "Fish Person", "Ape",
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
var _big_panel: Control
var _party: HBoxContainer          # online: one panel per player in the lobby
var _party_cards: Dictionary = {}  # peer id -> {panel, stage, name, state, char}
var _badges: Array = []            # per tile: the row of player badges on it
var _lock_btn: Button              # online: LOCK IN under the player panels
var _lobby_hooked := false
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
var finder: Node                 # match_finder.gd (main.gd sets it): open matches for the Join screen
var _match_list: VBoxContainer
var _find_note: Label
var _tick: AudioStreamPlayer
var _update_btn: Button
var _pw_box: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Look.make_theme()
	_load_character_list()
	_load_map_list()
	Profile.hook(get_node_or_null("/root/Net"))   # every finished match adds to your profile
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
	_screens["graphics"] = _build_graphics()
	_screens["profile"] = _build_profile()
	_screens["sound"] = _build_sound()
	for s in _screens.values():
		add_child(s)
	show_screen("title")


## Shows one screen and hides the rest.
func show_screen(which: String) -> void:
	for k in _screens:
		_screens[k].visible = (k == which)
	var party := which == "chars" and _from_lobby and _lobby_node() != null
	if _big_panel:
		_big_panel.visible = not party
		_lock_btn.visible = party
		_party.visible = party
	if _big_stage:
		_big_stage.set_spinning(which == "chars" and not party)
	if party:
		_hook_lobby()
		_lobby_node().set_pick(picked_character(), true)
	_refresh_party()
	if _gun_stage:
		_gun_stage.set_spinning(which == "weapons")
	if which == "lobby":
		lobby_screen.refresh()
	if finder:
		if which == "join":
			finder.start_search()
			_refresh_matches()
		else:
			finder.stop_search()
	if _profile_screen:
		_profile_screen.shown(which == "profile", func() -> Node3D: return _make_model(_picked))
	var first: Button = lobby_screen.main_button() if which == "lobby" else _first_button(_screens[which])
	if which == "chars" and _picked < _tiles.size():
		first = _tiles[_picked]   # keep the fighter you had, not the first tile
	elif which == "profile" and _profile_screen.focus_button():
		first = _profile_screen.focus_button()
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
	if OS.has_environment("PARTY_TEST") and not has_meta("party_test"):
		_party_test.call_deferred()


## Testing (PARTY_TEST=<fighter index>, PARTY_SHOT=<png>): open character select
## from the lobby, hover that fighter, and save a picture a few seconds later.
func _party_test() -> void:
	set_meta("party_test", true)
	await get_tree().create_timer(2.0).timeout
	_from_lobby = true
	show_screen("chars")
	await get_tree().process_frame
	_tiles[int(OS.get_environment("PARTY_TEST")) % _char_ids.size()].grab_focus()
	await get_tree().create_timer(5.0).timeout
	if OS.has_environment("PARTY_SHOT"):
		get_viewport().get_texture().get_image().save_png(OS.get_environment("PARTY_SHOT"))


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
	# Two half-width buttons a row, so every row fits.
	var pair := _pair(col)
	_menu_button(pair, "CHARACTERS", func() -> void:
		_hosting = false
		show_screen("chars")).custom_minimum_size.x = 196
	_menu_button(pair, "PROFILE & HATS", func() -> void: show_screen("profile")).custom_minimum_size.x = 196
	# Settings share one row so the column still fits a 720p window.
	var settings := HBoxContainer.new()
	settings.alignment = BoxContainer.ALIGNMENT_CENTER
	settings.add_theme_constant_override("separation", 8)
	col.add_child(settings)
	for e in [["CONTROLS", "controls"], ["GRAPHICS", "graphics"], ["SOUND", "sound"]]:
		var screen: String = e[1]
		var b := _menu_button(settings, e[0], func() -> void: show_screen(screen))
		b.custom_minimum_size = Vector2(128, 48)
	_menu_button(col, "QUIT", func() -> void: get_tree().current_scene.quit_game())
	status = Look.caption("", 16, 1, Look.EMBER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	status.custom_minimum_size = Vector2(700, 0)
	col.add_child(status)
	# An old copy: the download page has a newer one (scripts/update_check.gd).
	_update_btn = _menu_button(col, "NEW VERSION OUT  ·  DOWNLOAD IT", func() -> void:
		var uc := get_node_or_null("/root/UpdateCheck")
		OS.shell_open(str(uc.download) if uc else ServerConfig.DOWNLOAD_PAGE))
	_update_btn.add_theme_color_override("font_color", Look.GOLD)
	_update_btn.visible = false
	_footer(s, "ENTER / A SELECT  ·  ESC / B BACK", "BUILD " + Version.BUILD.to_upper())
	return s


## Title: show "new version out" when the download page has a newer build.
func show_update(on: bool) -> void:
	if _update_btn:
		_update_btn.visible = on


## A server asked for a password: ask for it over the title, then `retry` with it.
func ask_password(message: String, retry: Callable) -> void:
	if _pw_box:
		_pw_box.queue_free()
	_pw_box = ColorRect.new()
	(_pw_box as ColorRect).color = Color(0.03, 0.02, 0.02, 0.94)
	_pw_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_pw_box)
	var col := _vbox(_pw_box, 14, Vector2(0, 230))
	col.add_child(Look.heading("SERVER PASSWORD", 40))
	col.add_child(Look.caption(message.to_upper(), 16, 2, Look.EMBER))
	var edit := LineEdit.new()
	edit.secret = true
	edit.placeholder_text = "PASSWORD"
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.custom_minimum_size = Vector2(400, 48)
	edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(edit)
	var go := func() -> void:
		var pw := edit.text
		_pw_box.queue_free()
		_pw_box = null
		retry.call(pw)
	edit.text_submitted.connect(func(_t: String) -> void: go.call())
	_menu_button(col, "JOIN ▶", go)
	_menu_button(col, "CANCEL", func() -> void:
		_pw_box.queue_free()
		_pw_box = null)
	edit.call_deferred("grab_focus")


func _pair(col: Control) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pair.add_theme_constant_override("separation", 8)
	col.add_child(pair)
	return pair


func _build_join() -> Control:
	var s := _screen()
	_header(s, "JOIN A MATCH", "PICK A FRIEND'S MATCH, OR TYPE THEIR ADDRESS")
	var col := _vbox(s, 10, Vector2(0, 146))
	col.add_child(Look.caption("OPEN MATCHES", 16, 6, Look.GOLD))
	_find_note = Look.caption("LOOKING FOR MATCHES…", 15, 2)
	_find_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	_find_note.custom_minimum_size = Vector2(760, 0)
	col.add_child(_find_note)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(scroll)
	_match_list = VBoxContainer.new()
	_match_list.add_theme_constant_override("separation", 8)
	_match_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_match_list)
	col.add_child(Look.caption("NOT LISTED? TYPE THE HOST'S ADDRESS (TAILSCALE IP, E.G. 100.101.102.103)", 14, 2))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	addr_edit = LineEdit.new()
	addr_edit.placeholder_text = "100.x.x.x"
	addr_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	addr_edit.custom_minimum_size = Vector2(380, 52)
	row.add_child(addr_edit)
	var go := _menu_button(row, "JOIN ADDRESS ▶", func() -> void:
		_hosting = false
		_join_after_pick = true
		show_screen("chars"))
	go.custom_minimum_size = Vector2(240, 52)
	_menu_button(col, "BACK", func() -> void: show_screen("title"))
	_footer(s, "ENTER / A SELECT  ·  ESC / B BACK", "")
	return s


## A match picked from the list: fill in its address, then pick a fighter and join.
## (A password match: m["password"] is true; the cloud server work asks for it here.)
func _pick_match(m: Dictionary, addr: String) -> void:
	addr_edit.text = addr
	_hosting = false
	_join_after_pick = true
	show_screen("chars")


## The Join screen's open-match list, redrawn whenever the finder hears something new.
func _refresh_matches() -> void:
	if _match_list == null or finder == null:
		return
	var focused := get_viewport().gui_get_focus_owner()
	var had_focus := ""
	if focused and focused.has_meta("match_token"):
		had_focus = str(focused.get_meta("match_token"))
	var was_empty := _match_list.get_child_count() == 0
	for c in _match_list.get_children():
		buttons.erase(c)
		_match_list.remove_child(c)
		c.queue_free()
	var list: Array = finder.sorted_matches()
	var refocus: Button = null
	for m in list:
		var b := _match_row(m)
		_match_list.add_child(b)
		if str(b.get_meta("match_token")) == had_focus:
			refocus = b
	if list.is_empty():
		_find_note.text = "NO OPEN MATCHES YET. WHEN A FRIEND HOSTS, THEIR MATCH SHOWS UP HERE BY ITSELF."
		if not finder.tailscale_found:
			_find_note.text += " (IS TAILSCALE ON? YOU CAN ALSO TYPE THEIR ADDRESS ONCE BELOW: AFTER THAT THEY'RE REMEMBERED.)"
	else:
		_find_note.text = "%d MATCH%s FOUND · CLICK ONE TO JUMP IN" % [list.size(), "" if list.size() == 1 else "ES"]
	if refocus:
		refocus.call_deferred("grab_focus")
	elif was_empty and not list.is_empty() and is_showing("join") and focused != addr_edit:
		_match_list.get_child(0).call_deferred("grab_focus")   # the first match found: ready to pick
	elif had_focus != "" and is_showing("join"):
		var first := _first_button(_screens["join"])
		if first:
			first.call_deferred("grab_focus")


func _match_row(m: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(740, 60)
	b.set_meta("match_token", "%s:%d" % [m["ip"], m["port"]])
	var full: bool = int(m["players"]) >= int(m["max"])
	var ok: bool = m["same_build"] and not full
	b.disabled = not ok
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18
	h.offset_right = -18
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left)
	var title_text: String = str(m["name"]).to_upper() if m.get("dedicated", false) else "%s'S MATCH" % str(m["name"]).to_upper()
	if m.get("password", false):
		title_text += "  ·  PASSWORD"
	var title := Look.caption(title_text, 22, 2, Look.BONE if ok else Look.IRON, Look.serif())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(title)
	var sub := "%s  ·  %s" % [str(m["map_name"]).to_upper(), str(m["mode_name"]).to_upper()]
	if int(m["bots"]) > 0:
		sub += "  ·  %d BOT%s" % [m["bots"], "" if int(m["bots"]) == 1 else "S"]
	var info := Look.caption(sub, 14, 2, Look.DUST if ok else Look.IRON)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(info)
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 0)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)
	var count := Look.caption("%d / %d" % [m["players"], m["max"]], 24, 2, Look.GOLD if ok else Look.IRON, Look.serif())
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(count)
	var state := "IN THE LOBBY" if m["phase"] == "lobby" else "MATCH ON · JUMP IN"
	if full:
		state = "FULL"
	elif not m["same_build"]:
		state = "DIFFERENT VERSION"
	var st := Look.caption(state, 13, 2, Look.EMBER if not ok else (Look.DUST if m["phase"] == "lobby" else Look.GOLD))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(st)
	var labels := [title, info, count, st]
	var colours: Array = []
	for l in labels:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		colours.append(l.get_theme_color("font_color"))
	# A picked row turns gold, so its writing goes dark to stay readable.
	b.focus_entered.connect(func() -> void:
		for l in labels:
			l.add_theme_color_override("font_color", Look.COAL))
	b.focus_exited.connect(func() -> void:
		for i in labels.size():
			labels[i].add_theme_color_override("font_color", colours[i]))
	if not m["same_build"]:
		b.tooltip_text = "This match is on a different copy of BulletMan. You both need the same, latest download."
	var addr: String = finder.address_of(m)
	b.pressed.connect(func() -> void: _pick_match(m, addr))
	_wire_sounds(b)
	buttons.append(b)
	return b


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
		var badges := HBoxContainer.new()   # each player's cursor on this tile (online)
		badges.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		badges.offset_top = -12
		badges.offset_bottom = 12
		badges.alignment = BoxContainer.ALIGNMENT_CENTER
		badges.add_theme_constant_override("separation", 2)
		badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(badges)
		_badges.append(badges)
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
	_big_panel = panel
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
	# Online (from the lobby): a panel for every player instead of the one big panel.
	_party = HBoxContainer.new()
	_party.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_party.offset_left = -620
	_party.offset_right = 620
	_party.offset_top = -410
	_party.offset_bottom = -120
	_party.alignment = BoxContainer.ALIGNMENT_CENTER
	_party.add_theme_constant_override("separation", 12)
	_party.visible = false
	s.add_child(_party)
	_lock_btn = Button.new()
	_lock_btn.text = "LOCK IN ▶"
	_lock_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lock_btn.offset_left = -200
	_lock_btn.offset_right = 200
	_lock_btn.offset_top = -108
	_lock_btn.offset_bottom = -60
	_lock_btn.pressed.connect(_lock_in)
	_wire_sounds(_lock_btn)
	_lock_btn.visible = false
	s.add_child(_lock_btn)
	_footer(s, "ARROWS / D-PAD TO PICK  ·  DRAG OR RIGHT STICK TO SPIN  ·  ENTER / A TO LOCK IN  ·  ESC / B BACK", "")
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
	_footer(s, "ARROWS / D-PAD TO PICK  ·  DRAG OR RIGHT STICK TO SPIN  ·  ENTER / A TO LOCK IN  ·  ESC / B BACK", "")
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


func _build_graphics() -> Control:
	var s := _screen()
	_header(s, "GRAPHICS", "LOW · MEDIUM · HIGH  ·  SAVED ON THIS COMPUTER")
	var col := _vbox(s, 2, Vector2(0, 170))
	var panel := preload("res://scripts/ui/graphics_panel.gd").new()
	panel.closed.connect(func() -> void: show_screen("title"))
	col.add_child(panel)
	return s


var _profile_screen: Control


func _build_profile() -> Control:
	_profile_screen = ProfileScreen.new()
	_profile_screen.button_hook = _wire_sounds
	_profile_screen.closed.connect(func() -> void:
		var l := _lobby_node()
		if l:
			l.send_look()   # everyone in the lobby sees the new hat
		if _big_stage:
			_big_stage.setup(_hatted(_make_model(_picked), Profile.hat()), false)
		show_screen("title"))
	return _profile_screen


## A fighter model wearing a hat.
func _hatted(model: Node3D, hat: String) -> Node3D:
	Hats.put_on(model, hat)
	return model


func _build_sound() -> Control:
	var s := _screen()
	_header(s, "SOUND", "MUSIC · EFFECTS · VOICE  ·  SAVED ON THIS COMPUTER")
	var col := _vbox(s, 2, Vector2(0, 170))
	var panel := preload("res://scripts/ui/sound_panel.gd").new()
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
		_big_stage.setup(_hatted(_make_model(i), Profile.hat()), false)
	if _big_name:
		_big_name.text = _char_names[i].to_upper()
	if _from_lobby and is_showing("chars") and _lobby_node():
		_lobby_node().set_pick(picked_character(), true)   # everyone sees your cursor move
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
		if _lobby_node():
			_lobby_node().set_pick(picked_character(), false)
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
		if _lobby_node():
			_lobby_node().set_pick("", false)
		show_screen("lobby")
		accept_event()
	elif _screens["profile"].visible:
		_profile_screen.close()
		accept_event()
	elif _screens["join"].visible or _screens["chars"].visible or _screens["controls"].visible \
			or _screens["graphics"].visible or _screens["sound"].visible:
		_join_after_pick = false
		show_screen("title")
		accept_event()


# --- everyone's picks (online) ------------------------------------------------

func _lobby_node() -> Node:
	if not is_inside_tree() or not multiplayer.has_multiplayer_peer() \
			or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return null
	var main := get_tree().current_scene
	return main.get_node_or_null("Lobby") if main else null


func _hook_lobby() -> void:
	if _lobby_hooked:
		return
	_lobby_hooked = true
	_lobby_node().changed.connect(func() -> void:
		if is_showing("chars"):
			_refresh_party())


## Online: every lobby player's cursor badge on the tile they're looking at, and
## their panel below (their fighter turning, name, picking or locked in).
func _refresh_party() -> void:
	for b in _badges:
		for c in b.get_children():
			c.queue_free()
	var l := _lobby_node()
	if l == null or not _party.visible:
		return
	var me := multiplayer.get_unique_id()
	var ids: Array = l.member_ids()
	for id in _party_cards.keys():
		if not id in ids:
			_party_cards[id]["panel"].queue_free()
			_party_cards.erase(id)
	for n in ids.size():
		var id: int = ids[n]
		var picking: bool = l.picks.has(id) or id == me
		var ch := picked_character() if id == me else str(l.picks.get(id, Net.character_of(id) if Net.character_of(id) != null else ""))
		var col: Color = Look.PLAYER_COLOURS[Net.slot_of(id) % Look.PLAYER_COLOURS.size()]
		var t := _char_ids.find(ch)
		if t >= 0:
			_badges[t].add_child(_badge(Net.slot_of(id), col, id == me))
		if not _party_cards.has(id):
			_party_cards[id] = _party_card(ids.size())
			_party.add_child(_party_cards[id]["panel"])
		var card: Dictionary = _party_cards[id]
		_party.move_child(card["panel"], n)
		var box := (card["panel"] as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
		box.border_color = col
		box.border_width_top = 8 if id == me else 4
		card["name"].text = Net.name_of(id).to_upper() + ("  (YOU)" if id == me else "")
		card["name"].add_theme_color_override("font_color", col.lerp(Look.BONE, 0.5))
		card["fighter"].text = (_char_names[t] if t >= 0 else "").to_upper()
		card["state"].text = "PICKING…" if picking else "LOCKED IN ✓"
		card["state"].add_theme_color_override("font_color", Look.EMBER if picking else Color("8fd07a"))
		var hat: String = Profile.hat() if id == me else l.hat_of(id)
		if (card["char"] != ch or card.get("hat", "") != hat) and t >= 0:
			card["char"] = ch
			card["hat"] = hat
			card["stage"].setup(_hatted(_make_model(t), hat), false)
		card["stage"].set_spinning(true)


func _badge(slot: int, col: Color, mine: bool) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = Look.BONE if mine else Look.COAL
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Look.caption("P%d" % (slot + 1), 12, 0, Color.WHITE, Look.serif())
	p.add_child(l)
	return p


func _party_card(count: int) -> Dictionary:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.SOOT, 0.95)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	var w := clampi(1200 / maxi(count, 1) - 12, 190, 300)
	panel.custom_minimum_size = Vector2(w, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	panel.add_child(v)
	var stage: Control = Stage.new()
	stage.custom_minimum_size = Vector2(w - 12, 200)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stage)
	var name_l := Look.heading("", 20)
	name_l.clip_text = true
	v.add_child(name_l)
	var fighter := Look.caption("", 12, 3, Look.DUST)
	v.add_child(fighter)
	var state := Look.caption("", 13, 3)
	v.add_child(state)
	return {"panel": panel, "stage": stage, "name": name_l, "fighter": fighter, "state": state, "char": ""}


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
