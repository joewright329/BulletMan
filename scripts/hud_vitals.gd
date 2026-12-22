extends Control
## Shield and health, top centre: a smoked-glass visor plate holding ten shield
## cells that lean in towards the middle (gold when overcharged, flashing red when
## broken), a row of health pips under them, and a thin stamina line that shows
## while you sprint. Lost shield drains away as a pale ghost; while the shield
## recharges a bright edge runs along it.

const Style := preload("res://scripts/hud_style.gd")
const W := 440.0
const CELLS := 10
const PIPS := 8
const PIP_W := 25.0
const TOP := 9.0         # shield cells: top edge, height, lean at the outer ends
const H := 18.0
const LEAN := 14.0

var player: Node
var _t := 0.0
var _ghost := 0.0        # where the shield was before the last hit, catching up
var _last := 0.0
var _drawn: Array = []
var _alarm: Control      # the red cells of a broken shield: drawn once, pulsed by tint
var _hot: Control        # the pale throb over the last health pips, the same way
var _rise := 0.0         # 1 while recharging, fading out after


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -W / 2.0 - 8.0
	offset_right = W / 2.0 + 8.0
	offset_top = 12
	offset_bottom = 74
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The plate never changes, so it is drawn once.
	var back := Control.new()
	back.show_behind_parent = true
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.draw.connect(_draw_plate.bind(back))
	add_child(back)
	_alarm = _layer(func() -> void:
		var gap := 1.2 / (W - 28.0)
		for i in CELLS:
			var q := _span(float(i) / CELLS + gap, float(i + 1) / CELLS - gap)
			Style.fill(_alarm, q, Color(Style.DANGER, 0.3), Color(Style.DANGER, 0.16))
			Style.ring(_alarm, q, 1.2, Style.DANGER))
	_hot = _layer(func() -> void: _pips(_hot, Color(1.0, 0.75, 0.65), Color(1.0, 0.6, 0.5)))


