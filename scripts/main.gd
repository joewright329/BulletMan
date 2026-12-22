extends Node
## Menu, lobby and the running match: map, players and spawning.
##
## Hosting opens the lobby (scripts/lobby.gd): friends join, ready up, and the
## host starts. Everyone then builds the map and the host spawns them. After a
## match everyone returns to the lobby (or plays again, per settings.after_match).
## The world node (players + spawner) lives from hosting/joining until leaving;
## only the map and the players are swapped between matches.
##
## Command line (after "--"): --name=Joe  --host  --join=100.64.0.1
## Playtest bots: add --bot (a bot plays for you) and --bot-time=60 (seconds, then
## it prints a report and quits). A bot host starts the match from the lobby after
## --lobby-wait=N seconds (default 0). See README.

const PlayerScript := preload("res://scripts/player.gd")
const Maps := preload("res://scripts/maps.gd")
const MenuScript := preload("res://scripts/ui/menu.gd")
const LobbyScript := preload("res://scripts/lobby.gd")
const CtfScript := preload("res://scripts/ctf.gd")
const KothScript := preload("res://scripts/koth.gd")
const OddballScript := preload("res://scripts/oddball.gd")
const LaunchersScript := preload("res://scripts/launchers.gd")
const Warmup := preload("res://scripts/art/warmup.gd")
const Gfx := preload("res://scripts/gfx.gd")
const VoteScript := preload("res://scripts/match_vote.gd")
const Playlists := preload("res://scripts/playlists.gd")
const ServerConfig := preload("res://scripts/server_config.gd")
const FinderScript := preload("res://scripts/match_finder.gd")
const PREFS := "user://prefs.cfg"
const BALANCE_VERSION := 2  # bump when default match settings change (see _load_prefs)
const JOIN_TIMEOUT := 12.0

var test_character := ""  # --character=ID: testing, play as this fighter
var menu: Control
var name_edit: LineEdit
var addr_edit: LineEdit
var status: Label
var world: Node3D
var players: Node3D
var spawner: MultiplayerSpawner
var buttons: Array[Button] = []
var bot_time := 0.0
var map_id: String = Maps.DEFAULT  # the host picks it; joiners are told by the host
var lobby: Node
var vote: Node  # match_vote.gd: the vote for the next match
var lobby_wait := 0.0  # bot host: seconds in the lobby before starting
var _join_gen := 0     # stops an old join timeout firing on a newer attempt
var _match_no := 0     # host: counts matches started from the lobby
# Drop-outs: a joiner who loses the host tries to get back in for a while, then gives up.
const RECONNECT_FOR := 40.0   # seconds of trying before going back to the title
const RECONNECT_EVERY := 4.0  # a fresh attempt this often
var _join_addr := ""          # the host we last joined (address and port)
var _join_port := 0
var _reconnecting := false
var _reconnect_left := 0.0
var _reconnect_gen := 0
var _was_in := false          # joiner: got into the lobby or a match (so a drop is worth retrying)
var _net_banner: Label        # "connection problem" over the game
var finder: Node              # match_finder.gd: lists friends' open matches; answers for ours


func _ready() -> void:
	Gfx.load_and_apply(get_tree())   # this computer's graphics setting and frame counter
	var recorder: Node = load("res://scripts/replay_recorder.gd").new()
	recorder.name = "ReplayRecorder"
	add_child(recorder)  # the last few seconds of play, for killcam replays
	lobby = LobbyScript.new()
	lobby.name = "Lobby"
	add_child(lobby)
	vote = VoteScript.new()
	vote.name = "MatchVote"
	add_child(vote)
	_build_menu()
	_load_prefs()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(func() -> void:
		if not _reconnecting:
			leave_match(_cant_connect_text()))
	multiplayer.server_disconnected.connect(_on_lost_host)
	Net.host_ended.connect(func(host_name: String) -> void:
		leave_match("%s closed the game, so it's over. Thanks for playing!" % host_name))
	get_tree().set_auto_accept_quit(false)  # the host says goodbye before the window closes
	_build_net_banner()
	lobby.welcomed.connect(_on_welcomed)
	lobby.rejected.connect(_on_rejected)
	lobby.changed.connect(_on_lobby_changed)
	lobby.changed.connect(menu.lobby_screen.refresh)
	Net.match_over.connect(_on_match_over)
	if not Net.settings.has("map"):
		Net.settings["map"] = Maps.chosen()
	if not Net.settings.has("after_match"):
		Net.settings["after_match"] = "lobby"
	if not Net.settings.has("bot_fill"):
		# On for players (Joe 2026-12-20: hosting on your own should give you bots to fight);
		# test runs with command-line options keep it off unless they pass --bot-fill.
		Net.settings["bot_fill"] = OS.get_cmdline_user_args().is_empty()
	_handle_cmdline()


