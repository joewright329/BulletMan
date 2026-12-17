extends Node3D

const Weapons := preload("res://scripts/weapons.gd")
## A weapon on a fixed spot that comes back RESPAWN seconds after it is taken.
## Players press E nearby; the host decides who gets it.

var weapon_id := "shotgun"
var respawn := 25.0
var available := true
var _mesh: MeshInstance3D
var _label: Label3D


func setup(id: String, wid: String, respawn_time: float) -> void:
	name = id
	weapon_id = wid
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
	var m := StandardMaterial3D.new()
	m.albedo_color = Weapons.def(wid)["color"]
	m.emission_enabled = true
	m.emission = Weapons.def(wid)["color"]
	m.emission_energy_multiplier = 0.6
	_mesh.material_override = m
	add_child(_mesh)
	_label = Label3D.new()
	_label.text = str(Weapons.def(wid)["name"])
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 1.5
	_label.pixel_size = 0.004
	_label.font_size = 40
	add_child(_label)


func _process(delta: float) -> void:
	_mesh.rotate_y(delta * 1.5)


## Host only.
func server_take() -> void:
	if not multiplayer.is_server() or not available:
		return
	set_available.rpc(false)
	get_tree().create_timer(respawn).timeout.connect(func() -> void:
		if is_inside_tree() and multiplayer.is_server():
			set_available.rpc(true))


@rpc("any_peer", "call_local", "reliable")
func set_available(v: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	available = v
	_mesh.visible = v
	_label.visible = v
