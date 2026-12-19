extends VBoxContainer
## Graphics screen contents: Low / Medium / High, render resolution and the frame
## counter. Used on the title menu's GRAPHICS screen and from the pause menu.
## Changes apply and save straight away (scripts/gfx.gd).

const Look := preload("res://scripts/ui/menu_look.gd")
const Gfx := preload("res://scripts/gfx.gd")

signal closed   # the Back button (the owner decides what that means)

const WHAT := {
	"low": "FASTEST.  NO REFLECTIONS, BOUNCE LIGHT OR LIGHT SHAFTS.  ONLY THE SUN CASTS SHADOWS.\nRENDERS SMALLER AND SHARPENS UP.  HALF THE SMOKE, SPARKS AND SHELLS.",
	"medium": "BALANCED.  SOFT CONTACT SHADOWS, FOG WITH LIGHT SHAFTS, BLOOM, FOUR SHADOW LAMPS.\nRENDERS AT 80% AND SHARPENS UP.  MOST OF THE EFFECTS.  FILM FINISH.",
	"high": "BEST LOOK.  MIRROR-LIKE REFLECTIONS, BOUNCE LIGHT, EVERY SHADOW LAMP,\nTEMPORAL SMOOTHING, FULL RESOLUTION, ALL EFFECTS, FILM FINISH.  NEEDS A STRONG COMPUTER.",
}

var show_back := true
var _level_buttons: Dictionary = {}   # level -> Button
var _what: Label
var _scale: HSlider
var _scale_label: Label
var _fps: CheckButton
var _grain: CheckButton
var _blur: CheckButton


func _ready() -> void:
	theme = Look.make_theme()
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(820, 0)
	var help := Look.caption("PICK WHAT YOUR COMPUTER RUNS SMOOTHLY.  CHANGES SHOW STRAIGHT AWAY, EVEN MID-MATCH.", 13, 2, Look.DUST)
	add_child(help)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var group := ButtonGroup.new()
	for l in Gfx.LEVELS:
		var b := Button.new()
		b.text = Gfx.NAMES[l]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(200, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			Gfx.set_level(get_tree(), l)
			_refresh())
		row.add_child(b)
		_level_buttons[l] = b

	_what = Look.caption("", 15, 2, Look.BONE)
	_what.custom_minimum_size = Vector2(800, 48)
	add_child(_what)

	var scale_row := HBoxContainer.new()
	scale_row.alignment = BoxContainer.ALIGNMENT_CENTER
	scale_row.add_theme_constant_override("separation", 14)
	add_child(scale_row)
	_scale_label = Look.caption("", 15, 2, Look.BONE)
	_scale_label.custom_minimum_size = Vector2(300, 0)
	scale_row.add_child(_scale_label)
	_scale = HSlider.new()
	_scale.min_value = 0.5
	_scale.max_value = 1.0
	_scale.step = 0.05
	_scale.custom_minimum_size = Vector2(260, 24)
	_scale.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scale.value_changed.connect(func(v: float) -> void:
		Gfx.set_render_scale(get_tree(), v)
		_refresh())
	scale_row.add_child(_scale)

	var film_row := HBoxContainer.new()
	film_row.alignment = BoxContainer.ALIGNMENT_CENTER
	film_row.add_theme_constant_override("separation", 24)
	add_child(film_row)
	_grain = CheckButton.new()
	_grain.text = "FILM GRAIN"
	_grain.focus_mode = Control.FOCUS_NONE
	_grain.toggled.connect(func(on: bool) -> void: Gfx.set_film(get_tree(), on, Gfx.motion_blur))
	film_row.add_child(_grain)
	_blur = CheckButton.new()
	_blur.text = "MOTION BLUR"
	_blur.focus_mode = Control.FOCUS_NONE
	_blur.toggled.connect(func(on: bool) -> void: Gfx.set_film(get_tree(), Gfx.film_grain, on))
	film_row.add_child(_blur)

	_fps = CheckButton.new()
	_fps.text = "SHOW FRAME COUNTER  (F3)"
	_fps.focus_mode = Control.FOCUS_NONE
	_fps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fps.toggled.connect(func(on: bool) -> void: Gfx.set_show_fps(get_tree(), on))
	add_child(_fps)

	add_child(Look.caption("SUGGESTED FOR THIS COMPUTER: %s.  LOWER THE RESOLUTION IF IT STILL STUTTERS." % Gfx.NAMES[Gfx.default_level()], 13, 2, Look.EMBER))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	add_child(buttons)
	var reset := Button.new()
	reset.text = "SUGGESTED SETTING"
	reset.custom_minimum_size = Vector2(260, 44)
	reset.pressed.connect(func() -> void:
		Gfx.set_level(get_tree(), Gfx.default_level())
		_refresh())
	buttons.add_child(reset)
	if show_back:
		var back := Button.new()
		back.text = "BACK"
		back.custom_minimum_size = Vector2(260, 44)
		back.pressed.connect(func() -> void: closed.emit())
		buttons.add_child(back)
	visibility_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if _what == null:
		return
	for l in _level_buttons:
		(_level_buttons[l] as Button).set_pressed_no_signal(l == Gfx.level)
	_what.text = WHAT.get(Gfx.level, "")
	_scale.set_value_no_signal(Gfx.render_scale)
	_scale_label.text = "RENDER RESOLUTION  %d%%" % roundi(Gfx.render_scale * 100.0)
	_fps.set_pressed_no_signal(Gfx.show_fps)
	var low := Gfx.level == "low"   # Low has no film finish at all
	_grain.set_pressed_no_signal(Gfx.film_grain and not low)
	_blur.set_pressed_no_signal(Gfx.motion_blur and not low)
	_grain.disabled = low
	_blur.disabled = low
	_grain.tooltip_text = "OFF ON LOW" if low else ""
	_blur.tooltip_text = _grain.tooltip_text
