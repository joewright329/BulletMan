extends CharacterBody3D

const Weapons := preload("res://scripts/weapons.gd")
## A player. The owning peer moves it (client-authoritative movement, synced to others).
## The host owns everything that decides fights: hits, damage, shields, deaths, respawns.

const HudScript := preload("res://scripts/hud.gd")
const BotScript := preload("res://scripts/bot.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")

const WALK_SPEED := 7.0
const SPRINT_SPEED := 10.5
const STAMINA_MAX := 3.0          # seconds of sprint from full
const STAMINA_REGEN_DELAY := 1.2  # wait after sprinting before stamina refills
const STAMINA_REGEN := 1.0        # seconds of sprint regained per second
const ZOOM_SPEED := 16.0          # how quickly the view zooms in and out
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
const MELEE_RANGE := 3.0         # host check, measured from the eyes
const MELEE_CONE := 0.8           # cos of ~37 degrees: how far off-centre a melee still lands
const LUNGE_RANGE := 5.0          # melee pulls you toward an enemy this close in front of you
const LUNGE_SPEED := 13.0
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
var _lunge_t := 0.0
var _lunge_dir := Vector3.ZERO
var _gun_rest := Vector3.ZERO
var _grenade_cd := 0.0
var _zoomed := false
var stamina := STAMINA_MAX
var sprinting := false
var _stamina_wait := 0.0
var _sprint_locked := false       # after running dry or firing: let go of Shift to sprint again
var bot: Node = null          # playtest bot driving this player, if any
var shots_fired := 0
var pickups_taken := 0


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

	var color: Color = COLORS[0]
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
	gb.size = Vector3(0.06, 0.08, 0.4)
	gun_mesh.mesh = gb
	gun_mesh.position = Vector3(0.22, -0.2, -0.42)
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
		if Net.bot:
			bot = BotScript.new()
			bot.name = "Bot"
			add_child(bot)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _refresh_name() -> void:
	name_tag.text = Net.name_of(peer_id)
	var color: Color = COLORS[Net.slot_of(peer_id) % COLORS.size()]
	body_mesh.material_override = _flat(color)
	name_tag.modulate = color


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
			_cooldown = maxf(_cooldown, 0.25)  # the resume click should not fire
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_tick(delta)
	if not is_multiplayer_authority():
		return

	_cooldown = maxf(_cooldown - delta, 0.0)
	_melee_cd = maxf(_melee_cd - delta, 0.0)
	_grenade_cd = maxf(_grenade_cd - delta, 0.0)
	_tick_reload(delta)

	if not alive:
		velocity = Vector3.ZERO
		return

	var can_act := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or bot != null
	if bot:
		bot.think(delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var input := Vector2.ZERO
	if can_act:
		input = bot.move if bot else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if _just("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY
	_update_sprint(delta, can_act, input)
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	if _lunge_t > 0.0:
		_lunge_t -= delta
		velocity.x = _lunge_dir.x * LUNGE_SPEED
		velocity.z = _lunge_dir.z * LUNGE_SPEED
	else:
		velocity.x = move_toward(velocity.x, dir.x * speed, accel * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, accel * delta)
	move_and_slide()

	if global_position.y < -30.0:
		server_fell.rpc_id(1)

	if can_act:
		_handle_weapons()
	else:
		_zoomed = false
	_update_fov(delta)


## Sprint: hold Shift while moving forward. Runs out after STAMINA_MAX seconds,
## refills after a short rest. Running dry means letting go of Shift first.
func _update_sprint(delta: float, can_act: bool, input: Vector2) -> void:
	var wants := can_act and _held("sprint")
	if not wants:
		_sprint_locked = false
	sprinting = wants and not _sprint_locked and input.y < -0.3 and stamina > 0.0 and not _zoomed and _reload_left <= 0.0
	if sprinting:
		stamina = maxf(stamina - delta, 0.0)
		_stamina_wait = STAMINA_REGEN_DELAY
		if stamina <= 0.0:
			sprinting = false
			_sprint_locked = true
	elif _stamina_wait > 0.0:
		_stamina_wait -= delta
	else:
		stamina = minf(STAMINA_MAX, stamina + STAMINA_REGEN * delta)


func _update_fov(delta: float) -> void:
	var target := BASE_FOV
	if _zoomed:
		target *= float(Weapons.def(weapons[active])["zoom"])
	elif sprinting:
		target *= 1.08
	camera.fov = lerpf(camera.fov, target, 1.0 - exp(-ZOOM_SPEED * delta))


## Input from the keyboard and mouse, or from the playtest bot.
func _just(action: String) -> bool:
	return bot.just(action) if bot else Input.is_action_just_pressed(action)


func _held(action: String) -> bool:
	return bot.held(action) if bot else Input.is_action_pressed(action)


func _tick_reload(delta: float) -> void:
	if _reload_left <= 0.0:
		return
	_reload_left -= delta
	if _reload_left <= 0.0:
		var d := Weapons.def(weapons[active])
		var st: Dictionary = ammo[weapons[active]]
		var take := mini(int(d["mag"]) - int(st["mag"]), int(st["reserve"]))
		st["mag"] = int(st["mag"]) + take
		st["reserve"] = int(st["reserve"]) - take


func _handle_weapons() -> void:
	var wid := weapons[active]
	var d := Weapons.def(wid)
	var st: Dictionary = ammo[wid]

	if _just("swap_weapon"):
		active = 1 - active
		_reload_left = 0.0
		_cooldown = 0.35
		_set_zoom(false)
		_update_gun_look()
		_show_gun.rpc(weapons[active])
		return

	# Zoom while the right mouse button is held.
	_zoomed = _held("zoom") and float(d["zoom"]) < 1.0 and _reload_left <= 0.0

	if sprinting and (_held("fire") or _just("grenade")):
		sprinting = false        # firing ends a sprint
		_sprint_locked = true

	var wants: bool = _held("fire") if bool(d["auto"]) else _just("fire")
	if wants and _cooldown <= 0.0 and _reload_left <= 0.0:
		if int(st["mag"]) > 0:
			st["mag"] = int(st["mag"]) - 1
			_cooldown = 1.0 / float(d["rate"])
			shots_fired += 1
			server_fire.rpc_id(1, wid, camera.global_position, -camera.global_transform.basis.z)
		else:
			_start_reload(d, st)

	if _just("reload") and int(st["mag"]) < int(d["mag"]):
		_start_reload(d, st)

	if _just("melee") and _melee_cd <= 0.0:
		_melee_cd = MELEE_COOLDOWN
		_cooldown = maxf(_cooldown, 0.4)
		_start_melee()

	if _just("grenade") and grenades > 0 and _grenade_cd <= 0.0:
		grenades -= 1
		_grenade_cd = GRENADE_COOLDOWN
		server_throw.rpc_id(1, camera.global_position, -camera.global_transform.basis.z)

	if _just("interact"):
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
	var sender := multiplayer.get_remote_sender_id()
	if (sender != peer_id and sender != 1) or not Weapons.has(wid):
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


## Owner: swing, lunge at an enemy close in front, then ask the host to land the hit.
func _start_melee() -> void:
	var fwd := -camera.global_transform.basis.z
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var lunge_to: Node3D = null
	var best := LUNGE_RANGE
	for other in get_tree().get_nodes_in_group("players"):
		if other == self or not other.alive:
			continue
		var to: Vector3 = other.global_position - global_position
		var d := to.length()
		if d < best and Vector3(to.x, 0, to.z).normalized().dot(flat) > MELEE_CONE:
			best = d
			lunge_to = other
	var delay := 0.05
	if lunge_to and best > 1.4:
		var to: Vector3 = lunge_to.global_position - global_position
		_lunge_dir = Vector3(to.x, 0, to.z).normalized()
		_lunge_t = minf(0.2, (best - 1.2) / LUNGE_SPEED)
		delay = _lunge_t + 0.02
	_fx_melee.rpc()
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if alive:
			server_melee.rpc_id(1, camera.global_position, -camera.global_transform.basis.z))


@rpc("any_peer", "call_local", "reliable")
func server_melee(origin: Vector3, dir: Vector3) -> void:
	if not _sender_is_owner() or not alive or not _origin_ok(origin):
		return
	dir = dir.normalized()
	# Forgiving: any enemy close in front of you, with nothing solid in between.
	var best: Node3D = null
	var best_d := MELEE_RANGE
	for other in get_tree().get_nodes_in_group("players"):
		if other == self or not other.alive:
			continue
		var chest: Vector3 = other.global_position + Vector3.UP * 1.1
		var to := chest - origin
		var d := to.length()
		if d < best_d and to.normalized().dot(dir) > MELEE_CONE:
			var q := PhysicsRayQueryParameters3D.create(origin, chest, 1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				best = other
				best_d = d
	if best:
		if OS.has_environment("BOT_DEBUG"):
			print("melee hit %s -> %s at %.1f m" % [Net.name_of(peer_id), Net.name_of(best.peer_id), best_d])
		best.server_take_damage(MELEE_DAMAGE, peer_id)
		_hitmarker.rpc_id(peer_id)
		_fx_shot.rpc(best.global_position + Vector3.UP * 1.1, true)
	else:
		var hit := _raycast(origin, origin + dir * MELEE_RANGE)
		if hit:
			_fx_impact.rpc(hit["position"])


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


## Host: put everyone back at full strength for a new match.
func server_force_respawn() -> void:
	if multiplayer.is_server():
		_server_respawn()


## Host: tell a player who just joined what this player looks like right now.
func server_send_state_to(id: int) -> void:
	if not multiplayer.is_server():
		return
	_sync_vitals.rpc_id(id, shield, health)
	_show_gun.rpc_id(id, weapons[active])
	if not alive:
		_set_dead.rpc_id(id)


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
	global_position = pos  # every peer, so no "ghost" is left at the death spot
	collision_layer = 2
	visible = true
	if is_multiplayer_authority():
		velocity = Vector3.ZERO
		head.rotation.x = 0.0
		weapons = ["rifle", "pistol"]
		active = 0
		_reload_left = 0.0
		grenades = START_GRENADES
		stamina = STAMINA_MAX
		for id in Weapons.DATA.keys():
			var d := Weapons.def(id)
			ammo[id] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
		_update_gun_look()
		_show_gun.rpc(weapons[active])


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
	pickups_taken += 1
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


## Everyone: the gun jabs forward so a melee is visible.
@rpc("any_peer", "call_local", "reliable")
func _fx_melee() -> void:
	if multiplayer.get_remote_sender_id() != peer_id:
		return
	if _gun_rest == Vector3.ZERO:
		_gun_rest = gun_mesh.position
	var tw := create_tween()
	tw.tween_property(gun_mesh, "position", _gun_rest + Vector3(-0.12, 0.08, -0.35), 0.08)
	tw.parallel().tween_property(gun_mesh, "rotation_degrees", Vector3(-25, 20, 0), 0.08)
	tw.tween_property(gun_mesh, "position", _gun_rest, 0.2)
	tw.parallel().tween_property(gun_mesh, "rotation_degrees", Vector3.ZERO, 0.2)


## Everyone: a puff where a melee hit a wall.
@rpc("any_peer", "call_local", "unreliable")
func _fx_impact(at: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var puff := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	sm.radial_segments = 6
	sm.rings = 3
	puff.mesh = sm
	puff.material_override = _flat(Color(0.95, 0.85, 0.65), true)
	_fx_root().add_child(puff)
	puff.global_position = at
	get_tree().create_timer(0.12).timeout.connect(puff.queue_free)


func _fx_root() -> Node:
	var w = get_tree().current_scene.get("world")
	return w if w != null else get_tree().current_scene


static func _flat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
