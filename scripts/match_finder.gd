extends Node
## Open matches among friends, for the Join screen. No outside service.
##
## Host side (the "beacon"): while hosting, a small UDP socket on game port + 10
## (24690) answers "anyone hosting?" with the match: host name, players, map,
## mode, lobby or match, and the build. It also hands back the addresses of
## everyone it has played with, so friends learn about each other.
##
## Join side (the "finder"): while the Join screen is open, every PROBE_EVERY
## seconds it asks every address it knows about:
##   * Tailscale peers, from the tailscale command that comes with the Tailscale
##     app (status --json), re-read every TAILSCALE_EVERY seconds on a thread;
##   * friends remembered from earlier games (user://friends.cfg), both hosts you
##     joined and people who joined you, plus the ones other hosts told us about;
##   * this computer (127.0.0.1) and the home network (broadcast), for same Wi-Fi.
## Tailscale doesn't pass broadcasts, so that's why it asks each friend directly.
## A match that stops answering for FORGET_AFTER seconds leaves the list.

signal matches_changed

const MAGIC_ASK := "BULLETMAN?1"
const MAGIC_TELL := "BULLETMAN!1"
const BEACON_OFFSET := 10          # beacon port = game port + 10 (24690)
const EXTRA_PORTS := 3             # also ask 24691..24693 (a second copy hosting on 24681..24683)
const SERVER_GAMES := 3            # a cloud server address can run this many games, on the next game ports (24680, 24681, 24682)
const PROBE_EVERY := 1.5
const TAILSCALE_EVERY := 12.0
const FORGET_AFTER := 5.0
const FRIENDS_PATH := "user://friends.cfg"
const MAX_FRIENDS := 48
const Version := preload("res://scripts/version.gd")
const Maps := preload("res://scripts/maps.gd")
const SERVER_CONFIG := "res://scripts/server_config.gd"   # the cloud server thread's DEFAULT_SERVERS

## Open matches: token -> {name, ip, port, players, bots, max, map, map_name,
## mode, mode_name, phase, build, same_build, names, ping, seen}.
## ping: milliseconds from our ask to their answer (frame-rounded, smoothed), -1 unknown.
var matches: Dictionary = {}
var searching := false
var tailscale_found := false       # the tailscale command answered (shown as a hint)

var _beacon: PacketPeerUDP
var _beacon_port := 0
var _token := ""
var _ask: PacketPeerUDP
var _probe_t := 0.0
var _probe_at := -1.0              # when the last round of asks went out (seconds)
var _ts_t := 0.0
var _ts_thread: Thread
var _ts_peers: Array = []          # Tailscale peer addresses (online ones), from the thread
var _ts_mutex := Mutex.new()
var _friends: Dictionary = {}      # address -> unix time last seen
var _saved_servers: Array = []
var _servers: Array = []           # dedicated servers: [{ip, beacon}] resolved on the thread


func _ready() -> void:
	_load_friends()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)


# ---------------------------------------------------------------- host: the beacon

## Host: start answering. main.gd calls this right after hosting.
func open_beacon(game_port: int) -> void:
	close_beacon()
	_beacon = PacketPeerUDP.new()
	_beacon_port = game_port + BEACON_OFFSET
	if _beacon.bind(_beacon_port, "*") != OK:
		push_warning("Match finder: couldn't open port %d; friends will need your address" % _beacon_port)
		_beacon = null
		return
	_token = "%d-%d" % [Time.get_ticks_usec(), randi()]


func close_beacon() -> void:
	if _beacon:
		_beacon.close()
	_beacon = null


## What the host tells anyone who asks.
func match_info() -> Dictionary:
	var main := get_tree().current_scene
	var lobby: Node = main.get("lobby") if main else null
	var humans := 0
	var bots := 0
	for id in Net.player_names.keys():
		if Net.is_ai(id):
			bots += 1
		else:
			humans += 1
	var map_id := str(Net.settings.get("map", Maps.DEFAULT))
	if lobby and str(lobby.phase) == "match" and main.get("map_id") != null:
		map_id = str(main.map_id)
	return {
		"token": _token,
		"name": Net.local_name,
		"port": _beacon_port - BEACON_OFFSET,
		"players": humans,
		"names": _human_names(8),
		"bots": bots,
		"max": Net.max_players,
		"map": map_id,
		"mode": Net.mode(),
		"phase": str(lobby.phase) if lobby else "lobby",
		"build": Version.BUILD,
		"friends": _friend_list(16),
	}


