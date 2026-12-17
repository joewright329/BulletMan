extends Node
## Menu (host or join) and the running match: map, players and spawning.
##
## Command line (after "--"): --name=Joe  --host  --join=100.64.0.1  --autotest

const PlayerScript := preload("res://scripts/player.gd")
const MapScript := preload("res://scripts/desert_greybox.gd")

var menu: Control
var name_edit: LineEdit
var addr_edit: LineEdit
var status: Label
var world: Node3D
var players: Node3D
var spawner: MultiplayerSpawner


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
		elif a == "--autotest":
			Net.autotest = true
	for a in args:
		if a == "--host":
			_on_host()
		elif a.begins_with("--join="):
			addr_edit.text = a.substr(7)
			_on_join()


func _on_host() -> void:
	Net.local_name = _player_name()
	var err := Net.host()
	if err != OK:
		status.text = "Could not host (error %d). Is another copy already hosting?" % err
		return
	_start_world()
	spawner.spawn({"id": 1, "pos": pick_spawn_point()})
	print("Hosting on port %d" % Net.PORT)


func _on_join() -> void:
	Net.local_name = _player_name()
	var addr := addr_edit.text.strip_edges()
	if addr.is_empty():
		addr = "127.0.0.1"
	var err := Net.join(addr)
	if err != OK:
		status.text = "Could not start connecting (error %d)." % err
		return
	_start_world()
	status.text = "Connecting to %s..." % addr
	print("Joining %s" % addr)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server() or world == null:
		return
	spawner.spawn({"id": id, "pos": pick_spawn_point()})
	for p in get_tree().get_nodes_in_group("pickups"):
		p.set_available.rpc_id(id, p.available)
	print("Peer %d joined" % id)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and players:
		var p := players.get_node_or_null(str(id))
		if p:
			p.queue_free()
	print("Peer %d left" % id)


func _start_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	var map := MapScript.new()
	map.name = "Map"
	world.add_child(map)
	players = Node3D.new()
	players.name = "Players"
	world.add_child(players)
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	spawner.spawn_path = NodePath("../Players")
	spawner.spawn_function = _spawn_player
	world.add_child(spawner)
	menu.hide()


func _spawn_player(data: Variant) -> Node:
	var p := PlayerScript.new()
	p.setup(int(data["id"]))
	p.position = data["pos"]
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
	menu.show()
	status.text = message


func _player_name() -> String:
	var n := name_edit.text.strip_edges()
	return n if not n.is_empty() else "Player"


func _build_menu() -> void:
	menu = PanelContainer.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.09, 0.07)
	menu.add_theme_stylebox_override("panel", bg)
	add_child(menu)
	var center := CenterContainer.new()
	menu.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var title := Label.new()
	title.text = "RETRO ARENA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.95, 0.75, 0.45))
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Prototype: Desert grey-box, deathmatch"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 16
	box.add_child(name_edit)

	var host := Button.new()
	host.text = "Host a match"
	host.pressed.connect(_on_host)
	box.add_child(host)

	addr_edit = LineEdit.new()
	addr_edit.placeholder_text = "Host's address (Tailscale IP, e.g. 100.101.102.103)"
	box.add_child(addr_edit)

	var join := Button.new()
	join.text = "Join a match"
	join.pressed.connect(_on_join)
	box.add_child(join)

	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	status.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	box.add_child(status)

	var help := Label.new()
	help.text = "WASD move · Space jump · Mouse aim and fire · Right mouse zoom\nQ swap weapon · R reload · V or F melee · G grenade · E pick up\nEsc pause · Up to 4 players · First to %d kills" % Net.KILLS_TO_WIN
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_color", Color(0.75, 0.7, 0.65))
	box.add_child(help)
