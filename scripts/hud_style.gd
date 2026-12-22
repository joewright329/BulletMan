extends RefCounted
## The in-game HUD's look, shared by every HUD piece: smoked-glass plates with
## chamfered corners and a hairline brass edge, Oswald for numbers and Cinzel for
## titles, bone-white text, and the menu's gold and ember for accents.

const Look := preload("res://scripts/ui/menu_look.gd")

const GLASS_TOP := Color(0.10, 0.085, 0.075, 0.40)   # smoked glass, darker towards the bottom
const GLASS_MID := Color(0.07, 0.058, 0.05, 0.54)
const GLASS_LOW := Color(0.045, 0.037, 0.032, 0.66)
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


static var _num: Font
static var _title: Font


static func num_font() -> Font:
	if _num == null:
		_num = Look.sans(700)
	return _num


static func title_font() -> Font:
	if _title == null:
		_title = Look.serif(800)
	return _title

## ---- Crisp shapes. Godot's filled polygons have jagged edges and its smooth lines
## are blurry at some window sizes, so the HUD draws its own: every shape gets a soft
## edge exactly one screen pixel wide, at 1080p, 1440p and Retina alike.

## One screen pixel, in HUD units.
static func px(ci: CanvasItem) -> float:
	var s := ci.get_viewport().get_final_transform().get_scale().x if ci.is_inside_tree() else 1.0
	return 1.0 / maxf(s, 0.25)


## Offsets a closed convex outline (clockwise on screen) outwards by d.
static func _grow(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		var e0 := (p[i] - p[(i + n - 1) % n]).normalized()
		var e1 := (p[(i + 1) % n] - p[i]).normalized()
		var n0 := Vector2(e0.y, -e0.x)
		var n1 := Vector2(e1.y, -e1.x)
		var m := (n0 + n1).normalized()
		out.append(p[i] + m * d / maxf(m.dot(n1), 0.35))
	return out


static func _loops(ci: CanvasItem, loops: Array, cols: Array, closed := true) -> void:
	var pts := PackedVector2Array()
	var cl := PackedColorArray()
	var idx := PackedInt32Array()
	var n: int = loops[0].size()
	for k in loops.size():
		pts.append_array(loops[k])
		cl.append_array(cols[k])
	for k in loops.size() - 1:
		for i in (n if closed else n - 1):
			var a := k * n + i
			var b := k * n + (i + 1) % n
			idx.append_array([a, b, a + n, b, b + n, a + n])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cl)


static func _flat(c: Color, n: int) -> PackedColorArray:
	var a := PackedColorArray()
	a.resize(n)
	a.fill(c)
	return a


## A filled convex shape, top colour to bottom colour. soft = extra blur in HUD units (glows, shadows).
static func fill(ci: CanvasItem, p: PackedVector2Array, top: Color, bottom := Color(0, 0, 0, -1), soft := 0.0) -> void:
	if bottom.a < 0.0:
		bottom = top
	var n := p.size()
	var area := 0.0
	var y0 := INF
	var y1 := -INF
	for i in n:
		area += p[i].cross(p[(i + 1) % n])
		y0 = minf(y0, p[i].y)
		y1 = maxf(y1, p[i].y)
	if absf(area) < 0.01:
		return
	if area < 0.0:
		p = p.duplicate()
		p.reverse()
	var f := px(ci) * 0.5
	var inner := _grow(p, -f)
	var outer := _grow(p, f + soft)
	var pts := inner.duplicate()
	pts.append_array(outer)
	var cols := PackedColorArray()
	for v in p:
		cols.append(top.lerp(bottom, (v.y - y0) / maxf(y1 - y0, 0.001)))
	for i in n:
		cols.append(Color(cols[i], 0.0))
	var idx := PackedInt32Array()
	for i in range(1, n - 1):
		idx.append_array([0, i, i + 1])
	for i in n:
		var j := (i + 1) % n
		idx.append_array([i, j, n + i, j, n + j, n + i])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)


## The outline of a convex shape, w wide.
static func ring(ci: CanvasItem, p: PackedVector2Array, w: float, top: Color, bottom := Color(0, 0, 0, -1)) -> void:
	if bottom.a < 0.0:
		bottom = top
	var f := px(ci) * 0.5
	w = maxf(w, px(ci))
	var y0 := INF
	var y1 := -INF
	for v in p:
		y0 = minf(y0, v.y)
		y1 = maxf(y1, v.y)
	var on := PackedColorArray()
	var off := PackedColorArray()
	for v in p:
		var c := top.lerp(bottom, (v.y - y0) / maxf(y1 - y0, 0.001))
		on.append(c)
		off.append(Color(c, 0.0))
	_loops(ci, [_grow(p, -w / 2.0 - f), _grow(p, -w / 2.0 + f), _grow(p, w / 2.0 - f), _grow(p, w / 2.0 + f)], [off, on, on, off])