## Up to n player names (not bots), for the Join list's details panel.
static func _human_names(n: int) -> Array:
	var out: Array = []
	for id in Net.player_names.keys():
		if not Net.is_ai(id) and out.size() < n:
			out.append(str(Net.player_names[id]).substr(0, 16))
	return out


func _serve() -> void:
	while _beacon and _beacon.get_available_packet_count() > 0:
		var pkt := _beacon.get_packet()
		var ip := _beacon.get_packet_ip()
		var port := _beacon.get_packet_port()
		if pkt.get_string_from_utf8() != MAGIC_ASK or ip == "":
			continue
		var reply := (MAGIC_TELL + JSON.stringify(match_info())).to_utf8_buffer()
		_beacon.set_dest_address(ip, port)
		_beacon.put_packet(reply)


## Host: remember the people who join (so their games show up for us later).
func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(id):
		remember(enet.get_peer(id).get_remote_address())


## Joiner: remember the host we got into.
func _on_connected_to_server() -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(1):
		remember(enet.get_peer(1).get_remote_address())


# ---------------------------------------------------------------- join: the finder

## Join screen opened: start looking (and look straight away).
func start_search() -> void:
	if searching:
		return
	searching = true
	_ask = PacketPeerUDP.new()
	_ask.bind(0)
	_ask.set_broadcast_enabled(true)
	_probe_t = 0.0
	_ts_t = 0.0


func stop_search() -> void:
	searching = false
	if _ask:
		_ask.close()
	_ask = null


## Every address worth asking right now.
func candidates() -> Array:
	var out: Array = ["127.0.0.1"]
	_ts_mutex.lock()
	for a in _ts_peers:
		if not a in out:
			out.append(a)
	_ts_mutex.unlock()
	for a in _friends.keys():
		if not a in out:
			out.append(a)
	return out


## Dedicated servers to always ask: "host:port" (game port; host can be a name),
## from ServerConfig.server_addresses() (or its DEFAULT_SERVERS) plus any saved in friends.cfg [servers] list.
func server_addresses() -> Array:
	var out: Array = []
	if ResourceLoader.exists(SERVER_CONFIG):
		var sc: Script = load(SERVER_CONFIG)
		var c: Dictionary = sc.get_script_constant_map()
		var listed: Variant = sc.call("server_addresses") if sc.has_method("server_addresses") else c.get("DEFAULT_SERVERS", [])
		for a in (listed if listed is Array else []):
			if not str(a) in out:
				out.append(str(a))
	for a in _saved_servers:
		if not str(a) in out:
			out.append(str(a))
	return out


## Saved dedicated server ("host:port"); it's asked every time the Join screen looks.
func add_server(address: String) -> void:
	var a := address.strip_edges()
	if a != "" and not a in _saved_servers:
		_saved_servers.append(a)
		_save_friends()
		_ts_t = 0.0   # resolve it now


func _probe() -> void:
	var ask := MAGIC_ASK.to_utf8_buffer()
	_probe_at = Time.get_ticks_msec() / 1000.0
	var targets := candidates()
	_ts_mutex.lock()
	var servers := _servers.duplicate()
	_ts_mutex.unlock()
	for sv in servers:
		for g in SERVER_GAMES:
			_ask.set_dest_address(sv["ip"], int(sv["beacon"]) + g)
			_ask.put_packet(ask)
	for i in EXTRA_PORTS + 1:
		var port := Net.PORT + BEACON_OFFSET + i
		for a in targets:
			_ask.set_dest_address(a, port)
			_ask.put_packet(ask)
		_ask.set_dest_address("255.255.255.255", port)   # same Wi-Fi
		_ask.put_packet(ask)


