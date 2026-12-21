extends Node
## The pre-match lobby. main.gd adds it as "Lobby", so it has the same path on
## every peer. The host (peer 1) owns the lobby state and sends it to everyone.
##
## Flow: the host hosts and sits in the lobby. Friends connect, say hello (with
## their game version and fighter), and appear in the list. Everyone readies up,
## the host picks the arena and settings (Net.settings) and starts. When a match
## ends, everyone comes back here (or plays again, per settings.after_match).
## Someone joining while a match runs drops straight into it.

signal changed                        # anything in the lobby changed: redraw
signal welcomed(id: int)              # host: a joiner passed the version check
signal rejected(reason: String)       # joiner: the host turned us away

const Version := preload("res://scripts/version.gd")
const Profile := preload("res://scripts/profile.gd")
const Hats := preload("res://scripts/art/hats.gd")
const PING_EVERY := 1.5

var phase := "lobby"                  # the host's phase: "lobby" or "match"
var ready_ids: Dictionary = {}        # peer id -> bool (the host counts as ready)
var pings: Dictionary = {}            # peer id -> round trip in ms (host measures)
var accepted: Dictionary = {}         # host only: peer ids that passed the hello
var my_character := "sheriff"
var picks: Dictionary = {}            # peer id -> fighter id they're looking at on character select (live cursors)
var looks: Dictionary = {}            # peer id -> {"hat": hat id, "rank": int} (each player's profile)
var _ping_t := 0.0
# Dedicated server (scripts/server.gd): nobody hosts, so the first person in the lobby
# is the party leader, who picks the settings and can start. Everyone readying up
# starts the match too. Synced to everyone in _sync.
var dedicated := false
var server_name := ""
var leader_id := 0                    # peer id of the party leader (0: none / not a server)
var fill_to := 6                      # server: bots fill up to this many players
var auto_start_in := -1.0             # seconds until the server starts by itself (-1: not counting)
var password := ""                    # server only: joiners must send this (empty: no password)
var join_order: Array = []            # server only: accepted people, oldest first (picks the next leader)


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	# The match just played goes into this player's profile; a new rank or hat
	# is shown to everyone.
	Profile.hook(Net)
	Net.match_over.connect(func(w: String) -> void:
		Profile.record_match(Net, w)
		send_look())
	multiplayer.peer_disconnected.connect(_on_peer_left)


func reset() -> void:
	phase = "lobby"
	leader_id = 0
	auto_start_in = -1.0
	join_order.clear()
	if not Net.dedicated:
		dedicated = false
		server_name = ""
	picks.clear()
	ready_ids.clear()
	pings.clear()
	accepted.clear()


## Host: just started hosting.
func host_opened() -> void:
	reset()
	if Net.dedicated:
		dedicated = true
		_broadcast()
		return
	accepted[1] = true
	ready_ids[1] = true
	Net.characters[1] = my_character
	looks[1] = my_look()
	_broadcast()


## This player's hat and rank, from their profile on this computer.
static func my_look() -> Dictionary:
	return {"hat": Profile.hat(), "rank": Profile.rank()}


## Tell everyone this player's hat/rank changed (new hat picked, ranked up).
func send_look() -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if is_host():
		looks[1] = my_look()
		_broadcast()
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_set_look.rpc_id(1, my_look())


func hat_of(id: int) -> String:
	return str(looks.get(id, {}).get("hat", "none"))


func rank_of(id: int) -> int:
	return int(looks.get(id, {}).get("rank", 0))


static func _clean_look(d: Variant) -> Dictionary:
	if not d is Dictionary:
		return {"hat": "none", "rank": 1}
	var h := str(d.get("hat", "none"))
	return {"hat": h if Hats.NAMES.has(h) else "none", "rank": clampi(int(d.get("rank", 1)), 1, 999)}


