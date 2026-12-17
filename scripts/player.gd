extends CharacterBody3D
## A player. The owning peer moves it (client-authoritative movement, synced to others).
## The host owns everything that decides fights: hits, damage, shields, deaths, respawns.

const HudScript := preload("res://scripts/hud.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")

const WALK_SPEED := 7.0
const GROUND_ACCEL := 60.0
const AIR_ACCEL := 14.0
const JUMP_VELOCITY := 6.8
const GRAVITY := 16.0
const MOUSE_SENS := 0.0022
const EYE_HEIGHT := 1.6
const BASE_FOV := 75.0

const MAX_SHIELD := 70.0
const MAX_HEALTH := 45.0
const SHIELD_DELAY := 4.0
const SHIELD_RATE := 35.0
const HEALTH_RATE := 15.0
const MELEE_DAMAGE := 70.0
const MELEE_RANGE := 2.4
const MELEE_COOLDOWN := 0.9
const GRENADE_COOLDOWN := 0.8
const START_GRENADES := 2
const RESPAWN_TIME := 3.0
const HEAD_ZONE := 1.42           # hits above this height (from feet) count as headshots
const WORLD_AND_PLAYERS := 1 | 2  # physics layers rays can hit

const COLORS := [
	Color(0.95, 0.45, 0.15), Color(0.2, 0.75, 0.95),
	Color(0.55, 0.9, 0.25), Color(0.9, 0.3, 0.75),
]

var peer_id := 1
var head: Node3D
var camera: Camera3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var name_tag: Label3D
var hud: CanvasLayer

# Vitals: decided by the host, copied to everyone.
var shield := MAX_SHIELD
var health := MAX_HEALTH
var alive := true

# Host-only bookkeeping.
var _since_damage := 99.0
var _vitals_dirty := false
var _vitals_timer := 0.0

# Owner-only weapon state.
var weapons: Array[String] = ["rifle", "pistol"]
var active := 0
var ammo: Dictionary = {}  # weapon id -> {"mag": int, "reserve": int}
var grenades := START_GRENADES
var _cooldown := 0.0
var _reload_left := 0.0
var _melee_cd := 0.0
var _grenade_cd := 0.0
var _zoomed := false
var _autotest_t := 0.0


## Builds the node tree. Runs identically on every peer so node paths match.
func setup(id: int) -> void:
	peer_id = id
	name = str(id)
	collision_layer = 2
	collision_mask = WORLD_AND_PLAYERS
	floor_max_angle = deg_to_rad(50.0)
	add_to_group("players")

	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

	var color: Color = COLORS[absi(id) % COLORS.size()]
	body_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.4
	cm.height = 1.8
	cm.radial_segments = 8   # low-poly on purpose
	cm.rings = 2
	body_mesh.mesh = cm
	body_mesh.position.y = 0.9
	body_mesh.material_override = _flat(color)
	add_child(body_mesh)

	visor = MeshInstance3D.new()
	var vb := BoxMesh.new()
	vb.size = Vector3(0.5, 0.16, 0.2)
	visor.mesh = vb
	visor.position = Vector3(0, 1.55, -0.32)
	visor.material_override = _flat(Color(0.1, 0.12, 0.15))
	add_child(visor)

	name_tag = Label3D.new()
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.position.y = 2.2
	name_tag.font_size = 48
	name_tag.pixel_size = 0.004
	name_tag.no_depth_test = false
	name_tag.modulate = color
	add_child(name_tag)

	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_HEIGHT
	add_child(head)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = BASE_FOV
	camera.near = 0.05
	head.add_child(camera)

	gun_mesh = MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.09, 0.11, 0.55)
	gun_mesh.mesh = gb
	gun_mesh.position = Vector3(0.26, -0.22, -0.45)
	head.add_child(gun_mesh)

	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for path in [NodePath(".:position"), NodePath(".:rotation"), NodePath("Head:rotation")]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)

	set_multiplayer_authority(id)


func _ready() -> void:
	for id in Weapons.DATA.keys():
		var d := Weapons.def(id)
		ammo[id] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	_update_gun_look()
	Net.roster_changed.connect(_refresh_name)
	_refresh_name()
	if is_multiplayer_authority():
		camera.current = true
		body_mesh.visible = false
		visor.visible = false
		name_tag.visible = false
		hud = HudScript.new()
		add_child(hud)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _refresh_name() -> void:
	name_tag.text = Net.name_of(peer_id)


