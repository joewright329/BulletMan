extends Node
## Menu (host or join) and the running match: map, players and spawning.
##
## Command line (after "--"): --name=Joe  --host  --join=100.64.0.1
## Playtest bots: add --bot (a bot plays for you) and --bot-time=60 (seconds, then
## it prints a report and quits). See README.

const PlayerScript := preload("res://scripts/player.gd")
const Maps := preload("res://scripts/maps.gd")
const MenuScript := preload("res://scripts/ui/menu.gd")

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


func _ready() -> void:
	_build_menu()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(func() -> void: leave_match("Could not connect. Check the address and that the host is running."))
	multiplayer.server_disconnected.connect(func() -> void: leave_match("The host ended the match."))
	_handle_cmdline()


func _handle_cmdline() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--name="):
			name_edit.text = a.substr(7)
		elif a == "--bot":
			Net.bot = true
		elif a == "--weapon-test":  # testing: the weapon test range (tools/weapon_test.gd)
			add_child(load("res://tools/weapon_test.gd").new())
			return
		elif a.begins_with("--loadout="):  # testing: spawn with a random (or given) weapon
			Net.test_loadout = a.substr(10)
		elif a.begins_with("--bot-time="):
			bot_time = float(a.substr(11))
		# Custom game (host): --kills=10 --time=5 --respawn=2 --mods=one_hit,big_head
		# --map-pack=snipers --start-pack=marksman --player-packs --no-powerups --no-grenades
		# Your own start pack when players pick: --pack=brawler
		elif a.begins_with("--kills="):
			Net.settings["kills_to_win"] = int(a.substr(8))
		elif a.begins_with("--time="):
			Net.settings["time_limit"] = int(a.substr(7))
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
		elif a == "--no-grenades":
			Net.settings["grenade_pickups"] = false
			Net.settings["start_grenades"] = 0
		elif a.begins_with("--pack="):
			Net.my_pack = a.substr(7)
		elif a.begins_with("--shots="):  # dev helper: save screenshots to this folder
			_take_shots(a.substr(8))
	if bot_time > 0.0:
		get_tree().create_timer(bot_time).timeout.connect(_bot_report_and_quit)
	for a in args:
		if a == "--host":
			_on_host()
		elif a.begins_with("--join="):
			addr_edit.text = a.substr(7)
			_on_join()


func _on_host() -> void:
	Net.local_name = _player_name()
	menu.show_loading("BUILDING THE ARENA…", 0.3)
	await get_tree().process_frame  # let the loading screen draw before the map builds
	await get_tree().process_frame
	var err := Net.host()
	if err != OK:
		menu.show_title("Could not host (error %d). Is another copy already hosting?" % err)
		return
	map_id = menu.picked_map()
	_start_world()
	menu.set_loading_progress(1.0)
	spawner.spawn({"id": 1, "pos": pick_spawn_point()})
	print("Hosting on port %d" % Net.PORT)


func _on_join() -> void:
	Net.local_name = _player_name()
	var addr := addr_edit.text.strip_edges()
	if addr.is_empty():
		addr = "127.0.0.1"
	var err := Net.join(addr)
	if err != OK:
		menu.show_title("Could not start connecting (error %d)." % err)
		return
	menu.show_loading("CONNECTING TO %s…" % addr, 0.4)
	# Build the empty world now so the host's players can arrive; the map itself is
	# added when the host says which one it is playing (_load_map).
	_start_world(false)
	_set_buttons(false)
	print("Joining %s" % addr)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server() or world == null:
		return
	_load_map.rpc_id(id, map_id)  # the joiner builds this map, then calls _map_ready
	print("Peer %d joined" % id)


## Joiner: the host tells us its map. Build it, then tell the host we are ready.
@rpc("authority", "call_remote", "reliable")
func _load_map(id: String) -> void:
	if world == null or world.has_node("Map"):
		return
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
	spawner.spawn({"id": id, "pos": pick_spawn_point()})
	for p in get_tree().get_nodes_in_group("pickups"):
		p.server_send_state_to(id)
	for p in get_tree().get_nodes_in_group("powerups"):
		p.server_send_state_to(id)
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.peer_id != id:
			pl.server_send_state_to(id)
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
	Net.match_started.emit("deathmatch")


func _spawn_player(data: Variant) -> Node:
	var p := PlayerScript.new()
	p.setup(int(data["id"]))
	p.position = data["pos"]
	if p.peer_id == multiplayer.get_unique_id():
		menu.hide()  # we are in: show the game
	return p


## Spawn point farthest from living players, picked at random among the best few.
func pick_spawn_point() -> Vector3:
	var points := get_tree().get_nodes_in_group("spawn_points")
	if points.is_empty():
		return Vector3(0, 2, 0)
	var scored: Array = []
	for pt in points:
		var nearest := 1e9
		for pl in get_tree().get_nodes_in_group("players"):
			if pl.alive:
				nearest = minf(nearest, pt.global_position.distance_to(pl.global_position))
		scored.append([nearest, pt.global_position])
	scored.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	return scored[randi() % mini(3, scored.size())][1]


func leave_match(message: String) -> void:
	Net.leave()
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
	get_tree().quit()


func _player_name() -> String:
	var n := name_edit.text.strip_edges()
	return n if not n.is_empty() else "Player"


func _build_menu() -> void:
	menu = MenuScript.new()
	add_child(menu)
	name_edit = menu.name_edit
	addr_edit = menu.addr_edit
	status = menu.status
	buttons = menu.buttons
	menu.host_pressed.connect(_on_host)
	menu.join_pressed.connect(_on_join)
