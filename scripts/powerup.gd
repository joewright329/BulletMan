extends Node3D

const Weapons := preload("res://scripts/weapons.gd")
## A power-up on a fixed spot. Walk through it to take it (no key needed).
## The host decides who gets it; it comes back RESPAWN seconds later.
##   overshield: shield doubled until it is shot off (it does not recharge past normal)
##   camo:       nearly invisible to others for 20 s (firing shows you a little)
##   speed:      move 35% faster for 20 s
##   damage:     deal 50% more damage for 20 s

const KINDS := {
	"overshield": {"name": "Overshield", "color": Color(0.35, 0.9, 1.0), "time": 0.0},
	"camo": {"name": "Camo", "color": Color(0.75, 0.75, 1.0), "time": 20.0},
	"speed": {"name": "Speed Boost", "color": Color(1.0, 0.85, 0.2), "time": 20.0},
	"damage": {"name": "Damage Boost", "color": Color(1.0, 0.3, 0.25), "time": 20.0},
	# Grenade pickups: walk through to get 2 of that kind.
	"nade_frag": {"name": "Frag Grenades", "color": Color(0.45, 0.6, 0.35), "time": 0.0},
	"nade_sticky": {"name": "Sticky Grenades", "color": Color(0.3, 0.6, 1.0), "time": 0.0},
	"nade_prox": {"name": "Prox Mines", "color": Color(1.0, 0.35, 0.25), "time": 0.0},
	"nade_remote": {"name": "Remote Mines", "color": Color(1.0, 0.85, 0.2), "time": 0.0},
}
const TOUCH_RANGE := 1.4

var kind := "overshield"
var respawn := 90.0
var available := true
var ready_at := 0.0
var _gen := 0
var _orb: MeshInstance3D
var _label: Label3D
## Floating name over the pickup. Off: Joe wants no words on the maps (2026-12-18);
## the HUD still shows the pick-up prompt and power weapon countdowns.
const SHOW_NAME := false
var _t := 0.0


func setup(id: String, k: String, respawn_time: float) -> void:
	name = id
	kind = k
	respawn = respawn_time
	add_to_group("powerups")
	var c: Color = KINDS[k]["color"]
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.7
	cyl.bottom_radius = 0.8
	cyl.height = 0.1
	cyl.radial_segments = 8
	pad.mesh = cyl
	pad.position.y = 0.05
	var pm := StandardMaterial3D.new()
	pm.albedo_color = c.darkened(0.6)
	pad.material_override = pm
	add_child(pad)
	_orb = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.radial_segments = 8
	sm.rings = 4
	if k.begins_with("nade_"):
		sm.radius = 0.2
		sm.height = 0.4
	_orb.mesh = sm
	_orb.position.y = 1.0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.2
	_orb.material_override = m
	add_child(_orb)
	_label = Label3D.new()
	_label.text = display_name()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 1.7
	_label.pixel_size = 0.004
	_label.font_size = 40
	_label.modulate = c
	add_child(_label)
	_label.visible = SHOW_NAME


func is_grenades() -> bool:
	return kind.begins_with("nade_")


func display_name() -> String:
	return str(KINDS[kind]["name"])


func seconds_left() -> float:
	return maxf(0.0, ready_at - Time.get_ticks_msec() / 1000.0)


func _process(delta: float) -> void:
	_t += delta
	_orb.position.y = 1.0 + sin(_t * 2.0) * 0.12
	_orb.rotate_y(delta)


## Custom games can switch power-ups or grenade pickups off.
func allowed() -> bool:
	return bool(Net.settings.get("grenade_pickups" if is_grenades() else "powerups", true))


func _physics_process(_delta: float) -> void:
	visible = allowed()
	if not available or not multiplayer.is_server() or not allowed():
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.alive and p.global_position.distance_to(global_position) < TOUCH_RANGE:
			if is_grenades() and int(p.grenade_count) >= Weapons.MAX_GRENADES:
				continue  # already carrying 4: leave them for someone else
			if is_grenades():
				p.server_give_grenades(kind.substr(5), 2)
			else:
				p.server_give_powerup(kind)
			set_available.rpc(false, respawn)
			var gen := _gen
			get_tree().create_timer(respawn).timeout.connect(func() -> void:
				if is_inside_tree() and multiplayer.is_server() and gen == _gen:
					server_spawn_now())
			return


## Host only.
func server_spawn_now() -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	set_available.rpc(true, 0.0)


func server_send_state_to(id: int) -> void:
	set_available.rpc_id(id, available, seconds_left())


@rpc("any_peer", "call_local", "reliable")
func set_available(v: bool, wait: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	available = v
	ready_at = Time.get_ticks_msec() / 1000.0 + wait
	_orb.visible = v
	_label.visible = v and SHOW_NAME