# ---------------------------------------------------------------- owner input

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * (camera.fov / BASE_FOV)
		rotate_y(-event.relative.x * sens)
		head.rotate_x(-event.relative.y * sens)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if hud and not hud.is_pause_click(event.position):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_tick(delta)
	if not is_multiplayer_authority():
		return

	_cooldown = maxf(_cooldown - delta, 0.0)
	_melee_cd = maxf(_melee_cd - delta, 0.0)
	_grenade_cd = maxf(_grenade_cd - delta, 0.0)

	if not alive:
		velocity = Vector3.ZERO
		return

	var can_act := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Net.autotest
	if Net.autotest:
		_autotest_inputs(delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var input := Vector2.ZERO
	if can_act:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	velocity.x = move_toward(velocity.x, dir.x * WALK_SPEED, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * WALK_SPEED, accel * delta)
	move_and_slide()

	if global_position.y < -30.0:
		server_fell.rpc_id(1)

	if can_act:
		_handle_weapons(delta)


func _handle_weapons(delta: float) -> void:
	var wid := weapons[active]
	var d := Weapons.def(wid)
	var st: Dictionary = ammo[wid]

	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var take := mini(int(d["mag"]) - int(st["mag"]), int(st["reserve"]))
			st["mag"] = int(st["mag"]) + take
			st["reserve"] = int(st["reserve"]) - take

	if Input.is_action_just_pressed("swap_weapon"):
		active = 1 - active
		_reload_left = 0.0
		_cooldown = 0.35
		_set_zoom(false)
		_update_gun_look()
		_show_gun.rpc(weapons[active])
		return

	if Input.is_action_just_pressed("zoom"):
		_set_zoom(not _zoomed and float(d["zoom"]) < 1.0)

	var wants: bool = Input.is_action_pressed("fire") if bool(d["auto"]) else Input.is_action_just_pressed("fire")
	if wants and _cooldown <= 0.0 and _reload_left <= 0.0:
		if int(st["mag"]) > 0:
			st["mag"] = int(st["mag"]) - 1
			_cooldown = 1.0 / float(d["rate"])
			server_fire.rpc_id(1, wid, camera.global_position, -camera.global_transform.basis.z)
		else:
			_start_reload(d, st)

	if Input.is_action_just_pressed("reload") and int(st["mag"]) < int(d["mag"]):
		_start_reload(d, st)

	if Input.is_action_just_pressed("melee") and _melee_cd <= 0.0:
		_melee_cd = MELEE_COOLDOWN
		_cooldown = maxf(_cooldown, 0.4)
		server_melee.rpc_id(1, camera.global_position, -camera.global_transform.basis.z)

	if Input.is_action_just_pressed("grenade") and grenades > 0 and _grenade_cd <= 0.0:
		grenades -= 1
		_grenade_cd = GRENADE_COOLDOWN
		server_throw.rpc_id(1, camera.global_position, -camera.global_transform.basis.z)

	if Input.is_action_just_pressed("interact"):
		var p := nearby_pickup()
		if p:
			server_pickup.rpc_id(1, String(p.name))


func _start_reload(d: Dictionary, st: Dictionary) -> void:
	if _reload_left > 0.0 or int(st["reserve"]) <= 0 or int(st["mag"]) >= int(d["mag"]):
		return
	_reload_left = float(d["reload"])
	_set_zoom(false)


func _set_zoom(on: bool) -> void:
	_zoomed = on
	camera.fov = BASE_FOV * (float(Weapons.def(weapons[active])["zoom"]) if on else 1.0)


## Closest available pickup within reach, or null. Used for the HUD prompt too.
func nearby_pickup() -> Node3D:
	var best: Node3D = null
	var best_d := 2.4
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.available:
			var dist := global_position.distance_to(p.global_position)
			if dist < best_d:
				best_d = dist
				best = p
	return best


func current_weapon_name() -> String:
	return str(Weapons.def(weapons[active])["name"])


func is_reloading() -> bool:
	return _reload_left > 0.0


func _update_gun_look() -> void:
	gun_mesh.material_override = _flat(Weapons.def(weapons[active])["color"])


@rpc("any_peer", "call_local", "reliable")
func _show_gun(wid: String) -> void:
	if multiplayer.get_remote_sender_id() != peer_id or not Weapons.has(wid):
		return
	if not is_multiplayer_authority():
		weapons[active] = wid
		_update_gun_look()


# ---------------------------------------------------------------- host: actions

func _sender_is_owner() -> bool:
	return multiplayer.is_server() and multiplayer.get_remote_sender_id() == peer_id


func _origin_ok(origin: Vector3) -> bool:
	return origin.distance_to(global_position + Vector3.UP * EYE_HEIGHT) < 3.0


@rpc("any_peer", "call_local", "reliable")
func server_fire(wid: String, origin: Vector3, dir: Vector3) -> void:
	if not _sender_is_owner() or not alive or not Weapons.has(wid) or not _origin_ok(origin):
		return
	var d := Weapons.def(wid)
	dir = dir.normalized()
	for i in int(d["pellets"]):
		var spread := float(d["spread"])
		var shot := (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var to := origin + shot * float(d["range"])
		var hit := _raycast(origin, to)
		var end := to
		if hit:
			end = hit["position"]
			var target = hit["collider"]
			if target != self and target.has_method("server_take_damage"):
				var dmg := float(d["damage"])
				var headshot: bool = end.y - target.global_position.y > HEAD_ZONE
				if headshot and (bool(d["head_always"]) or target.shield <= 0.0):
					dmg *= float(d["head_mult"])
				target.server_take_damage(dmg, peer_id)
				_hitmarker.rpc_id(peer_id)
		_fx_shot.rpc(end, hit.size() > 0)


@rpc("any_peer", "call_local", "reliable")
func server_melee(origin: Vector3, dir: Vector3) -> void:
	if not _sender_is_owner() or not alive or not _origin_ok(origin):
		return
	var hit := _raycast(origin, origin + dir.normalized() * MELEE_RANGE)
	if hit:
		var target = hit["collider"]
		if target != self and target.has_method("server_take_damage"):
			target.server_take_damage(MELEE_DAMAGE, peer_id)
			_hitmarker.rpc_id(peer_id)


@rpc("any_peer", "call_local", "reliable")
func server_throw(origin: Vector3, dir: Vector3) -> void:
	if not _sender_is_owner() or not alive or not _origin_ok(origin):
		return
	dir = dir.normalized()
	_spawn_grenade.rpc(origin + dir * 0.7, dir * 15.0 + Vector3.UP * 3.0)


@rpc("any_peer", "call_local", "reliable")
func server_pickup(pickup_name: String) -> void:
	if not _sender_is_owner() or not alive:
		return
	var p: Node3D = null
	for node in get_tree().get_nodes_in_group("pickups"):
		if node.name == pickup_name:
			p = node
	if p == null or not p.available or p.global_position.distance_to(global_position) > 3.0:
		return
	p.server_take()
	_give_weapon.rpc_id(peer_id, p.weapon_id)


@rpc("any_peer", "call_local", "reliable")
func server_fell() -> void:
	if _sender_is_owner() and alive:
		server_take_damage(9999.0, peer_id)


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_AND_PLAYERS, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


# ---------------------------------------------------------------- host: vitals

func server_take_damage(amount: float, attacker: int) -> void:
	if not multiplayer.is_server() or not alive:
		return
	_since_damage = 0.0
	var to_shield := minf(amount, shield)
	shield -= to_shield
	health -= amount - to_shield
	_vitals_dirty = true
	_vitals_timer = 0.0
	if Net.autotest:
		print("damage %s -> %s: %.0f (shield %.0f, health %.0f)" % [attacker, peer_id, amount, shield, health])
	if health <= 0.0:
		health = 0.0
		alive = false
		_sync_vitals.rpc(shield, health)
		_set_dead.rpc()
		Net.server_report_kill(attacker, peer_id)
		get_tree().create_timer(RESPAWN_TIME).timeout.connect(_server_respawn)


func _server_tick(delta: float) -> void:
	if alive:
		_since_damage += delta
		if _since_damage > SHIELD_DELAY:
			if shield < MAX_SHIELD:
				shield = minf(MAX_SHIELD, shield + SHIELD_RATE * delta)
				_vitals_dirty = true
			elif health < MAX_HEALTH:
				health = minf(MAX_HEALTH, health + HEALTH_RATE * delta)
				_vitals_dirty = true
	_vitals_timer -= delta
	if _vitals_dirty and _vitals_timer <= 0.0:
		_vitals_dirty = false
		_vitals_timer = 0.05
		_sync_vitals.rpc(shield, health)


func _server_respawn() -> void:
	if not is_inside_tree():
		return
	shield = MAX_SHIELD
	health = MAX_HEALTH
	alive = true
	_since_damage = 99.0
	var main := get_tree().current_scene
	var pos: Vector3 = main.pick_spawn_point() if main.has_method("pick_spawn_point") else Vector3(0, 2, 0)
	_respawn.rpc(pos)
	_sync_vitals.rpc(shield, health)


@rpc("any_peer", "call_local", "reliable")
func _sync_vitals(s: float, h: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	shield = s
	health = h


@rpc("any_peer", "call_local", "reliable")
func _set_dead() -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	alive = false
	visible = false
	collision_layer = 0
	if is_multiplayer_authority():
		_set_zoom(false)


@rpc("any_peer", "call_local", "reliable")
func _respawn(pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	alive = true
	collision_layer = 2
	if is_multiplayer_authority():
		visible = true
		global_position = pos
		velocity = Vector3.ZERO
		head.rotation.x = 0.0
		weapons = ["rifle", "pistol"]
		active = 0
		_reload_left = 0.0
		grenades = START_GRENADES
		for id in Weapons.DATA.keys():
			var d := Weapons.def(id)
			ammo[id] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
		_update_gun_look()
		_show_gun.rpc(weapons[active])
	else:
		# Wait a frame so the synced position lands before we reappear.
		get_tree().create_timer(0.1).timeout.connect(func() -> void: visible = alive)


@rpc("any_peer", "call_local", "reliable")
func _give_weapon(wid: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.has(wid):
		return
	var d := Weapons.def(wid)
	if wid in weapons:
		var st: Dictionary = ammo[wid]
		st["reserve"] = int(d["reserve"])
		st["mag"] = int(d["mag"])
		return
	weapons[active] = wid
	ammo[wid] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	_reload_left = 0.0
	_set_zoom(false)
	_update_gun_look()
	_show_gun.rpc(wid)


# ---------------------------------------------------------------- effects

@rpc("any_peer", "call_local", "reliable")
func _hitmarker() -> void:
	if multiplayer.get_remote_sender_id() == 1:
		Net.hit_confirmed.emit()


@rpc("any_peer", "call_local", "unreliable")
func _fx_shot(end: Vector3, impact: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var start := head.global_transform * Vector3(0.26, -0.2, -0.75)
	var length := start.distance_to(end)
	if length < 0.1:
		return
	var tracer := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, length)
	tracer.mesh = bm
	tracer.material_override = _flat(Color(1.0, 0.85, 0.4), true)
	_fx_root().add_child(tracer)
	tracer.global_transform = Transform3D(Basis.looking_at((end - start).normalized(), Vector3.UP), (start + end) * 0.5)
	get_tree().create_timer(0.05).timeout.connect(tracer.queue_free)
	if impact:
		var spark := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.08
		sm.height = 0.16
		sm.radial_segments = 6
		sm.rings = 3
		spark.mesh = sm
		spark.material_override = _flat(Color(1.0, 0.95, 0.7), true)
		_fx_root().add_child(spark)
		spark.global_position = end
		get_tree().create_timer(0.08).timeout.connect(spark.queue_free)


@rpc("any_peer", "call_local", "reliable")
func _spawn_grenade(pos: Vector3, vel: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var g := GrenadeScript.new()
	g.thrower = peer_id
	_fx_root().add_child(g)
	g.global_position = pos
	g.linear_velocity = vel


func _fx_root() -> Node:
	return get_tree().current_scene


static func _flat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


# ---------------------------------------------------------------- headless test

## Presses actions on a schedule so a headless run exercises the gameplay code.
func _autotest_inputs(delta: float) -> void:
	_autotest_t += delta
	var t := fmod(_autotest_t, 4.0)
	for a in ["fire", "swap_weapon", "melee", "grenade", "jump", "reload", "move_forward"]:
		Input.action_release(a)
	if t < 1.0:
		Input.action_press("fire")
		Input.action_press("move_forward")
	elif t < 1.05:
		Input.action_press("swap_weapon")
	elif t < 1.1:
		Input.action_press("melee")
	elif t < 1.15:
		Input.action_press("grenade")
	elif t < 1.2:
		Input.action_press("jump")
	elif t < 1.25:
		Input.action_press("reload")
	# Aim at the nearest other living player so hits, deaths and respawns get exercised.
	var target: Node3D = null
	for pl in get_tree().get_nodes_in_group("players"):
		if pl != self and pl.alive:
			target = pl
	if target:
		var to := target.global_position + Vector3.UP * 1.0 - head.global_position
		rotation.y = atan2(-to.x, -to.z)
		head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
