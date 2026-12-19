extends Control
## Profile & Hats: your rank and XP, lifetime stats, favourite weapon, medal
## collection, and the hat rack. Everything is saved on this computer
## (scripts/profile.gd). Picking an unlocked hat wears it straight away; locked
## hats can be tried on in the preview and say how to earn them.

signal closed

const Look := preload("res://scripts/ui/menu_look.gd")
const Stage := preload("res://scripts/ui/char_stage.gd")
const Profile := preload("res://scripts/profile.gd")
const Hats := preload("res://scripts/art/hats.gd")
const Weapons := preload("res://scripts/weapons.gd")

const OTHER_KILLS := {"melee": "Melee", "grenade": "Frag Grenade", "sticky": "Sticky Grenade",
	"prox": "Proximity Mine", "remote": "Remote Mine", "other": "Other"}

var button_hook: Callable          # menu.gd: click/tick sounds on our buttons
var _stage: Control
var _builder: Callable            # makes your fighter model
var _hat_buttons: Dictionary = {}  # hat id -> Button
var _hat_name: Label
var _hat_note: Label
var _rank_big: Label
var _rank_name: Label
var _xp_bar: ProgressBar
var _xp_note: Label
var _stats: GridContainer
var _medals: HFlowContainer
var _medal_head: Label
var _wear: Button
var _preview := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var head := VBoxContainer.new()
	head.set_anchors_preset(Control.PRESET_CENTER_TOP)
	head.grow_horizontal = Control.GROW_DIRECTION_BOTH
	head.offset_top = 18
	head.add_theme_constant_override("separation", 2)
	add_child(head)
	head.add_child(Look.heading("PROFILE & HATS", 50))
	head.add_child(Look.caption("SAVED ON THIS COMPUTER  ·  PLAY MATCHES TO RANK UP AND EARN HATS", 14, 6))

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 36
	row.offset_right = -36
	row.offset_top = 112
	row.offset_bottom = -52
	row.add_theme_constant_override("separation", 16)
	add_child(row)

	# Left: you, in your hat, on the turning plinth.
	var left := _card(row, 320)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	left.add_child(lv)
	_stage = Stage.new()
	_stage.custom_minimum_size = Vector2(300, 300)
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_stage)
	_hat_name = Look.heading("", 26)
	lv.add_child(_hat_name)
	_hat_note = Look.caption("", 13, 3, Look.DUST)
	lv.add_child(_hat_note)

	# Middle: the hat rack.
	var mid := _card(row, 330)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 3)
	mid.add_child(mv)
	var hl := Look.caption("HAT RACK", 15, 5, Look.GOLD)
	mv.add_child(hl)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	mv.add_child(grid)
	for id in Hats.IDS:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(155, 40)
		b.add_theme_font_size_override("font_size", 14)
		b.clip_text = true
		var hid: String = id
		b.pressed.connect(func() -> void: _try(hid, true))
		b.focus_entered.connect(func() -> void: _try(hid, false))
		if button_hook.is_valid():
			button_hook.call(b)
		grid.add_child(b)
		_hat_buttons[id] = b
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(314, 40)
	back.pressed.connect(close)
	if button_hook.is_valid():
		button_hook.call(back)
	mv.add_child(back)

	# Right: rank, XP, stats, medals.
	var right := _card(row, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right.add_child(rv)
	var rank_row := HBoxContainer.new()
	rank_row.add_theme_constant_override("separation", 14)
	rv.add_child(rank_row)
	_rank_big = Look.heading("1", 64)
	_rank_big.custom_minimum_size = Vector2(90, 0)
	rank_row.add_child(_rank_big)
	var rcol := VBoxContainer.new()
	rcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rcol.alignment = BoxContainer.ALIGNMENT_CENTER
	rank_row.add_child(rcol)
	_rank_name = Look.heading("", 28)
	_rank_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rcol.add_child(_rank_name)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 14)
	_xp_bar.show_percentage = false
	rcol.add_child(_xp_bar)
	_xp_note = Look.caption("", 12, 3)
	_xp_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rcol.add_child(_xp_note)
	rv.add_child(_rule())
	_stats = GridContainer.new()
	_stats.columns = 4
	_stats.add_theme_constant_override("h_separation", 12)
	_stats.add_theme_constant_override("v_separation", 2)
	rv.add_child(_stats)
	rv.add_child(_rule())
	_medal_head = Look.caption("MEDAL COLLECTION", 14, 5, Look.GOLD)
	_medal_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rv.add_child(_medal_head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	rv.add_child(scroll)
	_medals = HFlowContainer.new()
	_medals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_medals.add_theme_constant_override("h_separation", 6)
	_medals.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_medals)

	var foot := Look.caption("ARROWS / D-PAD TO BROWSE  ·  ENTER / A TO WEAR  ·  DRAG OR RIGHT STICK TO SPIN  ·  ESC / B BACK", 14, 4)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 40
	foot.offset_top = -36
	add_child(foot)


## menu.gd: this screen was shown (on) or hidden. builder() makes your picked fighter.
func shown(on: bool, builder: Callable) -> void:
	_stage.set_spinning(on)
	if not on:
		return
	_builder = builder
	refresh()
	_preview = ""
	_try(Profile.hat(), false)


