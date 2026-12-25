extends RefCounted
## The gritty menu look: colours, fonts, theme, backdrop and menu sounds.
## Everything is made in code. Fonts: Cinzel and Oswald (SIL Open Font License, see fonts/).

const COAL := Color("0e0b09")
const SOOT := Color("17110d")
const IRON := Color("4a4038")
const GOLD := Color("e8b04a")
const GOLD_DARK := Color("7a4a12")
const BONE := Color("d8c8ac")
const DUST := Color("b9a98f")
const EMBER := Color("e0703a")
const PLAYER_COLOURS := [Color("a4161a"), Color("2f5d8a"), Color("3f7d3a"), Color("b5651d"), Color("6b3fa0"), Color("2a8a8a"), Color("c9c2b0"), Color("1f8f6a")]

const CINZEL := preload("res://fonts/Cinzel.ttf")
const OSWALD := preload("res://fonts/Oswald.ttf")
const LOGO := preload("res://fonts/BulletManLogo.ttf")  # only B U L E T M A N; the B's gaps are bullets (tools/logo/)


static func serif(weight := 900) -> Font:
	var f := FontVariation.new()
	f.base_font = CINZEL
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f


static func sans(weight := 600) -> Font:
	var f := FontVariation.new()
	f.base_font = OSWALD
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f