func _handle_cmdline() -> void:
	var args := OS.get_cmdline_user_args()
	# Dedicated server: the Linux server build (export feature "dedicated_server"), or
	# --server for testing. It reads server.cfg and hosts forever (scripts/server.gd).
	if OS.has_feature("dedicated_server") or "--server" in args:
		var srv: Node = load("res://scripts/server.gd").new()
		srv.name = "Server"
		add_child(srv)
		return
	if not "--bot" in args and get_tree().root.get_node_or_null("UpdateCheck") == null:
		# The cloud server's address and "a new version is out" (scripts/update_check.gd).
		var uc: Node = load("res://scripts/update_check.gd").new()
		uc.name = "UpdateCheck"
		uc.checked.connect(func() -> void: menu.show_update(uc.update_available()))
		get_tree().root.add_child.call_deferred(uc)
	for a in args:
		if a.begins_with("--name="):
			name_edit.text = a.substr(7)
		elif a == "--bot":
			Net.bot = true
		elif a == "--pad-test":  # testing: controller look, aim assist, menus, remapping (tools/pad_test.gd)
			add_child(load("res://tools/pad_test.gd").new())
		elif a == "--ramp-check":  # testing: walk every ramp (tools/ramp_check.gd)
			add_child(load("res://tools/ramp_check.gd").new())
		elif a == "--fix-check":  # testing: Joe's playtest fixes (tools/fix_check.gd)
			add_child(load("res://tools/fix_check.gd").new())
		elif a == "--menu-cycle-check":  # testing: lobby settings step back and forth in order (tools/menu_cycle_check.gd)
			add_child(load("res://tools/menu_cycle_check.gd").new())
		elif a == "--weapon-test":  # testing: the weapon test range (tools/weapon_test.gd)
			add_child(load("res://tools/weapon_test.gd").new())
			return
		elif a == "--fp-anim":  # testing: films the first-person gun (tools/fp_anim.gd)
			add_child(load("res://tools/fp_anim.gd").new())
		elif a == "--feel-film":  # testing: films recoil, hits, a barrel and the hit pause (tools/feel_film.gd)
			add_child(load("res://tools/feel_film.gd").new())
			return
		elif a.begins_with("--loadout="):  # testing: spawn with a random (or given) weapon
			Net.test_loadout = a.substr(10)
		elif a.begins_with("--password="):  # joining a server that has a password
			Net.join_password = a.substr(11)
		elif a == "--server-test":  # testing: a joiner that checks a dedicated server (tools/server_test.gd)
			add_child(load("res://tools/server_test.gd").new())
		elif a.begins_with("--port="):  # testing: host on another port
			Net.test_port = int(a.substr(7))
		elif a.begins_with("--character="):  # testing: play as this fighter
			test_character = a.get_slice("=", 1)
		elif a.begins_with("--fill-to="):  # testing: bots fill to this many players
			Net.settings["bots_fill_to"] = int(a.substr(10))
		elif a.begins_with("--map="):
			Net.settings["map"] = a.substr(6)
		elif a.begins_with("--lobby-wait="):
			lobby_wait = float(a.substr(13))
		elif a.begins_with("--bot-time="):
			bot_time = float(a.substr(11))
		# Custom game (host): --kills=10 --time=5 --respawn=2 --mods=one_hit,big_head
		# --map-pack=snipers --start-pack=marksman --player-packs --no-powerups --no-grenades
		# Your own start pack when players pick: --pack=brawler
		elif a.begins_with("--bot-skill="):  # easy / normal / hard
			Net.settings["bot_skill"] = a.get_slice("=", 1)
		elif a == "--bot-fill":  # bots fill the empty slots (run here, on the host)
			Net.settings["bot_fill"] = true
		elif a.begins_with("--points="):  # King of the Hill / Oddball points to win
			Net.settings["points_to_win"] = int(a.substr(9))
		elif a.begins_with("--playlist="):  # custom, quick, team, ffa
			Net.settings["playlist"] = a.substr(11)
		elif a.begins_with("--mode="):  # deathmatch, team_deathmatch, ctf, koth, team_koth, oddball, team_oddball, gungame
			Net.settings.merge(Net.with_mode_defaults({"mode": a.substr(7)}), true)
		elif a.begins_with("--captures="):
			Net.settings["captures_to_win"] = int(a.substr(11))
		elif a.begins_with("--kills="):
			Net.settings["kills_to_win"] = int(a.substr(8))
		elif a.begins_with("--time="):
			var tl := a.substr(7)
			Net.settings["time_limit"] = float(tl) if "." in tl else int(tl)  # 0.5 = 30 s, for tests
		elif a.begins_with("--respawn="):
			Net.settings["respawn_time"] = float(a.substr(10))
		elif a.begins_with("--mods="):
			Net.settings["modifiers"] = Array(a.substr(7).split(",", false))
		elif a.begins_with("--map-pack="):
			Net.settings["map_pack"] = a.substr(11)
		elif a.begins_with("--start-pack="):
			Net.settings["start_pack"] = a.substr(13)
		elif a == "--player-packs":
			Net.settings["player_packs"] = true
		elif a == "--no-powerups":
			Net.settings["powerups"] = false
		elif a == "--no-equipment":
			Net.settings["equipment"] = false
		elif a == "--no-weather":  # testing: weather and timed map events off
			Net.settings["weather"] = false
		elif a == "--no-grenades":
			Net.settings["grenade_pickups"] = false
			Net.settings["start_grenades"] = 0
		elif a.begins_with("--pack="):
			Net.my_pack = a.substr(7)
		elif a.begins_with("--gfx-bench"):  # testing: graphics levels, live (tools/gfx_bench.gd)
			var gb: Node = load("res://tools/gfx_bench.gd").new()
			gb.folder = a.get_slice("=", 1) if "=" in a else ""
			add_child(gb)
		elif a.begins_with("--perf-probe"):  # testing: frame cost and map census (tools/perf_probe.gd); =deep: per part
			var pp: Node = load("res://tools/perf_probe.gd").new()
			pp.deep = a.ends_with("=deep")
			if a.begins_with("--perf-probe=views"):   # =views or =views:DIR (pictures)
				pp.views = a.get_slice(":", 1) if ":" in a else "."
			add_child(pp)
		elif a.begins_with("--move-check"):  # testing: does the view wash out while the camera moves (tools/move_check.gd)
			var mc: Node = load("res://tools/move_check.gd").new()
			mc.out = a.get_slice("=", 1) if "=" in a else ""
			add_child(mc)
		elif a.begins_with("--action-cam="):  # testing: screenshots of the action in a bot match (tools/action_cam.gd)
			var ac: Node = load("res://tools/action_cam.gd").new()
			ac.out = a.get_slice("=", 1)
			add_child(ac)
		elif a == "--ragdoll-watch":  # testing: measures every dead body in the match (tools/ragdoll_watch.gd)
			add_child(load("res://tools/ragdoll_watch.gd").new())
		elif a.begins_with("--puppet-cam="):  # testing: how a joiner sees other players (tools/puppet_cam.gd)
			var pc: Node = load("res://tools/puppet_cam.gd").new()
			pc.out = a.get_slice("=", 1)
			add_child(pc)
		elif a.begins_with("--shots="):  # dev helper: save screenshots to this folder
			_take_shots(a.substr(8))
		elif a.begins_with("--join-shot="):  # dev helper: picture of the Join screen's match list
			_join_shot(a.substr(12))
	if bot_time > 0.0:
		get_tree().create_timer(bot_time).timeout.connect(_bot_report_and_quit)
	for a in args:
		if a == "--host":
			_on_host()
		elif a == "--join=listed":  # testing: join the first open match the finder lists
			_join_listed()
		elif a.begins_with("--join="):
			addr_edit.text = a.substr(7)
			_on_join()


