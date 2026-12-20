extends VBoxContainer
## Sound screen: music on / off and volumes for music, effects, the announcer and
## voice chat. Used on the title menu's SOUND screen and from the pause menu.
## Changes apply and save straight away (Audio: user://sound.cfg; voice chat's
## volume is Voice's own setting, the same one as on the Voice chat screen).
## Turning the music off never touches voice chat or your mic.

const Look := preload("res://scripts/ui/menu_look.gd")

signal closed   # the Back button (the owner decides what that means)

var show_back := true
var _music_on: CheckButton
var _sliders: Dictionary = {}   # key -> [HSlider, Label, title]


func _ready() -> void:
	theme = Look.make_theme()
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(820, 0)
	add_child(Look.caption("TURN THE MUSIC OFF HERE.  VOICE CHAT AND YOUR MIC STAY JUST AS THEY ARE.", 13, 2, Look.DUST))

	_music_on = CheckButton.new()
	_music_on.text = "MUSIC ON  (%s IN A MATCH)" % preload("res://scripts/keybinds.gd").hint("music_toggle").trim_prefix("[").trim_suffix("]")
	_music_on.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_music_on.toggled.connect(func(on: bool) -> void: Audio.set_music_on(on))
	add_child(_music_on)

	_slider("music", "MUSIC VOLUME", 0.0, 1.0, func(v: float) -> void: Audio.set_volume("music", v))
	_slider("effects", "EFFECTS VOLUME", 0.0, 1.0, func(v: float) -> void: Audio.set_volume("effects", v))
	_slider("announcer", "ANNOUNCER VOLUME", 0.0, 1.0, func(v: float) -> void: Audio.set_volume("announcer", v))
	_slider("voice", "VOICE CHAT VOLUME", 0.0, 2.0, func(v: float) -> void: Voice.set_voice_volume(v))
	add_child(Look.caption("MIC ON / OFF, MIC BOOST AND MUTING PLAYERS ARE ON THE VOICE CHAT SCREEN.", 13, 2, Look.EMBER))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	add_child(buttons)
	if show_back:
		var back := Button.new()
		back.text = "BACK"
		back.custom_minimum_size = Vector2(260, 44)
		back.pressed.connect(func() -> void: closed.emit())
		buttons.add_child(back)
	Audio.settings_changed.connect(_refresh)
	visibility_changed.connect(_refresh)
	_refresh()


func _slider(key: String, title: String, lo: float, hi: float, changed: Callable) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var l := Look.caption(title, 15, 2, Look.BONE)
	l.custom_minimum_size = Vector2(320, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.custom_minimum_size = Vector2(300, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v: float) -> void:
		changed.call(v)
		_label(key))
	row.add_child(s)
	_sliders[key] = [s, l, title]


func _value(key: String) -> float:
	match key:
		"music": return Audio.music_volume
		"effects": return Audio.effects_volume
		"announcer": return Audio.announcer_volume
		"voice": return Voice.voice_volume
	return 1.0


func _label(key: String) -> void:
	var e: Array = _sliders[key]
	(e[1] as Label).text = "%s  %d%%" % [e[2], roundi(_value(key) * 100.0)]


func _refresh() -> void:
	if not is_inside_tree():
		return
	_music_on.set_pressed_no_signal(Audio.music_on)
	for key in _sliders:
		(_sliders[key][0] as HSlider).set_value_no_signal(_value(key))
		_label(key)