static func _box(bg: Color, border: Color, width := 2, glow := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_content_margin_all(10)
	if glow.a > 0.0:
		sb.shadow_color = glow
		sb.shadow_size = 14
	return sb


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = sans()
	t.default_font_size = 20
	# Buttons: dark iron slabs; the focused one glows gold.
	var glow := Color(1.0, 0.55, 0.12, 0.45)
	t.set_stylebox("normal", "Button", _box(SOOT, IRON))
	t.set_stylebox("hover", "Button", _box(GOLD, Color("ffd98a"), 2, glow))
	t.set_stylebox("focus", "Button", _box(GOLD, Color("ffd98a"), 2, glow))
	t.set_stylebox("pressed", "Button", _box(Color("c98f2c"), Color("ffd98a"), 2, glow))
	t.set_stylebox("disabled", "Button", _box(Color("120d0a"), Color("2a241f")))
	t.set_color("font_color", "Button", BONE)
	t.set_color("font_hover_color", "Button", Color("1a0d05"))
	t.set_color("font_focus_color", "Button", Color("1a0d05"))
	t.set_color("font_pressed_color", "Button", Color("1a0d05"))
	t.set_color("font_hover_pressed_color", "Button", Color("1a0d05"))
	t.set_color("font_disabled_color", "Button", Color("6a5e50"))
	t.set_font("font", "Button", sans(700))
	t.set_font_size("font_size", "Button", 22)
	t.set_constant("outline_size", "Button", 0)
	# Character tiles: iron frame, gold when picked.
	t.set_type_variation("Tile", "Button")
	t.set_stylebox("normal", "Tile", _box(Color("2a1410"), IRON, 4))
	t.set_stylebox("hover", "Tile", _box(Color("2a1410"), Color("ffd98a"), 4, glow))
	t.set_stylebox("focus", "Tile", _box(Color(0, 0, 0, 0), GOLD, 4, glow))
	t.set_stylebox("pressed", "Tile", _box(Color("3a1a10"), GOLD, 4, glow))
	t.set_stylebox("hover_pressed", "Tile", _box(Color("3a1a10"), GOLD, 4, glow))
	# Game mode cards.
	t.set_type_variation("ModeCard", "Button")
	t.set_stylebox("normal", "ModeCard", _box(SOOT, IRON, 3))
	for st in ["hover", "focus", "pressed"]:
		t.set_stylebox(st, "ModeCard", _box(Color("2a1810"), GOLD, 3, glow))
	t.set_font("font", "ModeCard", serif(900))
	t.set_font_size("font_size", "ModeCard", 24)
	t.set_color("font_color", "ModeCard", GOLD)
	t.set_constant("h_separation", "ModeCard", 0)
	# Map choice: iron slab, gold border when chosen.
	t.set_type_variation("MapPick", "Button")
	t.set_stylebox("pressed", "MapPick", _box(Color("2a1810"), GOLD, 3, glow))
	t.set_color("font_pressed_color", "MapPick", GOLD)
	# Panels.
	t.set_type_variation("Card", "PanelContainer")
	var card := _box(SOOT, IRON, 3)
	card.set_content_margin_all(12)
	t.set_stylebox("panel", "Card", card)
	# Text fields.
	t.set_stylebox("normal", "LineEdit", _box(SOOT, IRON))
	t.set_stylebox("focus", "LineEdit", _box(SOOT, GOLD))
	t.set_color("font_color", "LineEdit", BONE)
	t.set_color("font_placeholder_color", "LineEdit", Color("8a7c66"))
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_font_size("font_size", "LineEdit", 20)
	# Loading bar.
	t.set_stylebox("background", "ProgressBar", _box(SOOT, IRON))
	var fill := _box(GOLD, GOLD, 0, glow)
	fill.set_content_margin_all(0)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_stylebox("panel", "TooltipPanel", _box(SOOT, IRON))
	# Title menu items (Halo 3 / Reach style): plain words on the art; the picked one
	# gets a gold bar that fades out to the right, with an ember notch on its left.
	t.set_type_variation("MenuItem", "Button")
	var plain := StyleBoxEmpty.new()
	plain.content_margin_left = 26
	plain.content_margin_right = 12
	t.set_stylebox("normal", "MenuItem", plain)
	t.set_stylebox("disabled", "MenuItem", plain)
	var lit := _fade_bar(GOLD, 0.95)
	t.set_stylebox("hover", "MenuItem", lit)
	t.set_stylebox("focus", "MenuItem", lit)
	t.set_stylebox("pressed", "MenuItem", _fade_bar(Color("c98f2c"), 1.0))
	t.set_font("font", "MenuItem", spaced(sans(600), 3))
	t.set_font_size("font_size", "MenuItem", 25)
	t.set_color("font_color", "MenuItem", BONE)
	t.set_color("font_outline_color", "MenuItem", Color(0, 0, 0, 0.7))
	t.set_constant("outline_size", "MenuItem", 4)
	# Join list rows: a dark glass strip; the picked one gets a gold frame and a warm wash.
	t.set_type_variation("Row", "Button")
	t.set_stylebox("normal", "Row", _box(Color(0.06, 0.045, 0.035, 0.86), Color("2e2620"), 1))
	t.set_stylebox("disabled", "Row", _box(Color(0.05, 0.04, 0.035, 0.6), Color("221c18"), 1))
	var row_lit := _box(Color(0.24, 0.15, 0.06, 0.92), GOLD, 2, glow)
	row_lit.shadow_size = 8
	t.set_stylebox("hover", "Row", row_lit)
	t.set_stylebox("focus", "Row", row_lit)
	t.set_stylebox("pressed", "Row", row_lit)
	# Glass panels on top of art (Join details, loading tip, title name plate).
	t.set_type_variation("Glass", "PanelContainer")
	var glass := _box(Color(0.05, 0.035, 0.028, 0.82), Color(0.91, 0.69, 0.29, 0.35), 1)
	glass.set_content_margin_all(16)
	t.set_stylebox("panel", "Glass", glass)
	return t


## A gold bar for the picked menu item: solid on the left, fading out to the right.
static func _fade_bar(colour: Color, alpha: float) -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.012, 0.02, 0.55, 1.0])
	g.colors = PackedColorArray([EMBER, EMBER, Color(colour, alpha), Color(colour, alpha * 0.75), Color(colour, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	var sb := StyleBoxTexture.new()
	sb.texture = gt
	sb.content_margin_left = 26
	sb.content_margin_right = 12
	return sb


## A font with extra space between letters.
static func spaced(f: Font, gap: int) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = gap
	return v


## The bottom strip of button hints, Halo style: [key] what it does, [key] what it does.
## entries: [["ENTER", "SELECT"], ["ESC", "BACK"]]. right: text for the far right (build).
static func hint_bar(entries: Array, right := "") -> Control:
	var bar := Control.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -46
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.015, 0.01, 0.0))
	g.set_color(1, Color(0.02, 0.015, 0.01, 0.78))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.offset_top = -24
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(shade)
	var line := ColorRect.new()
	line.color = Color(GOLD, 0.22)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_bottom = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(line)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 40
	row.offset_right = -40
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)
	for e in entries:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 7)
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pair)
		var key := PanelContainer.new()
		var kb := _box(Color(0.85, 0.78, 0.67, 0.92), Color(1, 1, 1, 0.0), 0)
		kb.set_corner_radius_all(3)
		kb.content_margin_left = 6
		kb.content_margin_right = 6
		kb.content_margin_top = 0
		kb.content_margin_bottom = 0
		key.add_theme_stylebox_override("panel", kb)
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(key)
		var kl := caption(str(e[0]), 13, 1, COAL, sans(700))
		key.add_child(kl)
		var what := caption(str(e[1]), 14, 3, DUST)
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(what)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	if right != "":
		var r := caption(right, 13, 4, Color(DUST, 0.7))
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(r)
	return bar


