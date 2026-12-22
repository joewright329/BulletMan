extends Control
## Motion tracker (bottom left) and objective markers.
## Tracker: a 25 m radar that turns with you. Teammates always show (yellow);
## enemies show (red) only while they move faster than a crouch-walk or have
## just fired. Someone well above or below you shows as a smaller, fainter dot.
## Host can turn it off in the lobby (Net.settings.motion_tracker).
## Capture the Flag: both flags and bases are marked on screen, through walls,
## with distance; a banner says when you carry the flag.

const Style := preload("res://scripts/hud_style.gd")
const Equipment := preload("res://scripts/equipment.gd")
const RANGE := 25.0
const RADIUS := 72.0
const MOVE_SHOWS := 4.0      # m/s: walking and sprinting show, crouch-walking doesn't
const PULSE := 2.6           # seconds between pulses
const MARGIN := Vector2(24, 24)

var player: Node


# Everything on the dial is drawn once and then only moved, scaled or tinted, so it costs next to nothing.
var _dial: Control        # the still part
var _pulse: Control       # the ring that runs outwards
var _dots: Array[Control] = []
var _used := 0            # how many dots show this frame


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial = Control.new()
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.show_behind_parent = true
	_dial.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_dial.position = Vector2(MARGIN.x + RADIUS, -MARGIN.y - RADIUS - 40.0)
	_dial.draw.connect(_draw_dial)
	add_child(_dial)
	_pulse = Control.new()
	_pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pulse.draw.connect(func() -> void:
		Style.arc(_pulse, Vector2.ZERO, RADIUS - 6.0, 0.0, TAU, 9.0, Color(Style.GOLD, 0.2))
		Style.arc(_pulse, Vector2.ZERO, RADIUS - 3.0, 0.0, TAU, 1.6, Style.GOLD))
	_dial.add_child(_pulse)


func _process(_delta: float) -> void:
	_dial.visible = player != null and is_instance_valid(player) and player.alive and bool(Net.settings.get("motion_tracker", true))
	queue_redraw()


func _draw() -> void:
	_used = 0
	_draw_all()
	for i in range(_used, _dots.size()):
		_dots[i].visible = false


func _draw_all() -> void:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	if player.blind_left > 0.0:   # a flare went off in your face: white out, fading
		var k: float = clampf(player.blind_left / maxf(player.blind_max, 0.01), 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 0.96, clampf(k * 1.4, 0.0, 0.97)))
	if bool(Net.settings.get("motion_tracker", true)) and player.alive:
		_draw_tracker()
	var ctf := get_tree().get_first_node_in_group("ctf")
	if ctf and player.camera:
		_draw_flags(ctf)


func _draw_tracker() -> void:
	# A slow pulse runs out from you and fades at the rim (the dial itself: _draw_dial).
	var t0 := fmod(Time.get_ticks_msec() / 1000.0 / PULSE, 1.0)
	var k := minf(t0 / 0.75, 1.0)
	_pulse.scale = Vector2.ONE * lerpf(0.12, 1.0, 1.0 - (1.0 - k) * (1.0 - k))
	_pulse.modulate.a = 0.55 * (1.0 - k)
	var me: Vector3 = player.global_position
	var fwd: Vector3 = -player.global_transform.basis.z
	var right: Vector3 = player.global_transform.basis.x
	var my_id: int = player.peer_id
	for other in get_tree().get_nodes_in_group("players"):
		if other == player or not other.alive:
			continue
		var to: Vector3 = other.global_position - me
		var flat := Vector2(to.dot(right), -to.dot(fwd))
		if flat.length() > RANGE:
			continue
		var mate := Net.same_team(my_id, other.peer_id)
		if not mate and other.tracker_speed < MOVE_SHOWS and other._reveal_t <= 0.0:
			continue  # still, or creeping: invisible on the tracker
		var col := Style.MATE if mate else Style.DANGER
		var r := 5.0
		if absf(to.y) > 3.0:  # another floor
			r = 3.5
			col.a = 0.55
		var dot := flat / RANGE * RADIUS
		_blip(dot, r, col)
	# An enemy radar jammer near you: fake enemies swarm the dial.
	var jam: Node3D = Equipment.jammer_near(get_tree(), me, my_id)
	if jam:
		var t := Time.get_ticks_msec() / 1000.0
		var seed_n: int = jam.name.hash()
		for i in 7:
			var ph := float((seed_n >> (i * 3)) & 63) * 0.3 + i * 1.7
			var wander := Vector2(sin(t * (0.7 + i * 0.13) + ph), cos(t * (0.5 + i * 0.11) + ph * 1.3)) * RANGE * 0.75
			var off := Vector2((jam.global_position - me).dot(right), -(jam.global_position - me).dot(fwd)) * 0.4
			var fake := (wander + off).limit_length(RANGE * 0.95)
			var dot2 := fake / RANGE * RADIUS
			var blink := 0.6 + 0.4 * sin(t * 9.0 + i)
			_blip(dot2, 5.0, Color(Style.DANGER, blink))


## A dot at this spot on the dial: soft glow, dark edge, bright middle.
func _blip(at: Vector2, r: float, col: Color) -> void:
	if _used >= _dots.size():
		var d := Control.new()
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.draw.connect(func() -> void:   # in greys: the tint gives it its colour
			Style.disc(d, Vector2.ZERO, 3.0, Color(0.8, 0.8, 0.8, 0.5), 7.5)
			Style.disc(d, Vector2.ZERO, 4.8, Color(0, 0, 0, 0.55))
			Style.disc(d, Vector2.ZERO, 4.0, Color(0.72, 0.72, 0.72))
			Style.disc(d, Vector2.ZERO, 1.6, Color.WHITE, 1.4))
		_dial.add_child(d)
		_dots.append(d)
	var dot := _dots[_used]
	_used += 1
	dot.visible = true
	dot.position = at
	dot.scale = Vector2.ONE * r / 5.0
	dot.modulate = Color(col.lightened(0.25), col.a)


