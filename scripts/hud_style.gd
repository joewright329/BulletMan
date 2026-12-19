extends RefCounted
## The in-game HUD's look, shared by every HUD piece: dark gunmetal plates with
## chamfered corners and a thin brass edge, Oswald for numbers and Cinzel for
## titles, bone-white text, and the menu's gold and ember for accents.

const Look := preload("res://scripts/ui/menu_look.gd")

const PLATE := Color(0.055, 0.045, 0.04, 0.66)
const PLATE_LIGHT := Color(1.0, 0.85, 0.6, 0.06)
const EDGE := Color(0.91, 0.69, 0.29, 0.55)     # brass
const EDGE_DIM := Color(0.91, 0.69, 0.29, 0.22)
const TEXT := Color(0.92, 0.86, 0.76)            # bone
const GOLD := Color(0.91, 0.69, 0.29)
const EMBER := Color(0.88, 0.44, 0.23)
const SHIELD := Color(0.62, 0.86, 1.0)           # pale arc-blue
const SHIELD_DIM := Color(0.62, 0.86, 1.0, 0.13)
const OVERSHIELD := Color(1.0, 0.78, 0.32)
const HEALTH := Color(0.86, 0.25, 0.17)
const DANGER := Color(1.0, 0.3, 0.22)
const MATE := Color(0.55, 0.95, 0.75)


static func num_font() -> Font:
	return Look.sans(700)


static func title_font() -> Font:
	return Look.serif(800)


## A plate: a dark panel with two chamfered corners, a faint light band along the
## top and a brass outline. cut = size of the chamfers.
static func plate(ci: CanvasItem, r: Rect2, edge := EDGE, cut := 10.0, fill := PLATE) -> void:
	var p := PackedVector2Array([
		r.position + Vector2(cut, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - cut), r.end - Vector2(cut, 0),
		Vector2(r.position.x, r.end.y), r.position + Vector2(0, cut)])
	ci.draw_colored_polygon(p, fill)
	ci.draw_rect(Rect2(r.position + Vector2(cut, 1), Vector2(r.size.x - cut - 1, 3)), PLATE_LIGHT)
	var outline := p.duplicate()
	outline.append(p[0])
	ci.draw_polyline(outline, edge, 1.5, true)
	# Rivets on the square corners.
	ci.draw_circle(Vector2(r.end.x - 5, r.position.y + 5), 1.6, edge)
	ci.draw_circle(Vector2(r.position.x + 5, r.end.y - 5), 1.6, edge)


## The same plate as a StyleBox, for containers (kill feed rows, score panel).
static func plate_box(edge := EDGE, left := 0, skew := 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PLATE
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.border_width_left = left if left > 0 else 1
	sb.corner_detail = 1
	sb.corner_radius_top_left = 0
	sb.set_content_margin_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.skew = Vector2(skew, 0)
	return sb


static func label(size_px: int, colour := TEXT, font: Font = null, outline := 3) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font if font else num_font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	return l
