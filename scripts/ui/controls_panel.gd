extends VBoxContainer
## Controls screen contents: every action with two key slots. Click a slot, then
## press a key or mouse button. Esc cancels, Delete clears the slot. Also mouse
## speed, invert look, and a reset button. Used on the title menu's CONTROLS
## screen and from the pause menu. Changes save straight away.

const Look := preload("res://scripts/ui/menu_look.gd")
const Keybinds := preload("res://scripts/keybinds.gd")

signal closed   # the Back button (the owner decides what that means)

var show_back := true
var _waiting_action := ""
var _waiting_slot := -1
var _listen_from := 0.0
var _slot_buttons: Dictionary = {}   # "action:slot" -> Button
var _note: Label
var _sens: HSlider
var _sens_label: Label
var _invert: CheckButton


func _ready() -> void:
	theme = Look.make_theme()
	add_theme_constant_override("separation", 10)
	var help := Look.caption("CLICK A KEY TO CHANGE IT, THEN PRESS THE NEW KEY OR MOUSE BUTTON.   ESC CANCELS  ·  DELETE CLEARS", 13, 2, Look.DUST)
	add_child(help)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	for a in Keybinds.ACTIONS:
		var name_l := Look.caption(String(a[1]).to_upper(), 15, 2, Look.BONE)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_l.custom_minimum_size = Vector2(360, 0)
		grid.add_child(name_l)
		for slot in 2:
			var b := Button.new()
			b.custom_minimum_size = Vector2(170, 34)
			b.add_theme_font_size_override("font_size", 17)
			for st in ["normal", "hover", "pressed", "focus"]:
				var sb: StyleBox = b.get_theme_stylebox(st)
				if sb:
					var c := sb.duplicate()
					c.content_margin_top = 3
					c.content_margin_bottom = 3
					b.add_theme_stylebox_override(st, c)
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(_start_listening.bind(a[0], slot))
			grid.add_child(b)
			_slot_buttons["%s:%d" % [a[0], slot]] = b

	var mouse_row := HBoxContainer.new()
	mouse_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_row.add_theme_constant_override("separation", 14)
	add_child(mouse_row)
	_sens_label = Look.caption("", 15, 2, Look.BONE)
	_sens_label.custom_minimum_size = Vector2(230, 0)
	mouse_row.add_child(_sens_label)
	_sens = HSlider.new()
	_sens.min_value = 0.25
	_sens.max_value = 3.0
	_sens.step = 0.05
	_sens.custom_minimum_size = Vector2(240, 24)
	_sens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sens.value_changed.connect(func(v: float) -> void:
		Keybinds.sensitivity = v
		Keybinds.save()
		_refresh())
	mouse_row.add_child(_sens)
	_invert = CheckButton.new()
	_invert.text = "INVERT LOOK"
	_invert.focus_mode = Control.FOCUS_NONE
	_invert.toggled.connect(func(on: bool) -> void:
		Keybinds.invert_y = on
		Keybinds.save())
	mouse_row.add_child(_invert)

	_note = Look.caption("", 14, 2, Look.EMBER)
	add_child(_note)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	add_child(buttons)
	var reset := Button.new()
	reset.text = "RESET TO DEFAULTS"
	reset.custom_minimum_size = Vector2(260, 44)
	reset.pressed.connect(func() -> void:
		_stop_listening()
		Keybinds.reset_defaults()
		_note.text = "BACK TO THE STANDARD CONTROLS."
		_refresh())
	buttons.add_child(reset)
	if show_back:
		var back := Button.new()
		back.text = "BACK"
		back.custom_minimum_size = Vector2(260, 44)
		back.pressed.connect(func() -> void:
			_stop_listening()
			closed.emit())
		buttons.add_child(back)
	_refresh()


func _refresh() -> void:
	for key in _slot_buttons.keys():
		var parts: PackedStringArray = key.split(":")
		var b: Button = _slot_buttons[key]
		if parts[0] == _waiting_action and int(parts[1]) == _waiting_slot:
			b.text = "PRESS A KEY…"
		else:
			b.text = Keybinds.text_of(str(Keybinds.bindings.get(parts[0], ["", ""])[int(parts[1])])).to_upper()
	_sens.set_value_no_signal(Keybinds.sensitivity)
	_sens_label.text = "MOUSE SPEED  %d%%" % roundi(Keybinds.sensitivity * 100.0)
	_invert.set_pressed_no_signal(Keybinds.invert_y)


func _start_listening(action: String, slot: int) -> void:
	_waiting_action = action
	_waiting_slot = slot
	_listen_from = Time.get_ticks_msec() / 1000.0 + 0.15  # not the click that opened it
	_note.text = ""
	_refresh()


func _stop_listening() -> void:
	_waiting_action = ""
	_waiting_slot = -1
	_refresh()


func is_listening() -> bool:
	return _waiting_action != ""


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not is_visible_in_tree():
		return
	if Time.get_ticks_msec() / 1000.0 < _listen_from:
		if event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_ESCAPE:
			_stop_listening()
			return
		if event.physical_keycode == KEY_DELETE:
			Keybinds.bind(_waiting_action, _waiting_slot, "")
			_stop_listening()
			return
	var code := Keybinds.code_of(event)
	if code == "":
		if event is InputEventKey and event.pressed and int(event.physical_keycode) in Keybinds.RESERVED:
			_note.text = "THAT KEY IS TAKEN BY THE GAME (ESC PAUSES, F8 IS MUSIC, F3 IS THE FRAME COUNTER)."
		return
	get_viewport().set_input_as_handled()
	var action := _waiting_action
	var moved := Keybinds.bind(action, _waiting_slot, code)
	_note.text = ("%s WAS ON %s: MOVED HERE." % [Keybinds.text_of(code).to_upper(), moved.to_upper()]) if moved != "" else ""
	_stop_listening()