## Testing (--join=listed): look for open matches like the Join screen does, then
## join the first one that will take us.
func _join_listed() -> void:
	finder.start_search()
	for i in 40:
		await get_tree().create_timer(0.25).timeout
		for m in finder.sorted_matches():
			if m["same_build"] and int(m["players"]) < int(m["max"]):
				finder.stop_search()
				print("Found %s's match at %s" % [m["name"], finder.address_of(m)])
				addr_edit.text = finder.address_of(m)
				_on_join()
				return
	finder.stop_search()
	print("BOT REPORT: no open match found")
	quit_game()


func _on_host() -> void:
	Net.local_name = _player_name()
	_save_prefs()
	var err := Net.host(Net.test_port)
	if err != OK:
		menu.show_title("Couldn't host (error %d). Is another copy of BulletMan already hosting on this computer?" % err)
		return
	Net.apply_settings({})  # map pack etc. for this session
	if not Net.dedicated:  # (a dedicated server answers the list itself: server_discovery.gd)
		finder.open_beacon(Net.test_port)  # friends' Join screens list this match
	lobby.my_character = test_character if test_character != "" else menu.picked_character()
	lobby.host_opened()
	_start_world(false)
	menu.show_lobby()
	print("Hosting on port %d" % Net.test_port)
	if Net.bot:  # playtest bot host: wait for joiners, then start
		await get_tree().create_timer(lobby_wait).timeout
		if world and lobby.phase == "lobby":
			start_match()


func _on_join() -> void:
	Net.local_name = _player_name()
	var addr := addr_edit.text.strip_edges()
	if addr.is_empty():
		addr = "127.0.0.1"
	_save_prefs()
	lobby.reset()
	lobby.my_character = test_character if test_character != "" else menu.picked_character()
	var port := Net.PORT
	if addr.count(":") == 1:  # "100.1.2.3:24681" picks another port
		port = int(addr.get_slice(":", 1))
		addr = addr.get_slice(":", 0)
	var err := Net.join(addr, port)
	if err != OK:
		menu.show_title("Couldn't start connecting (error %d). Check the address." % err)
		return
	_join_addr = addr
	_join_port = port
	_was_in = false
	menu.show_loading("CONNECTING TO %s…" % addr, 0.4)
	# Build the empty world now so the host's players can arrive; the map itself is
	# added when the host says which one it is playing (_load_map).
	_start_world(false)
	_set_buttons(false)
	print("Joining %s" % addr)
	_join_gen += 1
	var gen := _join_gen
	await get_tree().create_timer(JOIN_TIMEOUT).timeout
	if gen == _join_gen and world and multiplayer.multiplayer_peer \
			and multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		leave_match(_cant_connect_text())


