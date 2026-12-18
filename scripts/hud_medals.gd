extends VBoxContainer
## Medals you just earned, stacked top-right under the scores. Each stays a few seconds.

const SHOW_TIME := 3.5
const SILLY := ["Hot Potato", "Bullseye", "From the Grave", "Two for One", "Rocket Science", "BulletMan",
	"Bonk!", "Toasted", "Boing", "Shish Kebab", "Reeled In", "Mowed Down", "Chop Chop", "Stuck!"]


func _ready() -> void:
	# Pinned to the top-right corner, under the score list.
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -280
	offset_right = -20
	offset_top = 190
	offset_bottom = 490
	alignment = BoxContainer.ALIGNMENT_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	Net.medal_earned.connect(show_medal)


func show_medal(medal: String) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	var col := _color(medal)
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.75)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.border_width_left = 8
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = medal.to_upper()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", col.lightened(0.3))
	panel.add_child(l)
	add_child(panel)
	while get_child_count() > 5:
		get_child(0).free()
	# Pop in, wait, fade out.
	panel.scale = Vector2(1.3, 1.3)
	panel.pivot_offset = Vector2(240, 16)
	var tw := panel.create_tween()
	tw.tween_property(panel, "scale", Vector2.ONE, 0.15)
	tw.tween_interval(SHOW_TIME)
	tw.tween_property(panel, "modulate:a", 0.0, 0.4)
	tw.tween_callback(panel.queue_free)


func _color(medal: String) -> Color:
	if medal in SILLY:
		return Color(0.95, 0.4, 0.85)
	if medal.ends_with("Kill"):
		return Color(1.0, 0.55, 0.1)
	if medal in ["On Fire", "Unstoppable", "Untouchable"]:
		return Color(1.0, 0.25, 0.2)
	return Color(1.0, 0.82, 0.3)
