extends VBoxContainer
## Voice chat screen: mic on / off, a live mic meter, the background noise
## filter, mic boost, how loud other people are, and a mute switch for each
## player. Opened from the pause menu and the lobby. Changes save straight away
## (user://voice.cfg, see scripts/voice.gd).

const Look := preload("res://scripts/ui/menu_look.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
const SpeakerIcon := preload("res://scripts/ui/speaker_icon.gd")

signal closed

const GATES := ["low", "medium", "high"]
const GATE_NAMES := {"low": "LOW (QUIET ROOM)", "medium": "MEDIUM", "high": "HIGH (NOISY ROOM)"}

var _mic_btn: Button
var _meter: ProgressBar
var _meter_note: Label
var _gate_btn: Button
var _gain: HSlider
var _gain_l: Label
var _vol: HSlider
var _vol_l: Label
var _players: VBoxContainer
var _who: Label


func _ready() -> void:
	theme = Look.make_theme()
	add_theme_constant_override("separation", 10)
	custom_minimum_size = Vector2(720, 0)
	var title := Look.heading("VOICE CHAT", 40)
	add_child(title)
	_who = Look.caption("", 13, 2, Look.DUST)
	add_child(_who)

	_mic_btn = Button.new()
	_mic_btn.custom_minimum_size = Vector2(360, 48)
	_mic_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_mic_btn.focus_mode = Control.FOCUS_NONE
	_mic_btn.pressed.connect(func() -> void: Voice.toggle_mic())
	add_child(_mic_btn)

	var mrow := _row("YOUR MIC")
	_meter = ProgressBar.new()
	_meter.min_value = -70.0
	_meter.max_value = -10.0
	_meter.show_percentage = false
	_meter.custom_minimum_size = Vector2(300, 18)
	_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mrow.add_child(_meter)
	_meter_note = Look.caption("", 12, 2, Look.DUST)
	_meter_note.custom_minimum_size = Vector2(120, 0)
	mrow.add_child(_meter_note)

	var grow := _row("BACKGROUND NOISE FILTER")
	_gate_btn = Button.new()
	_gate_btn.custom_minimum_size = Vector2(300, 34)
	_gate_btn.add_theme_font_size_override("font_size", 17)
	_gate_btn.focus_mode = Control.FOCUS_NONE
	_gate_btn.pressed.connect(func() -> void:
		Voice.set_gate(GATES[(GATES.find(Voice.gate) + 1) % GATES.size()])
		_refresh())
	grow.add_child(_gate_btn)

	_gain_l = _slider_row(0.5, 3.0, func(v: float) -> void:
		Voice.set_mic_gain(v)
		_refresh())
	_gain = _gain_l.get_parent().get_child(1)
	_vol_l = _slider_row(0.0, 2.0, func(v: float) -> void:
		Voice.set_voice_volume(v)
		_refresh())
	_vol = _vol_l.get_parent().get_child(1)

	add_child(Look.caption("PLAYERS  ·  CLICK TO MUTE OR UNMUTE", 14, 4, Look.GOLD, Look.serif()))
	_players = VBoxContainer.new()
	_players.add_theme_constant_override("separation", 4)
	_players.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_players)

	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(260, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void: closed.emit())
	add_child(back)

	Voice.mic_changed.connect(func(_on: bool) -> void: _refresh())
	Voice.mutes_changed.connect(_refresh_players)
	Net.roster_changed.connect(_refresh_players)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_refresh()
			_refresh_players())
	_refresh()
	_refresh_players()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var live := Voice.mic_on and not Voice.others_online().is_empty()
	_meter.value = Voice.mic_level if live else -70.0
	if not Voice.mic_on:
		_meter_note.text = "MIC OFF"
	elif not live:
		_meter_note.text = "ONLINE ONLY"
	else:
		_meter_note.text = "SENDING" if Voice.sending else "QUIET"
	_meter_note.add_theme_color_override("font_color", Color("8fd07a") if Voice.sending else Look.DUST)


func _row(label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(700, 0)
	h.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	h.add_theme_constant_override("separation", 14)
	add_child(h)
	var l := Look.caption(label, 14, 2, Look.BONE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size = Vector2(260, 0)
	h.add_child(l)
	return h


func _slider_row(lo: float, hi: float, changed: Callable) -> Label:
	var h := _row("")
	var l: Label = h.get_child(0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.custom_minimum_size = Vector2(300, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(changed)
	h.add_child(s)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(120, 0)
	h.add_child(pad)
	return l


func _refresh() -> void:
	var key := Keybinds.hint("voice_mic")
	_mic_btn.text = ("MIC ON  ·  CLICK OR %s TO TURN OFF" % key) if Voice.mic_on else ("MIC OFF  ·  CLICK OR %s TO TURN ON" % key)
	_mic_btn.add_theme_color_override("font_color", Look.BONE if Voice.mic_on else Look.EMBER)
	_gate_btn.text = "◀  %s  ▶" % GATE_NAMES[Voice.gate]
	_gain.set_value_no_signal(Voice.mic_gain)
	_gain_l.text = "MIC BOOST  %d%%" % roundi(Voice.mic_gain * 100.0)
	_vol.set_value_no_signal(Voice.voice_volume)
	_vol_l.text = "OTHER PLAYERS' VOLUME  %d%%" % roundi(Voice.voice_volume * 100.0)
	_who.text = "OPEN MIC: WHILE YOUR MIC IS ON, YOU'RE HEARD WHENEVER YOU SPEAK.  TEAM GAMES: YOUR TEAM.  FREE FOR ALL AND LOBBY: EVERYONE."


func _refresh_players() -> void:
	if _players == null:
		return
	for c in _players.get_children():
		c.queue_free()
	var others: Array = Voice.others_online()
	if others.is_empty():
		_players.add_child(Look.caption("NOBODY ELSE IS HERE YET", 13, 2, Look.DUST))
		return
	for id in others:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var icon: Control = SpeakerIcon.new()
		icon.peer_id = id
		icon.custom_minimum_size = Vector2(30, 26)
		h.add_child(icon)
		var b := Button.new()
		b.custom_minimum_size = Vector2(420, 36)
		b.focus_mode = Control.FOCUS_NONE
		var muted: bool = Voice.is_muted(id)
		b.text = "%s  ·  %s" % [Net.name_of(id).to_upper(), "MUTED (CLICK TO UNMUTE)" if muted else "CLICK TO MUTE"]
		if muted:
			b.add_theme_color_override("font_color", Look.EMBER)
		b.pressed.connect(func() -> void: Voice.set_muted(id, not Voice.is_muted(id)))
		h.add_child(b)
		_players.add_child(h)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