## Smoked glass with a brass rim, a middle ring, four ticks and the wedge you can see.
func _draw_dial() -> void:
	var d := _dial
	var o := Vector2.ZERO
	Style.disc(d, o, RADIUS + 1.0, Color(0, 0, 0, 0.26), 11.0)
	Style.disc(d, o, RADIUS, Style.GLASS_MID)
	for i in 6:   # darker towards the rim, so the dots stand out in the middle
		Style.arc(d, o, RADIUS - 2.0 - i * 4.0, 0.0, TAU, 4.0, Color(0, 0, 0, 0.26 - i * 0.043))
	# What's in front of you: a faint wedge, brightest near you.
	var pts := PackedVector2Array([o])
	var cols := PackedColorArray([Color(Style.GOLD, 0.20)])
	for i in 13:
		pts.append(o + Vector2.from_angle(-PI / 2.0 + lerpf(-0.7, 0.7, i / 12.0)) * (RADIUS - 2.0))
		cols.append(Color(Style.GOLD, 0.03))
	d.draw_polygon(pts, cols)
	for a in [-0.7, 0.7]:
		var v := Vector2.from_angle(-PI / 2.0 + a)
		Style.bar(d, v * 11.0, v * (RADIUS - 2.0), 1.0, Color(Style.GOLD, 0.22))
	Style.arc(d, o, RADIUS * 0.5, 0.0, TAU, 1.0, Color(Style.GOLD, 0.26))
	Style.arc(d, o, RADIUS, 0.0, TAU, 1.0, Color(Style.EDGE, 0.5))
	for i in 4:   # heavier brass on the diagonals, ticks at front, back and sides
		var a := i * TAU / 4.0
		Style.arc(d, o, RADIUS, a + 0.35, a + TAU / 4.0 - 0.35, 2.2, Color(Style.GOLD, 0.9))
		var v := Vector2.from_angle(a)
		Style.bar(d, v * (RADIUS - 6.0), v * (RADIUS + 1.5), 1.8, Color(Style.GOLD, 0.9))
	# You, at the centre, facing up.
	for s in [-1.0, 1.0]:
		var half := PackedVector2Array([Vector2(0, -8.5), Vector2(5.5 * s, 5.5), Vector2(0, 2.5)])
		Style.fill(d, half, Color(1.0, 0.97, 0.9) if s > 0.0 else Style.TEXT.darkened(0.15))
	Style.text(d, Vector2(0, RADIUS + 19.0), "%dM" % int(RANGE), 12, Color(Style.GOLD, 0.9), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_flags(ctf: Node) -> void:
	var cam: Camera3D = player.camera
	var my_team := Net.team_of(player.peer_id)
	for t in 2:
		var col: Color = Color(1.0, 0.3, 0.25) if t == 0 else Color(0.3, 0.55, 1.0)
		var state := str(ctf.state[t])
		# The base: a small marker (the flag's own marker covers it while the flag is home).
		if state != "home" or t == my_team:
			_marker(cam, (ctf.bases[t] as Vector3) + Vector3.UP * 3.0, col.darkened(0.3), "BASE", 5.0)
		# The flag: a big one, unless you're the one carrying it.
		if state == "carried" and int(ctf.carrier[t]) == player.peer_id:
			continue
		var label := "FLAG"
		if state == "dropped":
			label = "DROPPED"
		elif state == "carried":
			label = "TAKEN"
		if state != "home" or t != my_team:
			_marker(cam, ctf.flag_position(t) + Vector3.UP * 2.8, col, label, 9.0)
	# Banner when you carry the enemy flag.
	for t in 2:
		if str(ctf.state[t]) == "carried" and int(ctf.carrier[t]) == player.peer_id:
			Style.strip(self, Rect2(size.x / 2.0 - 230.0, 134, 460, 32), Color(0.04, 0.03, 0.03, 0.6))
			Style.text(self, Vector2(size.x / 2.0, 158), "YOU HAVE THE FLAG: TAKE IT HOME", 22, Color(1, 0.88, 0.4), HORIZONTAL_ALIGNMENT_CENTER)


## A diamond over a world spot, held at the screen edge when it's off screen.
func _marker(cam: Camera3D, at: Vector3, col: Color, label: String, r: float) -> void:
	var behind := cam.is_position_behind(at)
	var p := cam.unproject_position(at)
	var centre := size / 2.0
	if behind:
		# Behind you: pin it to the left or right edge, halfway up.
		var side: float = (player.global_transform.basis.x as Vector3).dot(at - player.global_position)
		p = Vector2(size.x - 30.0 if side > 0.0 else 30.0, centre.y)
	var lo := Vector2(30, 60)
	var hi := size - Vector2(30, 260)  # stay clear of the tracker and ammo counter
	var clamped := p.clamp(lo, hi)
	var gem := func(k: float) -> PackedVector2Array:
		return PackedVector2Array([clamped + Vector2(0, -k), clamped + Vector2(k * 0.75, 0), clamped + Vector2(0, k), clamped + Vector2(-k * 0.75, 0)])
	Style.fill(self, gem.call(r + 3.0), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0.5), 3.0)
	Style.fill(self, gem.call(r), col.lightened(0.35), col.darkened(0.15))
	var dist := int(round(player.global_position.distance_to(at)))
	Style.text(self, clamped + Vector2(0, -r - 6.0), "%s %dM" % [label, dist], 14, col.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER)