## Slowly pushes a full-screen picture in and out (the "living photo" of Halo's
## menus and loading screens). Call after it is in the tree.
static func drift(r: Control, seconds := 26.0, zoom := 1.07) -> void:
	var set_pivot := func() -> void: r.pivot_offset = r.size * Vector2(0.55, 0.45)
	r.resized.connect(set_pivot)
	set_pivot.call()
	var tw := r.create_tween().set_loops()
	tw.tween_property(r, "scale", Vector2.ONE * zoom, seconds * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(r, "scale", Vector2.ONE, seconds * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Embers drifting up from the bottom of the screen.
static func embers(amount := 46) -> Control:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = Vector2(0.15, -1)
	p.spread = 18.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 22.0
	p.initial_velocity_max = 60.0
	p.scale_amount_min = 1.2
	p.scale_amount_max = 3.2
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 0.6, 0.2, 0.0), Color(1, 0.62, 0.22, 0.85), Color(0.95, 0.38, 0.1, 0.5), Color(0.6, 0.2, 0.05, 0.0)])
	p.color_ramp = ramp
	holder.add_child(p)
	var fit := func() -> void:
		p.position = Vector2(holder.size.x * 0.5, holder.size.y + 10)
		p.emission_rect_extents = Vector2(holder.size.x * 0.55, 8)
	holder.resized.connect(fit)
	fit.call()
	# Hidden (in a match): stop the particles so they cost nothing.
	holder.visibility_changed.connect(func() -> void:
		var on := holder.is_visible_in_tree()
		p.emitting = on
		p.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED)
	return holder


## A dark wash from one side of the screen (side: 0 left, 1 bottom), so text over art reads.
static func side_shade(side: int, strength := 0.85, reach := 0.6) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, reach, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.015, 0.01, strength), Color(0.02, 0.015, 0.01, 0.0), Color(0.02, 0.015, 0.01, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0) if side == 0 else Vector2(0, 1)
	gt.fill_to = Vector2(1, 0) if side == 0 else Vector2(0, 0)
	gt.width = 128
	gt.height = 128
	var r := TextureRect.new()
	r.texture = gt
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A turning ring of gold ticks (loading and searching). Spins by itself.
static func spinner(radius := 11.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(radius, radius) * 2.0 + Vector2(4, 4)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		var centre := c.size * 0.5
		for i in 10:
			var a := TAU * i / 10.0
			var lit := fposmod(t * 1.4 - i / 10.0, 1.0)
			var col := Color(GOLD, 0.2 + 0.8 * (1.0 - lit))
			var dir := Vector2(cos(a), sin(a))
			c.draw_line(centre + dir * radius * 0.55, centre + dir * radius, col, 2.5, true))
	c.ready.connect(func() -> void:
		c.create_tween().set_loops().tween_callback(c.queue_redraw).set_delay(0.04))
	return c


## Big gold title text with a carved bevel and ember glow.
static func heading(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", serif(900))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_shadow_color", Color("3a2008"))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(2, size / 20))
	l.add_theme_color_override("font_outline_color", GOLD_DARK)
	l.add_theme_constant_override("outline_size", maxi(2, size / 30))
	return l


