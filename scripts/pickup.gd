extends Node3D

const Weapons := preload("res://scripts/weapons.gd")
## A weapon on a fixed spot that comes back RESPAWN seconds after it is taken.
## Players press E nearby; the host decides who gets it.
## Power weapons (see weapons.gd) also show a respawn countdown on everyone's HUD.
## A spot can have a pool of weapons: each time it comes back, the host picks one
## at random (never the same twice in a row), so every match plays a bit differently.

var weapon_id := "shotgun"
var pool: Array = []    # weapon ids this spot can hold
var respawn := 25.0
var available := true
var ready_at := 0.0     # seconds (Time.get_ticks_msec / 1000) when it comes back, on every peer
var _gen := 0           # stops an old respawn timer after a match restart
var _mesh: MeshInstance3D
var _label: Label3D
## Floating name over the pickup. Off: Joe wants no words on the maps (2026-12-18);
## the HUD still shows the pick-up prompt and power weapon countdowns.
const SHOW_NAME := false


func setup(id: String, weapon_or_pool: Variant, respawn_time: float) -> void:
	name = id
	pool = weapon_or_pool if weapon_or_pool is Array else [weapon_or_pool]
	weapon_id = str(pool[0])
	respawn = respawn_time
	add_to_group("pickups")
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.7
	cyl.bottom_radius = 0.8
	cyl.height = 0.1
	cyl.radial_segments = 8
	pad.mesh = cyl
	pad.position.y = 0.05
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.2, 0.2, 0.22)
	pad.material_override = pm
	add_child(pad)
	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.14, 0.8)
	_mesh.mesh = box
	_mesh.position.y = 0.9
	add_child(_mesh)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 1.5
	_label.pixel_size = 0.004
	_label.font_size = 40
	add_child(_label)
	_label.visible = SHOW_NAME
	_show_weapon()


func _ready() -> void:
	if multiplayer.is_server() and pool.size() > 1:
		weapon_id = str(pool.pick_random())
		_show_weapon()


func _show_weapon() -> void:
	var c: Color = Weapons.def(weapon_id)["color"]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.6
	_mesh.material_override = m
	_label.text = display_name()


## Host: the next weapon from the pool, not the same as the last one.
func _pick_next() -> String:
	if pool.size() <= 1:
		return weapon_id
	var choices := pool.filter(func(w) -> bool: return w != weapon_id)
	return str(choices.pick_random())


func _process(delta: float) -> void:
	_mesh.rotate_y(delta * 1.5)
	if SHOW_NAME and not available and is_power():
		_label.visible = true
		_label.text = "%s  %d" % [Weapons.def(weapon_id)["name"], ceili(seconds_left())]


func is_power() -> bool:
	return Weapons.is_power(weapon_id)


func display_name() -> String:
	return str(Weapons.def(weapon_id)["name"])


func seconds_left() -> float:
	return maxf(0.0, ready_at - Time.get_ticks_msec() / 1000.0)


## Host only.
func server_take() -> void:
	if not multiplayer.is_server() or not available:
		return
	# Pick what comes back now, so the countdown can say what it will be.
	set_available.rpc(false, respawn, _pick_next())
	var gen := _gen
	get_tree().create_timer(respawn).timeout.connect(func() -> void:
		if is_inside_tree() and multiplayer.is_server() and gen == _gen:
			server_spawn_now())


## Host only: put it back right away (respawn timer ran out, or a new match).
func server_spawn_now() -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	var was_gone := not available
	set_available.rpc(true, 0.0, weapon_id)
	if is_power() and was_gone and Net.match_running:
		Net.server_announce("%s is up!" % display_name())


## Host only: tell a player who just joined.
func server_send_state_to(id: int) -> void:
	set_available.rpc_id(id, available, seconds_left(), weapon_id)


@rpc("any_peer", "call_local", "reliable")
func set_available(v: bool, wait: float, wid: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.has(wid):
		return
	weapon_id = wid
	_show_weapon()
	available = v
	ready_at = Time.get_ticks_msec() / 1000.0 + wait
	_mesh.visible = v
	_label.visible = v and SHOW_NAME
