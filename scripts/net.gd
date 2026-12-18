extends Node
## Autoload "Net": connection, player names and the deathmatch score.
## The host (peer id 1) is the authority for names, scores and damage.

signal roster_changed
signal kill_feed(text: String)
signal match_over(winner_name: String)
signal hit_confirmed
signal kill_confirmed                          # your shot or blast finished someone
signal medal_earned(medal: String)             # you earned a medal (HUD, sounds)
signal damage_taken(from: Vector3)             # you were hurt from this spot
signal stats_changed                           # Net.stats.table was updated
# Sound hooks: emitted on every peer, for every player.
signal weapon_fired(peer_id: int, weapon_id: String)
signal reload_started(peer_id: int, weapon_id: String)
signal footstep(peer_id: int, surface: String)
signal jumped(peer_id: int)
signal landed(peer_id: int)
signal slide_started(peer_id: int)
signal melee_swung(peer_id: int)
signal explosion(position: Vector3)
signal player_died(peer_id: int)
signal player_spawned(peer_id: int)
signal weapon_picked(peer_id: int, weapon_id: String)
signal powerup_picked(peer_id: int, kind: String)
signal match_started(mode: String)

const PORT := 24680
const MAX_PLAYERS := 4
const KILLS_TO_WIN := 15
const RESTART_DELAY := 15.0  # long enough to read the post-match stats
## Kill feed wording when nobody else gets the kill, by cause "w" (map hazards use these).
const SELF_DEATHS := {"fall": "fell to their death", "drown": "drowned", "molten": "fell in the molten steel",
	"cart": "got run over by a mine cart", "cold": "froze", "rocket": "blew themselves up",
	"grenade": "blew themselves up", "sticky": "blew themselves up", "prox": "stepped on their own mine",
	"remote": "blew themselves up", "bouncer": "blew themselves up", "crossbow": "pinned themselves", "laser": "walked into a laser"}
const StatsScript := preload("res://scripts/match_stats.gd")

var player_names: Dictionary = {}  # peer id -> String
var kills: Dictionary = {}         # peer id -> int
var deaths: Dictionary = {}        # peer id -> int
var local_name := "Player"
var match_running := true
var slots: Dictionary = {}         # peer id -> colour slot 0..3, in join order
var bot := false                   # set by --bot: a playtest bot drives the local player
var test_loadout := ""             # --loadout=random (or a weapon id): testing, spawn with that
var _match_gen := 0                # stops an old restart timer touching a newer match
var stats: Node                    # match_stats.gd: per-player stats and medals


func _ready() -> void:
	stats = StatsScript.new()
	stats.name = "Stats"
	add_child(stats)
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


## The player node for a peer id, or null.
func player_node(id: int) -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if p.peer_id == id:
			return p
	return null


func slot_of(id: int) -> int:
	return int(slots.get(id, 0))


func _reset_state() -> void:
	player_names.clear()
	kills.clear()
	deaths.clear()
	slots.clear()
	match_running = true
	_match_gen += 1
	stats.reset()


func _on_connected_to_server() -> void:
	_submit_name.rpc_id(1, local_name)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	player_names.erase(id)
	stats.forget(id)
	kills.erase(id)
	deaths.erase(id)
	slots.erase(id)
	# Deferred: sending while ENet is still tearing down the leaving peer prints errors.
	_broadcast_roster.call_deferred()


func _broadcast_roster() -> void:
	if multiplayer.is_server():
		_sync_roster.rpc(player_names, kills, deaths, slots)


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
	if not slots.has(id):
		var used := slots.values()
		for i in MAX_PLAYERS:
			if not i in used:
				slots[id] = i
				break
	_sync_roster.rpc(player_names, kills, deaths, slots)


@rpc("authority", "call_local", "reliable")
func _sync_roster(names: Dictionary, k: Dictionary, d: Dictionary, s: Dictionary) -> void:
	player_names = names
	kills = k
	deaths = d
	slots = s
	roster_changed.emit()


## Server only: record a kill, announce it, and end the match at KILLS_TO_WIN.
func server_report_kill(killer: int, victim: int, cause: Dictionary = {}, assists: Array = []) -> void:
	if not multiplayer.is_server() or not player_names.has(victim):
		return
	var text: String
	if killer == victim or not player_names.has(killer):
		text = "%s %s" % [name_of(victim), SELF_DEATHS.get(str(cause.get("w", "")), "died")]
		if match_running:
			kills[victim] = int(kills.get(victim, 0)) - 1
	else:
		text = "%s killed %s" % [name_of(killer), name_of(victim)]
		if match_running:
			kills[killer] = int(kills.get(killer, 0)) + 1
	if match_running:
		deaths[victim] = int(deaths.get(victim, 0)) + 1
		stats.server_on_kill(killer, victim, cause, assists)
	_announce.rpc(text)
	_sync_roster.rpc(player_names, kills, deaths, slots)
	if match_running and killer != victim and int(kills.get(killer, 0)) >= KILLS_TO_WIN:
		match_running = false
		stats.server_send()
		_match_end.rpc(name_of(killer))
		var gen := _match_gen
		get_tree().create_timer(RESTART_DELAY).timeout.connect(func() -> void: _server_restart_match(gen))


func _server_restart_match(gen: int) -> void:
	if not multiplayer.is_server() or gen != _match_gen:
		return
	for id in kills.keys():
		kills[id] = 0
		deaths[id] = 0
	match_running = true
	stats.reset()
	stats.server_send()
	_sync_roster.rpc(player_names, kills, deaths, slots)
	for p in get_tree().get_nodes_in_group("players"):
		p.server_force_respawn()
	for group in ["pickups", "powerups"]:
		for p in get_tree().get_nodes_in_group(group):
			p.server_spawn_now()
	_announce.rpc("New match: first to %d kills" % KILLS_TO_WIN)
	_started.rpc("deathmatch")


## Host only: a line in everyone's kill feed.
func server_announce(text: String) -> void:
	if multiplayer.is_server():
		_announce.rpc(text)


## Host only: a line in one player's kill feed.
func server_announce_to(id: int, text: String) -> void:
	if multiplayer.is_server():
		_announce.rpc_id(id, text)


@rpc("authority", "call_local", "reliable")
func _started(mode: String) -> void:
	match_started.emit(mode)


@rpc("authority", "call_local", "reliable")
func _announce(text: String) -> void:
	if bot:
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
	# Arrow keys work too: use whichever you like.
	_key("move_forward", KEY_UP)
	_key("move_back", KEY_DOWN)
	_key("move_left", KEY_LEFT)
	_key("move_right", KEY_RIGHT)
	_key("jump", KEY_SPACE)
	_key("sprint", KEY_SHIFT)
	_key("swap_weapon", KEY_Q)
	_key("reload", KEY_R)
	_key("interact", KEY_E)
	_key("melee", KEY_V)
	_key("melee", KEY_F)
	_key("grenade", KEY_G)
	_key("grenade_switch", KEY_X)
	_key("crouch", KEY_C)
	_key("crouch", KEY_CTRL)
	_key("scoreboard", KEY_TAB)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("zoom", MOUSE_BUTTON_RIGHT)
	_key("pause", KEY_ESCAPE)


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
