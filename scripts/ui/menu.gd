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
const Flavour := preload("res://scripts/ui/menu_flavour.gd")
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
var _loading_blurb: Label
var _loading_rule: Label
var _loading_tip: Label
var _loading_pct: Label
var _tip_i := 0
var _find_count: Label
var _det_pic: TextureRect
var _det_name: Label
var _det_map: Label
var _det_text: Label
var _det_who: Label
var _ping_rows: Dictionary = {}   # "ip:port" -> [ping bars, ms label]
var _ping_t := 0.0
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
	# Behind every screen: the title picture, dark and slowly drifting, with embers
	# rising (Halo keeps its menus alive the same way). Title and loading cover it.
	var under := Look.cover_image(Look.TITLE_ART)
	if under:
		under.modulate = Color(0.24, 0.2, 0.18)
		add_child(under)
		under.ready.connect(func() -> void: Look.drift(under, 40.0, 1.05))
	add_child(Look.embers(28))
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
	_clear_loading_map()   # the next loading screen (connecting) shouldn't show the last arena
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


## Shows this map's name, story line, rules and art on the loading screen.
func set_loading_map(id: String) -> void:
	var i := _map_ids.find(id)
	if i < 0:
		return
	_loading_title.text = String(_map_names[i]).to_upper()
	_loading_title.add_theme_font_size_override("font_size", 72 if _loading_title.text.length() <= 12 else 56)
	_loading_arena.text = "ARENA %02d  OF  %02d" % [i + 1, _map_ids.size()]
	_loading_blurb.text = Flavour.blurb(id)
	var net := get_node_or_null("/root/Net")
	if net:
		var goal := str(net.match_goal_text())
		var label := str(net.MODES[net.mode()]["label"])
		if not goal.begins_with(label):
			goal = label + "  ·  " + goal   # "First to 10 kills" alone doesn't say Free for All
		_loading_rule.text = goal.to_upper()
	else:
		_loading_rule.text = "FREE FOR ALL  ·  FIRST TO %d" % _kills_to_win()
	_loading_art.set_meta("theme", id)
	_loading_art.queue_redraw()
	var path := Look.LOADING_ART % id
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_loading_bg.texture = tex
	_loading_art.visible = tex == null
	_tip_i += 1
	_loading_tip.text = Flavour.tip(_tip_i)


## The character id the local player picked ("sheriff", ...).
func picked_character() -> String:
	return _char_ids[_picked]


# --- screens ---------------------------------------------------------------

