extends Control
## A small speaker drawn in code, for voice chat: lit with sound waves while that
## player talks, red and crossed out when you've muted them (or, for you, when
## your mic is off), faint otherwise. Set peer_id and it keeps itself up to date.
## clickable = true: a click mutes / unmutes that player (your own: mic on / off).

signal pressed

const Style := preload("res://scripts/hud_style.gd")

var peer_id := 0
var clickable := false
var hide_when_quiet := false   # HUD lists: only show while talking or muted
var tint := Style.GOLD
var _pulse := 0.0


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(26, 22)
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
	if clickable:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "Click: mic on / off" if _mine() else "Click: mute / unmute"


func _mine() -> bool:
	return peer_id == multiplayer.get_unique_id()


func _state() -> String:
	if peer_id <= 0 or not has_node("/root/Voice"):
		return ""
	if _mine():
		if not Voice.mic_on:
			return "muted"
	elif Voice.is_muted(peer_id):
		return "muted"
	return "talking" if Voice.is_talking(peer_id) else "quiet"


func _process(delta: float) -> void:
	_pulse = fmod(_pulse + delta * 6.0, TAU)
	var st := _state()
	if hide_when_quiet:
		visible = st == "talking"
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if clickable and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _mine():
			Voice.toggle_mic()
		elif peer_id > 0:
			Voice.set_muted(peer_id, not Voice.is_muted(peer_id))
		pressed.emit()
		accept_event()


func _draw() -> void:
	var st := _state()
	if st == "":
		return
	var h := minf(size.y, size.x * 0.85)
	var c := Vector2(h * 0.45, size.y * 0.5)
	var col: Color
	match st:
		"talking": col = tint.lerp(Color.WHITE, 0.25 + 0.2 * sin(_pulse))
		"muted": col = Style.DANGER
		_: col = Color(tint, 0.35)
	var u := h / 20.0
	# Box and cone.
	draw_rect(Rect2(c + Vector2(-6, -3.5) * u, Vector2(4, 7) * u), col)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-2.5, -3.5) * u, c + Vector2(3.5, -8) * u,
		c + Vector2(3.5, 8) * u, c + Vector2(-2.5, 3.5) * u]), col)
	if st == "talking":
		for k in 2:
			var r := (6.5 + k * 4.0) * u
			draw_arc(c + Vector2(4, 0) * u, r, -0.8, 0.8, 10, Color(col, 0.9 - k * 0.3), 1.6 * u + 0.4, true)
	elif st == "muted":
		draw_line(c + Vector2(6, -5) * u, c + Vector2(14, 5) * u, col, 2.0 * u + 0.4, true)
		draw_line(c + Vector2(6, 5) * u, c + Vector2(14, -5) * u, col, 2.0 * u + 0.4, true)
