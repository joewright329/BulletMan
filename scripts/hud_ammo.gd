extends Control
## Ammo counter, bottom right: the gun's name, a big count of rounds in the
## magazine with the spare rounds beside it, and one pip per round so you can
## see the magazine empty. Each gun has its own amounts (weapons.gd "mag" and
## "reserve"). There are no ammo packs: you top up by finding the same gun.
## Turns red when low, says when to reload, and shows the reload filling up.

const Equipment := preload("res://scripts/equipment.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
const Style := preload("res://scripts/hud_style.gd")

const W := 420.0
const H := 172.0
const PAD := 10.0            # plate edge to contents
const PLATE := Rect2(W - 300, -4, 304, 176)
const PIP_ROW := 36          # rounds per row of pips
const MAX_PIPS := 60         # bigger magazines show a bar instead
const LOW := Color(1.0, 0.32, 0.25)
const NORMAL := Style.TEXT

var player: Node
var _name: Label
var _count: Label
var _reserve: Label
var _status: Label
var _left: Label
var _equip: Label   # equipment carried, above the panel in its own colour
var _swap: Array = []    # the other gun: [key hint, name, rounds]
var _flash := 0.0
var _fitted := "?"       # the spare-rounds text the big count was last placed beside
var _drawn: Array = []   # what the drawing shows now; redrawn when this changes


func _ready() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -W - 24
	offset_right = -24
	offset_top = -H - 18
	offset_bottom = -18
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := Control.new()   # the plate never changes, so it is drawn once
	back.show_behind_parent = true
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.draw.connect(func() -> void:
		Style.plate(back, PLATE, Style.EDGE, 14.0)
		var y := 124.0
		Style.bar(back, Vector2(PLATE.position.x + 12, y), Vector2(W - PAD, y), 1.0, Color(Style.EDGE, 0.28)))
	add_child(back)
	_name = _label(17, HORIZONTAL_ALIGNMENT_RIGHT)
	_name.position = Vector2(0, 1)
	_name.size = Vector2(W - PAD, 24)
	_count = _label(54, HORIZONTAL_ALIGNMENT_RIGHT)
	_count.position = Vector2(0, 14)
	_count.size = Vector2(W - 96, 64)
	_reserve = _label(24, HORIZONTAL_ALIGNMENT_RIGHT)
	_reserve.position = Vector2(W - PAD - 100, 41)
	_reserve.size = Vector2(100, 32)
	_status = _label(15, HORIZONTAL_ALIGNMENT_LEFT)   # left of the big count
	_status.position = Vector2(PLATE.position.x + 14, 26)
	_status.size = Vector2(120, 44)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.add_theme_constant_override("line_spacing", -3)
	_left = _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
	_left.position = Vector2(0, -31)
	_left.size = Vector2(W - 4, 20)
	_equip = _label(17, HORIZONTAL_ALIGNMENT_RIGHT)
	_equip.position = Vector2(0, -58)
	_equip.size = Vector2(W - 4, 22)


func _label(size_px: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Style.num_font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Style.TEXT)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4 if size_px > 30 else 3)
	add_child(l)
	return l


## How full the current gun is: mag, mag size, reserve, and whether it counts at all.
func _state() -> Dictionary:
	var wid: String = player.weapons[player.active]
	var d := Weapons.def(wid)
	var st: Dictionary = player.ammo.get(wid, {"mag": 0, "reserve": 0})
	return {"wid": wid, "mag": int(st["mag"]), "size": int(d.get("mag", 0)), "reserve": int(st["reserve"]),
		"melee": Weapons.is_melee(wid), "unlimited": Weapons.unlimited(wid)}