func _build_title() -> Control:
	var s := _screen()
	# Halo 3 / Reach layout: the art fills the screen and slowly drifts, the menu is a
	# list of words down the left, a line under it says what the picked item does,
	# and your name plate sits top right.
	var art := Look.cover_image(Look.TITLE_ART)
	if art:
		s.add_child(art)
		art.ready.connect(func() -> void: Look.drift(art, 30.0, 1.06))
	s.add_child(Look.embers())
	s.add_child(Look.side_shade(0, 0.92, 0.62))
	s.add_child(Look.side_shade(1, 0.55, 0.35))
	var col := VBoxContainer.new()
	col.position = Vector2(64, 44)
	col.size = Vector2(470, 600)
	col.add_theme_constant_override("separation", 2)
	s.add_child(col)
	var logo := Look.heading("BULLETMAN", 84)
	logo.add_theme_font_override("font", Look.LOGO)
	logo.add_theme_constant_override("outline_size", 0)  # an outline and a deep shadow would fill the bullets in the B
	logo.add_theme_constant_override("shadow_offset_y", 2)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(logo)
	var rule := ColorRect.new()
	rule.color = Color(Look.GOLD, 0.45)
	rule.custom_minimum_size = Vector2(360, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 22)
	col.add_child(gap)
	var help := Look.caption("", 15, 1, Look.DUST)
	var item := func(text: String, what: String, action: Callable) -> Button:
		var b := Button.new()
		b.text = text
		b.theme_type_variation = "MenuItem"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(420, 44)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(action)
		b.focus_entered.connect(func() -> void: help.text = what)
		_wire_sounds(b)
		col.add_child(b)
		buttons.append(b)
		return b
	item.call("JOIN A MATCH", "Play on the BulletMan server, or join a friend's match. Shows the arena, mode, players and ping.",
		func() -> void: show_screen("join"))
	item.call("PLAY ON THIS COMPUTER", "Host your own match here: practise against bots, or play with friends on the same Wi-Fi.", func() -> void:
		_hosting = true
		show_screen("chars"))
	item.call("CHARACTERS", "Meet the fighters, spin them round and pick your favourite.", func() -> void:
		_hosting = false
		show_screen("chars"))
	item.call("PROFILE & HATS", "Your rank, career stats, medals and the hats you've unlocked.",
		func() -> void: show_screen("profile"))
	item.call("CONTROLS", "Keys, mouse and controller buttons, sensitivity and aim assist.",
		func() -> void: show_screen("controls"))
	item.call("GRAPHICS", "Quality presets and effects, to look better or run faster.",
		func() -> void: show_screen("graphics"))
	item.call("SOUND & MUSIC", "Music, effects and voice chat volume.", func() -> void: show_screen("sound"))
	item.call("QUIT", "Back to the desktop. The arena will miss you.",
		func() -> void: get_tree().current_scene.quit_game())
	# An old copy: the download page has a newer one (scripts/update_check.gd).
	_update_btn = item.call("NEW VERSION OUT  ·  DOWNLOAD IT", "A newer BulletMan is on the download page. Friends need the same version to play together.",
		func() -> void:
			var uc := get_node_or_null("/root/UpdateCheck")
			OS.shell_open(str(uc.download) if uc else ServerConfig.DOWNLOAD_PAGE))
	_update_btn.add_theme_color_override("font_color", Look.GOLD)
	_update_btn.visible = false
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 10)
	col.add_child(gap2)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	help.autowrap_mode = TextServer.AUTOWRAP_WORD
	help.custom_minimum_size = Vector2(420, 40)
	help.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(help)
	status = Look.caption("", 16, 1, Look.EMBER)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	status.custom_minimum_size = Vector2(440, 0)
	status.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(status)
	s.add_child(_name_plate(s))
	s.add_child(Look.hint_bar([["ENTER / A", "SELECT"], ["ESC / B", "BACK"], ["↑ ↓", "MOVE"]], "BUILD " + Version.BUILD.to_upper()))
	return s


