extends Control
## Hit markers (an X on the crosshair; bigger and red on a kill) and damage arrows
## (red arcs around the crosshair pointing where you were hurt from).

const ARROW_TIME := 1.4
const HIT_TIME := 0.18
const KILL_TIME := 0.45

var player: Node
var _arrows: Array = []    # [world position, time left]
var _hit_t := 0.0
var _kill_t := 0.0
var _hurt_flash := 0.0
var _shield_flash := 0.0
var _hit_col := Color(1, 1, 1, 0.9)
const HIT_COLORS := {"shield": Color(0.45, 0.8, 1.0, 0.95), "shield_break": Color(0.7, 0.95, 1.0, 1.0),
	"flesh": Color(1, 1, 1, 0.95), "head": Color(1.0, 0.65, 0.15, 1.0), "kill": Color(1, 0.2, 0.15, 1.0)}


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	for a in _arrows:
		a[1] -= delta
	_arrows = _arrows.filter(func(a) -> bool: return a[1] > 0.0)
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	# Hit marker.
	if _kill_t > 0.0:
		_draw_x(c, 15.0, 3.0, Color(1, 0.2, 0.15, clampf(_kill_t / KILL_TIME * 1.5, 0, 1)))
	elif _hit_t > 0.0:
		_draw_x(c, 10.0, 2.0, _hit_col)
	# Your shield popped: a blue flash round the edges.
	if _shield_flash > 0.0:
		var sc := Color(0.35, 0.75, 1.0, _shield_flash * 1.2)
		draw_rect(Rect2(0, 0, size.x, 26), sc)
		draw_rect(Rect2(0, size.y - 26, size.x, 26), sc)
		draw_rect(Rect2(0, 0, 26, size.y), sc)
		draw_rect(Rect2(size.x - 26, 0, 26, size.y), sc)
	# Red edge flash when hurt.
	if _hurt_flash > 0.0:
		var a := _hurt_flash * 1.2
		var col := Color(0.9, 0.05, 0.0, a * 0.5)
		draw_rect(Rect2(0, 0, size.x, 18), col)
		draw_rect(Rect2(0, size.y - 18, size.x, 18), col)
		draw_rect(Rect2(0, 0, 18, size.y), col)
		draw_rect(Rect2(size.x - 18, 0, 18, size.y), col)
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
		draw_arc(c, 90.0, screen_ang - 0.35, screen_ang + 0.35, 16, Color(1, 0.15, 0.1, alpha * 0.9), 9.0)


func _draw_x(c: Vector2, r: float, w: float, col: Color) -> void:
	var gap := 4.0
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		draw_line(c + d.normalized() * gap, c + d.normalized() * r, col, w)
