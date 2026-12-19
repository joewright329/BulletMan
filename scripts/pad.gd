extends Node
## Game controllers (Xbox, PlayStation and most others, wired or Bluetooth).
## Autoload "Pad". Knows whether the player last used a controller or the
## keyboard and mouse (on-screen hints and aim assist follow it), reads the
## right stick for looking, lets the controller drive every menu, and rumbles.

const Keybinds := preload("res://scripts/keybinds.gd")

signal device_changed(using_pad: bool)

const STICK_DEADZONE := 0.14
const LOOK_YAW := 3.4      # radians a second at full tilt, speed 100%
const LOOK_PITCH := 2.3
const TURN_BOOST := 1.7    # holding the stick right over speeds the turn up to this
const TURN_BOOST_TIME := 0.35

var using_pad := false
var test_stick := {}   # testing (tools/pad_test.gd): pretend stick positions, "left"/"right" -> Vector2
var _boost_t := 0.0
var _focus_wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(func(_dev: int, connected: bool) -> void:
		if connected:
			_set_using(true))
	Net.damage_taken.connect(func(_from: Vector3) -> void: rumble(0.35, 0.6, 0.18))


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_set_using(true)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.45:
		_set_using(true)
	elif (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed):
		_set_using(false)
	elif event is InputEventMouseMotion and event.relative.length() > 6.0:
		_set_using(false)
	# A controller in a menu with nothing picked yet: pick the first button.
	if using_pad and (event is InputEventJoypadButton or event is InputEventJoypadMotion) \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _has_focus():
		var first := first_focusable(get_tree().root)
		if first:
			first.grab_focus()
			if event.is_action_pressed("ui_accept"):
				get_viewport().set_input_as_handled()  # the first press only picks


func _process(delta: float) -> void:
	# A menu that just opened: put the controller's cursor on it.
	_focus_wait -= delta
	if using_pad and _focus_wait <= 0.0:
		_focus_wait = 0.25
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _has_focus():
			var first := first_focusable(get_tree().root)
			if first:
				first.grab_focus()


func _set_using(pad: bool) -> void:
	if pad != using_pad:
		using_pad = pad
		Keybinds.pad_active = pad
		device_changed.emit(pad)


func _has_focus() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f != null and f.is_visible_in_tree()


## The first button, slider or tick box on show, in screen order: the top
## screen layer first (the pause menu sits on the HUD's layer, inside the player).
func first_focusable(root: Node) -> Control:
	var layers: Array = root.find_children("*", "CanvasLayer", true, false)
	layers.sort_custom(func(a: CanvasLayer, b: CanvasLayer) -> bool: return a.layer > b.layer)
	for l in layers:
		if l.visible:
			var c := _first_in(l)
			if c:
				return c
	return _first_in(root)


func _first_in(n: Node) -> Control:
	for c in n.get_children():
		if c is Node3D or c is CanvasLayer:
			continue   # the 3D world, or a layer looked at on its own
		if c is CanvasItem and not c.visible:
			continue
		if c is Control and c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled) \
				and (c is BaseButton or c is Range):
			return c
		var deeper := _first_in(c)
		if deeper:
			return deeper
	return null


## Right stick, after the dead zone and response curve: radians to turn this
## frame (x = yaw, y = pitch, positive = right / down). Zero with no controller.
func look_delta(delta: float) -> Vector2:
	var raw: Vector2 = test_stick.get("right", Vector2.ZERO)
	for dev in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		if v.length() > raw.length():
			raw = v
	var mag := raw.length()
	if mag < STICK_DEADZONE:
		_boost_t = 0.0
		return Vector2.ZERO
	# Radial dead zone, then a curve: fine control in the middle, fast at the edge.
	var t := clampf((mag - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
	var curved := raw / mag * pow(t, 1.9)
	# Held hard over sideways: the turn speeds up after a moment (for 180s).
	if t > 0.92 and absf(raw.x) > 0.8:
		_boost_t = minf(_boost_t + delta, TURN_BOOST_TIME)
	else:
		_boost_t = maxf(_boost_t - delta * 3.0, 0.0)
	var boost := lerpf(1.0, TURN_BOOST, _boost_t / TURN_BOOST_TIME)
	var s := Keybinds.pad_sensitivity
	return Vector2(curved.x * LOOK_YAW * s * boost, curved.y * LOOK_PITCH * s) * delta


## How hard the player is pushing either stick (0 to 1): aim assist only pulls
## while you are moving or aiming, never on its own.
func stick_activity() -> float:
	var best := 0.0
	for k in test_stick.keys():
		best = maxf(best, (test_stick[k] as Vector2).length())
	for dev in Input.get_connected_joypads():
		for axes in [[JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]]:
			var v := Vector2(Input.get_joy_axis(dev, axes[0]), Input.get_joy_axis(dev, axes[1])).length()
			best = maxf(best, v)
	return clampf((best - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)


## Rumble every connected controller (if the player has rumble on).
func rumble(weak: float, strong: float, seconds: float) -> void:
	if not using_pad or not Keybinds.pad_vibration:
		return
	for dev in Input.get_connected_joypads():
		Input.start_joy_vibration(dev, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


## "PlayStation" or "Xbox": which button names to show.
func style() -> String:
	for dev in Input.get_connected_joypads():
		var n := Input.get_joy_name(dev).to_lower()
		for k in ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense", "sony"]:
			if n.contains(k):
				return "PlayStation"
		return "Xbox"
	return "Xbox"