## A straight bar from a to b, w wide.
static func bar(ci: CanvasItem, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var s := (b - a).normalized().orthogonal() * maxf(w, px(ci)) * 0.5
	fill(ci, PackedVector2Array([a + s, b + s, b - s, a - s]), col)


static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color, soft := 0.0) -> void:
	var p := PackedVector2Array()
	var n := clampi(int(r * 2.0) + 10, 12, 64)
	for i in n:
		p.append(c + Vector2.from_angle(i * TAU / n) * r)
	fill(ci, p, col, col, soft)


## Part of a circle, w wide. taper: thins and fades towards both ends.
static func arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, taper := false) -> void:
	var f := px(ci) * 0.5
	var full := a1 - a0 > TAU - 0.001
	var n := clampi(int(absf(a1 - a0) * (r + 12.0) / 3.0) + 3, 8, 96)
	var loops: Array = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var on := PackedColorArray()
	for i in n:
		var t := float(i) / (n if full else n - 1)
		var d := Vector2.from_angle(lerpf(a0, a1, t))
		var k := sqrt(sin(t * PI)) if taper else 1.0
		var h := maxf(w * k, f * 2.0) * 0.5
		loops[0].append(c + d * (r - h - f))
		loops[1].append(c + d * (r - h + f))
		loops[2].append(c + d * (r + h - f))
		loops[3].append(c + d * (r + h + f))
		on.append(Color(col, col.a * (minf(k * 1.3, 1.0) if taper else 1.0)))
	var off := PackedColorArray()
	for o in on:
		off.append(Color(o, 0.0))
	_loops(ci, loops, [off, on, on, off], full)


## The chamfered plate outline: top-left and bottom-right corners cut.
static func plate_points(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		r.position + Vector2(cut, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - cut), r.end - Vector2(cut, 0),
		Vector2(r.position.x, r.end.y), r.position + Vector2(0, cut)])


## A plate: smoked glass with two chamfered corners, a soft shadow so it reads on
## snow, a hairline brass edge, and brighter brass on the two cut corners.
static func plate(ci: CanvasItem, r: Rect2, edge := EDGE, cut := 10.0) -> void:
	var p := plate_points(r, cut)
	glass(ci, p, edge)
	var k := cut * 0.9
	for s in [[p[5] + Vector2(0, k), p[5], p[0], p[0] + Vector2(k, 0)], [p[2] - Vector2(0, k), p[2], p[3], p[3] - Vector2(k, 0)]]:
		for i in 3:
			bar(ci, s[i], s[i + 1], 1.8, Color(edge, minf(edge.a * 1.7, 1.0)))


## Smoked glass of any convex shape.
static func glass(ci: CanvasItem, p: PackedVector2Array, edge := EDGE) -> void:
	fill(ci, p, Color(0, 0, 0, 0.2), Color(0, 0, 0, 0.28), 9.0)
	fill(ci, p, GLASS_TOP, GLASS_LOW)
	ring(ci, p, 1.0, Color(edge, edge.a * 0.75), Color(edge, edge.a * 0.4))


## The same plate as a StyleBox, for containers (kill feed rows, score panel).
static func plate_box(edge := EDGE, left := 0, _skew := 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS_MID
	sb.border_color = Color(edge, edge.a * 0.8)
	sb.set_border_width_all(1)
	sb.border_width_left = left if left > 0 else 1
	sb.corner_detail = 1          # a one-step corner is a straight cut
	sb.corner_radius_top_left = 0 if left > 0 else 9
	sb.corner_radius_bottom_right = 7 if left > 0 else 9
	sb.shadow_color = Color(0, 0, 0, 0.16)
	sb.shadow_size = 7
	sb.set_content_margin_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	return sb


static func label(size_px: int, colour := TEXT, font: Font = null, outline := 3) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font if font else num_font())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", outline)
	return l


## Text drawn straight onto a HUD piece, with the same thin dark outline as label().
## at = the left end of the baseline, or the right end / middle with align.
static func text(ci: CanvasItem, at: Vector2, s: String, size_px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = null) -> float:
	var f := font if font else num_font()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= w
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= w / 2.0
	ci.draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 3, Color(0, 0, 0, 0.7 * col.a))
	ci.draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)
	return w


