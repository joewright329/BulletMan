extends Control
## The crosshair, drawn per kind of gun: a quartered ring with ticks for rifles, a wide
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

const WEIGHT := 1.7     # stroke width, the same on every reticle

var weapon := "rifle"
var spread := 1.0       # 0.85 (tight) to 1.35 (wide)
var on_enemy := false
var _drawn: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -40
	offset_right = 40
	offset_top = -40
	offset_bottom = 40
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	var now := [weapon, snappedf(spread, 0.004), on_enemy]
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var col := Color(1.0, 0.27, 0.2, 1.0) if on_enemy else Color(0.95, 0.92, 0.85, 0.95)
	var k := spread
	# Every shape is collected first, so all the dark outlines sit under all the light strokes.
	var lines: Array = []    # [from, to]
	var arcs: Array = []     # [radius, start, end]
	var dot := 1.6
	match KIND.get(weapon, "rifle"):
		"spread":
			for i in 4:
				var a := i * TAU / 4.0 + PI / 4.0
				arcs.append([22.0 * k, a - 0.52, a + 0.52])
		"pistol":
			var r := 13.0 * k
			for s in [-1.0, 1.0]:
				lines.append([c + Vector2(s * r, -7), c + Vector2(s * r, 7)])
				lines.append([c + Vector2(s * r, -7), c + Vector2(s * (r - 4), -7)])
				lines.append([c + Vector2(s * r, 7), c + Vector2(s * (r - 4), 7)])
		"long":
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				lines.append([c + d * 4.5 * k, c + d * (4.5 * k + 10.0)])
			dot = 1.1
		"launcher":
			var r := 14.0 * k
			for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var corner: Vector2 = c + s * r
				lines.append([corner, corner - Vector2(s.x * 7, 0)])
				lines.append([corner, corner - Vector2(0, s.y * 7)])
		"blade":
			lines.append([c + Vector2(-10, 5), c + Vector2(0, -4)])
			lines.append([c + Vector2(10, 5), c + Vector2(0, -4)])
			dot = 0.0
		_:
			# Four quarter rings with a tick through each gap.
			var r := 13.0 * k
			for i in 4:
				var a := i * TAU / 4.0
				arcs.append([r, a + 0.3, a + TAU / 4.0 - 0.3])
				var d := Vector2.from_angle(a)
				lines.append([c + d * (r - 2.5), c + d * (r + 6.0)])
	for shade in [true, false]:
		var w := WEIGHT + 2.0 if shade else WEIGHT
		var ink := Color(0, 0, 0, 0.5) if shade else col
		var more := 1.0 if shade else 0.0
		for a in arcs:
			var e: float = more / float(a[0])
			Style.arc(self, c, a[0], a[1] - e, a[2] + e, w, ink)
		for l in lines:
			var d: Vector2 = (l[1] - l[0]).normalized() * (more + (WEIGHT * 0.5 if KIND.get(weapon, "") in ["pistol", "launcher", "blade"] else 0.0))
			Style.bar(self, l[0] - d, l[1] + d, w, ink)
		if dot > 0.0:
			Style.disc(self, c, dot + more, ink)
