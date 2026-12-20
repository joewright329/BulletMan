extends VBoxContainer
## Controls screen contents: every action with two key slots and a controller
## button. Click a slot (or pick it with the controller), then press a key,
## mouse button or controller button. Esc or Start cancels, Delete clears the
## slot. Also mouse speed and invert look, controller look speed, invert look,
## aim assist and rumble, and a reset button. Used on the title menu's CONTROLS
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
var _zoom_toggle: CheckButton
var _pad_sens: HSlider
var _pad_sens_label: Label
var _pad_invert: CheckButton
var _assist: CheckButton
var _rumble: CheckButton


func _ready() -> void:
	theme = Look.make_theme()
	add_theme_constant_override("separation", 10)
	var help := Look.caption("PICK A SLOT, THEN PRESS THE NEW KEY, MOUSE BUTTON OR CONTROLLER BUTTON.   ESC / START CANCELS  ·  DELETE CLEARS", 13, 2, Look.DUST)
	add_child(help)
	var stick_help := Look.caption("CONTROLLER: LEFT STICK MOVES, RIGHT STICK LOOKS, START PAUSES", 13, 2, Look.DUST)
	add_child(stick_help)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(900, 290)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	for head in ["", "KEY", "SPARE KEY", "CONTROLLER"]:
		var hl := Look.caption(head, 12, 2, Look.DUST)
		grid.add_child(hl)
	for a in Keybinds.ACTIONS:
		var name_l := Look.caption(String(a[1]).to_upper(), 15, 2, Look.BONE)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_l.custom_minimum_size = Vector2(340, 0)
		grid.add_child(name_l)
		for slot in 3:   # 0 and 1: keys, 2: controller
			var b := Button.new()
			b.custom_minimum_size = Vector2(170, 34)
			b.add_theme_font_size_override("font_size", 17)
			for st in ["normal", "hover", "pressed", "focus", "disabled"]:
				var sb: StyleBox = b.get_theme_stylebox(st)
				if sb:
					var c := sb.duplicate()
					c.content_margin_top = 3
					c.content_margin_bottom = 3
					b.add_theme_stylebox_override(st, c)
			b.add_theme_color_override("font_focus_color", Look.GOLD)
			if slot == 2 and str(a[0]).begins_with("move_"):
				b.disabled = true   # the left stick moves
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
	_invert.toggled.connect(func(on: bool) -> void:
		Keybinds.invert_y = on
		Keybinds.save())
	mouse_row.add_child(_invert)
	_zoom_toggle = CheckButton.new()
	_zoom_toggle.text = "CLICK TO ZOOM (OFF = HOLD)"
	_zoom_toggle.tooltip_text = "On: click zoom once to scope in, again to come out. Off: hold the zoom button."
	_zoom_toggle.toggled.connect(func(on: bool) -> void:
		Keybinds.zoom_toggle = on
		Keybinds.save())
	mouse_row.add_child(_zoom_toggle)

	# Controller: look speed, invert, aim assist, rumble.
	var pad_row := HBoxContainer.new()
	pad_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pad_row.add_theme_constant_override("separation", 14)
	add_child(pad_row)
	_pad_sens_label = Look.caption("", 15, 2, Look.BONE)
	_pad_sens_label.custom_minimum_size = Vector2(230, 0)
	pad_row.add_child(_pad_sens_label)
	_pad_sens = HSlider.new()
	_pad_sens.min_value = 0.25
	_pad_sens.max_value = 3.0
	_pad_sens.step = 0.05
	_pad_sens.custom_minimum_size = Vector2(200, 24)
	_pad_sens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pad_sens.value_changed.connect(func(v: float) -> void:
		Keybinds.pad_sensitivity = v
		Keybinds.save()
		_refresh())
	pad_row.add_child(_pad_sens)
	_pad_invert = _toggle(pad_row, "INVERT", func(on: bool) -> void: Keybinds.pad_invert_y = on)
	_assist = _toggle(pad_row, "AIM ASSIST", func(on: bool) -> void: Keybinds.aim_assist = on)
	_rumble = _toggle(pad_row, "RUMBLE", func(on: bool) -> void: Keybinds.pad_vibration = on)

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


