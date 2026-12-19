extends Control
## The crosshair, drawn per kind of gun: a ring with ticks for rifles, a wide
## broken ring for shotguns, brackets and a dot for pistols, a fine cross for long
## guns, a box for launchers and a chevron for blades. It opens up with your
## spread and turns red while an enemy is under it in range.

const Style := preload("res://scripts/hud_style.gd")
const Weapons := preload("res://scripts/weapons.gd")
const KIND := {
	"shotgun": "spread", "twinbarrel": "spread", "flamer": "spread",
	"pistol": "pistol", "revolver": "pistol", "sheriff": "pistol", "hornet": "pistol",
	"sniper": "long", "railgun": "long", "longhorn": "long", "crossbow": "long", "harpoon": "long",
	"rocket": "launcher", "bouncer": "launcher",
	"machete": "blade", "pan": "blade",
}

var weapon := "rifle"
var spread := 1.0       # 0.85 (tight) to 1.35 (wide)
var on_enemy := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -40
	offset_right = 40
	offset_top = -40
	offset_bottom = 40
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var col := Color(Style.DANGER, 0.95) if on_enemy else Color(Style.TEXT, 0.9)
	var shade := Color(0, 0, 0, 0.55)
	var k := spread
	match KIND.get(weapon, "rifle"):
		"spread":
			var r := 22.0 * k
			for i in 4:
				var a := i * TAU / 4.0 + PI / 4.0
				_arc(c, r, a - 0.5, a + 0.5, col, shade)
			draw_circle(c, 1.8, col)
		"pistol":
			var r := 13.0 * k
			for s in [-1.0, 1.0]:
				_line(c + Vector2(s * r, -6), c + Vector2(s * r, 6), col, shade)
				_line(c + Vector2(s * r, -6), c + Vector2(s * (r - 4), -6), col, shade)
				_line(c + Vector2(s * r, 6), c + Vector2(s * (r - 4), 6), col, shade)
			draw_circle(c, 1.8, col)
		"long":
			var g := 4.0 * k
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_line(c + d * g, c + d * (g + 10.0), col, shade)
			draw_circle(c, 1.2, col)
		"launcher":
			var r := 13.0 * k
			for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var corner: Vector2 = c + s * r
				_line(corner, corner - Vector2(s.x * 6, 0), col, shade)
				_line(corner, corner - Vector2(0, s.y * 6), col, shade)
			draw_circle(c, 2.0, col)
		"blade":
			_line(c + Vector2(-9, 4), c + Vector2(0, -4), col, shade)
			_line(c + Vector2(9, 4), c + Vector2(0, -4), col, shade)
		_:
			var r := 12.0 * k
			_arc(c, r, 0.0, TAU, col, shade)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_line(c + d * (r + 2.0), c + d * (r + 7.0), col, shade)
			draw_circle(c, 1.5, col)


func _line(a: Vector2, b: Vector2, col: Color, shade: Color) -> void:
	draw_line(a, b, shade, 4.0, true)
	draw_line(a, b, col, 2.0, true)


func _arc(c: Vector2, r: float, a0: float, a1: float, col: Color, shade: Color) -> void:
	draw_arc(c, r, a0, a1, 32, shade, 4.0, true)
	draw_arc(c, r, a0, a1, 32, col, 2.0, true)
