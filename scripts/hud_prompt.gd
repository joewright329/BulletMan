extends Control
## The pick-up prompt under the crosshair: a key cap and what it does, on a soft band.
## Set parts to [["[E]", "PICK UP SMG"], ["HOLD [E]", "..."]] or [] for nothing.

const Style := preload("res://scripts/hud_style.gd")
const SIZE := 17

var parts: Array = []:
	set(v):
		if v != parts:
			parts = v
			queue_redraw()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -320
	offset_right = 320
	offset_top = 92     # clear of the kill confirmation
	offset_bottom = 122
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if parts.is_empty():
		return
	var f := Style.num_font()
	var w := -26.0
	for p in parts:
		w += maxf(f.get_string_size(_cap(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE - 2).x + 9.0, SIZE + 4.0) + 8.0 \
			+ f.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + 26.0
	Style.strip(self, Rect2(size.x / 2.0 - w / 2.0 - 60.0, 0, w + 120.0, 30), Color(0.04, 0.03, 0.03, 0.6), 0.28, 0.28)
	var x := size.x / 2.0 - w / 2.0
	for p in parts:
		x += Style.key(self, Vector2(x, 21), p[0], SIZE - 2, false, Style.GOLD.lightened(0.15)) + 8.0
		x += Style.text(self, Vector2(x, 21.5), p[1], SIZE, Style.TEXT) + 26.0


func _cap(s: String) -> String:
	return s.trim_prefix("[").trim_suffix("]").to_upper()