@rpc("any_peer", "reliable")
func _set_look(d: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and accepted.has(id):
		looks[id] = _clean_look(d)
		_broadcast()


func is_host() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.is_server() \
		and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


## Can this player change the match settings and start? The host can; on a
## dedicated server the party leader can.
func can_control() -> bool:
	if is_host():
		return true
	return dedicated and leader_id != 0 and multiplayer.multiplayer_peer != null \
		and leader_id == multiplayer.get_unique_id()


## Party leader on a server: change settings (the server checks and applies them).
func request_settings(change: Dictionary) -> void:
	if can_control() and not is_host():
		_request_settings.rpc_id(1, change)


## Party leader on a server: start the match now.
func request_start() -> void:
	if can_control() and not is_host():
		_request_start.rpc_id(1)


## Settings a party leader may change, with the type each must be.
const LEADER_KEYS := {"playlist": TYPE_STRING, "map": TYPE_STRING, "mode": TYPE_STRING, "kills_to_win": TYPE_INT,
	"captures_to_win": TYPE_INT, "points_to_win": TYPE_INT, "time_limit": TYPE_INT, "respawn_time": TYPE_FLOAT,
	"bot_fill": TYPE_BOOL, "bot_skill": TYPE_STRING, "map_pack": TYPE_STRING, "start_pack": TYPE_STRING,
	"player_packs": TYPE_BOOL, "powerups": TYPE_BOOL, "equipment": TYPE_BOOL, "grenade_pickups": TYPE_BOOL, "start_grenades": TYPE_INT,
	"motion_tracker": TYPE_BOOL, "weather": TYPE_BOOL, "modifiers": TYPE_ARRAY, "after_match": TYPE_STRING}


@rpc("any_peer", "reliable")
func _request_settings(change: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not dedicated or id != leader_id or phase != "lobby":
		return
	var clean := {}
	for k in change.keys():
		var t = LEADER_KEYS.get(str(k), null)
		if t == null:
			continue
		var v = change[k]
		if t == TYPE_FLOAT and v is int:
			v = float(v)
		if typeof(v) != t:
			continue
		if v is String:
			v = (v as String).substr(0, 32)
		if v is Array:
			v = (v as Array).filter(func(m) -> bool: return m is String).slice(0, 8)
		clean[str(k)] = v
	if not clean.is_empty():
		Net.apply_settings(clean)
		changed.emit()


@rpc("any_peer", "reliable")
func _request_start() -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and dedicated and id == leader_id and phase == "lobby":
		var main := get_tree().current_scene
		if main and main.has_method("start_match"):
			main.start_match()


## Players in the lobby, in colour-slot order.
func member_ids() -> Array:
	var ids: Array = Net.player_names.keys().filter(func(i) -> bool: return ready_ids.has(i))
	ids.sort_custom(func(a, b) -> bool: return Net.slot_of(a) < Net.slot_of(b))
	return ids


func is_ready(id: int) -> bool:
	return bool(ready_ids.get(id, false))


## Names of players who haven't readied up yet.
func waiting_on() -> Array:
	var out: Array = []
	for id in member_ids():
		if not is_ready(id):
			out.append(Net.name_of(id))
	return out


func set_ready(on: bool) -> void:
	if is_host():
		return
	_set_ready.rpc_id(1, on)


func set_character(c: String) -> void:
	my_character = c
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if is_host():
		Net.characters[1] = c
		_broadcast()
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_set_character.rpc_id(1, c)


## Character select: the fighter you're looking at (picking = true), or done
## (picking = false). Everyone sees each other's cursor move live.
func set_pick(c: String, picking: bool) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if is_host():
		_store_pick(1, c, picking)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_set_pick.rpc_id(1, c, picking)


func _store_pick(id: int, c: String, picking: bool) -> void:
	if picking:
		picks[id] = c.substr(0, 24)
	else:
		picks.erase(id)
	_sync_picks.rpc(picks)


@rpc("any_peer", "reliable")
func _set_pick(c: String, picking: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and accepted.has(id):
		_store_pick(id, c, picking)


@rpc("authority", "call_local", "reliable")
func _sync_picks(p: Dictionary) -> void:
	picks = p
	changed.emit()


## Host: the match is starting (or back to the lobby). Clears ready flags.
func host_set_phase(p: String) -> void:
	phase = p
	for id in ready_ids.keys():
		ready_ids[id] = id == 1
	_broadcast()


# ---------------------------------------------------------------- handshake

func _on_connected() -> void:
	_hello.rpc_id(1, Version.BUILD, my_character, Net.join_password)
	_set_look.rpc_id(1, my_look())


@rpc("any_peer", "reliable")
func _hello(build: String, character: String, pw: String = "") -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if build != Version.BUILD:
		var whose := "the server's" if dedicated else "the host's"
		_reject.rpc_id(id, "VERSION:Your copy of BulletMan doesn't match %s (yours: %s, %s: %s). " % [whose, build, whose.trim_prefix("the "), Version.BUILD]
			+ "Everyone needs the same, latest version.")
		_kick_later(id)
		return
	if dedicated and password != "" and pw != password:
		_reject.rpc_id(id, "PASSWORD:" + ("That password isn't right." if pw != "" else "This server needs a password."))
		_kick_later(id)
		return
	if dedicated and Net.human_ids().size() >= Net.max_players:
		_reject.rpc_id(id, "The server is full (%d players). Try again after this match." % Net.max_players)
		_kick_later(id)
		return
	accepted[id] = true
	ready_ids[id] = false
	Net.characters[id] = character.substr(0, 24)
	if dedicated:
		join_order.append(id)
		if leader_id == 0 or not accepted.has(leader_id):
			leader_id = id
		Net.server_admit(id)
	_broadcast()
	welcomed.emit(id)


func _kick_later(id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	if multiplayer.multiplayer_peer and multiplayer.is_server():
		multiplayer.multiplayer_peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _reject(reason: String) -> void:
	rejected.emit(reason)


@rpc("any_peer", "reliable")
func _set_ready(on: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and accepted.has(id):
		ready_ids[id] = on
		_broadcast()


@rpc("any_peer", "reliable")
func _set_character(c: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and accepted.has(id):
		Net.characters[id] = c.substr(0, 24)
		_broadcast()


func _on_peer_left(id: int) -> void:
	accepted.erase(id)
	ready_ids.erase(id)
	pings.erase(id)
	picks.erase(id)
	looks.erase(id)
	Net.characters.erase(id)
	join_order.erase(id)
	if is_host() and dedicated and leader_id == id:
		leader_id = int(join_order[0]) if not join_order.is_empty() else 0  # the next one in becomes leader
	if is_host():
		_broadcast.call_deferred()  # not while ENet is still dropping the peer
	changed.emit()


# ---------------------------------------------------------------- sync

func _broadcast() -> void:
	if is_host():
		_sync.rpc(phase, ready_ids, Net.characters, pings, looks, server_info())


## What joiners need to know about a dedicated server ({} when a person hosts).
func server_info() -> Dictionary:
	if not dedicated:
		return {}
	return {"name": server_name, "leader": leader_id, "auto": auto_start_in, "fill": Net.test_fill_to, "max": Net.max_players}


@rpc("authority", "call_local", "reliable")
func _sync(p: String, r: Dictionary, c: Dictionary, pg: Dictionary, lk: Dictionary = {}, srv: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		dedicated = not srv.is_empty()
		server_name = str(srv.get("name", ""))
		leader_id = int(srv.get("leader", 0))
		auto_start_in = float(srv.get("auto", -1.0))
		Net.max_players = clampi(int(srv.get("max", Net.MAX_PLAYERS)), 2, Net.SERVER_MAX_PLAYERS)
		fill_to = int(srv.get("fill", Net.max_players))
	phase = p
	looks = lk
	ready_ids = r
	Net.characters = c
	pings = pg
	changed.emit()


@rpc("authority", "call_local", "unreliable_ordered")
func _sync_pings(pg: Dictionary) -> void:
	pings = pg
	changed.emit()


func _process(delta: float) -> void:
	if not is_host():
		return
	_ping_t -= delta
	if _ping_t > 0.0:
		return
	_ping_t = PING_EVERY
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return
	pings[1] = 0
	for id in accepted.keys():
		if id == 1:
			continue
		var pp := enet.get_peer(id)
		if pp:
			pings[id] = int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	_sync_pings.rpc(pings)


# ---------------------------------------------------------------- addresses

## This computer's Tailscale addresses (100.64.0.0 to 100.127.255.255).
static func tailscale_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var parts := String(a).split(".")
		if parts.size() == 4 and parts[0] == "100" and int(parts[1]) >= 64 and int(parts[1]) <= 127:
			out.append(a)
	return out


## Home network addresses (for friends on the same Wi-Fi).
static func lan_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.begins_with("192.168.") or s.begins_with("10."):
			out.append(s)
		elif s.begins_with("172."):
			var second := int(s.split(".")[1])
			if second >= 16 and second <= 31:
				out.append(s)
	return out
