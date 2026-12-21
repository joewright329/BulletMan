extends RigidBody3D
## Thrown explosives. kind:
##   frag    bounces, goes off after FUSE
##   sticky  sticks to the first wall or player it touches, goes off after FUSE
##   prox    settles, arms after a second, goes off when someone comes close
##   remote  settles and waits; its thrower presses G again to set it off
##   bouncer the grenade launcher's round: bounces, goes off on touching a player,
##           after its fuse, or when its owner fires again
## Every peer simulates its own copy for looks. The host decides when and where it
## goes off and tells everyone (same node name on every peer).

const Explosion := preload("res://scripts/explosion.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const KINDS := {
	"frag": {"fuse": 2.2, "damage": 125.0, "radius": 5.5, "color": Color(0.25, 0.35, 0.2)},
	"sticky": {"fuse": 2.0, "damage": 190.0, "radius": 5.0, "color": Color(0.3, 0.6, 1.0)},
	"prox": {"fuse": 60.0, "damage": 165.0, "radius": 4.0, "color": Color(1.0, 0.3, 0.2)},
	"remote": {"fuse": 90.0, "damage": 175.0, "radius": 5.0, "color": Color(1.0, 0.85, 0.2)},
	"bouncer": {"fuse": 2.0, "damage": 150.0, "radius": 4.5, "color": Color(0.35, 0.45, 0.2)},
}
const PROX_RANGE := 3.0
const PROX_ARM := 1.0

var kind := "frag"
var thrower := 0
var thrower_rid := RID()
var thrown_from := Vector3.ZERO
var _k: Dictionary
var _t := 0.0
var _done := false
var _fixed := false            # stuck or settled: stays put (or rides a player)
var _ride: Node3D = null
var _offset := Vector3.ZERO
var _light: OmniLight3D
var _clink_at := -1.0          # every peer: last bounce sound time (seconds since throw)


func _init() -> void:
	collision_layer = 4
	collision_mask = 1 | 2
	mass = 0.4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.3
	mat.friction = 0.8
	physics_material_override = mat
	var shape := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.12
	shape.shape = s
	add_child(shape)


func _ready() -> void:
	_k = KINDS[kind]
	add_to_group("grenades")
	if kind in ["prox", "remote"]:
		(physics_material_override as PhysicsMaterial).bounce = 0.05
	# Model from the art script (bouncer rounds look like frags).
	add_child(Guns.build_grenade(kind if kind != "bouncer" else "frag"))
	if kind in ["sticky", "prox", "remote"]:
		_light = OmniLight3D.new()
		_light.light_color = _k["color"]
		_light.light_energy = 0.8
		_light.omni_range = 1.5
		add_child(_light)
	var me: Node = Net.player_node(thrower)
	if me:
		add_collision_exception_with(me)
	body_entered.connect(_on_body)
	body_entered.connect(_clink)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _ride and is_instance_valid(_ride):
		global_position = _ride.global_position + _offset
	if _light and kind == "prox":
		_light.visible = _t < PROX_ARM or fmod(_t, 0.8) < 0.15  # blinks once armed
	if not multiplayer.is_server():
		if _t > float(_k["fuse"]) + 4.0:
			queue_free()  # never heard from the host: tidy up
		return
	if kind == "prox" and _t > PROX_ARM:
		for p in get_tree().get_nodes_in_group("players"):
			if p.alive and p.peer_id != thrower and p.global_position.distance_to(global_position) < PROX_RANGE:
				server_detonate()
				return
	if _t >= float(_k["fuse"]):
		if kind in ["prox", "remote"]:
			_fizzle.rpc()
		else:
			server_detonate()


## Every peer: a clink when it lands or bounces, so you hear one near you.
func _clink(body: Node) -> void:
	if _done or (_fixed and kind != "sticky") or body.has_method("server_take_damage"):
		return
	var speed := linear_velocity.length()
	if speed < 1.2 or _t - _clink_at < 0.12:
		return
	_clink_at = _t
	var db := clampf(-16.0 + speed * 1.2, -16.0, -3.0)
	var key := "grenade_clink_%d" % (randi() % 3)
	if kind in ["prox", "remote", "sticky"]:
		key = "impact_metal"   # mines and stickies land with a dull knock
		db -= 4.0
	Audio.play_at(key, global_position, db)


## Host: what it touched.
func _on_body(body: Node) -> void:
	if not multiplayer.is_server() or _done or _fixed:
		return
	var is_player := body.has_method("server_take_damage")
	match kind:
		"sticky":
			_stick.rpc(body.peer_id if is_player else 0, global_position - (body.global_position if is_player else Vector3.ZERO), global_position)
		"bouncer":
			if is_player:
				server_detonate()
		"prox", "remote":
			if not is_player:
				_stick.rpc(0, global_position, global_position)


## Host: set it off now.
func server_detonate() -> void:
	if _done or not multiplayer.is_server():
		return
	Explosion.server_blast(get_tree(), get_world_3d().direct_space_state, global_position,
		float(_k["radius"]), float(_k["damage"]), thrower, kind if kind != "frag" else "grenade", thrown_from)
	_boom.rpc(global_position)


@rpc("authority", "call_local", "reliable")
func _stick(target_id: int, offset: Vector3, at: Vector3) -> void:
	_fixed = true
	freeze = true
	_ride = Net.player_node(target_id) if target_id != 0 else null
	_offset = offset
	global_position = _ride.global_position + offset if _ride else at


@rpc("authority", "call_local", "reliable")
func _boom(at: Vector3) -> void:
	_done = true
	Explosion.flash(get_parent(), at, float(_k["radius"]))
	queue_free()


@rpc("authority", "call_local", "reliable")
func _fizzle() -> void:
	_done = true
	queue_free()
