extends Node3D
## King of the Hill. Added under the map on every peer in "koth" and "team_koth".
## A ring marks the hill. Each second exactly one player (or one team) stands in
## it, they score a point; two sides in it at once is contested and nobody scores.
## The hill moves to the next spot every MOVE_TIME. The host decides; peers show it.

const PadKit := preload("res://scripts/art/pad_kit.gd")
const Spots := preload("res://scripts/objective_spots.gd")
const RADIUS := 4.0
const UP := 3.0              # metres above the ring that still count as on the hill
const DOWN := 1.0
const MOVE_TIME := 60.0
const NEUTRAL := Color(1.0, 1.0, 1.0)
const CONTESTED := Color(1.0, 0.6, 0.1)

var spots: Array = []
var current := 0
var holder := 0              # peer id scoring right now (0 none); in teams, a player on that team
var contested := false
var move_left := MOVE_TIME
var _tick := 0.0
var _ring: MeshInstance3D
var _fill: MeshInstance3D
var _beam: MeshInstance3D
var _ready_done := false


func _ready() -> void:
	add_to_group("objective")
	add_to_group("koth")
	_setup.call_deferred()


func _setup() -> void:
	var map := get_parent()
	for s in Spots.pick(map, 4, 12.0):
		spots.append(Spots.floor_below(self, s))
	_build()
	_ready_done = true
	_place()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_ask_state.rpc_id(1)


func _build() -> void:
	# The edge of the hill: a lit line on the floor with a low, soft curtain of light standing
	# on it (knee high, only adds light), and a faint band inside the line.
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS - 0.05
	torus.outer_radius = RADIUS + 0.05
	torus.rings = 48
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_fill = MeshInstance3D.new()
	_fill.mesh = PadKit.energy_mesh(RADIUS, RADIUS, 1.0, [RADIUS], 2, [RADIUS - 0.9, RADIUS + 0.35])
	_fill.material_override = PadKit.energy_mat({"climb": 0.8, "speed": 0.2, "wrap": 8.0, "far_reach": 1.0, "soft_edge": 0.0})
	_fill.set_instance_shader_parameter("strength", 0.32)
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill.position.y = 0.05
	add_child(_fill)
	_beam = Spots.beam(NEUTRAL)
	add_child(_beam)
	_colour(NEUTRAL)


func _colour(c: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c.darkened(0.4)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.7
	_ring.material_override = m
	_fill.set_instance_shader_parameter("tint", c)
	(_beam.material_override as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, 0.35)


func _place() -> void:
	if spots.is_empty():
		return
	global_position = spots[current % spots.size()] + Vector3.UP * 0.05


func centre() -> Vector3:
	return global_position


func on_hill(p: Node3D) -> bool:
	var d: Vector3 = p.global_position - global_position
	return Vector2(d.x, d.z).length() < RADIUS and d.y > -DOWN and d.y < UP


func server_reset() -> void:
	current = 0
	move_left = MOVE_TIME
	holder = 0
	contested = false
	_send()


func _physics_process(delta: float) -> void:
	if not _ready_done:
		return
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_server_tick(delta)
	else:
		move_left = maxf(move_left - delta, 0.0)


func _server_tick(delta: float) -> void:
	if not Net.match_running or Net.waiting_for_players or Net.countdown_left > 0.0:
		return
	move_left -= delta
	if move_left <= 0.0:
		move_left = MOVE_TIME
		current = (current + 1) % maxi(spots.size(), 1)
		holder = 0
		contested = false
		_send()
		Net._announce.rpc("The hill has moved!")
		return
	_tick += delta
	if _tick < 1.0:
		return
	_tick -= 1.0
	var sides := {}          # side (team, or peer id) -> a player on it
	for p in get_tree().get_nodes_in_group("players"):
		if p.alive and on_hill(p):
			var side: int = Net.team_of(p.peer_id) if Net.is_team_mode() else p.peer_id
			sides[side] = p.peer_id
	var was := [holder, contested]
	contested = sides.size() > 1
	holder = int(sides.values()[0]) if sides.size() == 1 else 0
	if holder != 0:
		Net.server_add_points(holder, 1)
	if was != [holder, contested]:
		_send()
	elif int(move_left) % 5 == 0:
		_send()  # keep the countdown honest on every peer


func _send() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_state.rpc(current, holder, contested, move_left)


@rpc("any_peer", "reliable")
func _ask_state() -> void:
	if multiplayer.is_server():
		_state.rpc_id(multiplayer.get_remote_sender_id(), current, holder, contested, move_left)


@rpc("authority", "call_local", "reliable")
func _state(c: int, h: int, con: bool, left: float) -> void:
	var moved := c != current
	current = c
	holder = h
	contested = con
	move_left = left
	if not _ready_done:
		return
	if moved or spots.size() > 0:
		_place()
	_colour(CONTESTED if contested else (Spots.colour_of(holder) if holder != 0 else NEUTRAL))


## One line for the scoreboard.
func status_text() -> String:
	var who := "nobody"
	if contested:
		who = "contested"
	elif holder != 0:
		who = (Net.TEAM_NAMES[Net.team_of(holder)] + " team") if Net.is_team_mode() else Net.name_of(holder)
	return "Hill: %s  ·  moves in %d s" % [who, int(move_left)]
