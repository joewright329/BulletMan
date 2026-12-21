extends Node
## Dedicated server: this copy of the game hosts forever and doesn't play.
##
## main.gd adds it (as "Server") when the game is the Linux server build (export
## feature "dedicated_server") or is started with --server. It reads server.cfg,
## opens the lobby and then runs itself:
##   - The first person in the lobby is the party leader: they pick the settings and
##     can press Start (Lobby.can_control). When the leader leaves, the next one is.
##   - When everyone in the lobby is ready, the match starts after a few seconds.
##   - After a match everyone votes on the next one (after_match = "vote") or goes back
##     to the lobby, as server.cfg says.
##   - When the last person leaves, the match ends, the bots go, and the settings go
##     back to server.cfg's.
##   - server.cfg max_players (2-8, default 6) is how many people one game takes.
##   - Every few seconds it writes status.json (players, map, version) next to the game,
##     which the updater (tools/server/bulletman-update) reads to update only when empty.
## Scores and rejoining after a drop work as for any host (Net._away, PR 78).
##
## Command line (testing): --server [--config=path/to/server.cfg] [--port=N]
## The live server runs from systemd (tools/server/install.sh), which restarts it if it stops.

const Version := preload("res://scripts/version.gd")
const Discovery := preload("res://scripts/server_discovery.gd")
const Maps := preload("res://scripts/maps.gd")
const ALL_READY_DELAY := 5.0   # seconds from "everyone's ready" to the match starting
const STATUS_EVERY := 5.0

## server.cfg, section [server] and [match]. Anything left out uses these.
const DEFAULTS := {
	"server": {"name": "BulletMan Server", "port": 24680, "password": "", "status_file": "", "max_players": 6},
	"match": {"playlist": "quick", "after_match": "vote", "bot_fill": true, "bots_fill_to": 0, "bot_skill": "normal",
		"mode": "deathmatch", "map": ""},
}

var cfg := {}            # section -> key -> value (DEFAULTS, then server.cfg)
var cfg_path := ""
var main: Node
var _tick := 0.0
var _status_t := 0.0
var _started_at := 0.0
var _matches := 0
var _was_empty := true
var _discovery: Node


