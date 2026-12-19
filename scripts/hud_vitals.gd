extends Control
## Shield and health, top centre: a brass-edged plate holding ten angled shield
## cells (gold when overcharged, flashing red when broken), a row of health pips
## under them, and a thin stamina line that shows while you sprint.

const Style := preload("res://scripts/hud_style.gd")
const W := 440.0
const CELLS := 10
const PIPS := 8

var player: Node
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -W / 2.0 - 8.0
	offset_right = W / 2.0 + 8.0
	offset_top = 12
	offset_bottom = 74
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if player == null or not is_instance_valid(player):
		return
	var r := Rect2(Vector2(8, 0), Vector2(W, 50))
	Style.plate(self, r, Style.EDGE, 12.0)
	var max_s: float = player.MAX_SHIELD
	var sh: float = player.shield
	var over := sh > max_s
	var broken: bool = sh <= 0.0 and player.alive
	# Shield cells: parallelograms leaning right.
	var x0 := r.position.x + 18.0
	var cw := (W - 36.0) / CELLS
	var top := 9.0
	var h := 18.0
	var lean := 6.0
	for i in CELLS:
		var x := x0 + i * cw
		var cell := PackedVector2Array([Vector2(x + lean, top), Vector2(x + cw - 2.0 + lean, top),
			Vector2(x + cw - 2.0, top + h), Vector2(x, top + h)])
		draw_colored_polygon(cell, Style.SHIELD_DIM)
		var per := max_s / CELLS
		var fill := clampf((minf(sh, max_s) - i * per) / per, 0.0, 1.0)
		if fill > 0.0:
			var fx := x + (cw - 2.0) * fill
			var part := PackedVector2Array([Vector2(x + lean, top), Vector2(fx + lean, top), Vector2(fx, top + h), Vector2(x, top + h)])
			draw_colored_polygon(part, Style.SHIELD)
			draw_line(Vector2(x + lean, top + 1), Vector2(fx + lean, top + 1), Color(1, 1, 1, 0.55), 1.0)
		if broken:
			var a := 0.35 + 0.65 * absf(sin(_t * 8.0))
			var outline := cell.duplicate()
			outline.append(cell[0])
			draw_polyline(outline, Color(Style.DANGER, a), 1.5)
	# Overshield: a gold band over the cells, as long as the extra shield.
	if over:
		var frac := clampf((sh - max_s) / max_s, 0.0, 1.0)
		draw_rect(Rect2(x0 + lean, top - 4, (W - 36.0) * frac, 3), Style.OVERSHIELD)
		for i in CELLS:
			var x := x0 + i * cw
			draw_line(Vector2(x + lean, top), Vector2(x + cw - 2.0 + lean, top), Style.OVERSHIELD, 2.0)
	# Health pips.
	var hp: float = player.health
	var max_h: float = player.MAX_HEALTH
	var pw := 22.0
	var gap := 4.0
	var total := PIPS * pw + (PIPS - 1) * gap
	var px := r.position.x + (W - total) / 2.0
	var py := top + h + 7.0
	for i in PIPS:
		var per := max_h / PIPS
		var fill := clampf((hp - i * per) / per, 0.0, 1.0)
		var pr := Rect2(px + i * (pw + gap), py, pw, 6)
		draw_rect(pr, Color(Style.HEALTH, 0.18))
		if fill > 0.0:
			var c := Style.HEALTH if hp > max_h * 0.3 else Style.DANGER.lerp(Color.WHITE, 0.4 * absf(sin(_t * 6.0)))
			draw_rect(Rect2(pr.position, Vector2(pw * fill, 6)), c)
	# Stamina: a thin gold line under the plate while it isn't full.
	if player.stamina < player.STAMINA_MAX:
		var sf: float = clampf(player.stamina / player.STAMINA_MAX, 0.0, 1.0)
		var sw := 180.0
		var sx := r.position.x + (W - sw) / 2.0
		draw_rect(Rect2(sx, 56, sw, 3), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(sx, 56, sw * sf, 3), Style.GOLD)
