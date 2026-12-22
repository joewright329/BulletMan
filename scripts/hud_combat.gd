extends Control
## Hit markers (an X on the crosshair; bigger and red on a kill) and damage arrows
## (red arcs around the crosshair pointing where you were hurt from).

const Style := preload("res://scripts/hud_style.gd")
const ARROW_TIME := 1.4
const HIT_TIME := 0.18
const KILL_TIME := 0.45

var player: Node
var _arrows: Array = []    # [world position, time left]
var _hit_t := 0.0
var _kill_t := 0.0
var _hurt_flash := 0.0
var _shield_flash := 0.0
var _low := 0.0      # 0..1: the red rim while badly hurt
var _beat := 0.0
var _busy := false
var _throb: Control   # the red rim while badly hurt: drawn once, pulsed by tint
var _hit_col := Color(1, 1, 1, 0.9)
const HIT_COLORS := {"shield": Color(0.45, 0.8, 1.0, 0.95), "shield_break": Color(0.7, 0.95, 1.0, 1.0),
	"flesh": Color(1, 1, 1, 0.95), "head": Color(1.0, 0.65, 0.15, 1.0), "kill": Color(1, 0.2, 0.15, 1.0)}


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Badly hurt with no shield: the rim throbs red, slowly, until you recover.
	_throb = Control.new()
	_throb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_throb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_throb.draw.connect(func() -> void: Style.rim(_throb, _throb.size, 120.0, Color(0.85, 0.04, 0.0)))
	add_child(_throb)
	Net.hit_confirmed.connect(func() -> void: _hit_t = HIT_TIME)
	Net.hit_predicted.connect(func() -> void: _hit_t = HIT_TIME)
	Net.kill_confirmed.connect(func() -> void: _kill_t = KILL_TIME)
	Net.damage_taken.connect(_on_hurt)
	# What your shot did: blue on shields, white on flesh, orange headshot, red kill.
	Net.hit_landed.connect(func(kind: String) -> void:
		_hit_col = HIT_COLORS.get(kind, Color(1, 1, 1, 0.9))
		if kind == "shield_break" or kind == "head":
			_hit_t = HIT_TIME * 1.6)
	Net.shield_broken.connect(func(id: int) -> void:
		if player and id == player.peer_id:
			_shield_flash = 0.4)


func _on_hurt(from: Vector3) -> void:
	_hurt_flash = 0.25
	if from.distance_to(player.global_position) < 0.5:
		return  # fell or hurt ourselves: no direction to show
	# Merge with an arrow already pointing roughly the same way.
	for a in _arrows:
		if (a[0] as Vector3).distance_to(from) < 2.0:
			a[0] = from
			a[1] = ARROW_TIME
			return
	_arrows.append([from, ARROW_TIME])


func _process(delta: float) -> void:
	_hit_t -= delta
	_kill_t -= delta
	_hurt_flash -= delta
	_shield_flash -= delta
	_beat = fmod(_beat + delta * 5.0, TAU)
	var bad: bool = player != null and player.alive and player.shield <= 0.0 and player.health <= player.MAX_HEALTH * 0.3
	_low = move_toward(_low, 1.0 if bad else 0.0, delta * 2.5)
	_throb.visible = _low > 0.01
	_throb.modulate.a = _low * (0.34 + 0.14 * sin(_beat))
	for a in _arrows:
		a[1] -= delta
	_arrows = _arrows.filter(func(a) -> bool: return a[1] > 0.0)
	var busy := maxf(maxf(_hit_t, _kill_t), maxf(_hurt_flash, _shield_flash)) > 0.0 or not _arrows.is_empty()
	if busy or _busy:   # once more after it ends, to clear it
		queue_redraw()
	_busy = busy


func _draw() -> void:
	var c := size / 2.0
	# Hit marker.
	if _kill_t > 0.0:
		var pop := clampf((_kill_t / KILL_TIME - 0.7) / 0.3, 0.0, 1.0)   # lands big, settles at once
		_draw_x(c, 8.0 + 5.0 * pop, 19.0 + 7.0 * pop, 3.4, Color(1, 0.22, 0.15, clampf(_kill_t / KILL_TIME * 1.6, 0, 1)))
	elif _hit_t > 0.0:
		var pop := clampf((_hit_t / HIT_TIME - 0.6) / 0.4, 0.0, 1.0)
		_draw_x(c, 7.0 + 2.0 * pop, 15.0 + 3.0 * pop, 2.4, Color(_hit_col, _hit_col.a * clampf(_hit_t / HIT_TIME * 2.5, 0.0, 1.0)))
	# Your shield popped: a blue flash round the edges.
	if _shield_flash > 0.0:
		Style.rim(self, size, 150.0, Color(0.35, 0.75, 1.0, _shield_flash * 1.25))
	# Red edge flash when hurt.
	if _hurt_flash > 0.0:
		Style.rim(self, size, 130.0, Color(0.95, 0.08, 0.02, _hurt_flash * 1.6))
	# Damage arrows: angle of the source relative to where we face, 0 = straight ahead.
	if player == null or not player.alive:
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	var right: Vector3 = player.global_transform.basis.x
	for a in _arrows:
		var to: Vector3 = (a[0] as Vector3) - player.global_position
		var ang := atan2(to.dot(right), to.dot(fwd))  # radians, + = to the right
		var alpha := clampf(float(a[1]) / ARROW_TIME * 1.3, 0.0, 1.0)
		var screen_ang := ang - PI / 2.0  # draw_arc: 0 is to the right, so ahead is -PI/2
		# A crescent that thins out at both ends, over a soft dark one so it shows on snow.
		var push := 6.0 * clampf((float(a[1]) / ARROW_TIME - 0.85) / 0.15, 0.0, 1.0)
		Style.arc(self, c, 92.0 + push, screen_ang - 0.44, screen_ang + 0.44, 13.0, Color(0.12, 0.0, 0.0, alpha * 0.45), true)
		Style.arc(self, c, 92.0 + push, screen_ang - 0.40, screen_ang + 0.40, 9.0, Color(0.95, 0.12, 0.07, alpha), true)
		Style.arc(self, c, 95.0 + push, screen_ang - 0.26, screen_ang + 0.26, 2.2, Color(1, 0.62, 0.5, alpha), true)


## Four strokes, wide outside and pointed inside, each over a dark edge.
func _draw_x(c: Vector2, r0: float, r1: float, w: float, col: Color) -> void:
	for k in 4:
		var d := Vector2.from_angle(PI / 4.0 + k * PI / 2.0)
		var s := d.orthogonal() * w * 0.5
		var a := c + d * r0
		var b := c + d * r1
		Style.fill(self, PackedVector2Array([a - d * 1.6 - s, b + d * 1.2 - s * 1.9, b + d * 1.2 + s * 1.9, a - d * 1.6 + s]), Color(0, 0, 0, 0.55 * col.a))
		Style.fill(self, PackedVector2Array([a - s * 0.35, b - s, b + s, a + s * 0.35]), col)