## Recolours a label only when the colour really changes: setting it again makes the label lay itself out again.
func _tint(l: Label, col: Color) -> void:
	if l.get_theme_color("font_color") != col:
		l.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_flash += delta
	var s := _state()
	var d := Weapons.def(s["wid"])
	_name.text = String(player.current_weapon_name()).to_upper()
	var low: bool = not s["unlimited"] and s["size"] > 0 and s["mag"] <= maxi(1, s["size"] / 4)
	var empty_all: bool = not s["unlimited"] and not s["melee"] and s["mag"] == 0 and s["reserve"] == 0
	var col := LOW if low else NORMAL
	if s["unlimited"]:
		_count.text = "∞"
		_reserve.text = ""
	elif s["melee"]:
		_count.text = str(s["mag"])
		_reserve.text = "SWINGS"
	else:
		_count.text = str(s["mag"])
		_reserve.text = "/ %d" % s["reserve"]
	# The big count sits just left of the spare rounds, however long those are.
	if _reserve.text != _fitted:
		_fitted = _reserve.text
		var rw := Style.num_font().get_string_size(_fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		_count.size.x = W - PAD - (rw + 9.0 if rw > 0.0 else 0.0)
	_tint(_count, col)
	_tint(_reserve, LOW if (s["reserve"] == 0 and not s["melee"] and not s["unlimited"]) else Color(Style.TEXT, 0.7))

	# What to do next.
	var blink := fmod(_flash, 0.8) < 0.5
	if player.is_reloading():
		_status.text = "RELOADING"
		_tint(_status, Color(1, 0.85, 0.4))
	elif d.has("charge") and player.charge > 0.0:
		var pct := clampf(player.charge / float(d["charge"]), 0.0, 1.0)
		_status.text = "CHARGED" if pct >= 1.0 else "CHARGING %d%%" % roundi(pct * 100.0)
		_tint(_status, Color(0.5, 0.9, 1.0))
	elif empty_all:
		_status.text = "OUT OF AMMO" if blink else ""
		_tint(_status, LOW)
	elif s["mag"] == 0 and s["reserve"] > 0:
		_status.text = ("RELOAD %s" % Keybinds.hint("reload")) if blink else ""
		_tint(_status, LOW)
	elif low and s["reserve"] > 0:
		_status.text = "LOW AMMO %s" % Keybinds.hint("reload")
		_tint(_status, LOW)
	elif low:
		_status.text = "LAST ROUNDS"
		_tint(_status, LOW)
	else:
		_status.text = ""

	# Second gun when dual-wielding.
	if player.left_wid != "":
		var la: Dictionary = player.left_ammo
		_left.text = "LEFT HAND: %s  %d / %d%s" % [String(Weapons.def(player.left_wid)["name"]).to_upper(), int(la["mag"]), int(la["reserve"]),
			"  RELOADING" if player.is_left_reloading() else ""]
	else:
		_left.text = ""

	if player.equipment != "":   # equipment carried (scripts/equipment.gd)
		_equip.text = "%s  %s" % [Keybinds.hint("equipment"), Equipment.display_name(player.equipment).to_upper()]
		_tint(_equip, Equipment.KINDS[player.equipment]["color"])
	else:
		_equip.text = ""
	var other: String = player.weapons[1 - player.active]
	var ost: Dictionary = player.ammo.get(other, {"mag": 0, "reserve": 0})
	var other_count := "" if (Weapons.unlimited(other) or Weapons.is_melee(other)) else "%d / %d" % [int(ost["mag"]), int(ost["reserve"])]
	_swap = [Keybinds.hint("swap_weapon"), String(Weapons.def(other)["name"]).to_upper(), other_count]
	var now := [s["wid"], s["mag"], player.reload_progress() if player.is_reloading() else -1.0, _swap, player.grenades.duplicate(),
		player.grenade_kind, Keybinds.hint("grenade"), Keybinds.hint("grenade_switch"), _equip.text, _left.text]
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _draw() -> void:
	if player == null or not is_instance_valid(player):
		return
	# Soft bands behind the lines above the plate.
	for l in [_left, _equip]:
		if l.text != "":
			var w: float = Style.num_font().get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			Style.strip(self, Rect2(W - w - 70.0, l.position.y + 1.0, w + 74.0, 23), Color(0.05, 0.04, 0.035, 0.6), 0.35, 0.0)
	_draw_grenades()
	# The other gun.
	var right := W - PAD
	if not _swap.is_empty():
		var x := PLATE.position.x + 14.0
		x += Style.key(self, Vector2(x, 163), _swap[0], 12, false, Color(Style.TEXT, 0.85)) + 8.0
		Style.text(self, Vector2(x, 163.5), _swap[1], 14, Color(Style.TEXT, 0.85))
		Style.text(self, Vector2(right, 163.5), _swap[2], 14, Color(Style.TEXT, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_rounds(right)


## Grenades: the selected kind lit with its count and name, then any others you carry.
func _draw_grenades() -> void:
	var y := 141.5
	var x := PLATE.position.x + 14.0
	x += Style.key(self, Vector2(x, y), Keybinds.hint("grenade"), 12, false, Color(Style.TEXT, 0.85)) + 14.0
	var kinds: Array = [player.grenade_kind]
	for k in Weapons.GRENADES.keys():
		if k != player.grenade_kind and int(player.grenades.get(k, 0)) > 0:
			kinds.append(k)
	for k in kinds:
		var n := int(player.grenades.get(k, 0))
		var on: bool = k == player.grenade_kind
		var col := Color(Style.TEXT, 0.6)
		if on:
			col = Style.GOLD.lightened(0.15) if n > 0 else Color(LOW, 0.8)
		Style.grenade(self, Vector2(x, y - 5.0), k, Color(0, 0, 0, 0.35), 1.15)
		Style.grenade(self, Vector2(x, y - 5.0), k, col, 0.95)
		x += 13.0
		x += Style.text(self, Vector2(x, y), str(n), 15, col) + 5.0
		if on:
			x += Style.text(self, Vector2(x, y), str(Weapons.GRENADES[k]["name"]).to_upper(), 12, Color(col, 0.8)) + 4.0
		x += 12.0
	var right := W - PAD
	var total := "%d/%d" % [player.grenade_total(), Weapons.MAX_GRENADES]
	right -= Style.text(self, Vector2(right, y), total, 12, Color(Style.TEXT, 0.6), HORIZONTAL_ALIGNMENT_RIGHT) + 8.0
	if kinds.size() > 1:
		Style.key(self, Vector2(right, y), Keybinds.hint("grenade_switch"), 12, true, Color(Style.TEXT, 0.6))


func _draw_rounds(right: float) -> void:
	var s := _state()
	var top := 84.0
	var span := PLATE.size.x - PAD * 2.0 - 8.0
	if s["unlimited"] or s["size"] <= 0:
		return
	var low: bool = s["mag"] <= maxi(1, s["size"] / 4)
	var col := LOW if low else Style.GOLD
	var hot := col.lightened(0.3)
	var cold := col.darkened(0.22)
	var off := Color(1, 0.95, 0.85, 0.14)
	if player.is_reloading() or s["size"] > MAX_PIPS:
		# Big magazines (minigun, flamethrower, SMG...) show a bar; so does a reload filling back up.
		var frac: float = player.reload_progress() if player.is_reloading() else float(s["mag"]) / float(s["size"])
		if player.is_reloading():
			hot = Color(1, 0.93, 0.65)
			cold = Color(1, 0.74, 0.3)
		_round(Rect2(right - span, top + 5, span, 9), off, off, 3.0)
		if frac > 0.01:
			_round(Rect2(right - span, top + 5, maxf(span * frac, 4.0), 9), hot, cold, minf(3.0, span * frac * 0.4))
		return
	# One pip per round, newest on the right; up to two rows.
	var n: int = s["size"]
	var in_mag: int = s["mag"]
	var per_row: int = mini(n, PIP_ROW)
	var step := minf(span / per_row, 25.0)
	var pip_w := step - (2.0 if step > 7.0 else 1.6)
	var pip_h := 13.0 if n <= PIP_ROW else 11.0
	for i in n:
		var x: float = right - (i % per_row) * step - pip_w
		var y: float = top + (i / per_row) * (pip_h + 3.0) + (2.0 if n <= PIP_ROW else 0.0)
		_round(Rect2(x, y, pip_w, pip_h), hot if i < in_mag else off, cold if i < in_mag else off, minf(pip_w * 0.32, 4.0))


## A round: a slim bar with its top corners cut, like a cartridge's nose.
func _round(r: Rect2, top: Color, low: Color, cut: float) -> void:
	Style.fill(self, PackedVector2Array([r.position + Vector2(cut, 0), Vector2(r.end.x - cut, r.position.y), Vector2(r.end.x, r.position.y + cut),
		r.end, Vector2(r.position.x, r.end.y), r.position + Vector2(0, cut)]), top, low)
