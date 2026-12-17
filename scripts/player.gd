extends CharacterBody3D

const Weapons := preload("res://scripts/weapons.gd")
## A player. The owning peer moves it (client-authoritative movement, synced to others).
## The host owns everything that decides fights: hits, damage, shields, deaths, respawns.

const HudScript := preload("res://scripts/hud.gd")
const BotScript := preload("res://scripts/bot.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const RocketScript := preload("res://scripts/rocket.gd")
const PowerupScript := preload("res://scripts/powerup.gd")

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
const HEAD_ZONE := 0.38           # hits this close to the top of the body count as headshots
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const CROUCH_EYE := 1.0
const CROUCH_SPEED := 3.6
const SLIDE_SPEED := 12.5         # burst when you crouch while sprinting
const SLIDE_TIME := 0.75          # the burst fades to crouch speed over this long
const SLIDE_COOLDOWN := 0.9
const SPEED_BOOST := 1.35
const DAMAGE_BOOST := 1.5
const ASSIST_WINDOW := 8.0        # damage this recent counts as an assist
const STEP_LENGTH := 2.4          # metres per footstep sound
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
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D

# Vitals: decided by the host, copied to everyone.
var shield := MAX_SHIELD
var health := MAX_HEALTH
var alive := true

# Power-ups: seconds left, set by the host, counted down on every peer.
var camo_left := 0.0
var speed_left := 0.0
var damage_left := 0.0
var _reveal_t := 0.0             # camo shows a little just after firing

# Crouch and slide. "crouching" is synced so others see it and the host's hitbox shrinks.
var crouching := false
var _crouch_amt := 0.0           # 0 standing .. 1 crouched, eased for looks
var _slide_t := 0.0
var _slide_cd := 0.0
var _slide_dir := Vector3.ZERO
var _was_on_floor := true
var _step_dist := 0.0
var _last_step_pos := Vector3.ZERO

# Host-only bookkeeping.
var _since_damage := 99.0
var _damagers: Dictionary = {}   # attacker id -> time (s) of their last hit on us
var _last_cause: Dictionary = {}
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

	col_shape = CollisionShape3D.new()
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = STAND_HEIGHT
	col_shape.shape = capsule
	col_shape.position.y = STAND_HEIGHT / 2.0
	add_child(col_shape)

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
	cfg.add_property(NodePath(".:crouching"))
	cfg.property_set_replication_mode(NodePath(".:crouching"), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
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
	_slide_cd = maxf(_slide_cd - delta, 0.0)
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
			_slide_t = 0.0  # jumping out of a slide keeps its speed
			_fx_event.rpc("jump")
	_update_crouch(can_act)
	_update_sprint(delta, can_act, input)
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	if speed_left > 0.0:
		speed *= SPEED_BOOST
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	if _lunge_t > 0.0:
		_lunge_t -= delta
		velocity.x = _lunge_dir.x * LUNGE_SPEED
		velocity.z = _lunge_dir.z * LUNGE_SPEED
	elif _slide_t > 0.0:
		_slide_t -= delta
		var k := clampf(_slide_t / SLIDE_TIME, 0.0, 1.0)
		var slide_speed := lerpf(CROUCH_SPEED, SLIDE_SPEED * (SPEED_BOOST if speed_left > 0.0 else 1.0), k)
		velocity.x = _slide_dir.x * slide_speed
		velocity.z = _slide_dir.z * slide_speed
	else:
		velocity.x = move_toward(velocity.x, dir.x * speed, accel * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, accel * delta)
	move_and_slide()
	if is_on_floor() and not _was_on_floor:
		_fx_event.rpc("land")
	_was_on_floor = is_on_floor()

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
	sprinting = wants and not _sprint_locked and input.y < -0.3 and stamina > 0.0 and not _zoomed \
		and _reload_left <= 0.0 and not crouching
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


## Crouch: hold C or Ctrl. Pressing it while sprinting (or running fast) starts a slide.
## You stay crouched while something is right above your head.
func _update_crouch(can_act: bool) -> void:
	var wants := can_act and _held("crouch")
	if wants and _just("crouch") and is_on_floor() and _slide_cd <= 0.0 and not crouching:
		var flat := Vector3(velocity.x, 0, velocity.z)
		if sprinting or flat.length() > WALK_SPEED * 0.9:
			_slide_t = SLIDE_TIME
			_slide_cd = SLIDE_COOLDOWN + SLIDE_TIME
			_slide_dir = flat.normalized() if flat.length() > 0.5 else -transform.basis.z
			sprinting = false
			_sprint_locked = true
			_fx_event.rpc("slide")
	if not wants:
		_slide_t = 0.0
		if crouching and _blocked_above():
			wants = true
	crouching = wants
	_apply_crouch_shape()


func _blocked_above() -> bool:
	var from := global_position + Vector3.UP * (CROUCH_HEIGHT - 0.1)
	var q := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.UP * (STAND_HEIGHT + 0.05), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The hitbox follows "crouching" right away on every peer (the host uses it for hits).
func _apply_crouch_shape() -> void:
	var h := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	if not is_equal_approx(capsule.height, h):
		capsule.height = h
		col_shape.position.y = h / 2.0


## Top of the body right now, from the feet.
func body_height() -> float:
	return capsule.height


func _process(delta: float) -> void:
	# Power-up timers.
	camo_left = maxf(camo_left - delta, 0.0)
	speed_left = maxf(speed_left - delta, 0.0)
	damage_left = maxf(damage_left - delta, 0.0)
	_reveal_t = maxf(_reveal_t - delta, 0.0)
	if not is_multiplayer_authority():
		_apply_crouch_shape()
	# Crouch looks: lower the eyes, squash the body.
	_crouch_amt = move_toward(_crouch_amt, 1.0 if crouching else 0.0, delta * 8.0)
	head.position.y = lerpf(EYE_HEIGHT, CROUCH_EYE, _crouch_amt)
	var squash := lerpf(1.0, CROUCH_HEIGHT / STAND_HEIGHT, _crouch_amt)
	body_mesh.scale.y = squash
	body_mesh.position.y = 0.9 * squash
	visor.position.y = lerpf(1.55, CROUCH_EYE - 0.05, _crouch_amt)
	name_tag.position.y = lerpf(2.2, 1.6, _crouch_amt)
	_apply_camo()
	_footsteps(delta)


## Camo: others see a faint shimmer; you see your own gun see-through.
func _apply_camo() -> void:
	var t := 0.0
	if camo_left > 0.0:
		if is_multiplayer_authority():
			t = 0.6
		else:
			t = 0.55 if _reveal_t > 0.0 else 0.92
	for n in [body_mesh, visor, gun_mesh]:
		(n as GeometryInstance3D).transparency = t
	if not is_multiplayer_authority():
		name_tag.visible = camo_left <= 0.0 and alive


func is_camo() -> bool:
	return camo_left > 0.0 and _reveal_t <= 0.0


func _footsteps(_delta: float) -> void:
	var pos := global_position
	var moved := Vector2(pos.x - _last_step_pos.x, pos.z - _last_step_pos.z).length()
	var grounded := absf(pos.y - _last_step_pos.y) < 0.05
	_last_step_pos = pos
	if not alive or not grounded or crouching or moved > 2.0:
		_step_dist = 0.0
		return
	_step_dist += moved
	if _step_dist > STEP_LENGTH:
		_step_dist = 0.0
		Net.footstep.emit(peer_id, "default")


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
	_fx_event.rpc("reload", weapons[active])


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
	Net.stats.add(peer_id, "shots", 1)
	_fx_fired.rpc(wid)
	if d.get("projectile", false):
		_spawn_rocket.rpc(wid, origin + dir * 0.8, dir * float(d["speed"]))
		return
	var landed := false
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
				var headshot: bool = end.y - target.global_position.y > target.body_height() - HEAD_ZONE
				var bonus: bool = headshot and (bool(d["head_always"]) or target.shield <= 0.0) and float(d["head_mult"]) > 1.0
				if bonus:
					dmg *= float(d["head_mult"])
				target.server_take_damage(dmg, peer_id, {"w": wid, "head": bonus, "from": origin,
					"dist": origin.distance_to(end)})
				landed = true
		_fx_shot.rpc(end, hit.size() > 0)
	if landed:
		Net.stats.add(peer_id, "hits", 1)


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
		var their_fwd: Vector3 = -best.global_transform.basis.z
		var from_them: Vector3 = (global_position - best.global_position)
		var back := Vector3(from_them.x, 0, from_them.z).normalized().dot(their_fwd) < -0.3
		best.server_take_damage(MELEE_DAMAGE, peer_id, {"w": "melee", "back": back, "from": origin, "dist": best_d})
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
	Net.stats.add(peer_id, "grenades", 1)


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
	_fx_event.rpc("pick", p.weapon_id)


@rpc("any_peer", "call_local", "reliable")
func server_fell() -> void:
	if _sender_is_owner() and alive:
		server_take_damage(9999.0, peer_id, {"w": "fall"})


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_AND_PLAYERS, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


# ---------------------------------------------------------------- host: vitals

## cause: what hurt us. Keys: "w" weapon id (or "melee", "grenade", "fall"),
## "head" headshot bonus, "back" melee from behind, "from" where it came from,
## "dist" metres from the attacker, "blast" explosion id.
func server_take_damage(amount: float, attacker: int, cause: Dictionary = {}) -> void:
	if not multiplayer.is_server() or not alive:
		return
	var atk: Node = Net.player_node(attacker)
	if atk and atk != self and atk.damage_left > 0.0:
		amount *= DAMAGE_BOOST
	_since_damage = 0.0
	var to_shield := minf(amount, shield)
	shield -= to_shield
	health -= amount - to_shield
	_vitals_dirty = true
	_vitals_timer = 0.0
	var now := Time.get_ticks_msec() / 1000.0
	if attacker != peer_id:
		_damagers[attacker] = now
		Net.stats.add(attacker, "damage", int(round(amount)))
	var from: Vector3 = cause.get("from", atk.global_position if atk else global_position)
	_hurt.rpc_id(peer_id, from)
	var killed := health <= 0.0
	if attacker != peer_id:
		_hitmarker.rpc_id(attacker, killed)
	if killed:
		health = 0.0
		alive = false
		_sync_vitals.rpc(shield, health)
		_set_dead.rpc()
		var assists: Array = []
		for id in _damagers.keys():
			if id != attacker and now - float(_damagers[id]) < ASSIST_WINDOW:
				assists.append(id)
		_damagers.clear()
		Net.server_report_kill(attacker, peer_id, cause, assists)
		get_tree().create_timer(RESPAWN_TIME).timeout.connect(_server_respawn)


## Host: a power-up was walked through.
func server_give_powerup(kind: String) -> void:
	if not multiplayer.is_server() or not alive:
		return
	match kind:
		"overshield":
			shield = MAX_SHIELD * 2.0
			_vitals_dirty = true
			_vitals_timer = 0.0
		"camo":
			camo_left = float(PowerupScript.KINDS["camo"]["time"])
		"speed":
			speed_left = float(PowerupScript.KINDS["speed"]["time"])
		"damage":
			damage_left = float(PowerupScript.KINDS["damage"]["time"])
	_sync_powerups.rpc(camo_left, speed_left, damage_left)
	_fx_event.rpc("powerup", kind)
	Net.server_announce_to(peer_id, "%s!" % PowerupScript.KINDS[kind]["name"])


func _server_tick(delta: float) -> void:
	if alive:
		_since_damage += delta
		if _since_damage > SHIELD_DELAY:
			if shield < MAX_SHIELD:  # an overshield (above MAX_SHIELD) never recharges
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
	_sync_powerups.rpc_id(id, camo_left, speed_left, damage_left)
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
	_damagers.clear()
	camo_left = 0.0
	speed_left = 0.0
	damage_left = 0.0
	_sync_powerups.rpc(0.0, 0.0, 0.0)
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
func _sync_powerups(camo: float, speed: float, dmg: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	camo_left = camo
	speed_left = speed
	damage_left = dmg


## Host to the victim: something hurt you from this spot (for the damage arrows).
@rpc("any_peer", "call_local", "reliable")
func _hurt(from: Vector3) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		Net.damage_taken.emit(from)


@rpc("any_peer", "call_local", "reliable")
func _set_dead() -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	alive = false
	visible = false
	collision_layer = 0
	Net.player_died.emit(peer_id)
	if is_multiplayer_authority():
		_set_zoom(false)
		crouching = false
		_slide_t = 0.0


@rpc("any_peer", "call_local", "reliable")
func _respawn(pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	alive = true
	global_position = pos  # every peer, so no "ghost" is left at the death spot
	collision_layer = 2
	visible = true
	_last_step_pos = pos
	Net.player_spawned.emit(peer_id)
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
func _hitmarker(kill: bool) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		Net.hit_confirmed.emit()
		if kill:
			Net.kill_confirmed.emit()


## Everyone: a shot went off (sound hook, and camo flickers).
@rpc("any_peer", "call_local", "unreliable")
func _fx_fired(wid: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_reveal_t = 0.8
	Net.weapon_fired.emit(peer_id, wid)


## Everyone: small events for sounds. Sent by the owner (or the host).
@rpc("any_peer", "call_local", "unreliable")
func _fx_event(kind: String, arg: String = "") -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id and sender != 1:
		return
	match kind:
		"jump": Net.jumped.emit(peer_id)
		"land": Net.landed.emit(peer_id)
		"slide": Net.slide_started.emit(peer_id)
		"reload": Net.reload_started.emit(peer_id, arg)
		"pick": Net.weapon_picked.emit(peer_id, arg)
		"powerup": Net.powerup_picked.emit(peer_id, arg)


@rpc("any_peer", "call_local", "reliable")
func _spawn_rocket(wid: String, pos: Vector3, vel: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.has(wid):
		return
	var d := Weapons.def(wid)
	var r := RocketScript.new()
	r.shooter = peer_id
	r.shooter_rid = get_rid()
	r.velocity = vel
	r.blast_damage = float(d["blast_damage"])
	r.blast_radius = float(d["blast_radius"])
	r.position = pos
	_fx_root().add_child(r)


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
	g.thrown_from = pos
	_fx_root().add_child(g)
	g.global_position = pos
	g.linear_velocity = vel


## Everyone: the gun jabs forward so a melee is visible.
@rpc("any_peer", "call_local", "reliable")
func _fx_melee() -> void:
	if multiplayer.get_remote_sender_id() != peer_id:
		return
	Net.melee_swung.emit(peer_id)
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