## Small spaced-out caps text.
static func caption(text: String, size: int, spacing := 4, colour := DUST, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var f: Font = font if font else sans(500)
	var spaced := FontVariation.new()
	spaced.base_font = f
	spaced.spacing_glyph = spacing
	l.add_theme_font_override("font", spaced)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


## Dark stone backdrop with an ember glow rising from the bottom.
static func backdrop() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = COAL
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var g := Gradient.new()
	g.set_color(0, Color(0.8, 0.24, 0.04, 0.55))
	g.set_color(1, Color(0.8, 0.24, 0.04, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 1.15)
	gt.fill_to = Vector2(0.5, 0.35)
	gt.width = 256
	gt.height = 256
	var glow := TextureRect.new()
	glow.texture = gt
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(glow)
	# Grain: a small noise texture tiled over everything.
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 128:
		for x in 128:
			var v := rng.randf()
			var a := 0.05 if y % 4 < 2 else 0.0
			img.set_pixel(x, y, Color(v, v * 0.9, v * 0.8, a + v * 0.035))
	var grain := TextureRect.new()
	grain.texture = ImageTexture.create_from_image(img)
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(grain)
	return root


## The iron star with lines either side, above the logo.
static func star_rule() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(340, 70)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void:
		var pts := PackedVector2Array()
		for i in 11:
			var ang := -PI / 2.0 + i * PI / 5.0
			var r := 32.0 if i % 2 == 0 else 13.0
			pts.append(Vector2(170, 36) + Vector2(cos(ang), sin(ang)) * r)
		c.draw_polyline(pts, IRON, 3.0, true)
		c.draw_line(Vector2(0, 38), Vector2(120, 38), IRON, 3.0)
		c.draw_line(Vector2(220, 38), Vector2(340, 38), IRON, 3.0))
	return c


## Stand-in art for the loading screen until there are real map screenshots:
## a sky, a sun, a far ridge and two near layers, coloured per map.
## Set meta "theme" to a map id and call queue_redraw() to switch.
const ARENA_COLOURS := {
	"desert": ["2a1a14", "b4582a", "e8a04a", "4a2a1c", "8a5a34", "2a1a14"],
	"underwater": ["06121c", "1d5a6e", "7fd0d8", "0e2a36", "1b4650", "06121c"],
	"space": ["02030a", "1a1440", "f4f0e0", "3a4660", "8a929c", "1c2028"],
	"rainforest": ["1a2a1c", "6a8a5a", "e8e0b0", "1f3a22", "2f5a2a", "142414"],
	"antarctica": ["5a6a80", "c8d4e0", "f8f8ff", "8a9ab0", "dce6f0", "f0f4f8"],
	"steel_mill": ["1a1010", "6a2a14", "ff8a2a", "2a2220", "4a3a34", "140e0c"],
	"data_centre": ["04080e", "0e2a3a", "4ae0ff", "101820", "1a2a36", "06080c"],
	"mine": ["0a0806", "2a1e14", "e8b04a", "1e1610", "3a2a1c", "0a0806"],
	"wet_market": ["2a1414", "c84a2a", "ffd24a", "5a1e1a", "8a3a24", "2a1410"],
	"haunted_house": ["0a0a14", "2a2440", "d8d8c0", "14121e", "241e2a", "08080c"],
	"office": ["4a5a6a", "a8b8c8", "fff8e0", "6a7480", "9aa4ae", "3a4048"],
	"beach": ["2a7ae0", "a8e0ff", "fff4c0", "3ab0b8", "f0dca0", "e8c880"],
	"casino": ["1a0828", "ff3399", "ffd633", "6a1a2a", "3a1a5a", "120618"],
}


const TITLE_ART := "res://assets/ui/title.jpg"
const LOADING_ART := "res://assets/ui/loading/%s.jpg"


## A picture that fills its parent, cropped to cover it (no bars), or null if missing.
static func cover_image(path: String) -> TextureRect:
	if not ResourceLoader.exists(path):
		return null
	var r := TextureRect.new()
	r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A full-screen dark wash over art so gold text and buttons stay readable:
## darkest through the middle column, lighter at the edges.
static func art_shade(centre := 0.62, edge := 0.2) -> Control:
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.02, 0.015, centre))
	g.set_color(1, Color(0.03, 0.02, 0.015, edge))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	gt.width = 256
	gt.height = 256
	var r := TextureRect.new()
	r.texture = gt
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func arena_card() -> Control:
	var c := Control.new()
	c.clip_contents = true
	c.draw.connect(func() -> void:
		var pal: Array = ARENA_COLOURS.get(c.get_meta("theme", "desert"), ARENA_COLOURS["desert"])
		var w := c.size.x
		var h := c.size.y
		var steps := 12
		for i in steps:
			var t := float(i) / steps
			c.draw_rect(Rect2(0, h * 0.62 * t, w, h * 0.62 / steps + 1), Color(pal[0]).lerp(Color(pal[1]), t))
		c.draw_circle(Vector2(w * 0.7, h * 0.5), h * 0.16, Color(pal[2]))
		var mesa := PackedVector2Array([Vector2(0, h * 0.62), Vector2(w * 0.08, h * 0.45), Vector2(w * 0.22, h * 0.45),
			Vector2(w * 0.27, h * 0.56), Vector2(w * 0.5, h * 0.52), Vector2(w * 0.55, h * 0.4), Vector2(w * 0.66, h * 0.4),
			Vector2(w * 0.7, h * 0.55), Vector2(w, h * 0.5), Vector2(w, h), Vector2(0, h)])
		c.draw_colored_polygon(mesa, Color(pal[3]))
		var dune := PackedVector2Array([Vector2(0, h * 0.78), Vector2(w * 0.3, h * 0.7), Vector2(w * 0.6, h * 0.8),
			Vector2(w, h * 0.72), Vector2(w, h), Vector2(0, h)])
		c.draw_colored_polygon(dune, Color(pal[4]))
		var near := PackedVector2Array([Vector2(0, h * 0.92), Vector2(w * 0.45, h * 0.86), Vector2(w, h * 0.95), Vector2(w, h), Vector2(0, h)])
		c.draw_colored_polygon(near, Color(pal[5])))
	return c


