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
var _nades: Label
var _equip: Label   # equipment carried, above the panel in its own colour
var _swap: Label
var _flash := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -W - 24
	offset_right = -24
	offset_top = -H - 18
	offset_bottom = -18
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = _label(18, HORIZONTAL_ALIGNMENT_RIGHT)
	_name.position = Vector2(0, 0)
	_name.size = Vector2(W, 24)
	_count = _label(54, HORIZONTAL_ALIGNMENT_RIGHT)
	_count.position = Vector2(0, 18)
	_count.size = Vector2(W - 120, 64)
	_reserve = _label(24, HORIZONTAL_ALIGNMENT_LEFT)
	_reserve.position = Vector2(W - 112, 44)
	_reserve.size = Vector2(112, 32)
	_status = _label(16, HORIZONTAL_ALIGNMENT_RIGHT)
	_status.position = Vector2(0, 112)
	_status.size = Vector2(W, 20)
	_left = _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
	_left.position = Vector2(0, -22)
	_left.size = Vector2(W, 20)
	_nades = _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
	_nades.position = Vector2(0, 132)
	_nades.size = Vector2(W, 20)
	_swap = _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
	_swap.position = Vector2(0, 150)
	_swap.size = Vector2(W, 20)
	_equip = _label(17, HORIZONTAL_ALIGNMENT_RIGHT)
	_equip.position = Vector2(0, -46)
	_equip.size = Vector2(W, 22)


func _label(size_px: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Style.num_font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Style.TEXT)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5 if size_px > 30 else 3)
	add_child(l)
	return l


## How full the current gun is: mag, mag size, reserve, and whether it counts at all.
func _state() -> Dictionary:
	var wid: String = player.weapons[player.active]
	var d := Weapons.def(wid)
	var st: Dictionary = player.ammo.get(wid, {"mag": 0, "reserve": 0})
	return {"wid": wid, "mag": int(st["mag"]), "size": int(d.get("mag", 0)), "reserve": int(st["reserve"]),
		"melee": Weapons.is_melee(wid), "unlimited": Weapons.unlimited(wid)}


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
	_count.add_theme_color_override("font_color", col)
	_reserve.add_theme_color_override("font_color", LOW if (s["reserve"] == 0 and not s["melee"] and not s["unlimited"]) else Color(Style.TEXT, 0.7))

	# What to do next.
	var blink := fmod(_flash, 0.8) < 0.5
	if player.is_reloading():
		_status.text = "RELOADING"
		_status.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	elif d.has("charge") and player.charge > 0.0:
		var pct := clampf(player.charge / float(d["charge"]), 0.0, 1.0)
		_status.text = "CHARGED - FIRE!" if pct >= 1.0 else "CHARGING %d%%" % roundi(pct * 100.0)
		_status.add_theme_color_override("font_color", Color(0.5, 0.9, 1.0))
	elif empty_all:
		_status.text = "OUT OF AMMO - FIND ANOTHER GUN" if blink else ""
		_status.add_theme_color_override("font_color", LOW)
	elif s["mag"] == 0 and s["reserve"] > 0:
		_status.text = ("RELOAD %s" % Keybinds.hint("reload")) if blink else ""
		_status.add_theme_color_override("font_color", LOW)
	elif low and s["reserve"] > 0:
		_status.text = "LOW - RELOAD %s" % Keybinds.hint("reload")
		_status.add_theme_color_override("font_color", LOW)
	elif low:
		_status.text = "LAST ROUNDS"
		_status.add_theme_color_override("font_color", LOW)
	else:
		_status.text = ""

	# Second gun when dual-wielding.
	if player.left_wid != "":
		var la: Dictionary = player.left_ammo
		_left.text = "LEFT HAND: %s  %d / %d%s" % [String(Weapons.def(player.left_wid)["name"]).to_upper(), int(la["mag"]), int(la["reserve"]),
			"  RELOADING" if player.is_left_reloading() else ""]
	else:
		_left.text = ""

	# Grenades: the kind that's selected first.
	var nades: Array[String] = []
	for k in Weapons.GRENADES.keys():
		var n := int(player.grenades.get(k, 0))
		var label := "%s %d" % [Weapons.GRENADES[k]["name"], n]
		if k == player.grenade_kind:
			nades.push_front(Keybinds.hint("grenade") + " " + label)
		elif n > 0:
			nades.append(label)
	_nades.text = "GRENADES %d/%d   " % [player.grenade_total(), Weapons.MAX_GRENADES] + "  ".join(nades) \
		+ ("   %s next" % Keybinds.hint("grenade_switch") if nades.size() > 1 else "")
	if player.equipment != "":   # equipment carried (scripts/equipment.gd)
		_equip.text = "%s %s" % [Keybinds.hint("equipment"), Equipment.display_name(player.equipment).to_upper()]
		_equip.add_theme_color_override("font_color", Equipment.KINDS[player.equipment]["color"])
	else:
		_equip.text = ""
	var other: String = player.weapons[1 - player.active]
	var ost: Dictionary = player.ammo.get(other, {"mag": 0, "reserve": 0})
	var other_count := "" if (Weapons.unlimited(other) or Weapons.is_melee(other)) else "  %d / %d" % [int(ost["mag"]), int(ost["reserve"])]
	_swap.text = "%s %s%s" % [Keybinds.hint("swap_weapon"), Weapons.def(other)["name"], other_count]
	queue_redraw()


var _bg: StyleBoxFlat


func _backing() -> StyleBoxFlat:
	if _bg == null:
		_bg = StyleBoxFlat.new()
		_bg.bg_color = Color(0, 0, 0, 0.38)
		_bg.set_corner_radius_all(10)
		_bg.shadow_color = Color(0, 0, 0, 0.25)
		_bg.shadow_size = 12
	return _bg


func _draw() -> void:
	if player == null or not is_instance_valid(player):
		return
	# A brass-edged plate so the numbers read over any gun or map.
	Style.plate(self, Rect2(W - 300, -4, 304, 176), Style.EDGE, 14.0)
	var s := _state()
	var top := 84.0
	var right := W
	if s["unlimited"] or s["size"] <= 0:
		return
	var low: bool = s["mag"] <= maxi(1, s["size"] / 4)
	var full_col := LOW if low else Style.GOLD
	var empty_col := Color(1, 1, 1, 0.18)
	if player.is_reloading():
		# The magazine fills back up while you reload.
		var t: float = player.reload_progress()
		draw_rect(Rect2(right - 260, top + 4, 260, 8), empty_col)
		draw_rect(Rect2(right - 260, top + 4, 260 * t, 8), Color(1, 0.85, 0.4))
		return
	if s["size"] > MAX_PIPS:
		# Big magazines (minigun, flamethrower, SMG...): a bar.
		var frac := float(s["mag"]) / float(s["size"])
		draw_rect(Rect2(right - 260, top + 4, 260, 8), empty_col)
		draw_rect(Rect2(right - 260, top + 4, 260 * frac, 8), full_col)
		return
	# One pip per round, newest on the right; up to two rows.
	var size: int = s["size"]
	var in_mag: int = s["mag"]
	var per_row: int = mini(size, PIP_ROW)
	var pip_w: float = clampf(260.0 / per_row - 2.0, 4.0, 22.0)
	var pip_h: float = 12.0 if size <= 12 else 9.0
	for i in size:
		var row: int = i / per_row
		var col_i: int = i % per_row
		var x: float = right - (col_i + 1) * (pip_w + 2.0)
		var y: float = top + row * (pip_h + 3.0)
		draw_rect(Rect2(x, y, pip_w, pip_h), full_col if i < in_mag else empty_col)
