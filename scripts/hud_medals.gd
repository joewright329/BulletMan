extends VBoxContainer
## Medals you just earned, stacked top-right under the scores (hud.gd keeps them below the list). Each stays a few seconds.

const Style := preload("res://scripts/hud_style.gd")
const MULTI := ["Double", "Triple", "Quad", "Mega", "Ultra"]
const SHOW_TIME := 3.5
const SILLY := ["Hot Potato", "Bullseye", "From the Grave", "Two for One", "Rocket Science", "BulletMan",
	"Bonk!", "Toasted", "Boing", "Shish Kebab", "Reeled In", "Mowed Down", "Chop Chop", "Stuck!"]


func _ready() -> void:
	# Pinned to the top-right corner, under the score list.
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -280
	offset_right = -22
	offset_top = 190
	offset_bottom = 490
	alignment = BoxContainer.ALIGNMENT_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)
	Net.medal_earned.connect(show_medal)


func show_medal(medal: String) -> void:
	var m := Control.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.custom_minimum_size = Vector2(260, 36)
	m.draw.connect(_draw_medal.bind(m, medal, _color(medal)))
	add_child(m)
	while get_child_count() > 5:
		get_child(0).free()
	# Pop in, wait, fade out.
	m.scale = Vector2(1.3, 1.3)
	m.pivot_offset = Vector2(240, 18)
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector2.ONE, 0.15)
	tw.tween_interval(SHOW_TIME)
	tw.tween_property(m, "modulate:a", 0.0, 0.4)
	tw.tween_callback(m.queue_free)


## The name on a band that fades out to the left, and a metal badge at the right edge.
func _draw_medal(m: Control, medal: String, col: Color) -> void:
	var w := Style.num_font().get_string_size(medal.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var right := m.size.x
	Style.strip(m, Rect2(right - w - 96.0, 5, w + 78.0, 26), Color(0.05, 0.04, 0.035, 0.66), 0.4, 0.0)
	Style.text(m, Vector2(right - 44.0, 24.5), medal.to_upper(), 18, col.lightened(0.42), HORIZONTAL_ALIGNMENT_RIGHT)
	var c := Vector2(right - 18.0, 18.0)
	var hexa := func(r: float) -> PackedVector2Array:
		var p := PackedVector2Array()
		for i in 6:
			p.append(c + Vector2.from_angle(-PI / 2.0 + i * TAU / 6.0) * r)
		return p
	Style.fill(m, hexa.call(17.5), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.45), 3.0)
	Style.fill(m, hexa.call(17.0), col.lightened(0.55), col.darkened(0.5))
	Style.fill(m, hexa.call(14.0), col.darkened(0.72), col.darkened(0.45))
	var ink := col.lightened(0.5)
	var n := 1 + MULTI.find(medal.get_slice(" ", 0))
	if medal in SILLY:   # a grin
		Style.disc(m, c + Vector2(-3.6, -3), 1.7, ink)
		Style.disc(m, c + Vector2(3.6, -3), 1.7, ink)
		Style.arc(m, c + Vector2(0, -0.5), 6.0, 0.35, PI - 0.35, 2.0, ink)
	elif medal.ends_with("Kill") and n > 0:   # one stripe per kill
		n = mini(n + 1, 4)
		for i in n:
			var y := (i - (n - 1) / 2.0) * 4.2 - 1.5
			Style.bar(m, c + Vector2(-6.5, y + 3.2), c + Vector2(0.4, y), 2.2, ink)
			Style.bar(m, c + Vector2(6.5, y + 3.2), c + Vector2(-0.4, y), 2.2, ink)
	elif medal in ["On Fire", "Unstoppable", "Untouchable"]:   # a flame
		Style.fill(m, PackedVector2Array([c + Vector2(0.5, -9), c + Vector2(4.8, -1.5), c + Vector2(5.2, 3), c + Vector2(2.6, 7),
			c + Vector2(-2.6, 7), c + Vector2(-5.2, 3), c + Vector2(-4.4, -1)]), ink, col)
		Style.fill(m, PackedVector2Array([c + Vector2(0, -0.5), c + Vector2(2.4, 3.6), c + Vector2(0, 6), c + Vector2(-2.4, 3.6)]), col.darkened(0.6))
	elif medal == "Headshot":
		Style.arc(m, c, 6.0, 0.0, TAU, 1.8, ink)
		for i in 4:
			var d := Vector2.from_angle(i * PI / 2.0)
			Style.bar(m, c + d * 4.0, c + d * 9.0, 1.8, ink)
		Style.disc(m, c, 1.8, ink)
	else:
		Style.star(m, c + Vector2(0, 0.6), 9.0, ink)


func _color(medal: String) -> Color:
	if medal in SILLY:
		return Color(0.95, 0.4, 0.85)
	if medal.ends_with("Kill"):
		return Color(1.0, 0.55, 0.1)
	if medal in ["On Fire", "Unstoppable", "Untouchable"]:
		return Color(1.0, 0.25, 0.2)
	return Color(1.0, 0.82, 0.3)