## A heavy "chunk" for pressing a button: low thump plus a metal click.
static func click_sound() -> AudioStreamWAV:
	return _synth(0.12, func(t: float, rng: RandomNumberGenerator) -> float:
		var thump := sin(TAU * (140.0 - 500.0 * t) * t) * exp(-t * 40.0)
		var clack := (rng.randf() * 2.0 - 1.0) * exp(-t * 160.0)
		var ring := sin(TAU * 2300.0 * t) * exp(-t * 90.0) * 0.25
		return thump * 0.8 + clack * 0.6 + ring)


## A light tick when moving between buttons.
static func tick_sound() -> AudioStreamWAV:
	return _synth(0.04, func(t: float, rng: RandomNumberGenerator) -> float:
		return (sin(TAU * 1800.0 * t) * 0.6 + (rng.randf() * 2.0 - 1.0) * 0.4) * exp(-t * 180.0))


static func _synth(length: float, f: Callable) -> AudioStreamWAV:
	var rate := 22050
	var n := int(length * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in n:
		var v: float = clampf(f.call(float(i) / rate, rng), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


## A "◀  VALUE  ▶" button that steps through its choices: a click on the ◀ half goes
## back, on the ▶ half goes forward (Joe 2026-12-21: every click went forward, so the
## ◀ arrow looked like it jumbled the order). Right-click and ← also go back; → and
## Enter / A go forward. step.call(+1 or -1).
static func wire_arrows(b: Button, step: Callable) -> void:
	b.set_meta("arrow_step", 1)
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			b.set_meta("arrow_step", -1 if e.position.x < b.size.x * 0.5 else 1)
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			step.call(-1)
			b.accept_event()
		elif e.is_action_pressed("ui_right"):
			step.call(1)
			b.accept_event()
		elif e.is_action_pressed("ui_left"):
			step.call(-1)
			b.accept_event())
	b.pressed.connect(func() -> void:
		var s: int = b.get_meta("arrow_step", 1)
		b.set_meta("arrow_step", 1)  # Enter / A next time: forward
		step.call(s))
