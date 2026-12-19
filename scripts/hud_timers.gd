extends Label
## Under the shield bar: countdowns for power weapons coming back (and power-ups
## in their last 30 seconds), and your own active power-ups.


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -300
	offset_right = 300
	offset_top = 62
	offset_bottom = 182
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 16)
	add_theme_color_override("font_outline_color", Color.BLACK)
	add_theme_constant_override("outline_size", 4)


func _process(_delta: float) -> void:
	var player: Node = get_parent().get_parent().player
	var lines: Array[String] = []
	var mine: Array[String] = []
	if player.camo_left > 0.0:
		mine.append("CAMO %d" % ceili(player.camo_left))
	if player.speed_left > 0.0:
		mine.append("SPEED %d" % ceili(player.speed_left))
	if player.damage_left > 0.0:
		mine.append("DAMAGE %d" % ceili(player.damage_left))
	if player.shield > player.MAX_SHIELD:
		mine.append("OVERSHIELD")
	if not mine.is_empty():
		lines.append("  ".join(mine))
	var coming: Array[String] = []
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.is_power() and not p.available and not p.has_method("is_drop"):
			coming.append("%s %s" % [p.display_name(), _clock(p.seconds_left())])
	# Power-ups only show for their last 30 seconds, to keep this short.
	for p in get_tree().get_nodes_in_group("powerups"):
		if not p.available and p.seconds_left() <= 30.0 and not p.is_grenades() and p.allowed():
			coming.append("%s %s" % [p.display_name(), _clock(p.seconds_left())])
	if not coming.is_empty():
		lines.append("   ".join(coming))
	text = "\n".join(lines)
	modulate = Color(1, 0.95, 0.8, 0.85)


func _clock(secs: float) -> String:
	var s := ceili(secs)
	return "%d:%02d" % [s / 60, s % 60]