## Top right of the title: your name (type to change it), rank and progress to the next.
func _name_plate(screen: Control) -> Control:
	var plate := PanelContainer.new()
	plate.theme_type_variation = "Glass"
	plate.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	plate.offset_left = -360
	plate.offset_right = -40
	plate.offset_top = 40
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	plate.add_child(v)
	var who := Look.caption("PLAYER", 13, 5, Look.GOLD)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(who)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "TYPE YOUR NAME"
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(288, 44)
	v.add_child(name_edit)
	var rank := Look.caption("RANK %d  ·  %s" % [Profile.rank(), Profile.rank_name().to_upper()], 15, 3, Look.BONE)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(rank)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(288, 6)
	bar.value = Profile.rank_progress() * 100.0
	v.add_child(bar)
	# Rank can change after a match: refresh it whenever the title shows again.
	screen.visibility_changed.connect(func() -> void:
		if screen.visible:
			rank.text = "RANK %d  ·  %s" % [Profile.rank(), Profile.rank_name().to_upper()]
			bar.value = Profile.rank_progress() * 100.0)
	return plate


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
	# Halo-style match browser: a list of open matches on the left (arena picture,
	# name, arena and mode, players, ping), the picked one's details on the right,
	# and a box to type an address at the bottom.
	_header(s, "JOIN A MATCH", "PICK A MATCH, OR TYPE A FRIEND'S ADDRESS")
	var frame := Control.new()   # 1152 wide, centred, so wide screens keep it together
	frame.set_anchors_preset(Control.PRESET_CENTER_TOP)
	frame.offset_left = -576
	frame.offset_right = 576
	frame.offset_top = 0
	frame.offset_bottom = 720
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(frame)
	# Search status: spinner + how many found.
	var top := HBoxContainer.new()
	top.position = Vector2(0, 132)
	top.size = Vector2(740, 26)
	top.add_theme_constant_override("separation", 8)
	frame.add_child(top)
	top.add_child(Look.spinner(8.0))
	_find_count = Look.caption("SEARCHING", 14, 5, Look.GOLD)
	_find_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_find_count)
	# Column heads, lined up with the row contents (_match_row).
	var heads := Control.new()
	heads.position = Vector2(0, 160)
	heads.size = Vector2(740, 18)
	frame.add_child(heads)
	for h in [["MATCH", 124, HORIZONTAL_ALIGNMENT_LEFT, 300], ["PLAYERS", 520, HORIZONTAL_ALIGNMENT_CENTER, 110],
			["PING", 636, HORIZONTAL_ALIGNMENT_CENTER, 86]]:
		var l := Look.caption(h[0], 12, 4, Look.IRON.lightened(0.35))
		l.horizontal_alignment = h[2]
		l.position = Vector2(h[1], 0)
		l.size = Vector2(h[3], 18)
		heads.add_child(l)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 180)
	scroll.size = Vector2(752, 344)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	_match_list = VBoxContainer.new()
	_match_list.add_theme_constant_override("separation", 6)
	_match_list.custom_minimum_size = Vector2(740, 0)
	scroll.add_child(_match_list)
	_find_note = Look.caption("LOOKING FOR MATCHES…", 15, 1, Look.DUST, Look.sans(400))
	_find_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_find_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	_find_note.position = Vector2(4, 188)
	_find_note.size = Vector2(700, 80)
	frame.add_child(_find_note)
	frame.add_child(_build_match_details())
	# Type an address, or go back.
	var row := HBoxContainer.new()
	row.position = Vector2(0, 544)
	row.size = Vector2(1152, 52)
	row.add_theme_constant_override("separation", 10)
	frame.add_child(row)
	var ask := Look.caption("NOT LISTED?", 14, 4, Look.DUST)
	ask.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ask)
	addr_edit = LineEdit.new()
	addr_edit.placeholder_text = "TYPE AN ADDRESS (100.x.x.x)"
	addr_edit.custom_minimum_size = Vector2(330, 52)
	row.add_child(addr_edit)
	var go := _menu_button(row, "JOIN ADDRESS ▶", func() -> void:
		_hosting = false
		_join_after_pick = true
		show_screen("chars"))
	go.custom_minimum_size = Vector2(220, 52)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_menu_button(row, "BACK", func() -> void: show_screen("title")).custom_minimum_size = Vector2(160, 52)
	_footer(s, [["ENTER / A", "JOIN"], ["↑ ↓", "PICK A MATCH"], ["ESC / B", "BACK"]])
	return s


## The right-hand panel: the picked match's arena picture, story, mode, who's in it,
## ping and address, and a JOIN button. Empty list: what to do instead.
func _build_match_details() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Glass"
	card.position = Vector2(764, 132)
	card.size = Vector2(388, 392)
	card.clip_contents = true
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	_det_pic = TextureRect.new()
	_det_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_det_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_det_pic.custom_minimum_size = Vector2(356, 160)
	_det_pic.texture = load(Look.TITLE_ART) if ResourceLoader.exists(Look.TITLE_ART) else null
	v.add_child(_det_pic)
	_det_name = Look.caption("", 24, 1, Look.GOLD, Look.serif())
	_det_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_det_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_det_name.custom_minimum_size = Vector2(356, 0)
	v.add_child(_det_name)
	_det_map = Look.caption("", 14, 4, Look.BONE)
	_det_map.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(_det_map)
	_det_text = Look.caption("", 15, 0, Look.DUST, Look.sans(400))
	_det_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_det_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	_det_text.custom_minimum_size = Vector2(356, 0)
	v.add_child(_det_text)
	_det_who = Look.caption("", 14, 1, Look.BONE, Look.sans(500))
	_det_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_det_who.autowrap_mode = TextServer.AUTOWRAP_WORD
	_det_who.custom_minimum_size = Vector2(356, 0)
	v.add_child(_det_who)
	_show_match_details({})
	return card