## Joiner: the host or server turned us away. Some reasons start with a tag.
func _on_rejected(reason: String) -> void:
	if reason.begins_with("PASSWORD:"):
		var again := addr_edit.text
		leave_match(reason.substr(9))
		menu.ask_password(reason.substr(9), func(pw: String) -> void:
			Net.join_password = pw
			addr_edit.text = again
			_on_join())
		return
	if reason.begins_with("VERSION:"):
		reason = reason.substr(8) + " Get it at " + ServerConfig.DOWNLOAD_PAGE
	leave_match(reason)


func _cant_connect_text() -> String:
	if ServerConfig.is_known_server(addr_edit.text.strip_edges()):
		return "Couldn't reach the BulletMan server. Check your internet, then try again in a minute (it may be restarting)."
	return ("Couldn't reach %s. Check that: you're both online, the address is right, " % addr_edit.text.strip_edges()
		+ "and the host has clicked Play on this computer.")


## Host: a joiner passed the version check. Mid-match, they drop straight in.
func _on_welcomed(id: int) -> void:
	if world and lobby.phase == "match":
		_load_map.rpc_id(id, map_id)
	vote.server_send_to(id)  # a vote for the next match is open: they get a say too
	print("Peer %d joined" % id)


## Lobby state changed. A joiner moves to the lobby screen once the host says so.
func _on_lobby_changed() -> void:
	if multiplayer.is_server() or world == null:
		return
	_was_in = true
	if _reconnecting:
		_reconnecting = false
		print("Reconnected to %s" % _join_addr)
	if lobby.phase == "lobby" and not world.has_node("Map") and not menu.is_showing("lobby") and not menu.is_showing("chars"):
		_set_buttons(true)
		menu.show_lobby()
	# Playtest bots on a dedicated server ready up, so the server starts the match.
	if Net.bot and lobby.dedicated and lobby.phase == "lobby" and not lobby.is_ready(multiplayer.get_unique_id()) \
			and lobby.accepted.is_empty() and Net.player_names.has(multiplayer.get_unique_id()):
		lobby.set_ready(true)


## Host: start the match from the lobby. Everyone builds the arena, then spawns.
func start_match() -> void:
	if not multiplayer.is_server() or world == null or lobby.phase == "match":
		return
	if Net.dedicated and Net.human_ids().is_empty():
		return  # a server with nobody on it waits (a vote can finish just after everyone left)
	map_id = str(Net.settings.get("map", Maps.DEFAULT))
	if not Maps.MAPS.has(map_id):
		map_id = Maps.DEFAULT
	_save_prefs()
	_match_no += 1
	lobby.host_set_phase("match")
	for id in lobby.accepted.keys():
		if id != 1:
			_load_map.rpc_id(id, map_id)
	menu.set_loading_map(map_id)
	menu.show_loading("BUILDING THE ARENA…", 0.3)
	await get_tree().process_frame  # let the loading screen draw before the map builds
	await get_tree().process_frame
	if world == null:
		return
	Net.begin_match()
	_add_map()
	menu.set_loading_progress(1.0)
	if not Net.dedicated:  # a dedicated server hosts but doesn't play
		spawner.spawn({"id": 1, "pos": pick_spawn_point(1)})
	spawn_ai_players(Net.server_fill_bots())
	Net.server_wait_for(lobby.accepted.keys())  # 3-2-1 once everyone has loaded
	print("Match %d started on %s" % [_match_no, map_id])


## Host: end the match (or the post-match screen) and take everyone to the lobby.
func back_to_lobby(next_queued := false) -> void:
	if not multiplayer.is_server() or world == null:
		return
	for id in Net.ai_ids():
		remove_ai_player(Net.server_remove_bot(id))
	Net.end_match_to_lobby()
	lobby.host_set_phase("lobby")
	_to_lobby.rpc()
	# Each player is removed once its owner has stopped sending updates for it
	# (_left_match), so no late update arrives for a player that's gone.
	await get_tree().create_timer(2.0).timeout
	if players and lobby.phase == "lobby":
		for p in players.get_children():
			p.queue_free()
	print("Back to the lobby")
	if Net.bot and not next_queued:  # playtest bot host: go again
		await get_tree().create_timer(maxf(lobby_wait, 2.0)).timeout
		start_match()


@rpc("authority", "call_local", "reliable")
func _to_lobby() -> void:
	if world == null:
		return
	for p in players.get_children():
		if p.is_multiplayer_authority() and p.has_node("Sync"):
			(p.get_node("Sync") as MultiplayerSynchronizer).public_visibility = false
	if multiplayer.is_server():
		_left_match.call_deferred(1)
	else:
		_left_match.rpc_id(1)
	for c in world.get_children():
		if c != players and c != spawner:
			world.remove_child(c)
			c.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_buttons(true)
	menu.show()
	menu.show_lobby()


## Host: this player has stopped sending updates, so remove them (the spawner tells everyone).
@rpc("any_peer", "call_remote", "reliable")
func _left_match(id: int = 0) -> void:
	if not multiplayer.is_server() or players == null or lobby.phase != "lobby":
		return
	var who := id if id != 0 else multiplayer.get_remote_sender_id()
	var p := players.get_node_or_null(str(who))
	if p:
		p.queue_free()