func _layer(draws: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(draws)
	add_child(c)
	return c


func _process(delta: float) -> void:
	_t += delta
	if player and is_instance_valid(player):
		var sh: float = player.shield
		_rise = 1.0 if sh > _last + 0.01 else maxf(_rise - delta * 3.0, 0.0)
		_ghost = maxf(sh, _ghost - delta * float(player.MAX_SHIELD) * 0.9)
		_last = sh
		_alarm.visible = sh <= 0.0 and player.alive
		_alarm.modulate.a = 0.7 + 0.3 * sin(_t * 12.0)
		_hot.visible = player.alive and _low()
		_hot.modulate.a = 0.3 + 0.3 * sin(_t * 7.0)
		var now := [sh, _ghost, player.health, player.stamina, player.alive]
		if _rise > 0.0 or now != _drawn:
			_drawn = now
			queue_redraw()
			_hot.queue_redraw()


func _draw_plate(back: Control) -> void:
	# Wide at the top, drawn in at the bottom, like the brow of a visor.
	var x := 8.0
	var p := PackedVector2Array([Vector2(x + 6, 0), Vector2(x + W - 6, 0), Vector2(x + W, 6), Vector2(x + W - 7, 28),
		Vector2(x + W - 92, 50), Vector2(x + 92, 50), Vector2(x + 7, 28), Vector2(x, 6)])
	Style.glass(back, p)
	for s in [[p[7], p[0], 1], [p[2], p[1], -1]]:
		Style.bar(back, s[0], s[1], 1.8, Color(Style.EDGE, 0.95))
		Style.bar(back, s[1], s[1] + Vector2(16.0 * s[2], 0), 1.8, Color(Style.EDGE, 0.95))


## A point on the shield bar: u runs 0..1 along it, v 0..1 down it. The ends lean in.
func _at(u: float, v: float) -> Vector2:
	var half := (W - 28.0) / 2.0
	var k := u * 2.0 - 1.0
	return Vector2(8.0 + W / 2.0 + k * (half - LEAN * v * absf(k)), TOP + H * v)


func _span(u0: float, u1: float, v0 := 0.0, v1 := 1.0) -> PackedVector2Array:
	return PackedVector2Array([_at(u0, v0), _at(u1, v0), _at(u1, v1), _at(u0, v1)])


func _draw() -> void:
	if player == null or not is_instance_valid(player):
		return
	var max_s: float = player.MAX_SHIELD
	var sh: float = player.shield
	var over := clampf((sh - max_s) / max_s, 0.0, 1.0)
	var broken: bool = sh <= 0.0 and player.alive
	var gap := 1.2 / (W - 28.0)
	var full := clampf(sh / max_s, 0.0, 1.0)
	var ghost := clampf(_ghost / max_s, 0.0, 1.0)
	if full > 0.0:   # a soft bloom behind the lit part
		var glow := Style.OVERSHIELD if over > 0.0 else Style.SHIELD
		Style.fill(self, _span(0.0, full), Color(glow, 0.16 + 0.12 * _rise), Color(glow, 0.16 + 0.12 * _rise), 7.0)
	for i in CELLS:
		var u0 := float(i) / CELLS + gap
		var u1 := float(i + 1) / CELLS - gap
		if broken:
			break   # the red cells: _alarm
		Style.fill(self, _span(u0, u1), Color(Style.SHIELD, 0.10), Color(Style.SHIELD, 0.17))
		if ghost > full and ghost > u0:
			var g0 := maxf(u0, full)
			if g0 < u1:
				Style.fill(self, _span(g0, minf(u1, ghost)), Color(1, 1, 1, 0.5), Color(1.0, 0.8, 0.7, 0.35))
		var e := minf(u1, full)
		if e > u0:
			Style.fill(self, _span(u0, e), Style.SHIELD.lightened(0.45), Color(0.33, 0.62, 0.86))
			if over > 0.0:   # overshield: gold washes over the cells as far as the extra goes
				var o := minf(u1, over)
				if o > u0:
					Style.fill(self, _span(u0, o), Style.OVERSHIELD.lightened(0.35), Style.OVERSHIELD.darkened(0.22))
			Style.fill(self, _span(u0, e, 0.06, 0.2), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.15))
	if _rise > 0.0 and full > 0.0 and full < 1.0:   # recharging: the bright leading edge
		var tail := maxf(full - 0.09, 0.0)
		var q := _span(tail, full)
		Style.fill(self, q, Color(1, 1, 1, 0.25 * _rise))
		Style.bar(self, _at(full, -0.12), _at(full, 1.12), 2.4, Color(1, 1, 1, _rise))
		Style.disc(self, _at(full, 0.5), 3.0, Color(Style.SHIELD, 0.5 * _rise), 11.0)
	# Health pips.
	for i in PIPS:
		_pip(self, _pip_x(i), PIP_W - 3.0, Color(Style.HEALTH, 0.24), Color(Style.HEALTH, 0.24))
	var c := Style.DANGER if _low() else Style.HEALTH.lightened(0.12)
	_pips(self, c.lightened(0.18), c.darkened(0.18))
	# Stamina: a thin gold line under the plate while it isn't full.
	if player.stamina < player.STAMINA_MAX:
		var sf: float = clampf(player.stamina / player.STAMINA_MAX, 0.0, 1.0)
		var a := Vector2(8.0 + W / 2.0 - 88.0, 56.0)
		Style.bar(self, a - Vector2(1, 0), a + Vector2(177, 0), 5.0, Color(0, 0, 0, 0.45))
		if sf > 0.01:
			Style.bar(self, a, a + Vector2(176.0 * sf, 0), 2.6, Style.GOLD)


func _low() -> bool:
	return player.health <= player.MAX_HEALTH * 0.3


func _pip_x(i: int) -> float:
	return 8.0 + (W - PIPS * PIP_W) / 2.0 + i * PIP_W + 1.5


## The lit part of the health pips.
func _pips(on: Control, top: Color, low: Color) -> void:
	if player == null or not is_instance_valid(player):
		return
	var per: float = player.MAX_HEALTH / PIPS
	for i in PIPS:
		_pip(on, _pip_x(i), (PIP_W - 3.0) * clampf((player.health - i * per) / per, 0.0, 1.0), top, low)


func _pip(on: Control, x: float, w: float, top: Color, low: Color) -> void:
	if w < 0.5:
		return
	var y := TOP + H + 8.0
	Style.fill(on, PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + 6), Vector2(x, y + 6)]), top, low)
