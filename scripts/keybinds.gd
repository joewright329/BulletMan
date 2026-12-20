extends RefCounted
## Keyboard, mouse and controller controls. Each action has two keyboard/mouse
## slots (a main key and a spare) and one controller button; players can change
## them on the Controls screen. Saved on this computer in user://controls.cfg,
## so each player keeps their own. The left stick always moves and the right
## stick always looks (scripts/pad.gd); Start always pauses.

const FILE := "user://controls.cfg"

## [action, what the Controls screen calls it], in the order shown.
const ACTIONS := [
	["move_forward", "Move forward"], ["move_back", "Move back"],
	["move_left", "Move left"], ["move_right", "Move right"],
	["jump", "Jump (hold at a ledge to climb)"], ["sprint", "Sprint"],
	["crouch", "Crouch / slide"], ["fire", "Fire"],
	["zoom", "Zoom / fire left gun"], ["reload", "Reload"],
	["swap_weapon", "Swap weapon"], ["interact", "Pick up (hold: dual-wield)"],
	["melee", "Melee"], ["grenade", "Throw grenade / set off mines"],
	["grenade_switch", "Next grenade kind"], ["equipment", "Use equipment (bubble shield, flare...)"], ["ping", "Ping a spot for your team"],
	["scoreboard", "Scoreboard (hold)"], ["inspect", "Inspect gun"],
	["voice_mic", "Voice chat mic on / off"], ["emote", "Taunt (wave, shrug, bow, fist pump)"],
	["music_toggle", "Music on / off (sound effects stay on)"],
]

## Built-in controls: two slots per action, "" for none.
const DEFAULTS := {
	"move_forward": ["key:%d" % KEY_W, "key:%d" % KEY_UP],
	"move_back": ["key:%d" % KEY_S, "key:%d" % KEY_DOWN],
	"move_left": ["key:%d" % KEY_A, "key:%d" % KEY_LEFT],
	"move_right": ["key:%d" % KEY_D, "key:%d" % KEY_RIGHT],
	"jump": ["key:%d" % KEY_SPACE, ""],
	"sprint": ["key:%d" % KEY_SHIFT, ""],
	"crouch": ["key:%d" % KEY_C, "key:%d" % KEY_CTRL],
	"fire": ["mouse:%d" % MOUSE_BUTTON_LEFT, ""],
	"zoom": ["mouse:%d" % MOUSE_BUTTON_RIGHT, ""],
	"reload": ["key:%d" % KEY_R, ""],
	"swap_weapon": ["key:%d" % KEY_Q, ""],
	"interact": ["key:%d" % KEY_E, ""],
	"melee": ["key:%d" % KEY_V, "key:%d" % KEY_F],
	"grenade": ["key:%d" % KEY_G, ""],
	"grenade_switch": ["key:%d" % KEY_X, ""],
	"equipment": ["key:%d" % KEY_H, "key:%d" % KEY_4],
	"ping": ["key:%d" % KEY_Z, "mouse:%d" % MOUSE_BUTTON_MIDDLE],
	"scoreboard": ["key:%d" % KEY_TAB, ""],
	"inspect": ["key:%d" % KEY_T, ""],
	"voice_mic": ["key:%d" % KEY_M, ""],
	"emote": ["key:%d" % KEY_B, ""],
	"music_toggle": ["key:%d" % KEY_N, ""],
}