func _collect() -> void:
	var changed := false
	var now := Time.get_ticks_msec() / 1000.0
	while _ask and _ask.get_available_packet_count() > 0:
		var pkt := _ask.get_packet().get_string_from_utf8()
		var ip := _ask.get_packet_ip()
		if not pkt.begins_with(MAGIC_TELL):
			continue
		var d: Variant = JSON.parse_string(pkt.substr(MAGIC_TELL.length()))
		if not d is Dictionary:
			continue
		var list: Array = d["matches"] if d.get("matches") is Array else [d]
		for e in list:
			if e is Dictionary and _take(e, ip, now):
				changed = true
		if ip != "127.0.0.1":
			remember(ip, false)
		var told: Variant = d.get("friends", [])
		if told is Array:
			for a in told:
				remember(str(a), false)
	for tok in matches.keys():
		if now - float(matches[tok]["seen"]) > FORGET_AFTER:
			matches.erase(tok)
			changed = true
	if changed:
		matches_changed.emit()


## One match from a reply. True when the list needs redrawing.
func _take(d: Dictionary, ip: String, now: float) -> bool:
	var tok := str(d.get("token", ""))
	if tok == "" or tok == _token:
		return false
	var old: Dictionary = matches.get(tok, {})
	# The same match can answer on several addresses (127.0.0.1, Tailscale, Wi-Fi):
	# keep the first one that answered so the row doesn't flicker.
	var info := {
		"name": str(d.get("name", "Someone")).substr(0, 24),
		"ip": str(old.get("ip", ip)),
		"port": int(d.get("port", Net.PORT)),
		"players": int(d.get("players", 1)),
		"bots": int(d.get("bots", 0)),
		"max": int(d.get("max", Net.MAX_PLAYERS)),
		"map": str(d.get("map", "")),
		"map_name": map_name(str(d.get("map", ""))),
		"mode": str(d.get("mode", "deathmatch")),
		"mode_name": str(Net.MODES.get(str(d.get("mode", "")), {}).get("label", "Free for All")),
		"phase": str(d.get("phase", "lobby")),
		"build": str(d.get("build", "")),
		"same_build": str(d.get("build", "")) == Version.BUILD,
		"password": bool(d.get("password", false)),
		"dedicated": bool(d.get("dedicated", false)),
		"names": _names_from(d.get("names", [])),
		"ping": _ping(float(old.get("ping", -1)), now),
		"seen": now,
	}
	# Ping wobbles every ask: the Join screen updates it in place, so it doesn't
	# count as a change that redraws the list.
	var shown := old.duplicate()
	shown.erase("seen")
	shown.erase("ping")
	var fresh := info.duplicate()
	fresh.erase("seen")
	fresh.erase("ping")
	matches[tok] = info
	return shown != fresh


static func _names_from(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for n in v:
			if out.size() < 8:
				out.append(str(n).substr(0, 16))
	return out


## Round trip of the last ask, in ms, smoothed with the last reading (-1 = unknown).
func _ping(last: float, now: float) -> int:
	if _probe_at < 0.0 or now - _probe_at > PROBE_EVERY:
		return int(last)
	var ms := (now - _probe_at) * 1000.0
	return int(round(ms if last < 0.0 else lerpf(last, ms, 0.35)))


## Matches to show, best first: same version, room to join, in the lobby, then by name.
func sorted_matches() -> Array:
	var out: Array = matches.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka := [0 if a["same_build"] else 1, 0 if a["players"] < a["max"] else 1, 0 if a["phase"] == "lobby" else 1, str(a["name"]).to_lower()]
		var kb := [0 if b["same_build"] else 1, 0 if b["players"] < b["max"] else 1, 0 if b["phase"] == "lobby" else 1, str(b["name"]).to_lower()]
		for i in ka.size():
			if ka[i] != kb[i]:
				return ka[i] < kb[i]
		return false)
	return out


## The address to type for a match ("100.1.2.3", or "100.1.2.3:24681" off the usual port).
static func address_of(m: Dictionary) -> String:
	return str(m["ip"]) if int(m["port"]) == 24680 else "%s:%d" % [m["ip"], m["port"]]


static func map_name(id: String) -> String:
	if Maps.NAMES.has(id):
		return Maps.NAMES[id]
	return id.replace("_", " ").capitalize() if id != "" else "Arena"


func _process(delta: float) -> void:
	if _beacon:
		_serve()
	if not searching:
		return
	_collect()
	_probe_t -= delta
	if _probe_t <= 0.0:
		_probe_t = PROBE_EVERY
		_probe()
	_ts_t -= delta
	if _ts_t <= 0.0:
		_ts_t = TAILSCALE_EVERY
		_refresh_tailscale()