## Fills the details panel for one match ({} = nothing picked yet).
func _show_match_details(m: Dictionary) -> void:
	if _det_name == null:
		return
	if m.is_empty():
		_det_pic.texture = load(Look.TITLE_ART) if ResourceLoader.exists(Look.TITLE_ART) else null
		_det_name.text = "FINDING MATCHES"
		_det_map.text = ""
		_det_text.text = "Matches hosted by friends, on the same Wi-Fi or over Tailscale, and on BulletMan servers show up here by themselves."
		_det_who.text = "Hosting yourself? Pick PLAY ON THIS COMPUTER on the title screen and your friends will see it here."
		return
	var path := Look.LOADING_ART % str(m.get("map", ""))
	var empty := _nobody_in(m)
	_det_pic.texture = load(path) if ResourceLoader.exists(path) and not empty else load(Look.TITLE_ART)
	_det_name.text = _match_title(m)
	_det_map.text = _arena_and_mode(m)
	_det_text.text = "Nobody's here yet. Join first and you pick the arena and the mode." if empty \
		else Flavour.blurb(str(m.get("map", "")))
	var names: Array = m.get("names", [])
	var who := "%d OF %d PLAYERS" % [m["players"], m["max"]]
	if int(m["bots"]) > 0:
		who += "  +  %d BOT%s" % [m["bots"], "" if int(m["bots"]) == 1 else "S"]
	if not names.is_empty():
		who += "\n" + ",  ".join(names)
	who += "\n" + ("IN THE LOBBY" if m["phase"] == "lobby" else "MATCH UNDER WAY: YOU JOIN MID-GAME")
	if m.get("password", false):
		who += "  ·  NEEDS A PASSWORD"
	var bits: Array[String] = []
	if int(m.get("ping", -1)) >= 0:
		bits.append("PING %d MS" % int(m["ping"]))
	if finder:
		bits.append(str(finder.address_of(m)))
	_det_who.text = who + "\n" + "  ·  ".join(bits)


## No players in it yet: the first one in picks the arena and mode, so a Join row
## shows none (Joe 2026-12-21: a server's leftover pick looked like a real choice).
func _nobody_in(m: Dictionary) -> bool:
	return int(m.get("players", 0)) <= 0


## "FOUNDRY  ·  FREE FOR ALL", or blank for a match nobody is in.
func _arena_and_mode(m: Dictionary) -> String:
	if _nobody_in(m):
		return ""
	return "%s  ·  %s" % [str(m["map_name"]).to_upper(), str(m["mode_name"]).to_upper()]


func _match_title(m: Dictionary) -> String:
	return str(m["name"]).to_upper() if m.get("dedicated", false) else "%s'S MATCH" % str(m["name"]).to_upper()


## A small coloured tag on a row ("SERVER", "FRIEND", "LOCKED").
func _tag(text: String, colour: Color) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(colour, 0.18)
	sb.border_color = Color(colour, 0.8)
	sb.set_border_width_all(1)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Look.caption(text, 11, 2, colour, Look.sans(700))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


## Pick a match from the list: fill in its address, then pick a fighter and join.
## (A password match: m["password"] is true; the server asks for it after we connect.)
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
	_ping_rows.clear()
	var list: Array = finder.sorted_matches()
	var refocus: Button = null
	for m in list:
		var b := _match_row(m)
		_match_list.add_child(b)
		if str(b.get_meta("match_token")) == had_focus:
			refocus = b
	_find_note.visible = list.is_empty()
	if list.is_empty():
		_find_count.text = "SEARCHING"
		_find_note.text = "No open matches yet. When a friend hosts, or a server is up, it shows up here by itself."
		if not finder.tailscale_found:
			_find_note.text += "\n\nPlaying over the internet? Type your friend's address once below: after that they're remembered."
		_show_match_details({})
	else:
		var open := list.filter(func(m: Dictionary) -> bool: return m["same_build"] and int(m["players"]) < int(m["max"])).size()
		_find_count.text = "SEARCHING  ·  %d MATCH%s  ·  %d OPEN" % [list.size(), "" if list.size() == 1 else "ES", open]
	if refocus:
		refocus.call_deferred("grab_focus")
	elif was_empty and not list.is_empty() and is_showing("join") and focused != addr_edit:
		_match_list.get_child(0).call_deferred("grab_focus")   # the first match found: ready to pick
		_show_match_details(list[0])
	elif had_focus != "" and is_showing("join"):
		var first := _first_button(_screens["join"])
		if first:
			first.call_deferred("grab_focus")