## Controller buttons, Halo style: triggers shoot and throw, bumpers melee and
## swap, click the left stick to crouch and the right stick to zoom.
## "joy:N" is a button, "axis:N" a trigger pulled past halfway.
const PAD_DEFAULTS := {
	"move_forward": "", "move_back": "", "move_left": "", "move_right": "",  # left stick
	"jump": "joy:%d" % JOY_BUTTON_A,
	"sprint": "joy:%d" % JOY_BUTTON_B,
	"crouch": "joy:%d" % JOY_BUTTON_LEFT_STICK,
	"fire": "axis:%d" % JOY_AXIS_TRIGGER_RIGHT,
	"zoom": "joy:%d" % JOY_BUTTON_RIGHT_STICK,
	"reload": "joy:%d" % JOY_BUTTON_X,
	"swap_weapon": "joy:%d" % JOY_BUTTON_LEFT_SHOULDER,
	"interact": "joy:%d" % JOY_BUTTON_Y,
	"melee": "joy:%d" % JOY_BUTTON_RIGHT_SHOULDER,
	"grenade": "axis:%d" % JOY_AXIS_TRIGGER_LEFT,
	"grenade_switch": "joy:%d" % JOY_BUTTON_DPAD_DOWN,
	"ping": "joy:%d" % JOY_BUTTON_DPAD_UP,
	"scoreboard": "joy:%d" % JOY_BUTTON_BACK,
	"equipment": "joy:%d" % JOY_BUTTON_DPAD_LEFT,   # Halo 3 had equipment on a face button; ours are taken
	"inspect": "",   # (was d-pad left; bind one in Controls)
	"voice_mic": "joy:%d" % JOY_BUTTON_DPAD_RIGHT,
	"emote": "",   # no free button on a pad; bind one in Controls
	"music_toggle": "",
}
const PAD_RESERVED := [JOY_BUTTON_START, JOY_BUTTON_GUIDE]

## Keys nobody can take: Esc always pauses (and frees the mouse), F8 is music,
## F3 shows the frame counter.
const RESERVED := [KEY_ESCAPE, KEY_F8, KEY_F3]

static var bindings: Dictionary = {}   # action -> [slot 0, slot 1] as "key:N" / "mouse:N" / ""
static var sensitivity := 1.0          # times the normal mouse speed (0.25 to 3)
static var invert_y := false
## Zoom: click once to scope in, again to come out (Halo style, the default), or
## hold the button. Toggle also suits Mac trackpads, which can't hold a right click
## while clicking to fire (Joe 2026-12-20: "when using scope fire gun doesn't work").
static var zoom_toggle := true
static var pad_bindings: Dictionary = {}  # action -> "joy:N" / "axis:N" / ""
static var pad_sensitivity := 1.0         # controller look speed (0.25 to 3)
static var pad_invert_y := false
static var aim_assist := true             # controller only: slow-down and a slight pull on targets
static var pad_vibration := true
static var pad_active := false            # set by scripts/pad.gd: the controller was used last


## At start-up: read this computer's controls (or the defaults) and apply them.
static func load_and_apply() -> void:
	bindings = DEFAULTS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		for a in DEFAULTS.keys():
			var v = cfg.get_value("bindings", a, null)
			if v is Array and v.size() == 2:
				bindings[a] = [str(v[0]), str(v[1])]
		sensitivity = clampf(float(cfg.get_value("mouse", "sensitivity", 1.0)), 0.25, 3.0)
		invert_y = bool(cfg.get_value("mouse", "invert_y", false))
		zoom_toggle = bool(cfg.get_value("mouse", "zoom_toggle", true))
	_load_pad(cfg)
	apply()
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
	InputMap.action_erase_events("pause")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	InputMap.action_add_event("pause", esc)
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	InputMap.action_add_event("pause", start)
	_pad_menus()


static func _load_pad(cfg: ConfigFile) -> void:
	pad_bindings = PAD_DEFAULTS.duplicate(true)
	if not cfg.has_section("pad"):
		return
	for a in PAD_DEFAULTS.keys():
		var v = cfg.get_value("pad", a, null)
		if v is String:
			pad_bindings[a] = v
	pad_sensitivity = clampf(float(cfg.get_value("pad", "_sensitivity", 1.0)), 0.25, 3.0)
	pad_invert_y = bool(cfg.get_value("pad", "_invert_y", false))
	aim_assist = bool(cfg.get_value("pad", "_aim_assist", true))
	pad_vibration = bool(cfg.get_value("pad", "_vibration", true))


