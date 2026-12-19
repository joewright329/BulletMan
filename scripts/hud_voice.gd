extends VBoxContainer
## Voice chat on the HUD, bottom left above the motion tracker: a row for each
## player talking right now (speaker + name, in team colour), and under them a
## small line saying whether your mic is on.

const Style := preload("res://scripts/hud_style.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
const SpeakerIcon := preload("res://scripts/ui/speaker_icon.gd")
const Tracker := preload("res://scripts/hud_tracker.gd")

var _rows: Dictionary = {}   # peer id -> row
var _mic: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = Tracker.MARGIN.x
	offset_right = Tracker.MARGIN.x + 300
	offset_bottom = -(Tracker.MARGIN.y + Tracker.RADIUS * 2.0 + 52.0)
	offset_top = offset_bottom
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic = Style.label(12, Style.TEXT, Style.num_font(), 2)
	add_child(_mic)
	Voice.talking_changed.connect(_on_talking)
	Voice.mic_changed.connect(func(_on: bool) -> void: _refresh_mic())
	Net.roster_changed.connect(_refresh_mic)
	_refresh_mic()


func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 30 == 0:
		_refresh_mic()  # players come and go; the key may have been changed


func _refresh_mic() -> void:
	var online := Voice.enabled and not Voice.others_online().is_empty()
	_mic.visible = online
	if Voice.mic_on:
		_mic.text = "MIC ON  ·  %s  ·  TO %s" % [Keybinds.hint("voice_mic"), Voice.audience_text()]
		_mic.add_theme_color_override("font_color", Color(Style.TEXT, 0.55))
	else:
		_mic.text = "MIC OFF  ·  %s TO TALK" % Keybinds.hint("voice_mic")
		_mic.add_theme_color_override("font_color", Color(Style.EMBER, 0.8))


func _on_talking(id: int, talking: bool) -> void:
	if not talking:
		if _rows.has(id):
			_rows[id].queue_free()
			_rows.erase(id)
		return
	if _rows.has(id):
		return
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", Style.plate_box(Style.EDGE_DIM, 3))
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	row.add_child(h)
	var icon: Control = SpeakerIcon.new()
	icon.peer_id = id
	icon.custom_minimum_size = Vector2(24, 20)
	h.add_child(icon)
	var col: Color = Style.TEXT
	if Net.team_of(id) >= 0:
		col = Net.team_color(id).lerp(Color.WHITE, 0.35)
	icon.tint = col
	var l := Style.label(15, col, Style.num_font(), 2)
	l.text = (Net.name_of(id) + (" (YOU)" if id == multiplayer.get_unique_id() else "")).to_upper()
	h.add_child(l)
	add_child(row)
	move_child(_mic, get_child_count() - 1)
	_rows[id] = row
	_refresh_mic()