## Host: is there a vote for the next match? (A party playlist, or the host chose it.)
func voting() -> bool:
	return Playlists.is_party(str(Net.settings.get("playlist", "custom"))) \
		or str(Net.settings.get("after_match", "lobby")) == "vote"


func _on_match_over(_winner: String) -> void:
	if multiplayer.is_server() and voting():
		_run_vote()
		return
	if not multiplayer.is_server() or str(Net.settings.get("after_match", "lobby")) == "again":
		return
	var n := _match_no
	await get_tree().create_timer(Net.RESTART_DELAY - 1.0).timeout  # before Net's own restart
	if world and n == _match_no and lobby.phase == "match" and not Net.match_running:
		back_to_lobby()


## Host: offer three next matches on the post-match screen, then play the winner.
func _run_vote() -> void:
	var n := _match_no
	var players_n: int = lobby.accepted.size()
	players_n = maxi(players_n, Net.bots_fill_to())
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var opts: Array = Playlists.options(str(Net.settings.get("playlist", "custom")), map_id, Net.mode(),
		players_n >= 4, Net.MODES, rng)
	vote.server_open(opts, Net.ai_ids())
	await get_tree().create_timer(Net.RESTART_DELAY - 1.0).timeout  # before Net's own restart
	if world == null or n != _match_no or lobby.phase != "match" or Net.match_running:
		return
	var won: Dictionary = vote.server_close()
	if won.is_empty():
		back_to_lobby()
		return
	Net.settings["map"] = str(won["map"])
	Net.apply_settings({"map": str(won["map"]), "mode": str(won["mode"])})
	await back_to_lobby(true)
	await get_tree().create_timer(2.0).timeout
	if world and lobby.phase == "lobby":
		start_match()


## Joiner: the host tells us its map. Build it, then tell the host we are ready.
@rpc("authority", "call_remote", "reliable")
func _load_map(id: String) -> void:
	if world == null or world.has_node("Map"):
		return
	_join_gen += 1  # connected: no join timeout
	map_id = id if Maps.MAPS.has(id) else Maps.DEFAULT
	menu.set_loading_map(map_id)
	menu.show_loading("BUILDING THE ARENA…", 0.7)
	await get_tree().process_frame
	await get_tree().process_frame
	if world == null:
		return
	_add_map()
	_map_ready.rpc_id(1)


## Host: a joiner has built the map, so spawn them and send them the match state.
@rpc("any_peer", "call_remote", "reliable")
func _map_ready() -> void:
	if not multiplayer.is_server() or world == null:
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has_node(str(id)):
		return
	spawner.spawn({"id": id, "pos": pick_spawn_point(id)})
	Net.server_player_ready(id)
	for g in get_tree().get_nodes_in_group("drops"):  # guns lying on the floor (a rejoiner missed them)
		Net._spawn_drop.rpc_id(id, String(g.name), g.weapon_id, g.mag, g.reserve, g.global_position)
	for p in get_tree().get_nodes_in_group("pickups"):
		p.server_send_state_to(id)
	for p in get_tree().get_nodes_in_group("powerups"):
		p.server_send_state_to(id)
	for p in get_tree().get_nodes_in_group("equipment_pickups"):
		p.server_send_state_to(id)
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.peer_id != id:
			pl.server_send_state_to(id)
	for b in get_tree().get_nodes_in_group("breakables"):   # barrels and broken glass
		b.server_send_state_to(id)
	print("Peer %d ready on %s" % [id, map_id])


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and players:
		var p := players.get_node_or_null(str(id))
		if p:
			p.queue_free()
	print("Peer %d left" % id)


## Builds the world: map (unless a joiner is still waiting to hear which), players, spawner.
func _start_world(with_map := true) -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	players = Node3D.new()
	players.name = "Players"
	world.add_child(players)
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	spawner.spawn_path = NodePath("../Players")
	spawner.spawn_function = _spawn_player
	world.add_child(spawner)
	if with_map:
		_add_map()


func _add_map() -> void:
	var map := Maps.build(map_id)
	map.name = "Map"
	world.add_child(map)
	world.move_child(map, 0)
	var pads = map.get("JUMP_PADS")
	var teles = map.get("TELEPORTERS")
	if pads is Array or teles is Array:
		var l := LaunchersScript.new()
		l.name = "Launchers"
		map.add_child(l)
		l.setup(pads if pads is Array else [], teles if teles is Array else [])
	if Net.mode() == "ctf":
		var ctf := CtfScript.new()
		ctf.name = "CTF"
		map.add_child(ctf)
	elif Net.mode() in ["koth", "team_koth"]:
		var hill := KothScript.new()
		hill.name = "Hill"
		map.add_child(hill)
	elif Net.mode() in ["oddball", "team_oddball"]:
		var ball := OddballScript.new()
		ball.name = "Oddball"
		map.add_child(ball)
	Net.match_started.emit(Net.mode())