func _match_row(m: Dictionary) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Row"
	b.custom_minimum_size = Vector2(740, 64)
	b.set_meta("match_token", "%s:%d" % [m["ip"], m["port"]])
	var full: bool = int(m["players"]) >= int(m["max"])
	var ok: bool = m["same_build"] and not full
	b.disabled = not ok
	var dim := func(c: Color) -> Color: return c if ok else Look.IRON.lightened(0.15)
	# Arena picture.
	var pic := TextureRect.new()
	var path := Look.LOADING_ART % str(m.get("map", ""))
	pic.texture = load(path) if ResourceLoader.exists(path) and not _nobody_in(m) else \
		(load(Look.TITLE_ART) if ResourceLoader.exists(Look.TITLE_ART) else null)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.position = Vector2(6, 5)
	pic.size = Vector2(104, 54)
	pic.modulate = Color.WHITE if ok else Color(0.4, 0.4, 0.4)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	# Name and tags, then arena and mode.
	var mid := VBoxContainer.new()
	mid.position = Vector2(124, 6)
	mid.size = Vector2(390, 52)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 1)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(mid)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(line)
	var title := Look.caption(_match_title(m), 19, 1, dim.call(Look.BONE), Look.serif())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.add_child(title)
	line.add_child(_tag("SERVER" if m.get("dedicated", false) else "FRIEND", dim.call(Look.GOLD if m.get("dedicated", false) else Color("8fb8d8"))))
	if m.get("password", false):
		line.add_child(_tag("LOCKED", dim.call(Look.EMBER)))
	var sub := _arena_and_mode(m)
	var info := Look.caption(sub, 13, 2, dim.call(Look.DUST))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	mid.add_child(info)
	# Players: count, a pip per slot, and the state underneath.
	var pl := VBoxContainer.new()
	pl.position = Vector2(520, 6)
	pl.size = Vector2(110, 52)
	pl.alignment = BoxContainer.ALIGNMENT_CENTER
	pl.add_theme_constant_override("separation", 2)
	pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pl)
	var count := Look.caption("%d / %d" % [m["players"], m["max"]], 20, 2, dim.call(Look.GOLD), Look.serif())
	pl.add_child(count)
	var pips := Control.new()
	pips.custom_minimum_size = Vector2(110, 5)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var humans := int(m["players"])
	var bots := int(m["bots"])
	var slots := maxi(int(m["max"]), 1)
	pips.draw.connect(func() -> void:
		var w := 110.0 / slots
		for i in slots:
			var c := Color(Look.IRON, 0.8)
			if i < humans:
				c = dim.call(Look.GOLD)
			elif i < humans + bots:
				c = dim.call(Color(Look.DUST, 0.55))
			pips.draw_rect(Rect2(i * w + 1, 0, w - 2, 4), c))
	pl.add_child(pips)
	var state := "IN LOBBY" if m["phase"] == "lobby" else "MATCH ON"
	var state_col: Color = Look.DUST if m["phase"] == "lobby" else Look.GOLD
	if full:
		state = "FULL"
		state_col = Look.EMBER
	elif not m["same_build"]:
		state = "OLD VERSION"
		state_col = Look.EMBER
	pl.add_child(Look.caption(state, 11, 3, state_col))
	# Ping: four bars and the number.
	var pg := VBoxContainer.new()
	pg.position = Vector2(636, 6)
	pg.size = Vector2(86, 52)
	pg.alignment = BoxContainer.ALIGNMENT_CENTER
	pg.add_theme_constant_override("separation", 2)
	pg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pg)
	var bars := Control.new()
	bars.custom_minimum_size = Vector2(86, 16)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.set_meta("ping", int(m.get("ping", -1)))
	bars.draw.connect(func() -> void:
		var ms := int(bars.get_meta("ping", -1))
		var lit := 0 if ms < 0 else (4 if ms < 50 else (3 if ms < 100 else (2 if ms < 180 else 1)))
		var col: Color = [Look.EMBER, Look.EMBER, Color("d8b84a"), Color("9cc85a"), Color("6fcf6a")][lit]
		for i in 4:
			var h := 4.0 + i * 4.0
			bars.draw_rect(Rect2(31 + i * 6, 16 - h, 4, h), dim.call(col) if i < lit else Color(Look.IRON, 0.9)))
	pg.add_child(bars)
	var ms_label := Look.caption(_ping_text(int(m.get("ping", -1))), 11, 2, dim.call(Look.DUST))
	pg.add_child(ms_label)
	_ping_rows[b.get_meta("match_token")] = [bars, ms_label]
	for c in [title, info, count, ms_label]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not m["same_build"]:
		b.tooltip_text = "This match is on a different copy of BulletMan. You both need the same, latest download."
	var addr: String = finder.address_of(m)
	b.pressed.connect(func() -> void: _pick_match(m, addr))
	b.focus_entered.connect(func() -> void: _show_match_details(m))
	_wire_sounds(b)
	buttons.append(b)
	return b


