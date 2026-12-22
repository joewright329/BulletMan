extends Node3D

const Weapons := preload("res://scripts/weapons.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const Props := preload("res://scripts/art/prop_models.gd")
const PadKit := preload("res://scripts/art/pad_kit.gd")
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
var _waiting := false   # host: taken, back when seconds_left() runs out (same clock as the HUD)
var _orb: Node3D
var _pad: Node3D        # the stand and its light (scripts/art/pad_kit.gd)
var _label: Label3D
## Floating name over the pickup. Off: Joe wants no words on the maps (2026-12-18);
## the HUD still shows the pick-up prompt and power weapon countdowns.
const SHOW_NAME := false
var _t := 0.0
var _base_y := 1.0


func setup(id: String, k: String, respawn_time: float) -> void:
	name = id
	kind = k
	respawn = respawn_time
	add_to_group("powerups")
	var c: Color = KINDS[k]["color"]
	var top := 0.35
	_pad = PadKit.new()
	add_child(_pad)
	_pad.setup(0.65, top, 0.5)
	_pad.set_tint(c, 0.5 if k.begins_with("nade_") else 0.8)
	_orb = Node3D.new()
	_orb.position.y = top + 0.5
	_base_y = _orb.position.y
	add_child(_orb)
	var model: Node3D = null
	if k.begins_with("nade_"):
		# Two of the real grenades, side by side.
		for i in 2:
			var g: Node3D = Guns.build_grenade(k.substr(5))
			g.scale = Vector3.ONE * 1.6
			g.position.x = (i - 0.5) * 0.22
			_orb.add_child(g)
	else:
		model = Props.fitted("pu_" + k, 0.6, true, false)
	if model:
		_orb.add_child(model)
	elif not k.begins_with("nade_"):
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		sm.radial_segments = 8
		sm.rings = 4
		orb.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c, 0.75)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.2
		orb.material_override = m
		_orb.add_child(orb)
	PadKit.highlight(_orb, c.lerp(Color.WHITE, 0.3), 0.4 if k.begins_with("nade_") else 0.6)
	# Coloured glow so each power-up reads from across the map. Over the item, so it lights
	# the item and the stand rather than a disc of floor.
	var light := OmniLight3D.new()
	light.light_color = c.lerp(Color.WHITE, 0.35)
	light.position.y = 0.45
	light.omni_range = 2.5 if not k.begins_with("nade_") else 1.5
	light.light_energy = 1.2 if not k.begins_with("nade_") else 0.6
	_orb.add_child(light)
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
	_orb.position.y = _base_y + sin(_t * 2.0) * 0.12
	_orb.rotate_y(delta)


## Custom games can switch power-ups or grenade pickups off.
func allowed() -> bool:
	if is_grenades() and Net.grenades_off():
		return false
	return bool(Net.settings.get("grenade_pickups" if is_grenades() else "powerups", true))


func _physics_process(_delta: float) -> void:
	if _waiting and seconds_left() <= 0.0 and multiplayer.is_server():
		server_spawn_now()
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
			_waiting = true  # comes back when seconds_left() runs out (checked every frame)
			return


## Host only.
func server_spawn_now() -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	_waiting = false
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
	_pad.set_live(v)
	_label.visible = v and SHOW_NAME