## Host: bring in bots that fill empty slots (they run here, on the host).
func spawn_ai_players(ids: Array) -> void:
	if spawner == null or players == null:
		return
	for id in ids:
		if players.get_node_or_null(str(id)) == null:
			spawner.spawn({"id": id, "pos": pick_spawn_point(id)})


func remove_ai_player(id: int) -> void:
	if players and id < 0:
		var p := players.get_node_or_null(str(id))
		if p:
			p.queue_free()


func _spawn_player(data: Variant) -> Node:
	var p := PlayerScript.new()
	p.setup(int(data["id"]))
	p.position = data["pos"]
	if p.peer_id == multiplayer.get_unique_id():
		_warm_then_show.call_deferred(p)  # we are in: warm up under the loading screen, then show the game
	return p


## Builds every shader the arena and its effects need while the loading screen is
## still up (scripts/art/warmup.gd), so the match doesn't stutter as it starts.
func _warm_then_show(p: Node3D) -> void:
	if is_instance_valid(p) and p.is_inside_tree() and world:
		menu.show_loading("GETTING THE ARENA READY…", 1.0)
		await Warmup.run(p, world)
	menu.hide()


## Spawn point farthest from living players, picked at random among the best few.
## The two team "home" spots: the pair of spawn points farthest apart
## (Red at the first, Blue at the second). Capture the Flag puts the bases here.
func team_sides(points: Array = []) -> Array:
	var map: Node = world.get_node_or_null("Map") if world else null
	var fixed = map.get("FLAG_BASES") if map else null
	if fixed is Array and fixed.size() == 2:
		return fixed
	if points.is_empty():
		points = get_tree().get_nodes_in_group("spawn_points")
	if points.size() < 2:
		return [Vector3(-10, 0, 0), Vector3(10, 0, 0)]
	var best := [Vector3.ZERO, Vector3.ZERO]
	var best_d := -1.0
	for a in points:
		for b in points:
			var d: float = Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
			if d > best_d + 0.01:
				best_d = d
				best = [a.global_position, b.global_position]
	# Same answer on every peer: order the pair by x, then z.
	if best[0].x > best[1].x + 0.01 or (absf(best[0].x - best[1].x) <= 0.01 and best[0].z > best[1].z):
		best = [best[1], best[0]]
	return best


var _spawn_shape: CapsuleShape3D = null


## True if a standing player at this spot would be inside or overlapping the map
## (a map edit can bury a spawn point inside a solid block).
func _spawn_blocked(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	if _spawn_shape == null:
		_spawn_shape = CapsuleShape3D.new()
		_spawn_shape.radius = 0.36
		_spawn_shape.height = 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _spawn_shape
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.05)
	if not space.intersect_shape(q, 1).is_empty():
		return true
	# Inside a solid block: a ray straight up hits the block's top from inside.
	var r := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.UP * 1.9, 1)
	r.hit_back_faces = true
	r.hit_from_inside = true
	return not space.intersect_ray(r).is_empty()


const SMALL_FFA_SPAWN_DIST := 20.0  # metres from the nearest enemy, free-for-all with 2 or 3 players
var _recent_spawns: Array = []  # [time, position] of spawns handed out in the last 10 s


func pick_spawn_point(id: int = 0) -> Vector3:
	var points: Array = get_tree().get_nodes_in_group("spawn_points")
	if points.is_empty():
		return Vector3(0, 2, 0)
	# Team modes: spawn on your own team's half of the map.
	var team := Net.team_of(id)
	if team >= 0 and points.size() >= 4:
		var sides := team_sides(points)
		var mine: Array = []
		for pt in points:
			var p3: Vector3 = pt.global_position
			if (p3.distance_to(sides[team]) < p3.distance_to(sides[1 - team])):
				mine.append(pt)
		if not mine.is_empty():
			points = mine
	# Score each point: far from enemies, out of their sight, and (in team
	# modes) near a teammate.
	var space := get_viewport().world_3d.direct_space_state if get_viewport() else null
	var scored: Array = []
	# Free-for-all with only one or two others: spawning as far away as possible means a long
	# walk to find anyone, so aim for a middle distance instead (still out of their sight).
	var few := 0
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.peer_id != id:
			few += 1
	var near_fight := team < 0 and few <= 2
	var now := Time.get_ticks_msec() / 1000.0
	for pt in points:
		var at: Vector3 = pt.global_position
		var nearest := 60.0
		var seen := false
		var mate := false
		var crowd := 0
		for pl in get_tree().get_nodes_in_group("players"):
			if not pl.alive or pl.peer_id == id:
				continue
			var dist := at.distance_to(pl.global_position)
			if team >= 0 and Net.same_team(pl.peer_id, id):
				mate = mate or dist < 18.0
				continue
			nearest = minf(nearest, dist)
			if dist < 20.0:
				crowd += 1
			if space and not seen and dist < 60.0:
				var q := PhysicsRayQueryParameters3D.create(pl.global_position + Vector3.UP * 1.6, at + Vector3.UP * 1.4, 1)
				seen = space.intersect_ray(q).is_empty()
		# Danger: an enemy close by even behind a wall (they will be round the corner in a
		# second), a crowd, and fresh kills nearby (a fight is going on there right now).
		var danger := (25.0 if seen else 0.0) + (20.0 if nearest < 10.0 else 0.0) + 4.0 * maxf(0.0, crowd - 1)
		for r in Net.recent_deaths:
			var age := now - float(r[0])
			if age > 12.0:
				continue
			var fade := 1.0 - age / 12.0
			for p in [r[1], r[2]]:
				var dd := at.distance_to(p)
				if dd < 14.0:
					danger += (14.0 - dd) * 1.5 * fade
		var score := nearest - danger + (8.0 if mate else 0.0)
		if near_fight:
			score = 40.0 - absf(nearest - SMALL_FFA_SPAWN_DIST) - danger
		# Never inside a wall or prop (a map edit can bury a spawn point).
		if space and _spawn_blocked(space, at):
			score -= 500.0
		# Never on top of someone (teammates too), or where someone spawned a moment ago.
		for pl in get_tree().get_nodes_in_group("players"):
			if pl.peer_id != id and pl.alive and at.distance_to(pl.global_position) < 2.5:
				score -= 200.0
		for r in _recent_spawns:
			var since := now - float(r[0])
			if since < 2.0 and at.distance_to(r[1]) < 2.5:
				score -= 200.0
			elif since < 10.0 and at.distance_to(r[1]) < 8.0:
				score -= 12.0   # someone just spawned here: don't keep feeding one corner
		scored.append([score, at])
	scored.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	# A little variety: the second best only when it is nearly as safe as the best.
	var pick: Vector3 = scored[0][1]
	if scored.size() > 1 and scored[1][0] > scored[0][0] - 6.0 and randi() % 2 == 1:
		pick = scored[1][1]
	var t := Time.get_ticks_msec() / 1000.0
	_recent_spawns = _recent_spawns.filter(func(r) -> bool: return t - float(r[0]) < 10.0)
	_recent_spawns.append([t, pick])
	# A small random nudge: standing exactly on a seam of the map's floor can
	# wedge the physics so you can't move.
	return pick + Vector3(randf_range(-0.2, 0.2), 0.05, randf_range(-0.2, 0.2))


