extends Node3D
## Oddball. Added under the map on every peer in "oddball" and "team_oddball".
## Walk into the ball to pick it up. While you carry it you score a point a second,
## you can't shoot or throw grenades, and one whack with the ball kills (player.gd).
## Everyone can see where the ball is. Drop it by dying; a ball left alone goes
## back to the middle after RETURN_TIME. The host decides; peers show it.

const Spots := preload("res://scripts/objective_spots.gd")
const TOUCH := 1.5
const TOUCH_UP := 2.2
const RETURN_TIME := 20.0
const GOLD := Color(1.0, 0.82, 0.2)

var home := Vector3.ZERO
var state := "home"          # home, carried, dropped
var carrier := 0
var pos := Vector3.ZERO
var _drop_t := 0.0
var _tick := 0.0
var _ball: MeshInstance3D
var _beam: MeshInstance3D
var _ready_done := false
var _spin := 0.0


func _ready() -> void:
	add_to_group("objective")
	add_to_group("oddball")
	_setup.call_deferred()


func _setup() -> void:
	var s: Array = Spots.pick(get_parent(), 1, 0.0)
	home = Spots.floor_below(self, s[0])
	pos = home
	_build()
	_ready_done = true
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_ask_state.rpc_id(1)


func _build() -> void:
	_ball = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.32
	sph.height = 0.64
	_ball.mesh = sph
	var m := StandardMaterial3D.new()
	m.albedo_color = GOLD
	m.metallic = 0.7
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = GOLD
	m.emission_energy_multiplier = 0.8
	_ball.material_override = m
	add_child(_ball)
	_beam = Spots.beam(GOLD)
	add_child(_beam)


func server_reset() -> void:
	state = "home"
	carrier = 0
	pos = home
	_send()


func _process(delta: float) -> void:
	if not _ready_done:
		return
	_spin += delta
	if state == "dropped" and multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_drop_t += delta  # the host counts its own in _physics_process
	var at := pos + Vector3.UP * (0.45 + sin(_spin * 2.0) * 0.08)
	if state == "carried":
		var c: Node3D = Net.player_node(carrier)
		if c and c.alive:
			# Held up in front of the carrier's chest.
			var fwd: Vector3 = -c.global_transform.basis.z
			at = c.global_position + Vector3.UP * (float(c.body_height()) - 0.55) + fwd * 0.45
			if c.peer_id == multiplayer.get_unique_id() and not c.ai:
				at += Vector3.DOWN * 0.25  # lower in your own view, so it doesn't block the middle
	global_position = at
	_ball.rotation.y = _spin * 1.5
	(_beam.material_override as StandardMaterial3D).albedo_color = (Spots.colour_of(carrier) if state == "carried" else GOLD) * Color(1, 1, 1, 0.35)


func _physics_process(delta: float) -> void:
	if not _ready_done or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if not Net.match_running:
		return
	match state:
		"carried":
			var c: Node3D = Net.player_node(carrier)
			if c == null or not c.alive:
				# Dropped where they fell.
				var at: Vector3 = c.global_position if c else pos
				state = "dropped"
				_drop_t = 0.0
				pos = Spots.floor_below(self, at + Vector3.UP * 0.5)
				if at.y < home.y - 12.0:
					state = "home"  # fell off the map with it: straight back to the middle
					pos = home
				var who := Net.name_of(carrier)
				carrier = 0
				_send()
				Net._announce.rpc("%s dropped the ball" % who)
				return
			pos = c.global_position
			_tick += delta
			if _tick >= 1.0 and not Net.waiting_for_players and Net.countdown_left <= 0.0:
				_tick -= 1.0
				Net.server_add_points(carrier, 1)
		"home", "dropped":
			if state == "dropped":
				_drop_t += delta
				if _drop_t > RETURN_TIME:
					state = "home"
					pos = home
					_send()
					Net._announce.rpc("The ball has reset")
					return
			for p in get_tree().get_nodes_in_group("players"):
				if not p.alive:
					continue
				var d: Vector3 = p.global_position - pos
				if Vector2(d.x, d.z).length() < TOUCH and absf(d.y) < TOUCH_UP:
					state = "carried"
					carrier = p.peer_id
					_tick = 0.0
					_send()
					Net._announce.rpc("%s has the ball!" % Net.name_of(carrier))
					break


func _send() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_state.rpc(state, carrier, pos)


@rpc("any_peer", "reliable")
func _ask_state() -> void:
	if multiplayer.is_server():
		_state.rpc_id(multiplayer.get_remote_sender_id(), state, carrier, pos)


@rpc("authority", "call_local", "reliable")
func _state(s: String, c: int, at: Vector3) -> void:
	if s != state:
		_drop_t = 0.0
	state = s
	carrier = c
	pos = at


## One line for the scoreboard.
func status_text() -> String:
	match state:
		"carried":
			var who: String = (Net.TEAM_NAMES[Net.team_of(carrier)] + " team (" + Net.name_of(carrier) + ")") if Net.is_team_mode() else Net.name_of(carrier)
			return "Ball: %s" % who
		"dropped":
			return "Ball: dropped, resets in %d s" % maxi(int(RETURN_TIME - _drop_t), 0)
	return "Ball: in the middle"