func _ready() -> void:
	main = get_parent()
	_started_at = Time.get_unix_time_from_system()
	_load_config()
	Engine.max_fps = 60  # headless: no screen to sync to, so don't spin the CPU
	Net.dedicated = true
	Net.bot = false
	var s: Dictionary = cfg["server"]
	var port := int(s["port"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.substr(7))
	Net.test_port = port
	Net.local_name = str(s["name"]).substr(0, 32)
	main.lobby.server_name = Net.local_name
	main.lobby.password = str(s["password"])
	# People per game: 6 by default, up to 8 (no Tailscale limit here). Joiners are told in the lobby.
	Net.max_players = clampi(int(s["max_players"]), 2, Net.SERVER_MAX_PLAYERS)
	_apply_match_defaults()
	Net.match_started.connect(func(_m: String) -> void: _matches += 1)
	_open.call_deferred()


func _open() -> void:
	main.name_edit.max_length = 32  # a player name stops at 16 letters; "BulletMan Sydney 2" is longer
	main.name_edit.text = Net.local_name
	main._on_host()
	if not multiplayer.is_server() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		push_error("BulletMan server: couldn't open UDP port %d. Is another server running?" % Net.test_port)
		get_tree().quit(1)
		return
	_discovery = Discovery.new()
	_discovery.name = "Discovery"
	_discovery.server = self
	add_child(_discovery)
	print("BulletMan server \"%s\" (build %s) is up on UDP port %d%s" % [Net.local_name, Version.BUILD, Net.test_port,
		", password on" if main.lobby.password != "" else ""])
	_write_status()


func _load_config() -> void:
	cfg = DEFAULTS.duplicate(true)
	cfg_path = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--config="):
			cfg_path = a.substr(9)
	if cfg_path == "":
		var beside := OS.get_executable_path().get_base_dir().path_join("server.cfg")
		cfg_path = beside if FileAccess.file_exists(beside) else "user://server.cfg"
	var f := ConfigFile.new()
	if f.load(cfg_path) != OK:
		print("No server.cfg at %s: using the defaults" % cfg_path)
		return
	for section in cfg.keys():
		for key in f.get_section_keys(section) if f.has_section(section) else []:
			cfg[section][key] = f.get_value(section, key)
	print("Settings from %s" % cfg_path)


## The match settings an empty server starts from (server.cfg [match]).
func _apply_match_defaults() -> void:
	var m: Dictionary = cfg["match"]
	var s := {"playlist": str(m["playlist"]), "after_match": str(m["after_match"]), "bot_fill": bool(m["bot_fill"]),
		"bot_skill": str(m["bot_skill"])}
	var mode := str(m["mode"])
	if Net.MODES.has(mode):
		s["mode"] = mode
	for k in m.keys():  # any other match setting (time_limit, kills_to_win, modifiers...)
		if Net.DEFAULT_SETTINGS.has(k) and not s.has(k) and k != "mode":
			s[k] = m[k]
	var map := str(m["map"])
	var maps: Array = Maps.MAPS.keys()
	s["map"] = map if maps.has(map) else maps.pick_random()
	s["bots_fill_to"] = clampi(int(m["bots_fill_to"]), 0, Net.max_players)  # 0 = every slot (old fill_to is ignored)
	Net.settings["map"] = s["map"]
	Net.apply_settings(s)


func humans() -> Array:
	return Net.human_ids()


func _process(delta: float) -> void:
	if main == null or main.world == null:
		return
	_status_t -= delta
	if _status_t <= 0.0:
		_status_t = STATUS_EVERY
		_write_status()
	_tick -= delta
	var lobby: Node = main.lobby
	var people := humans()
	if people.is_empty():
		if not _was_empty:
			_on_empty()
		_was_empty = true
		return
	if _was_empty:
		print("First player in: %s" % Net.name_of(people[0]))
	_was_empty = false
	if lobby.phase != "lobby":
		return
	# Everyone ready: count down and start. Anyone un-readying stops the count.
	var all_ready: bool = lobby.waiting_on().is_empty() and not lobby.member_ids().is_empty()
	if not all_ready:
		if lobby.auto_start_in >= 0.0:
			lobby.auto_start_in = -1.0
			lobby._broadcast()
		return
	if lobby.auto_start_in < 0.0:
		lobby.auto_start_in = ALL_READY_DELAY
		lobby._broadcast()
		return
	var before := ceili(lobby.auto_start_in)
	lobby.auto_start_in = maxf(lobby.auto_start_in - delta, 0.0)
	if lobby.auto_start_in <= 0.0:
		lobby.auto_start_in = -1.0
		main.start_match()
	elif ceili(lobby.auto_start_in) != before:
		lobby._broadcast()


## The last person left: stop the match, send the bots home and reset the settings.
func _on_empty() -> void:
	print("Server empty")
	var lobby: Node = main.lobby
	lobby.auto_start_in = -1.0
	if lobby.phase == "match":
		main.vote.server_close()
		await main.back_to_lobby()
	_apply_match_defaults()
	lobby.leader_id = 0
	lobby._broadcast()


## For the open-match list and the updater.
func info() -> Dictionary:
	var lobby: Node = main.lobby if main else null
	return {
		"token": "server-%s-%d" % [Net.local_name, Net.test_port],
		"name": Net.local_name,
		"build": Version.BUILD,
		"port": Net.test_port,
		"players": humans().size(),
		"names": humans().map(func(id: int) -> String: return str(Net.player_names.get(id, "")).substr(0, 16)).slice(0, 8),
		"bots": Net.ai_ids().size(),
		"max": Net.max_players,
		"phase": str(lobby.phase) if lobby else "lobby",
		"map": str(Net.settings.get("map", "")),
		"mode": Net.mode(),
		"password": lobby != null and str(lobby.password) != "",
		"dedicated": true,
		"matches": _matches,
		"uptime": int(Time.get_unix_time_from_system() - _started_at),
	}


func _write_status() -> void:
	var path := str(cfg["server"].get("status_file", ""))
	if path == "":
		path = OS.get_executable_path().get_base_dir().path_join("status.json") if OS.has_feature("dedicated_server") \
			else "user://status.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		f = FileAccess.open("user://status.json", FileAccess.WRITE)
	if f:
		var d := info()
		d["time"] = int(Time.get_unix_time_from_system())
		f.store_string(JSON.stringify(d))
