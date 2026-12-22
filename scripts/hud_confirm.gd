extends Control
## Kill confirmation: "KILLED BOT NOODLE" pops in just under the crosshair when
## you finish someone, tagged HEADSHOT, BEAT DOWN or BLAST, and counts up when
## the kills come quickly ("x2", "x3"). Fades after a moment.

const Look := preload("res://scripts/ui/menu_look.gd")
const Style := preload("res://scripts/hud_style.gd")
const SHOW := 1.6          # seconds a confirmation stays
const CHAIN := 4.0         # kills this close together count up
const TAGS := {"head": ["HEADSHOT", Color(1.0, 0.7, 0.2)], "melee": ["BEAT DOWN", Color(1.0, 0.45, 0.3)],
	"blast": ["BLAST", Color(1.0, 0.55, 0.2)]}

var _label: Label
var _band: Control
var _t := 0.0
var _punch := 0.0
var _chain := 0
var _last := -99.0


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var font := FontVariation.new()  # the game's Oswald, spaced like the menus' captions
	font.base_font = Look.sans(700)
	font.spacing_glyph = 2
	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 4)
	var band := Control.new()   # a soft dark band behind the words
	band.show_behind_parent = true
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.draw.connect(func() -> void:
		var w := font.get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 110.0
		Style.strip(band, Rect2(_label.size.x / 2.0 - w / 2.0, 1, w, _label.size.y - 2.0), Color(0.04, 0.03, 0.03, 0.55)))
	_label.add_child(band)
	_band = band
	_label.anchor_left = 0.5
	_label.anchor_right = 0.5
	_label.anchor_top = 0.5
	_label.anchor_bottom = 0.5
	_label.offset_left = -300
	_label.offset_right = 300
	_label.offset_top = 46
	_label.offset_bottom = 76
	_label.pivot_offset = Vector2(300, 15)
	_label.visible = false
	add_child(_label)
	Net.kill_detail.connect(_on_kill)


func _on_kill(victim: int, how: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_chain = _chain + 1 if now - _last < CHAIN else 1
	_last = now
	var tag: Array = TAGS.get(how, [])
	var text := "KILLED " + Net.name_of(victim).to_upper()
	if not tag.is_empty():
		text = "%s  ·  %s" % [tag[0], text]
	if _chain > 1:
		text += "   x%d" % _chain
	_label.text = text
	_band.queue_redraw()
	_label.modulate = tag[1] if not tag.is_empty() else Color(1, 1, 1)
	_label.visible = true
	_t = SHOW
	_punch = 1.0
	if OS.has_environment("KILL_SHOTS"):  # testing: a picture of the confirmation
		get_tree().create_timer(0.25).timeout.connect(func() -> void:
			get_viewport().get_texture().get_image().save_png("%s/kill_%d.png" % [OS.get_environment("KILL_SHOTS"), Time.get_ticks_msec()]))


func _process(delta: float) -> void:
	if not _label.visible:
		return
	if not Net.match_running:
		_label.visible = false  # the match is over: don't sit on top of the post-match screen
		return
	_t -= delta
	_punch = maxf(_punch - delta * 7.0, 0.0)
	_label.scale = Vector2.ONE * (1.0 + 0.35 * _punch)
	_label.modulate.a = clampf(_t / 0.4, 0.0, 1.0)
	if _t <= 0.0:
		_label.visible = false
