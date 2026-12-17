extends Node
## Autoload "Net": connection, player names and the deathmatch score.
## The host (peer id 1) is the authority for names, scores and damage.

signal roster_changed
signal kill_feed(text: String)
signal match_over(winner_name: String)
signal hit_confirmed

const PORT := 24680
const MAX_PLAYERS := 4
const KILLS_TO_WIN := 15
const RESTART_DELAY := 8.0

var player_names: Dictionary = {}  # peer id -> String
var kills: Dictionary = {}         # peer id -> int
var deaths: Dictionary = {}        # peer id -> int
var local_name := "Player"
var match_running := true
var autotest := false              # set by --autotest, drives inputs for headless checks


func _ready() -> void:
	_setup_input()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)


func host(port: int = PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_reset_state()
	_register(1, local_name)
	return OK


func join(address: String, port: int = PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_reset_state()
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_state()


func name_of(id: int) -> String:
	return str(player_names.get(id, "Player %d" % id))


func _reset_state() -> void:
	player_names.clear()
	kills.clear()
	deaths.clear()
	match_running = true


func _on_connected_to_server() -> void:
	_submit_name.rpc_id(1, local_name)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	player_names.erase(id)
	kills.erase(id)
	deaths.erase(id)
	_sync_roster.rpc(player_names, kills, deaths)


@rpc("any_peer", "reliable")
func _submit_name(n: String) -> void:
	if not multiplayer.is_server():
		return
	var clean := n.strip_edges().substr(0, 16)
	if clean.is_empty():
		clean = "Player"
	_register(multiplayer.get_remote_sender_id(), clean)


func _register(id: int, n: String) -> void:
	player_names[id] = n
	kills[id] = int(kills.get(id, 0))
	deaths[id] = int(deaths.get(id, 0))
	_sync_roster.rpc(player_names, kills, deaths)


@rpc("authority", "call_local", "reliable")
func _sync_roster(names: Dictionary, k: Dictionary, d: Dictionary) -> void:
	player_names = names
	kills = k
	deaths = d
	roster_changed.emit()


## Server only: record a kill, announce it, and end the match at KILLS_TO_WIN.
func server_report_kill(killer: int, victim: int) -> void:
	if not multiplayer.is_server():
		return
	deaths[victim] = int(deaths.get(victim, 0)) + 1
	var text: String
	if killer == victim or killer == 0:
		kills[victim] = int(kills.get(victim, 0)) - 1
		text = "%s died" % name_of(victim)
	else:
		kills[killer] = int(kills.get(killer, 0)) + 1
		text = "%s killed %s" % [name_of(killer), name_of(victim)]
	_announce.rpc(text)
	_sync_roster.rpc(player_names, kills, deaths)
	if match_running and killer != victim and int(kills.get(killer, 0)) >= KILLS_TO_WIN:
		match_running = false
		_match_end.rpc(name_of(killer))
		get_tree().create_timer(RESTART_DELAY).timeout.connect(_server_restart_match)


func _server_restart_match() -> void:
	if not multiplayer.is_server():
		return
	for id in kills.keys():
		kills[id] = 0
		deaths[id] = 0
	match_running = true
	_sync_roster.rpc(player_names, kills, deaths)
	_announce.rpc("New match: first to %d kills" % KILLS_TO_WIN)


@rpc("authority", "call_local", "reliable")
func _announce(text: String) -> void:
	if autotest:
		print("feed: ", text)
	kill_feed.emit(text)


@rpc("authority", "call_local", "reliable")
func _match_end(winner: String) -> void:
	match_over.emit(winner)


func _setup_input() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_key("swap_weapon", KEY_Q)
	_key("reload", KEY_R)
	_key("interact", KEY_E)
	_key("melee", KEY_V)
	_key("melee", KEY_F)
	_key("grenade", KEY_G)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("zoom", MOUSE_BUTTON_RIGHT)
	_key("pause", KEY_ESCAPE)
	_key("scores", KEY_TAB)


func _key(action: String, code: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
