extends Node3D
## An equipment spot on a map (scripts/equipment.gd has what each item does).
## Walk over it to take it, if your hands are free of equipment. A spot always
## holds the same item (scripts/equipment_spots.gd says which, per map).

const Equipment := preload("res://scripts/equipment.gd")
const PadKit := preload("res://scripts/art/pad_kit.gd")
const TOUCH_RANGE := 1.3
const RESPAWN := 40.0

var kind := "bubble"
var available := true
var ready_at := 0.0
var _waiting := false
var _orb: Node3D
var _pad: Node3D        # the stand and its light (scripts/art/pad_kit.gd)
var _model: Node3D
var _light: OmniLight3D
var _t := 0.0
var _base_y := 1.0


func setup(id: String, k: String) -> void:
	name = id
	kind = k if Equipment.KINDS.has(k) else "bubble"
	add_to_group("equipment_pickups")
	var top := 0.3
	_pad = PadKit.new()
	add_child(_pad)
	_pad.setup(0.5, top, 0.35)
	_orb = Node3D.new()
	_orb.position.y = top + 0.35
	_base_y = _orb.position.y
	add_child(_orb)
	_light = OmniLight3D.new()
	_light.omni_range = 1.8
	_light.light_energy = 0.9
	_light.position.y = 0.4   # over the item: lights it, not a disc of floor
	_orb.add_child(_light)
	_show_kind()


func _show_kind() -> void:
	if _model:
		_model.queue_free()
	_model = Equipment.build_model(kind)
	_model.scale = Vector3.ONE * 1.5
	_model.position.y = -0.3
	_orb.add_child(_model)
	var c: Color = Equipment.KINDS[kind]["color"]
	_light.light_color = c.lerp(Color.WHITE, 0.35)
	_pad.set_tint(c, 0.6)
	PadKit.highlight(_model, c.lerp(Color.WHITE, 0.3), 0.45)


func display_name() -> String:
	return Equipment.display_name(kind)


func seconds_left() -> float:
	return maxf(0.0, ready_at - Time.get_ticks_msec() / 1000.0)


func allowed() -> bool:
	return bool(Net.settings.get("equipment", true)) and not Net.is_gun_game()


func _process(delta: float) -> void:
	_t += delta
	_orb.position.y = _base_y + sin(_t * 2.2) * 0.08
	_orb.rotate_y(delta * 1.2)


func _physics_process(_delta: float) -> void:
	if _waiting and seconds_left() <= 0.0 and multiplayer.is_server():
		server_spawn_now()
	visible = allowed()
	if not available or not multiplayer.is_server() or not allowed():
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.alive and p.equipment == "" and p.global_position.distance_to(global_position) < TOUCH_RANGE:
			p.server_give_equipment(kind)
			_set_state.rpc(false, RESPAWN, kind)
			_waiting = true
			return


## Host only: the item comes back.
func server_spawn_now() -> void:
	if not multiplayer.is_server():
		return
	_waiting = false
	_set_state.rpc(true, 0.0, kind)


func server_send_state_to(id: int) -> void:
	_set_state.rpc_id(id, available, seconds_left(), kind)


@rpc("any_peer", "call_local", "reliable")
func _set_state(v: bool, wait: float, k: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Equipment.KINDS.has(k):
		return
	available = v
	ready_at = Time.get_ticks_msec() / 1000.0 + wait
	if k != kind:
		kind = k
		_show_kind()
	_orb.visible = v
	_pad.set_live(v)