func _toggle(row: Control, text: String, set_value: Callable) -> CheckButton:
	var t := CheckButton.new()
	t.text = text
	t.toggled.connect(func(on: bool) -> void:
		set_value.call(on)
		Keybinds.save())
	row.add_child(t)
	return t


func _refresh() -> void:
	for key in _slot_buttons.keys():
		var parts: PackedStringArray = key.split(":")
		var b: Button = _slot_buttons[key]
		var slot := int(parts[1])
		if parts[0] == _waiting_action and slot == _waiting_slot:
			b.text = "PRESS A BUTTON…" if slot == 2 else "PRESS A KEY…"
		elif slot == 2:
			b.text = "LEFT STICK" if parts[0].begins_with("move_") \
				else Keybinds.pad_text(str(Keybinds.pad_bindings.get(parts[0], ""))).to_upper()
		else:
			b.text = Keybinds.text_of(str(Keybinds.bindings.get(parts[0], ["", ""])[slot])).to_upper()
	_sens.set_value_no_signal(Keybinds.sensitivity)
	_sens_label.text = "MOUSE SPEED  %d%%" % roundi(Keybinds.sensitivity * 100.0)
	_invert.set_pressed_no_signal(Keybinds.invert_y)
	_zoom_toggle.set_pressed_no_signal(Keybinds.zoom_toggle)
	_pad_sens.set_value_no_signal(Keybinds.pad_sensitivity)
	_pad_sens_label.text = "CONTROLLER LOOK  %d%%" % roundi(Keybinds.pad_sensitivity * 100.0)
	_pad_invert.set_pressed_no_signal(Keybinds.pad_invert_y)
	_assist.set_pressed_no_signal(Keybinds.aim_assist)
	_rumble.set_pressed_no_signal(Keybinds.pad_vibration)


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
	var is_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if Time.get_ticks_msec() / 1000.0 < _listen_from:
		if event is InputEventMouseButton or is_pad:
			get_viewport().set_input_as_handled()  # not the press that opened it
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_ESCAPE:
			_stop_listening()
			return
		if event.physical_keycode == KEY_DELETE:
			if _waiting_slot == 2:
				Keybinds.bind_pad(_waiting_action, "")
			else:
				Keybinds.bind(_waiting_action, _waiting_slot, "")
			_stop_listening()
			return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		get_viewport().set_input_as_handled()
		_stop_listening()
		return
	var action := _waiting_action
	if _waiting_slot == 2:
		# Controller slot: only controller buttons and triggers count.
		if is_pad or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		var pcode := Keybinds.pad_code_of(event)
		if pcode == "":
			if event is InputEventKey and event.pressed:
				_note.text = "PRESS A BUTTON OR TRIGGER ON THE CONTROLLER (ESC CANCELS)."
			return
		var moved_pad := Keybinds.bind_pad(action, pcode)
		_note.text = ("%s WAS ON %s: MOVED HERE." % [Keybinds.pad_text(pcode).to_upper(), moved_pad.to_upper()]) if moved_pad != "" else ""
		_stop_listening()
		_refocus(action, 2)
		return
	if is_pad:
		get_viewport().set_input_as_handled()   # a key slot: the controller can't fill it
		if Keybinds.pad_code_of(event) != "":
			_note.text = "THAT IS A KEYBOARD SLOT: PICK THE CONTROLLER COLUMN FOR BUTTONS."
		return
	var code := Keybinds.code_of(event)
	if code == "":
		if event is InputEventKey and event.pressed and int(event.physical_keycode) in Keybinds.RESERVED:
			_note.text = "THAT KEY IS TAKEN BY THE GAME (ESC PAUSES, F8 IS MUSIC, F3 IS THE FRAME COUNTER)."
		return
	get_viewport().set_input_as_handled()
	var moved := Keybinds.bind(action, _waiting_slot, code)
	_note.text = ("%s WAS ON %s: MOVED HERE." % [Keybinds.text_of(code).to_upper(), moved.to_upper()]) if moved != "" else ""
	var slot := _waiting_slot
	_stop_listening()
	_refocus(action, slot)


## Keep the controller's cursor on the slot just changed.
func _refocus(action: String, slot: int) -> void:
	var b: Button = _slot_buttons.get("%s:%d" % [action, slot])
	if b and b.focus_mode != Control.FOCUS_NONE:
		b.grab_focus.call_deferred()