## Joiner: the connection to the host is gone (their game closed without a goodbye,
## or either internet dropped). Try to get back in; the host keeps our score.
func _on_lost_host() -> void:
	if not _was_in or _join_addr == "":
		leave_match("The host left, so the game ended.")
		return
	print("Lost the host: reconnecting to %s:%d" % [_join_addr, _join_port])
	_reconnecting = true
	_reconnect_left = RECONNECT_FOR
	_reconnect_gen += 1
	_reconnect_loop(_reconnect_gen)


func _reconnect_loop(gen: int) -> void:
	while _reconnecting and gen == _reconnect_gen and _reconnect_left > 0.0:
		_drop_world()
		Net.leave()
		lobby.reset()
		menu.show()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		menu.show_loading("CONNECTION TO THE HOST LOST  ·  RECONNECTING… %d s  (Esc to give up)" % ceili(_reconnect_left),
			1.0 - _reconnect_left / RECONNECT_FOR)
		if Net.join(_join_addr, _join_port) == OK:
			_start_world(false)
		var waited := 0.0
		while waited < RECONNECT_EVERY and _reconnecting and gen == _reconnect_gen:
			await get_tree().create_timer(0.5).timeout
			waited += 0.5
			_reconnect_left -= 0.5
			var p := multiplayer.multiplayer_peer
			if p and not p is OfflineMultiplayerPeer and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				menu.show_loading("RECONNECTED  ·  GETTING BACK IN…", 0.9)
				return  # the usual join flow takes over (lobby, or straight into the match)
			menu.show_loading("CONNECTION TO THE HOST LOST  ·  RECONNECTING… %d s  (Esc to give up)" % ceili(maxf(_reconnect_left, 0.0)),
				1.0 - _reconnect_left / RECONNECT_FOR)
	if _reconnecting and gen == _reconnect_gen:
		leave_match("Lost the connection to the host. They may have quit, or an internet connection dropped. "
			+ "Check with them, then join again: you'll keep your score if the match is still on.")


func _unhandled_input(event: InputEvent) -> void:
	if _reconnecting and event.is_action_pressed("ui_cancel"):
		leave_match("You stopped reconnecting.")
		get_viewport().set_input_as_handled()


func _drop_world() -> void:
	if world:
		world.queue_free()
		world = null
		players = null
		spawner = null


## The host closing the window: say goodbye first so friends aren't left frozen.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Quit, saying goodbye first if we're hosting (so friends go back to the title at once).
func quit_game() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and not multiplayer.get_peers().is_empty():
		Net.leave()
		await get_tree().create_timer(0.7).timeout
	get_tree().quit()


## Over the game: a banner when the host has gone quiet (lag spike or a dropped connection).
func _build_net_banner() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_net_banner = Label.new()
	_net_banner.text = "CONNECTION PROBLEM  ·  waiting for the host…"
	_net_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_net_banner.add_theme_font_size_override("font_size", 22)
	_net_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_net_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_net_banner.add_theme_constant_override("outline_size", 6)
	_net_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_net_banner.position.y = 90
	_net_banner.visible = false
	_net_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_net_banner)