## A small key cap ("[E]" draws as E in a box) with its right or left end at x. Returns its width.
static func key(ci: CanvasItem, at: Vector2, hint: String, size_px := 13, right := false, col := TEXT) -> float:
	var s := hint.trim_prefix("[").trim_suffix("]").to_upper()
	var f := num_font()
	var w := maxf(f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + 9.0, size_px + 6.0)
	var h := size_px + 6.0
	var x := at.x - w if right else at.x
	var r := Rect2(x, at.y - size_px - 1.0, w, h)
	var p := PackedVector2Array([r.position + Vector2(3, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(0, 3),
		r.end - Vector2(3, 0), Vector2(r.position.x, r.end.y), r.position + Vector2(0, 3)])
	fill(ci, p, Color(0, 0, 0, 0.45))
	ring(ci, p, 1.0, Color(col, 0.6 * col.a))
	ci.draw_string(f, Vector2(x + (w - f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x) / 2.0, at.y),
		s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)
	return w


## A soft wash round the screen edges (hurt, shield broken): strongest at the rim, gone by depth in.
static func rim(ci: CanvasItem, s: Vector2, depth: float, col: Color) -> void:
	var o := PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)])
	var d := Vector2(depth, depth)
	var loops := [o]
	var cols := [_flat(col, 4)]
	for k in [0.35, 0.7, 1.0]:   # falls off as a curve, not a straight ramp
		var q: Vector2 = d * k
		loops.append(PackedVector2Array([q, Vector2(s.x - q.x, q.y), s - q, Vector2(q.x, s.y - q.y)]))
		cols.append(_flat(Color(col, col.a * (1.0 - k) * (1.0 - k)), 4))
	_loops(ci, loops, cols)


## A soft dark band behind loose text: full in the middle, gone at one or both ends.
static func strip(ci: CanvasItem, r: Rect2, col: Color, fade_left := 0.3, fade_right := 0.3) -> void:
	var f := px(ci)
	var xs := [r.position.x, r.position.x + r.size.x * fade_left, r.end.x - r.size.x * fade_right, r.end.x]
	var k := [0.0 if fade_left > 0.0 else 1.0, 1.0, 1.0, 0.0 if fade_right > 0.0 else 1.0]
	var loops: Array = []
	var cols: Array = []
	for y in [[r.position.y - f, 0.0], [r.position.y, 1.0], [r.end.y, 1.0], [r.end.y + f, 0.0]]:
		var pts := PackedVector2Array()
		var cl := PackedColorArray()
		for i in 4:
			pts.append(Vector2(xs[i], y[0]))
			cl.append(Color(col, col.a * k[i] * y[1]))
		loops.append(pts)
		cols.append(cl)
	_loops(ci, loops, cols, false)


static func star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	for i in 5:
		var a := -PI / 2.0 + i * TAU / 5.0
		fill(ci, PackedVector2Array([c, c + Vector2.from_angle(a - TAU / 10.0) * r * 0.45, c + Vector2.from_angle(a) * r,
			c + Vector2.from_angle(a + TAU / 10.0) * r * 0.45]), col)


## A grenade, drawn small: "sticky" is a spiked ball, mines are discs, the rest a round body with a lever.
static func grenade(ci: CanvasItem, c: Vector2, kind: String, col: Color, u := 1.0) -> void:
	match kind:
		"sticky":
			for i in 6:
				var d := Vector2.from_angle(i * TAU / 6.0 + PI / 6.0)
				bar(ci, c + d * 3.0 * u, c + d * 7.6 * u, 1.8 * u, col)
			disc(ci, c, 4.6 * u, col)
		"prox", "remote":
			fill(ci, PackedVector2Array([c + Vector2(-4, -3) * u, c + Vector2(4, -3) * u, c + Vector2(8, 4) * u, c + Vector2(-8, 4) * u]), col)
			disc(ci, c + Vector2(0, -5.6) * u, 1.7 * u, col)
			if kind == "remote":
				bar(ci, c + Vector2(5, -3) * u, c + Vector2(7, -8) * u, 1.3 * u, col)
		_:
			disc(ci, c + Vector2(0, 1.5) * u, 5.6 * u, col)
			fill(ci, PackedVector2Array([c + Vector2(-2.4, -7) * u, c + Vector2(2.4, -7) * u, c + Vector2(2.4, -4) * u, c + Vector2(-2.4, -4) * u]), col)
			bar(ci, c + Vector2(2, -6.4) * u, c + Vector2(7, -1.5) * u, 1.6 * u, col)