## The button to focus when the screen opens: the hat you're wearing.
func focus_button() -> Button:
	return _hat_buttons.get(Profile.hat())


func close() -> void:
	closed.emit()


func refresh() -> void:
	for id in _hat_buttons:
		var b: Button = _hat_buttons[id]
		var have := Profile.has_hat(id)
		b.text = str(Hats.NAMES[id]).to_upper().replace("REALLY BIG ", "BIG ")
		b.set_pressed_no_signal(id == Profile.hat())
		b.modulate = Color.WHITE if have else Color(1, 1, 1, 0.4)
		b.tooltip_text = "" if have else Profile.unlock_text(id)
	var r := Profile.rank()
	_rank_big.text = str(r)
	_rank_name.text = "RANK %d  ·  %s" % [r, Profile.rank_name(r).to_upper()]
	_xp_bar.value = Profile.rank_progress() * 100.0
	_xp_note.text = "%d XP  ·  %d MORE FOR RANK %d (%s)" % [Profile.xp(), Profile.xp_to_next(), r + 1, Profile.rank_name(r + 1).to_upper()]
	for c in _stats.get_children():
		c.queue_free()
	var k := Profile.stat("kills")
	var d := Profile.stat("deaths")
	var shots := Profile.stat("shots")
	var fav := Profile.favourite_weapon()
	var fav_name := "-"
	if fav != "":
		fav_name = OTHER_KILLS.get(fav, Weapons.def(fav).get("name", fav) if Weapons.has(fav) else fav.capitalize())
		fav_name += "  (%d)" % int(Profile.data()["weapons"].get(fav, 0))
	var rows := [
		["KILLS", str(k)], ["DEATHS", str(d)],
		["K/D", "%.2f" % (float(k) / maxi(d, 1))], ["ASSISTS", str(Profile.stat("assists"))],
		["MATCHES", str(Profile.stat("matches"))], ["WINS", str(Profile.stat("wins"))],
		["HEADSHOTS", str(Profile.stat("headshots"))], ["MELEE KILLS", str(Profile.stat("melee_kills"))],
		["BEST SPREE", str(Profile.stat("best_spree"))], ["ACCURACY", "-" if shots == 0 else "%d%%" % roundi(100.0 * Profile.stat("hits") / shots)],
		["FAVOURITE", fav_name], ["", ""],
	]
	for pair in rows:
		var a := Look.caption(pair[0], 12, 3, Look.DUST)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		a.custom_minimum_size = Vector2(96, 0)
		_stats.add_child(a)
		var v := Look.caption(pair[1], 17, 1, Look.BONE, Look.serif())
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.custom_minimum_size = Vector2(100, 0)
		_stats.add_child(v)
	for c in _medals.get_children():
		c.queue_free()
	var mc: Dictionary = Profile.medals()
	var names := mc.keys()
	names.sort_custom(func(a, b) -> bool: return int(mc[a]) > int(mc[b]))
	var total := 0
	for m in names:
		total += int(mc[m])
	_medal_head.text = "MEDAL COLLECTION  ·  %d KINDS  ·  %d IN ALL" % [names.size(), total]
	if names.is_empty():
		var none := Look.caption("NO MEDALS YET. GO WIN SOME.", 14, 2, Look.DUST)
		_medals.add_child(none)
	for m in names:
		_medals.add_child(_chip(str(m), int(mc[m])))


## Shows hat id on your fighter; wear = also put it on for real (if unlocked).
func _try(id: String, wear: bool) -> void:
	if wear and Profile.has_hat(id):
		Profile.set_hat(id)
		refresh()
	if id != _preview and _builder.is_valid():
		_preview = id
		var m: Node3D = _builder.call()
		Hats.put_on(m, id)
		_stage.setup(m, false)
	_hat_name.text = str(Hats.NAMES.get(id, "")).to_upper()
	if not Profile.has_hat(id):
		_hat_note.text = "LOCKED  ·  " + Profile.unlock_text(id)
		_hat_note.add_theme_color_override("font_color", Look.EMBER)
	elif id == Profile.hat():
		_hat_note.text = "WEARING IT ✓"
		_hat_note.add_theme_color_override("font_color", Color("8fd07a"))
	else:
		_hat_note.text = "PRESS ENTER TO WEAR IT"
		_hat_note.add_theme_color_override("font_color", Look.DUST)


func _card(parent: Control, w: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	if w > 0:
		p.custom_minimum_size = Vector2(w, 0)
	parent.add_child(p)
	return p


func _rule() -> Control:
	var c := ColorRect.new()
	c.color = Color(Look.GOLD_DARK, 0.7)
	c.custom_minimum_size = Vector2(0, 2)
	return c


func _chip(medal: String, n: int) -> Control:
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.13, 0.06, 0.95)
	sb.border_color = Look.GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", sb)
	chip.add_child(Look.caption("★ " + medal.to_upper() + ("  ×%d" % n if n > 1 else ""), 12, 2, Look.BONE))
	return chip