# ---------------------------------------------------------------- Tailscale peers

func _refresh_tailscale() -> void:
	if _ts_thread and _ts_thread.is_alive():
		return
	if _ts_thread:
		_ts_thread.wait_to_finish()
	_ts_thread = Thread.new()
	_ts_thread.start(_read_tailscale.bind(server_addresses()))


## On a thread: look up the dedicated servers' addresses, and ask the Tailscale
## app who's on the network.
func _read_tailscale(server_list: Array) -> void:
	var servers: Array = []
	for a in server_list:
		var host := str(a)
		var port := Net.PORT
		if host.count(":") == 1:
			port = int(host.get_slice(":", 1))
			host = host.get_slice(":", 0)
		var ip := host if host.is_valid_ip_address() else IP.resolve_hostname(host, IP.TYPE_IPV4)
		if ip != "":
			servers.append({"ip": ip, "beacon": port + BEACON_OFFSET})
	_ts_mutex.lock()
	_servers = servers
	_ts_mutex.unlock()
	for exe in _tailscale_commands():
		var out: Array = []
		var code := OS.execute(exe, ["status", "--json"], out, true)
		if code != 0 or out.is_empty():
			continue
		var peers := parse_tailscale_status(str(out[0]))
		_ts_mutex.lock()
		_ts_peers = peers
		tailscale_found = true
		_ts_mutex.unlock()
		return


## Where the tailscale command lives on each kind of computer.
static func _tailscale_commands() -> Array:
	match OS.get_name():
		"macOS":
			return ["/Applications/Tailscale.app/Contents/MacOS/Tailscale", "/opt/homebrew/bin/tailscale",
				"/usr/local/bin/tailscale"]
		"Windows":
			return ["C:/Program Files/Tailscale/tailscale.exe", "C:/Program Files (x86)/Tailscale/tailscale.exe",
				"tailscale.exe"]
		_:
			return ["tailscale", "/usr/bin/tailscale", "/usr/local/bin/tailscale"]


## The IPv4 Tailscale address of every peer that's online (or might be), from
## `tailscale status --json` (its "Peer" map). Offline peers are skipped.
static func parse_tailscale_status(json_text: String) -> Array:
	var out: Array = []
	var start := json_text.find("{")
	if start < 0:
		return out
	var d: Variant = JSON.parse_string(json_text.substr(start))
	if not d is Dictionary or not d.get("Peer") is Dictionary:
		return out
	for p in d["Peer"].values():
		if not p is Dictionary or (p.has("Online") and not bool(p["Online"])):
			continue
		for a in p.get("TailscaleIPs", []):
			if String(a).count(".") == 3:
				out.append(String(a))
	return out


# ---------------------------------------------------------------- friends book

func remember(address: String, save := true) -> void:
	var a := address.strip_edges()
	if a == "" or a.begins_with("127.") or a == "0.0.0.0" or a.count(".") != 3:
		return
	var is_new := not _friends.has(a)
	_friends[a] = int(Time.get_unix_time_from_system())
	if _friends.size() > MAX_FRIENDS:
		var oldest: String = _friends.keys()[0]
		for k in _friends.keys():
			if _friends[k] < _friends[oldest]:
				oldest = k
		_friends.erase(oldest)
	if save or is_new:
		_save_friends()


func _friend_list(n: int) -> Array:
	var keys: Array = _friends.keys()
	keys.sort_custom(func(a, b) -> bool: return _friends[a] > _friends[b])
	return keys.slice(0, n)


func _load_friends() -> void:
	if "--bot" in OS.get_cmdline_user_args():
		return
	var cfg := ConfigFile.new()
	if cfg.load(FRIENDS_PATH) != OK:
		return
	var d: Variant = cfg.get_value("friends", "seen", {})
	if d is Dictionary:
		for k in d.keys():
			_friends[str(k)] = int(d[k])
	var sv: Variant = cfg.get_value("servers", "list", [])
	if sv is Array:
		_saved_servers = sv


func _save_friends() -> void:
	if Net.bot:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("friends", "seen", _friends)
	cfg.set_value("servers", "list", _saved_servers)
	cfg.save(FRIENDS_PATH)


func _exit_tree() -> void:
	close_beacon()
	stop_search()
	if _ts_thread:
		_ts_thread.wait_to_finish()
