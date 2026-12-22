extends Control
## The standings under the clock, top right: a name on the left, a number on the
## right, your own line lit. hud.gd fills in the rows.
## A row: {"l": text, "r": number, "col": colour, "me": bool, "big": bool} or {} for a gap.

const Style := preload("res://scripts/hud_style.gd")
const ROW := 20.0
const BIG := 27.0
const GAP := 7.0

var _rows: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_rows(rows: Array) -> void:
	if rows == _rows:
		return
	_rows = rows
	var f := Style.num_font()
	var w := 204.0
	var h := 0.0
	for r in rows:
		h += _height(r)
		if not r.is_empty():
			w = maxf(w, f.get_string_size(r["l"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + f.get_string_size(r["r"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 34.0)
	custom_minimum_size = Vector2(minf(w, 330.0), h)
	queue_redraw()


func _height(r: Dictionary) -> float:
	return GAP if r.is_empty() else (BIG if r.get("big", false) else ROW)


func _draw() -> void:
	var y := 0.0
	for r in _rows:
		var h := _height(r)
		if r.is_empty():
			Style.bar(self, Vector2(0, y + h / 2.0), Vector2(size.x, y + h / 2.0), 1.0, Color(Style.EDGE, 0.25))
			y += h
			continue
		var big: bool = r.get("big", false)
		var col: Color = r.get("col", Style.TEXT)
		if big:   # a team's total: a band in its colour
			Style.strip(self, Rect2(0, y + 1.5, size.x, h - 3.0), Color(col, 0.42 if r.get("me", false) else 0.22), 0.0, 0.9)
			Style.bar(self, Vector2(1.5, y + 1.5), Vector2(1.5, y + h - 1.5), 3.0, col)
		elif r.get("me", false):
			Style.strip(self, Rect2(0, y + 1, size.x, h - 2.0), Color(Style.GOLD, 0.24), 0.0, 0.7)
			Style.bar(self, Vector2(1, y + 1), Vector2(1, y + h - 1), 2.0, Style.GOLD)
		elif r.has("dot"):
			Style.bar(self, Vector2(1, y + 3), Vector2(1, y + h - 3), 2.0, r["dot"])
		var fs := 18 if big else 15
		var by := y + h * 0.5 + fs * 0.36
		var tc := Color.WHITE.lerp(col, 0.25) if big else (Style.GOLD.lightened(0.25) if r.get("me", false) else col)
		Style.text(self, Vector2(9, by), r["l"], fs, tc)
		Style.text(self, Vector2(size.x - 2, by), r["r"], fs, tc, HORIZONTAL_ALIGNMENT_RIGHT)
		y += h