func _process(_delta: float) -> void:
	if _net_banner:
		var quiet := Net.host_silence()
		_net_banner.visible = quiet > 1.5 and world != null
		if _net_banner.visible:
			_net_banner.text = "CONNECTION PROBLEM  ·  waiting for the host… %d s" % int(quiet)


func leave_match(message: String) -> void:
	print("Back to the title: ", message)
	_reconnecting = false
	_reconnect_gen += 1
	_join_gen += 1
	finder.close_beacon()
	Net.leave()
	lobby.reset()
	if world:
		world.queue_free()
		world = null
		players = null
		spawner = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_buttons(true)
	menu.show()
	menu.show_title(message)


func _take_shots(folder: String) -> void:
	for i in 4:
		await get_tree().create_timer(6.0 if i == 0 else 9.0).timeout
		get_viewport().get_texture().get_image().save_png("%s/shot_%d.png" % [folder, i])


## Dev helper (--join-shot=FOLDER): the Join screen listing the matches that other
## copies of the game on this computer or network are hosting, then a click on the first.
func _join_shot(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	menu.show_screen("join")
	await get_tree().create_timer(5.0).timeout
	for m in finder.sorted_matches():
		print("LISTED: %s at %s, %d/%d, %s, %s, %s, same build %s" % [m["name"], finder.address_of(m), m["players"],
			m["max"], m["map_name"], m["mode_name"], m["phase"], m["same_build"]], ", ping %d ms, players %s" % [int(m.get("ping", -1)), str(m.get("names", []))])
	get_viewport().get_texture().get_image().save_png("%s/join-list.png" % folder)
	if menu._match_list.get_child_count() > 0:
		menu._match_list.get_child(0).pressed.emit()
		await get_tree().create_timer(1.0).timeout
		print("CLICKED: address %s, fighter select showing %s" % [addr_edit.text, menu.is_showing("chars")])
	quit_game()


func _set_buttons(on: bool) -> void:
	for b in buttons:
		b.disabled = not on


func _bot_report_and_quit() -> void:
	var me: Node = null
	if players:
		me = players.get_node_or_null(str(multiplayer.get_unique_id()))
	if me and me.bot:
		me.bot.print_report()
	else:
		print("BOT REPORT: %s never got into a match" % Net.local_name)
	quit_game()


func _player_name() -> String:
	var n := name_edit.text.strip_edges()
	return n if not n.is_empty() else "Player"


func _build_menu() -> void:
	finder = FinderScript.new()
	finder.name = "MatchFinder"
	add_child(finder)
	menu = MenuScript.new()
	menu.finder = finder
	add_child(menu)
	finder.matches_changed.connect(menu._refresh_matches)
	name_edit = menu.name_edit
	addr_edit = menu.addr_edit
	status = menu.status
	buttons = menu.buttons
	menu.host_pressed.connect(_on_host)
	menu.join_pressed.connect(_on_join)
	menu.start_pressed.connect(func() -> void:
		if multiplayer.is_server():
			start_match()
		else:
			lobby.request_start())  # the party leader on a dedicated server
	menu.leave_pressed.connect(func() -> void:
		leave_match("You closed the lobby." if multiplayer.is_server() else "You left the lobby."))
	menu.fighter_changed.connect(func(c: String) -> void: lobby.set_character(c))


# ---------------------------------------------------------------- saved choices

## Remembers your name, the last address you joined and the host's last settings.
func _load_prefs() -> void:
	if "--bot" in OS.get_cmdline_user_args():
		return  # playtest bots always start from the defaults
	var cfg := ConfigFile.new()
	if cfg.load(PREFS) != OK:
		return
	name_edit.text = str(cfg.get_value("player", "name", ""))
	addr_edit.text = str(cfg.get_value("player", "address", ""))
	var saved = cfg.get_value("host", "settings", {})
	if saved is Dictionary:
		# Settings saved before the Dec 2026 balance pass carry the old first-to-15 with
		# no time limit: start those from the new defaults instead.
		if int(cfg.get_value("host", "balance", 1)) < BALANCE_VERSION:
			var m: Dictionary = Net.MODES.get(str(saved.get("mode", "deathmatch")), Net.MODES["deathmatch"])
			saved["kills_to_win"] = int(m["kills"])
			saved["time_limit"] = int(m["time"])
		for k in saved.keys():
			if Net.settings.has(k) or k in ["map", "after_match", "bot_fill"]:
				Net.settings[k] = saved[k]
	var ch := str(cfg.get_value("player", "character", ""))
	if ch != "":
		menu.select_character(ch)


func _save_prefs() -> void:
	if Net.bot:
		return
	var cfg := ConfigFile.new()
	cfg.load(PREFS)
	cfg.set_value("player", "name", name_edit.text.strip_edges())
	cfg.set_value("player", "address", addr_edit.text.strip_edges())
	cfg.set_value("player", "character", menu.picked_character())
	if multiplayer.multiplayer_peer and multiplayer.is_server() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		cfg.set_value("host", "settings", Net.settings)
		cfg.set_value("host", "balance", BALANCE_VERSION)
	cfg.save(PREFS)