static func _ping_text(ms: int) -> String:
	return "— MS" if ms < 0 else "%d MS" % ms


## Join screen: ping changes every ask, so update the bars in place (no redraw of the list).
func _update_pings() -> void:
	if finder == null or _ping_rows.is_empty():
		return
	for m in finder.sorted_matches():
		var key := "%s:%d" % [m["ip"], m["port"]]
		if _ping_rows.has(key):
			var bars: Control = _ping_rows[key][0]
			var ms := int(m.get("ping", -1))
			if int(bars.get_meta("ping", -1)) != ms:
				bars.set_meta("ping", ms)
				bars.queue_redraw()
				(_ping_rows[key][1] as Label).text = _ping_text(ms)


func _process(delta: float) -> void:
	_ping_t -= delta
	if _ping_t <= 0.0:
		_ping_t = 0.5
		if is_showing("join"):
			_update_pings()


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
	_footer(s, [["ARROWS / D-PAD", "PICK"], ["DRAG / RIGHT STICK", "SPIN"], ["ENTER / A", "LOCK IN"], ["ESC / B", "BACK"]])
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
	_footer(s, [["ARROWS / D-PAD", "PICK"], ["DRAG / RIGHT STICK", "SPIN"], ["ENTER / A", "LOCK IN"], ["ESC / B", "BACK"]])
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
	# Halo 3 / Reach loading: the arena's picture fills the screen and slowly pushes
	# in; its name, a line about it and the match rules sit bottom left, a tip that
	# changes every few seconds bottom right, and a slim bar runs along the bottom.
	_loading_art = Look.arena_card()   # drawn stand-in for an arena with no picture
	_loading_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.add_child(_loading_art)
	_loading_bg = TextureRect.new()
	_loading_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_loading_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_loading_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_bg.modulate = Color(0.86, 0.84, 0.82)
	_loading_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(_loading_bg)
	_loading_bg.ready.connect(func() -> void: Look.drift(_loading_bg, 24.0, 1.08))
	_loading_pic = _loading_bg   # older callers: the picture and the background are one now
	s.add_child(Look.side_shade(1, 0.94, 0.55))
	s.add_child(Look.side_shade(0, 0.55, 0.45))
	var info := VBoxContainer.new()
	info.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info.offset_left = 64
	info.offset_top = -300
	info.offset_right = 64 + 680
	info.offset_bottom = -112
	info.alignment = BoxContainer.ALIGNMENT_END
	info.add_theme_constant_override("separation", 4)
	s.add_child(info)
	_loading_arena = Look.caption("", 15, 8, Look.GOLD)
	_loading_arena.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(_loading_arena)
	_loading_title = Look.heading("", 72)
	_loading_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(_loading_title)
	_loading_blurb = Look.caption("", 19, 0, Look.BONE, Look.sans(400))
	_loading_blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_loading_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD
	_loading_blurb.custom_minimum_size = Vector2(620, 0)
	info.add_child(_loading_blurb)
	_loading_rule = Look.caption("", 16, 4, Look.GOLD)
	_loading_rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(_loading_rule)
	# The tip, in a glass box bottom right.
	var tip_box := PanelContainer.new()
	tip_box.theme_type_variation = "Glass"
	tip_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	tip_box.offset_left = -440
	tip_box.offset_right = -64
	tip_box.offset_top = -196
	tip_box.offset_bottom = -104
	s.add_child(tip_box)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tip_box.add_child(tv)
	var tip_head := Look.caption("TIP", 13, 6, Look.GOLD)
	tip_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tv.add_child(tip_head)
	_loading_tip = Look.caption("", 17, 0, Look.BONE, Look.sans(400))
	_loading_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_loading_tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	_loading_tip.custom_minimum_size = Vector2(340, 0)
	tv.add_child(_loading_tip)
	_tip_i = randi() % Flavour.TIPS.size()
	_loading_tip.text = Flavour.tip(_tip_i)
	# Status line, spinner and bar along the bottom.
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 64
	row.offset_right = -64
	row.offset_top = -82
	row.offset_bottom = -54
	row.add_theme_constant_override("separation", 10)
	s.add_child(row)
	row.add_child(Look.spinner(10.0))
	_loading_note = Look.caption("PREPARE TO FIGHT", 15, 6, Look.DUST)
	_loading_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_loading_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loading_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_loading_note)
	_loading_pct = Look.caption("0%", 15, 3, Look.GOLD)
	_loading_pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_loading_pct)
	_loading_bar = ProgressBar.new()
	_loading_bar.show_percentage = false
	_loading_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_loading_bar.offset_left = 64
	_loading_bar.offset_right = -64
	_loading_bar.offset_top = -46
	_loading_bar.offset_bottom = -40
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.1, 0.08, 0.06, 0.8)
	track.border_color = Color(Look.GOLD, 0.25)
	track.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Look.GOLD
	fill.shadow_color = Color(1.0, 0.55, 0.12, 0.5)
	fill.shadow_size = 6
	_loading_bar.add_theme_stylebox_override("background", track)
	_loading_bar.add_theme_stylebox_override("fill", fill)
	_loading_bar.value_changed.connect(func(v: float) -> void: _loading_pct.text = "%d%%" % roundi(v))
	s.add_child(_loading_bar)
	# A new tip every few seconds while loading (a dedicated reconnect can take a while).
	var t := Timer.new()
	t.wait_time = 7.0
	t.autostart = true
	t.timeout.connect(func() -> void:
		if not s.is_visible_in_tree():
			return
		_tip_i += 1
		var tw := _loading_tip.create_tween()
		tw.tween_property(_loading_tip, "modulate:a", 0.0, 0.25)
		tw.tween_callback(func() -> void: _loading_tip.text = Flavour.tip(_tip_i))
		tw.tween_property(_loading_tip, "modulate:a", 1.0, 0.35))
	s.add_child(t)
	_clear_loading_map()
	return s


## No arena yet (connecting): the title picture, no name.
func _clear_loading_map() -> void:
	_loading_title.text = ""
	_loading_arena.text = ""
	_loading_blurb.text = ""
	_loading_rule.text = ""
	_loading_bg.texture = load(Look.TITLE_ART) if ResourceLoader.exists(Look.TITLE_ART) else null
	_loading_art.visible = false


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


## The Halo-style hint strip along the bottom: [["ENTER / A", "SELECT"], ...].
func _footer(s: Control, entries: Array, right := "") -> void:
	s.add_child(Look.hint_bar(entries, right))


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
