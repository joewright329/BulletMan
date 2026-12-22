extends Control
## Under the shield bar: countdowns for power weapons coming back (and power-ups
## in their last 30 seconds), and your own active power-ups.

const Style := preload("res://scripts/hud_style.gd")
const SIZE := 14

var _rows: Array = []     # each row: [[name, value, colour], ...]


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -420
	offset_right = 420
	offset_top = 78
	offset_bottom = 134
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 6 != 0:
		return   # these only change once a second
	var player: Node = get_parent().get_parent().player
	var rows: Array = []
	var mine: Array = []
	if player.camo_left > 0.0:
		mine.append(["CAMO", str(ceili(player.camo_left)), Color(0.6, 0.85, 1.0)])
	if player.speed_left > 0.0:
		mine.append(["SPEED", str(ceili(player.speed_left)), Color(0.6, 1.0, 0.6)])
	if player.damage_left > 0.0:
		mine.append(["DAMAGE", str(ceili(player.damage_left)), Color(1.0, 0.5, 0.4)])
	if player.shield > player.MAX_SHIELD:
		mine.append(["OVERSHIELD", "", Style.OVERSHIELD])
	if not mine.is_empty():
		rows.append(mine)
	var coming: Array = []
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.is_power() and not p.available and not p.has_method("is_drop"):
			coming.append([str(p.display_name()).to_upper(), _clock(p.seconds_left()), Color(Style.TEXT, 0.75)])
	# Power-ups only show for their last 30 seconds, to keep this short.
	for p in get_tree().get_nodes_in_group("powerups"):
		if not p.available and p.seconds_left() <= 30.0 and not p.is_grenades() and p.allowed():
			coming.append([str(p.display_name()).to_upper(), _clock(p.seconds_left()), Color(Style.TEXT, 0.75)])
	if not coming.is_empty():
		rows.append(coming)
	if rows != _rows:
		_rows = rows
		queue_redraw()


func _draw() -> void:
	var f := Style.num_font()
	for i in _rows.size():
		var w := -24.0
		for p in _rows[i]:
			w += f.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + 24.0
			if p[1] != "":
				w += f.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + 6.0
		var y := i * 25.0
		var x := (size.x - w) / 2.0
		Style.strip(self, Rect2(x - 44.0, y, w + 88.0, 22), Color(0.04, 0.03, 0.03, 0.5), 0.2, 0.2)
		for p in _rows[i]:
			x += Style.text(self, Vector2(x, y + 16.5), p[0], SIZE, p[2])
			if p[1] != "":
				x += 6.0 + Style.text(self, Vector2(x + 6.0, y + 16.5), p[1], SIZE, Style.GOLD.lightened(0.2))
			x += 24.0


func _clock(secs: float) -> String:
	var s := ceili(secs)
	return "%d:%02d" % [s / 60, s % 60]