## Menus: D-pad or left stick moves, A picks, B goes back (any controller).
static func _pad_menus() -> void:
	var add := func(action: String, ev: InputEvent) -> void:
		for e in InputMap.action_get_events(action):
			if e.is_match(ev, true):
				return
		InputMap.action_add_event(action, ev)
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["ui_up", JOY_BUTTON_DPAD_UP],
			["ui_down", JOY_BUTTON_DPAD_DOWN], ["ui_left", JOY_BUTTON_DPAD_LEFT], ["ui_right", JOY_BUTTON_DPAD_RIGHT]]:
		var b := InputEventJoypadButton.new()
		b.button_index = pair[1]
		add.call(pair[0], b)
	for spec in [["ui_left", JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_AXIS_LEFT_X, 1.0],
			["ui_up", JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var m := InputEventJoypadMotion.new()
		m.axis = spec[1]
		m.axis_value = spec[2]
		add.call(spec[0], m)


static func save() -> void:
	var cfg := ConfigFile.new()
	for a in bindings.keys():
		cfg.set_value("bindings", a, bindings[a])
	cfg.set_value("mouse", "sensitivity", sensitivity)
	cfg.set_value("mouse", "invert_y", invert_y)
	cfg.set_value("mouse", "zoom_toggle", zoom_toggle)
	for a in pad_bindings.keys():
		cfg.set_value("pad", a, pad_bindings[a])
	cfg.set_value("pad", "_sensitivity", pad_sensitivity)
	cfg.set_value("pad", "_invert_y", pad_invert_y)
	cfg.set_value("pad", "_aim_assist", aim_assist)
	cfg.set_value("pad", "_vibration", pad_vibration)
	cfg.save(FILE)


## Push `bindings` into Godot's input map.
static func apply() -> void:
	for a in DEFAULTS.keys():
		if InputMap.has_action(a):
			InputMap.action_erase_events(a)
		else:
			InputMap.add_action(a)
		for code in bindings.get(a, ["", ""]):
			var ev := to_event(str(code))
			if ev:
				InputMap.action_add_event(a, ev)
		var pev := to_event(str(pad_bindings.get(a, "")))
		if pev:
			InputMap.action_add_event(a, pev)
	# The left stick always moves (with a small dead zone, so gentle pushes walk).
	for spec in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
			["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0]]:
		var m := InputEventJoypadMotion.new()
		m.axis = spec[1]
		m.axis_value = spec[2]
		InputMap.action_add_event(spec[0], m)
		InputMap.action_set_deadzone(spec[0], 0.2)


## Put `code` in one slot of `action`. If another action already uses it, that
## one loses it (returns that action's label, so the screen can say so).
static func bind(action: String, slot: int, code: String) -> String:
	var moved_from := ""
	if code != "":
		for a in bindings.keys():
			for i in 2:
				if bindings[a][i] == code and not (a == action and i == slot):
					bindings[a][i] = ""
					moved_from = label_of(a)
	bindings[action][slot] = code
	apply()
	save()
	return moved_from


static func reset_defaults() -> void:
	bindings = DEFAULTS.duplicate(true)
	sensitivity = 1.0
	invert_y = false
	pad_bindings = PAD_DEFAULTS.duplicate(true)
	pad_sensitivity = 1.0
	pad_invert_y = false
	aim_assist = true
	pad_vibration = true
	apply()
	save()


## Put a controller button on `action`. If another action had it, that one
## loses it (returns that action's label).
static func bind_pad(action: String, code: String) -> String:
	var moved_from := ""
	if code != "":
		for a in pad_bindings.keys():
			if a != action and pad_bindings[a] == code:
				pad_bindings[a] = ""
				moved_from = label_of(a)
	pad_bindings[action] = code
	apply()
	save()
	return moved_from


## "joy:0" or "axis:5" for a controller button or trigger; "" for anything
## else (sticks, Start, the guide button).
static func pad_code_of(event: InputEvent) -> String:
	if event is InputEventJoypadButton and event.pressed:
		return "" if event.button_index in PAD_RESERVED else "joy:%d" % event.button_index
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] \
			and event.axis_value > 0.6:
		return "axis:%d" % event.axis
	return ""


## How a controller binding reads on screen, in Xbox or PlayStation names.
static func pad_text(code: String) -> String:
	var ps := _pad_style() == "PlayStation"
	if code.begins_with("axis:"):
		match int(code.substr(5)):
			JOY_AXIS_TRIGGER_LEFT: return "L2" if ps else "LT"
			JOY_AXIS_TRIGGER_RIGHT: return "R2" if ps else "RT"
		return "Axis %s" % code.substr(5)
	if code.begins_with("joy:"):
		var names_x := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
			JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
			JOY_BUTTON_LEFT_STICK: "Click LS", JOY_BUTTON_RIGHT_STICK: "Click RS",
			JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu",
			JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
			JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
			JOY_BUTTON_MISC1: "Share", JOY_BUTTON_TOUCHPAD: "Touchpad"}
		var names_ps := {JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
			JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
			JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
			JOY_BUTTON_BACK: "Create", JOY_BUTTON_START: "Options"}
		var b := int(code.substr(4))
		if ps and names_ps.has(b):
			return names_ps[b]
		return names_x.get(b, "Button %d" % b)
	return "-"


static func _pad_style() -> String:
	var loop := Engine.get_main_loop()
	if loop is SceneTree and loop.root.has_node("Pad"):
		return loop.root.get_node("Pad").style()
	return "Xbox"


## The main key for an action, for on-screen hints: "[E]" (or "[Y]" when
## playing with a controller).
static func hint(action: String) -> String:
	if pad_active and str(pad_bindings.get(action, "")) != "":
		return "[%s]" % pad_text(str(pad_bindings[action]))
	var b: Array = bindings.get(action, DEFAULTS.get(action, ["", ""]))
	var code: String = b[0] if b[0] != "" else b[1]
	return "[%s]" % text_of(code)


static func label_of(action: String) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return a[1]
	return action


## "key:87" or "mouse:1" for a key or button press; "" for anything else.
static func code_of(event: InputEvent) -> String:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		return "" if k == 0 or k in RESERVED else "key:%d" % k
	if event is InputEventMouseButton and event.pressed:
		return "mouse:%d" % event.button_index
	return ""


static func to_event(code: String) -> InputEvent:
	if code.begins_with("joy:"):
		var jb := InputEventJoypadButton.new()
		jb.button_index = int(code.substr(4)) as JoyButton
		return jb
	if code.begins_with("axis:"):
		var jm := InputEventJoypadMotion.new()
		jm.axis = int(code.substr(5)) as JoyAxis
		jm.axis_value = 1.0
		return jm
	if code.begins_with("key:"):
		var ev := InputEventKey.new()
		ev.physical_keycode = int(code.substr(4))
		return ev
	if code.begins_with("mouse:"):
		var ev := InputEventMouseButton.new()
		ev.button_index = int(code.substr(6))
		return ev
	return null


## How a binding reads on screen: "W", "Left mouse", "-".
static func text_of(code: String) -> String:
	if code.begins_with("key:"):
		var phys := int(code.substr(4))
		var local := 0  # the key as labelled on this keyboard (AZERTY etc.), where the system can say
		if DisplayServer.get_name() != "headless":
			local = DisplayServer.keyboard_get_keycode_from_physical(phys)
		var s := OS.get_keycode_string(local if local != 0 else phys)
		return s if s != "" else "Key %d" % phys
	if code.begins_with("mouse:"):
		match int(code.substr(6)):
			MOUSE_BUTTON_LEFT: return "Left mouse"
			MOUSE_BUTTON_RIGHT: return "Right mouse"
			MOUSE_BUTTON_MIDDLE: return "Middle mouse"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel down"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
		return "Mouse %s" % code.substr(6)
	return "-"
