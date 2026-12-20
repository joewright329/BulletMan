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
const MARGIN := Vector2(24, 24)

var player: Node


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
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
	var c := Vector2(MARGIN.x + RADIUS, size.y - MARGIN.y - RADIUS - 40.0)
	# A gunmetal dial with a brass rim, range rings, tick marks and a slow sweep.
	draw_circle(c, RADIUS + 6.0, Color(0, 0, 0, 0.35))
	draw_circle(c, RADIUS, Style.PLATE)
	var sweep := fmod(Time.get_ticks_msec() / 1000.0 * 1.6, TAU)
	for i in 14:
		draw_arc(c, RADIUS * (0.15 + 0.06 * i), sweep - 0.55, sweep, 10, Color(Style.GOLD, 0.05), RADIUS * 0.06)
	draw_arc(c, RADIUS, 0.0, TAU, 64, Style.EDGE, 2.0, true)
	draw_arc(c, RADIUS + 4.0, 0.0, TAU, 64, Style.EDGE_DIM, 1.0, true)
	draw_arc(c, RADIUS * 0.5, 0.0, TAU, 40, Color(Style.GOLD, 0.18), 1.0, true)
	for i in 16:
		var a := i * TAU / 16.0
		var inner := RADIUS - (9.0 if i % 4 == 0 else 5.0)
		draw_line(c + Vector2.from_angle(a) * inner, c + Vector2.from_angle(a) * RADIUS, Color(Style.GOLD, 0.5 if i % 4 == 0 else 0.25), 1.5)
	var font := Style.num_font()
	draw_string(font, c + Vector2(-RADIUS, RADIUS + 18.0), "%dM" % int(RANGE), HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 11, Color(Style.GOLD, 0.7))
	# You, at the centre, facing up.
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(5, 5), c + Vector2(0, 2), c + Vector2(-5, 5)]), Style.TEXT)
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
		var dot := c + flat / RANGE * RADIUS
		draw_circle(dot, r + 3.0, Color(col, col.a * 0.25))
		draw_circle(dot, r, col)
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
			var dot2 := c + fake / RANGE * RADIUS
			var blink := 0.6 + 0.4 * sin(t * 9.0 + i)
			draw_circle(dot2, 8.0, Color(Style.DANGER, 0.25 * blink))
			draw_circle(dot2, 5.0, Color(Style.DANGER, blink))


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
			var font := get_theme_default_font()
			var text := "YOU HAVE THE FLAG: TAKE IT HOME"
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			draw_string(font, Vector2((size.x - w) / 2.0, 110), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.9, 0.3))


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
	draw_colored_polygon(PackedVector2Array([clamped + Vector2(0, -r), clamped + Vector2(r * 0.75, 0),
		clamped + Vector2(0, r), clamped + Vector2(-r * 0.75, 0)]), col)
	var dist := int(round(player.global_position.distance_to(at)))
	var font := get_theme_default_font()
	var text := "%s %dm" % [label, dist]
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, clamped + Vector2(-w / 2.0, -r - 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(col.r, col.g, col.b, 0.95))
