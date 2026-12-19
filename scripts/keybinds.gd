extends RefCounted
## Keyboard and mouse controls. Each action has two slots (a main key and a
## spare); players can change them on the Controls screen. Saved on this
## computer in user://controls.cfg, so each player keeps their own.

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
	["grenade_switch", "Next grenade kind"], ["ping", "Ping a spot for your team"],
	["scoreboard", "Scoreboard (hold)"], ["inspect", "Inspect gun"],
	["voice_mic", "Voice chat mic on / off"],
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
	"ping": ["key:%d" % KEY_Z, "mouse:%d" % MOUSE_BUTTON_MIDDLE],
	"scoreboard": ["key:%d" % KEY_TAB, ""],
	"inspect": ["key:%d" % KEY_T, ""],
	"voice_mic": ["key:%d" % KEY_M, ""],
}

## Keys nobody can take: Esc always pauses (and frees the mouse), F8 is music,
## F3 shows the frame counter.
const RESERVED := [KEY_ESCAPE, KEY_F8, KEY_F3]

static var bindings: Dictionary = {}   # action -> [slot 0, slot 1] as "key:N" / "mouse:N" / ""
static var sensitivity := 1.0          # times the normal mouse speed (0.25 to 3)
static var invert_y := false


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
	apply()
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	InputMap.action_add_event("pause", esc)


static func save() -> void:
	var cfg := ConfigFile.new()
	for a in bindings.keys():
		cfg.set_value("bindings", a, bindings[a])
	cfg.set_value("mouse", "sensitivity", sensitivity)
	cfg.set_value("mouse", "invert_y", invert_y)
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
	apply()
	save()


## The main key for an action, for on-screen hints: "[E]".
static func hint(action: String) -> String:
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
