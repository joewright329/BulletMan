extends CharacterBody3D

const FlameTex := preload("res://scripts/art/fx_tex.gd")
const Weapons := preload("res://scripts/weapons.gd")
const GunModels := preload("res://scripts/art/weapon_models.gd")

## The first-person gun has its final pose for this frame (hands follow it).
signal viewmodel_posed
## A player. The owning peer moves it (client-authoritative movement, synced to others).
## The host owns everything that decides fights: hits, damage, shields, deaths, respawns.

const HudScript := preload("res://scripts/hud.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
const Look := preload("res://scripts/art/player_look.gd")
const GunMoves := preload("res://scripts/art/gun_moves.gd")
const BotScript := preload("res://scripts/bot.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const ProjectileScript := preload("res://scripts/projectile.gd")
const PowerupScript := preload("res://scripts/powerup.gd")
const EquipmentScript := preload("res://scripts/equipment.gd")
const Explosion := preload("res://scripts/explosion.gd")
const GunFx := preload("res://scripts/art/gun_fx.gd")
const PaintFx := preload("res://scripts/art/paint_fx.gd")
const Recoil := preload("res://scripts/recoil.gd")
const SurfaceFx := preload("res://scripts/art/surface_fx.gd")
const HitPause := preload("res://scripts/art/hit_pause.gd")

const WALK_SPEED := 7.0
const SPRINT_SPEED := 9.5    # calmer pace (Joe 2026-12-20); Halo 3 had no sprint
const STAMINA_MAX := 3.0          # seconds of sprint from full
const STAMINA_REGEN_DELAY := 1.2  # wait after sprinting before stamina refills
const STAMINA_REGEN := 1.0        # seconds of sprint regained per second
const ZOOM_SPEED := 16.0          # how quickly the view zooms in and out
const GROUND_ACCEL := 60.0
const AIR_ACCEL := 28.0            # strong air control (Halo-style)
const JUMP_VELOCITY := 6.8         # with this gravity: about 1.85 m high, 1.1 s in the air
const GRAVITY := 12.5              # the same on every map, always
const STEP_MAX := 0.35             # walk straight up steps and lips this high
const TUCK := CROUCH_HEIGHT - STAND_HEIGHT  # crouching in the air pulls your feet up this much (negative)
const MANTLE_MIN := 0.7      # ledges this high (from your feet) up to MANTLE_MAX can be climbed
const MANTLE_MAX := 2.1
const MANTLE_REACH := 0.75   # how far in front of you the ledge can be
const MOUSE_SENS := 0.00155  # calmer default (was 0.0022); the settings slider multiplies it
# Controller aim assist (controller players only, scripts/pad.gd): looking
# slows down over an enemy, and moving or aiming near one pulls a little toward them.
const ASSIST_RANGE := 45.0
const ASSIST_RADIUS := 1.1        # metres around the enemy's chest that count as "near"
const ASSIST_SLOW := 0.45         # look speed right on target (1 = no slow-down)
const ASSIST_PULL := 0.7          # radians a second of pull at full stick, right next to the target
const EYE_HEIGHT := 1.6
const BASE_FOV := 59.0   # vertical: about 90 degrees across on 16:9 (was 75 / ~107). Halo 3: 70 across
const VM_SQUEEZE := 0.738      # tan(59/2) / tan(75/2): keeps the gun where it sat in the old wide view

const MAX_SHIELD := 90.0   # 25% tougher than Halo 3 (Joe 2026-12-20: "dying too fast")
const MAX_HEALTH := 55.0
const SHIELD_DELAY := 5.0   # Halo 3
const SHIELD_RATE := 45.0   # a full refill still takes 2 s
const HEALTH_RATE := 18.0
const MELEE_DAMAGE := 90.0   # one melee still pops a full shield
const MELEE_RANGE := 3.0         # host check, measured from the eyes
const MELEE_CONE := 0.8           # cos of ~37 degrees: how far off-centre a melee still lands
const LUNGE_RANGE := 5.0          # melee pulls you toward an enemy this close in front of you
const LUNGE_SPEED := 13.0
const MELEE_COOLDOWN := 0.75        # was 0.9, then 0.6 (Joe: wait too long); 0.75 after bot test round 4 (two punches killed in 0.6 s)
const MELEE_BUFFER := 0.3           # a melee press this close to the end of the wait swings as soon as it can
const GRENADE_COOLDOWN := 0.8
const PULL_SPEED := 15.0           # harpoon drag
const PULL_TIME := 0.35
const BACK_BLOCK := -0.3          # pan: shots from behind (dot with facing below this) are blocked
const RESPAWN_TIME := 5.0          # default; the host's custom game setting wins
const BIG_HEAD_ZONE := 0.7         # "Big Heads" modifier: headshot zone from the top
const DUAL_HOLD := 0.45            # hold E this long on a one-handed gun to dual-wield it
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
const HAZARD_CREDIT := 6.0        # hurt this recently, then killed by the map: the kill is theirs
const STEP_LENGTH := 2.4          # metres per footstep sound
const WORLD_AND_PLAYERS := 1 | 2  # physics layers rays can hit
const COYOTE_TIME := 0.1          # you can still jump this long after running off an edge
const JUMP_BUFFER := 0.12         # a jump pressed this long before landing still happens
const FIRE_BUFFER := 0.12         # a click during a gun's cooldown fires as soon as it's ready
const LAND_MIN_AIR := 0.3         # the landing sound needs this long in the air...
const LAND_MIN_FALL := 5.0        # ...or a fall at least this fast (m/s)
const SPAWN_PROTECT := 1.0        # seconds a fresh spawn can't be hurt (ends when you fire)
const HEAD_RADIUS := 0.28         # a shot counts as a headshot if it passes this close to the head
const BACKSMACK_MULT := 10.0      # a plain melee from behind kills outright

const COLORS := [
	Color(0.95, 0.45, 0.15), Color(0.2, 0.75, 0.95),
	Color(0.55, 0.9, 0.25), Color(0.9, 0.3, 0.75),
	Color(0.95, 0.85, 0.2), Color(0.6, 0.45, 0.95),
	Color(0.95, 0.95, 0.95), Color(0.15, 0.85, 0.6),   # 7th and 8th: cloud server games only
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
var _burn_by := 0
var _pulled_by := 0
var _pulled_at := -100.0
var _burn_dps := 0.0
var _burn_acc := 0.0
var _next_thing := 0             # names for grenades and projectiles (same on every peer)
var _vitals_dirty := false
var _vitals_timer := 0.0

# Owner-only weapon state.
var weapons: Array[String] = ["rifle", "pistol"]
var active := 0
var ammo: Dictionary = {}  # weapon id -> {"mag": int, "reserve": int}
var grenades: Dictionary = {}    # grenade kind -> count (see Weapons.GRENADES)
var grenade_kind := "frag"       # the kind G throws; X picks the next one you have
var equipment := ""              # equipment carried (scripts/equipment.gd), "" for none. Synced by the host.
var blind_left := 0.0            # whited out by a flare: seconds left (set where this player is run)
var blind_max := 1.0
var _equip_cd := 0.0
var equipment_used := 0          # for the bot report
var left_wid := ""               # dual-wield: the gun in your left hand ("" = none). Synced for looks.
var left_ammo := {"mag": 0, "reserve": 0}
var _left_cd := 0.0
var _left_reload := 0.0
var _e_held := 0.0               # how long E has been held (tap = swap, hold = dual-wield)
var _e_used := false
var left_gun_mesh: MeshInstance3D
var charge := 0.0                # railgun: seconds held
var _spin := 0.0                 # minigun: seconds spun up
var _burst_left := 0
var _burst_t := 0.0
var _burst_wid := ""
var _pull_t := 0.0
var _pull_dir := Vector3.ZERO
var burn_left := 0.0             # on fire (flamethrower): every peer, for looks
var _flame: CPUParticles3D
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
var _pad_sprint := false          # controller: one press of sprint keeps you running while the stick is forward
var _sprint_locked := false       # after running dry or firing: let go of Shift to sprint again
var bot: Node = null          # playtest bot driving this player, if any
var _dbg_last := Vector3.ZERO
var _mantle_cd := 0.0
var mantles := 0              # for the bot report
var launches := 0             # jump pads and teleporters used
var _pos_log_t := 0.0             # playtest heatmaps (bots): seconds to the next POSLOG line
var _ttk_first: Dictionary = {}   # balance runs (bots): attacker -> [time of first hit, weapon]
var killed_by := 0            # who killed us last (for the killcam and HUD)
var killed_with := ""
var dead_at := 0.0
var _killcam: Camera3D = null
var _killcam_hid: Node3D = null  # the killer whose name tag we hid (huge up close)
var _replay: Node3D = null       # killcam replay of how you died (killcam_replay.gd)
var _launch_t := 0.0          # flying off a jump pad: keep its throw until we land
var grenade_count := 0        # grenades carried in all (synced, so grenade pickups skip full players)
var ammo_picked := 0          # rounds taken from dropped guns (bot report)
var _floor_t := 0.0
var ads := 0.0                # 0 = gun at the hip, 1 = raised to the eye (aiming)
const ADS_SPEED := 12.0
const ADS_POS := Vector3(0.0, -0.11, -0.3)
var ai := false               # a bot filling an empty slot, run by the host
var shots_fired := 0
var pickups_taken := 0
var _coyote_t := 0.0
var _jump_buf := 0.0
var _fire_buf := 0.0
var _zoom_latched := false   # click-to-zoom: scoped in until the next click
var _melee_buf := 0.0   # melee pressed a moment too early: swing when ready
var _air_t := 0.0
var _wedged_t := 0.0
# First-person gun motion (local player only; see _update_viewmodel).
var _ads_pos := Vector3.ZERO
var _ads_rot_z := 0.0
var _bob_t := 0.0
var _bob_amt := 0.0
var _look_acc := Vector2.ZERO     # mouse movement since last frame (for gun sway)
var _sway := Vector2.ZERO
var gun_moves := GunMoves.new()   # weight, recoil, draw/reload/inspect moves (read by player_look)
var recoil := Recoil.new()        # per-gun climb pattern and camera jolt (local player)
var _old_feel := OS.get_cmdline_user_args().has("--old-feel")   # before/after films
var hit_pause := HitPause.new()   # a beat of freeze on melee and headshot kills (local player)
var _vm_swap_seen := 0.0
var _vm_reload_seen := false
var _sprint_amt := 0.0
var _swap_t := 0.0
var _throw_t := 0.0
var _melee_t := 0.0
var _land_t := 0.0
var _land_amp := 0.0
var _shake := 0.0
var _bloom := 0.0                 # 0..1: automatic guns spread more the longer you hold fire
var _bloom_wait := 0.0
var _vm_hooked := false
var _recharging := false          # host: this shield is refilling
var tracker_speed := 0.0          # how fast this player moves, as seen here (motion tracker)
var _tracker_last := Vector3.ZERO
var aimed_until := 0.0            # enemy name tags show while you aim at them (HUD sets this)
# Network smoothing: the owner publishes these; everyone else draws the player a
# little in the past, blending between the last updates so nobody judders.
var net_pos := Vector3.ZERO
var net_rot_y := 0.0
var net_head_x := 0.0
var _snaps: Array = []            # [time, pos, rot_y, head_x], oldest first
const INTERP_DELAY := 0.1
const SNAP_JUMP := 5.0            # further than this between updates: a teleport, jump straight there
const SWAP_TIME := 0.35
const MELEE_ANIM := 0.28
const LEFT_REST := Vector3(-0.22, -0.2, -0.42)
var _protect_left := SPAWN_PROTECT  # host: spawn protection left


## Builds the node tree. Runs identically on every peer so node paths match.
func setup(id: int) -> void:
	peer_id = id
	ai = id < 0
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

	_flame = CPUParticles3D.new()   # licks of fire while burning (was a flat orange ball)
	_flame.amount = 14
	_flame.lifetime = 0.6
	_flame.mesh = FlameTex.quad(0.6)
	_flame.material_override = FlameTex.flipbook_mat("fireball")
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.local_coords = false
	_flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_flame.emission_box_extents = Vector3(0.25, 0.6, 0.25)
	_flame.direction = Vector3.UP
	_flame.spread = 15.0
	_flame.gravity = Vector3(0, 2.5, 0)
	_flame.initial_velocity_min = 0.4
	_flame.initial_velocity_max = 1.0
	_flame.angle_min = -180.0
	_flame.angle_max = 180.0
	_flame.anim_speed_min = 1.0
	_flame.anim_speed_max = 1.0
	_flame.scale_amount_curve = FlameTex.curve([[0.0, 0.4], [0.4, 1.0], [1.0, 0.3]])
	_flame.color_ramp = FlameTex.ramp([[0.0, Color(1.0, 0.9, 0.6, 1.0)], [0.5, Color(1.0, 0.5, 0.15, 0.85)], [1.0, Color(0.3, 0.15, 0.08, 0.0)]])
	_flame.position.y = 1.0
	_flame.emitting = false
	add_child(_flame)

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

	# Dual-wield: the second gun, in the left hand (hidden until you hold two).
	left_gun_mesh = MeshInstance3D.new()
	left_gun_mesh.name = "LeftGun"
	var lb := BoxMesh.new()
	lb.size = Vector3(0.06, 0.08, 0.35)
	left_gun_mesh.mesh = lb
	left_gun_mesh.position = Vector3(-0.22, -0.2, -0.42)
	left_gun_mesh.visible = false
	head.add_child(left_gun_mesh)

	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	# Other players are drawn from these, smoothed (see _interpolate_remote).
	for path in [NodePath(".:net_pos"), NodePath(".:net_rot_y"), NodePath(".:net_head_x")]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	cfg.add_property(NodePath(".:grenade_count"))  # so the host knows who is full
	cfg.property_set_replication_mode(NodePath(".:grenade_count"), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	cfg.add_property(NodePath(".:crouching"))
	cfg.property_set_replication_mode(NodePath(".:crouching"), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	sync.replication_config = cfg
	add_child(sync)

	set_multiplayer_authority(1 if ai else id)


## True only on the computer of the person playing this character.
func is_local_human() -> bool:
	return is_multiplayer_authority() and not ai


## Where messages meant for this player's own computer go (the host for bots).
func owner_peer() -> int:
	return get_multiplayer_authority()


func _ready() -> void:
	for id in Weapons.DATA.keys():
		var d := Weapons.def(id)
		ammo[id] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	if is_multiplayer_authority():
		_spawn_loadout.call_deferred()  # after the host's settings are in
		_face_open_space.call_deferred()
	else:
		_reset_grenades()
	_update_gun_look()
	Look.attach(self)  # character + gun models (scripts/art)
	Net.roster_changed.connect(_refresh_name)
	_refresh_name()
	if ai and is_multiplayer_authority():
		bot = BotScript.new()
		bot.name = "Bot"
		add_child(bot)
	elif is_multiplayer_authority():
		camera.current = true
		body_mesh.visible = false
		visor.visible = false
		name_tag.visible = false
		hud = HudScript.new()
		add_child(hud)
		if Net.bot:
			# Testing: GLITCH_HUNT=1 swaps in the glitch hunter (tools/glitch_bot.gd)
			bot = load("res://tools/glitch_bot.gd").new() if OS.has_environment("GLITCH_HUNT") else BotScript.new()
			bot.name = "Bot"
			add_child(bot)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _refresh_name() -> void:
	name_tag.text = Net.name_of(peer_id)
	var color: Color = COLORS[Net.slot_of(peer_id) % COLORS.size()]
	body_mesh.material_override = _flat(color)
	name_tag.modulate = Net.team_color(peer_id) if Net.team_of(peer_id) >= 0 else color


# ---------------------------------------------------------------- owner input

func _unhandled_input(event: InputEvent) -> void:
	if not is_local_human():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * Keybinds.sensitivity * (minf(camera.fov, BASE_FOV) / BASE_FOV)  # zoom slows it, sprint doesn't
		rotate_y(-event.relative.x * sens)
		_look_acc += event.relative * sens
		var pitch: float = -event.relative.y * sens * (-1.0 if Keybinds.invert_y else 1.0)
		head.rotate_x(pitch)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))
		recoil.absorb(rad_to_deg(pitch))
	elif event.is_action_pressed("pause"):
		# Start on a controller pauses and, pressed again on the pause menu, resumes.
		if event is InputEventJoypadButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
				and hud and hud.pause_panel.visible:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_cooldown = maxf(_cooldown, 0.25)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if hud and not hud.is_pause_click(event.position):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_cooldown = maxf(_cooldown, 0.25)  # the resume click should not fire
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_tick(delta)
		_record_trail()
	if not is_multiplayer_authority():
		return

	_cooldown = maxf(_cooldown - delta, 0.0)
	_melee_cd = maxf(_melee_cd - delta, 0.0)
	_grenade_cd = maxf(_grenade_cd - delta, 0.0)
	_equip_cd = maxf(_equip_cd - delta, 0.0)
	blind_left = maxf(blind_left - delta, 0.0)
	_slide_cd = maxf(_slide_cd - delta, 0.0)
	_tick_reload(delta)

	if not alive:
		velocity = Vector3.ZERO
		return

	var frozen := Net.is_frozen()  # match start countdown: nobody moves or shoots yet
	var can_act := (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or bot != null) and not frozen
	if bot and not frozen:
		bot.think(delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	# Jump grace: a jump just after running off an edge, or pressed just before
	# landing, still happens.
	_coyote_t = COYOTE_TIME if is_on_floor() else maxf(_coyote_t - delta, 0.0)
	_jump_buf = maxf(_jump_buf - delta, 0.0)
	var input := Vector2.ZERO
	if can_act:
		input = bot.move if bot else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if _just("jump"):
			_jump_buf = JUMP_BUFFER
		if _jump_buf > 0.0 and _coyote_t > 0.0 and _launch_t <= 0.0:
			velocity.y = JUMP_VELOCITY
			_jump_buf = 0.0
			_coyote_t = 0.0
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
	if _spin > 0.0:
		speed *= float(Weapons.def(weapons[active]).get("move_mult", 1.0))
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	_mantle_cd = maxf(_mantle_cd - delta, 0.0)
	if can_act and not is_on_floor() and input.y < -0.5 and _held("jump") and _mantle_cd <= 0.0:
		_try_mantle()
	if _launch_t > 0.0:
		_launch_t -= delta
		if is_on_floor() and _launch_t < 0.9:
			_launch_t = 0.0
	if _launch_t > 0.0:
		pass  # in flight: the pad's throw carries us
	elif _pull_t > 0.0:
		_pull_t -= delta
		velocity = _pull_dir * PULL_SPEED + Vector3.UP * 1.5
	elif _lunge_t > 0.0:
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
	var fall_speed := -velocity.y
	var before_move := global_position
	var pre_slide_vel := velocity
	move_and_slide()
	if input.length() > 0.1 and _slide_t <= 0.0 and _lunge_t <= 0.0:
		_try_step_up(Vector3(pre_slide_vel.x, 0, pre_slide_vel.z), delta)
	# Safety net: wedged so tight that nothing moves (seen right after a spawn).
	# Pop up a little and carry on.
	if input.length() > 0.5 and global_position.distance_to(before_move) < 0.001 and not frozen:
		_wedged_t += delta
		if _wedged_t > 1.0:
			_wedged_t = 0.0
			# Someone running straight into a wall isn't stuck: leave them be.
			# Otherwise pop free, but never through a wall (bot test round 3:
			# the old pop carried players through thin walls and shutters).
			if not is_on_wall():
				_unwedge()
	else:
		_wedged_t = 0.0
	# Landing sound only after a real fall, not every bump or stair.
	if is_on_floor() and not _was_on_floor and (_air_t > LAND_MIN_AIR or fall_speed > LAND_MIN_FALL):
		_fx_event.rpc("land")
		_land_t = 0.28
		_land_amp = clampf((fall_speed - 2.0) / 14.0, 0.0, 1.0) * 0.09
	_air_t = 0.0 if is_on_floor() else _air_t + delta
	_was_on_floor = is_on_floor()

	if global_position.y < -30.0:
		if OS.has_environment("BOT_DEBUG"):
			print("FELL %s from %s" % [Net.name_of(peer_id), _dbg_last])
		server_fell.rpc_id(1)
	elif is_on_floor():
		_dbg_last = global_position

	_floor_t -= delta
	if _floor_t <= 0.0:
		_floor_t = 0.2
		_check_floor_ammo()
	if can_act:
		_handle_weapons()
	else:
		_zoomed = false
	_update_fov(delta)


## Killcam: while you wait to respawn, the camera watches whoever killed you
## from just behind them (or circles where you fell, if nobody did).
func _start_killcam() -> void:
	_end_killcam()
	_killcam = Camera3D.new()
	_killcam.name = "KillCam"
	_killcam.fov = BASE_FOV
	get_parent().add_child(_killcam)
	_killcam.global_position = camera.global_position
	_killcam.current = true
	# After a moment, replay how it happened (if this computer saw enough of it).
	var died := dead_at
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if not alive and dead_at == died and _killcam:
			var wait: float = float(Net.settings.get("respawn_time", RESPAWN_TIME)) - 0.5
			_replay = load("res://scripts/killcam_replay.gd").try_start(self, killed_by, died, wait))
	if OS.has_environment("KILLCAM_SHOTS"):  # testing: picture of the killcam
		get_tree().create_timer(1.8).timeout.connect(func() -> void:
			if not alive:
				get_viewport().get_texture().get_image().save_png("%s/killcam_%d.png" % [OS.get_environment("KILLCAM_SHOTS"), Time.get_ticks_msec()]))


## The replay is over (or skipped): back to the live killcam until you respawn.
func on_replay_finished() -> void:
	_replay = null
	if _killcam and is_instance_valid(_killcam):
		_killcam.current = true


func _end_killcam() -> void:
	if _replay and is_instance_valid(_replay):
		_replay.finish()
	_replay = null
	if _killcam_hid and is_instance_valid(_killcam_hid):
		_killcam_hid.name_tag.visible = true
	_killcam_hid = null
	if _killcam and is_instance_valid(_killcam):
		_killcam.queue_free()
	_killcam = null
	camera.current = true


func _update_killcam(delta: float) -> void:
	if _killcam == null or not is_instance_valid(_killcam):
		return
	var k: Node3D = Net.player_node(killed_by) if killed_by != peer_id else null
	var want: Vector3
	var look_at_pt: Vector3
	var since := Time.get_ticks_msec() / 1000.0 - dead_at
	if k and k.alive and since > 0.6:
		if _killcam_hid != k:
			k.name_tag.visible = false
			_killcam_hid = k
		var back: Vector3 = k.global_transform.basis.z
		look_at_pt = k.global_position + Vector3.UP * 1.5 - back * 4.0
		want = k.global_position + Vector3.UP * 2.3 + back * 3.2
		var hit := _raycast(k.global_position + Vector3.UP * 1.6, want)
		if not hit.is_empty():
			want = hit["position"] + (k.global_position + Vector3.UP * 1.6 - want).normalized() * 0.3
	else:
		var ang := since * 0.4
		look_at_pt = global_position + Vector3.UP * 0.5
		want = global_position + Vector3(cos(ang) * 4.0, 3.5, sin(ang) * 4.0)
	_killcam.global_position = _killcam.global_position.lerp(want, clampf(delta * 4.0, 0.0, 1.0))
	if _killcam.global_position.distance_to(look_at_pt) > 0.1:
		_killcam.look_at(look_at_pt)


## A jump pad threw us or a teleporter moved us (launchers.gd).
func used_launcher(kind: String) -> void:
	launches += 1
	if kind == "pad":
		_launch_t = 1.0
		_slide_t = 0.0
	_fx_event.rpc("jump")
	if bot:
		bot.on_launched(kind)


## Mantle: in the air, holding jump and forward against a ledge you can't quite
## reach, you pull yourself up onto it. Same for everyone on every map.
func _try_mantle() -> void:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var feet := global_position
	var wall := _raycast(feet + Vector3.UP * 0.6, feet + Vector3.UP * 0.6 + fwd * MANTLE_REACH)
	if wall.is_empty() or absf((wall["normal"] as Vector3).y) > 0.3:
		return
	var probe := feet + fwd * (MANTLE_REACH + 0.25)
	var top := _raycast(probe + Vector3.UP * (MANTLE_MAX + 0.3), probe + Vector3.UP * 0.3)
	if top.is_empty() or (top["normal"] as Vector3).y < 0.7:
		return
	var rise: float = (top["position"] as Vector3).y - feet.y
	if rise < MANTLE_MIN or rise > MANTLE_MAX:
		return
	# Room to stand up there?
	var stand: Vector3 = top["position"]
	if not _raycast(stand + Vector3.UP * 0.1, stand + Vector3.UP * 1.7).is_empty():
		return
	if not _raycast(feet + Vector3.UP * (rise + 0.4), feet + Vector3.UP * (rise + 0.4) + fwd * (MANTLE_REACH + 0.3)).is_empty():
		return
	velocity = Vector3.UP * sqrt(2.0 * GRAVITY * (rise + 0.35)) + fwd * 2.5
	_mantle_cd = 0.6
	mantles += 1
	_fx_event.rpc("jump")


## Sprint: hold Shift while moving forward. Runs out after STAMINA_MAX seconds,
## refills after a short rest. Running dry means letting go of Shift first.
func _update_sprint(delta: float, can_act: bool, input: Vector2) -> void:
	if bot == null and Pad.using_pad and can_act and _just("sprint"):
		_pad_sprint = true
	if not can_act or input.y > -0.3 or not Pad.using_pad:
		_pad_sprint = false
	var wants := can_act and (_held("sprint") or _pad_sprint)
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
	# Crouch-jump: crouching in the air pulls your feet up (the top of you stays
	# put), so you clear higher ledges; standing back up in the air drops them
	# again if there's room below.
	if not is_on_floor() and wants != crouching:
		var lift := -TUCK if wants else TUCK
		if wants or not _blocked_below(-TUCK):
			global_position.y += lift
			_crouch_amt = 1.0 if wants else 0.0  # keep the eyes where they were
			head.position.y = lerpf(EYE_HEIGHT, CROUCH_EYE, _crouch_amt)
		else:
			wants = true  # the ground is too close to unfold: stay tucked till you land
	crouching = wants
	_apply_crouch_shape()


## Steps: walking into a lip or stair up to STEP_MAX high lifts you onto it
## instead of stopping you dead.
## Pop a stuck player (up a little, toward the middle of the map, or any open
## way) to a spot that no wall separates them from. Checked with rays, which
## still work when the capsule itself is caught on the floor's mesh.
func _unwedge() -> void:
	var space := get_world_3d().direct_space_state
	var at := global_position
	var inward := Vector3(-at.x, 0, -at.z).normalized()
	var tries: Array = [inward * 0.8, inward * 0.4]
	for i in 8:
		tries.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * 0.6)
	for off in tries:
		var clear := true
		for h in [0.45, 1.0, 1.5]:
			var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * h, at + off * 1.5 + Vector3.UP * h, 1)
			q.exclude = [get_rid()]
			if not space.intersect_ray(q).is_empty():
				clear = false
				break
		if clear:
			global_position = at + off + Vector3.UP * 0.3
			return


func _try_step_up(flat_vel: Vector3, delta: float) -> void:
	if not is_on_floor() or not is_on_wall() or flat_vel.length() < 0.5:
		return
	var move := flat_vel.normalized() * maxf(flat_vel.length() * delta, 0.12)
	var t := global_transform
	if test_move(t, Vector3.UP * STEP_MAX):
		return  # no headroom
	t.origin += Vector3.UP * STEP_MAX
	if test_move(t, move):
		return  # still blocked higher up: it's a wall, not a step
	t.origin += move
	var col := KinematicCollision3D.new()
	if not test_move(t, Vector3.DOWN * (STEP_MAX + 0.05), col):
		return
	if col.get_normal().y < 0.7:
		return
	var rise := STEP_MAX + col.get_travel().y
	if rise < 0.03:
		return
	global_position = t.origin + col.get_travel()
	velocity = flat_vel
	velocity.y = 0.0


## Host: a blast shoves this player (their own computer moves them).
func server_push(v: Vector3) -> void:
	if multiplayer.is_server():
		_pushed.rpc_id(owner_peer(), v)


@rpc("any_peer", "call_local", "reliable")
func _pushed(v: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not alive:
		return
	velocity += v
	if v.y > 1.0:
		_launch_t = maxf(_launch_t, 0.35)  # keep the shove for a moment instead of braking at once


func _blocked_below(dist: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.05, global_position - Vector3.UP * dist, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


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


## Standing on something, for the body's walk or air pose. A player this computer moves
## asks physics. Everyone else is drawn from network snapshots and never runs
## move_and_slide here, so is_on_floor() stays false and they would hang in the jump pose
## (fighters seemed to hover on the cloud server): look for floor just below the feet.
func looks_grounded() -> bool:
	if is_multiplayer_authority():
		return is_on_floor()
	if not is_inside_tree():
		return true
	var from := global_position + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.75, 1, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _process(delta: float) -> void:
	if is_multiplayer_authority():
		net_pos = position
		net_rot_y = rotation.y
		net_head_x = head.rotation.x
	else:
		_interpolate_remote()
	if delta > 0.0:
		var moved := Vector2(global_position.x - _tracker_last.x, global_position.z - _tracker_last.z).length() / delta
		tracker_speed = lerpf(tracker_speed, minf(moved, 30.0), 1.0 - exp(-8.0 * delta))
		_tracker_last = global_position
	if not alive and _killcam:
		_update_killcam(delta)
	if is_local_human():
		_pad_look(delta)
		_update_ads(delta)
		_update_viewmodel(delta)
	# Power-up timers.
	camo_left = maxf(camo_left - delta, 0.0)
	speed_left = maxf(speed_left - delta, 0.0)
	damage_left = maxf(damage_left - delta, 0.0)
	_reveal_t = maxf(_reveal_t - delta, 0.0)
	burn_left = maxf(burn_left - delta, 0.0)
	var burning := burn_left > 0.0 and alive
	if _flame.emitting != burning:
		_flame.emitting = burning
	var fl: OmniLight3D = get_node_or_null("FlameLight")
	if fl and fl.visible and Time.get_ticks_msec() > int(fl.get_meta("off_at", 0)):
		fl.visible = false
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
	_apply_big_head()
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
	if not is_local_human():
		# Teammates' names show through walls; an enemy's only while you aim at them.
		var mate := Net.same_team(multiplayer.get_unique_id(), peer_id)
		name_tag.no_depth_test = mate
		name_tag.visible = camo_left <= 0.0 and alive and (mate or Time.get_ticks_msec() / 1000.0 < aimed_until)


## Big Heads modifier: blow up the character model's head.
var _model_head: Node3D = null
func _apply_big_head() -> void:
	if _model_head == null or not is_instance_valid(_model_head):
		_model_head = body_mesh.find_child("Head", true, false) as Node3D
		if _model_head == null:
			return
	_model_head.scale = Vector3.ONE * (2.4 if Net.has_mod("big_head") else 1.0)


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
		# what's underfoot picks the sound (metal grate, wooden boards, sand, carpet...)
		var kind := "" if _old_feel else SurfaceFx.step_kind(get_world_3d().direct_space_state, pos, str(get_tree().current_scene.get("map_id")) if get_tree().current_scene else "")
		Net.footstep.emit(peer_id, kind if kind != "" else "default")


## Aiming: raise the gun to your eye. Scoped guns then show the scope instead.
func _update_ads(delta: float) -> void:
	var want := 1.0 if _zoomed and alive else 0.0
	var before := ads
	ads = move_toward(ads, want, ADS_SPEED * delta * (1.0 if want > ads else 1.6))
	if _gun_rest == Vector3.ZERO:
		_gun_rest = gun_mesh.position
	if ads == 0.0 and before == 0.0:
		_ads_pos = _gun_rest
		_ads_rot_z = 0.0
		return
	var t := ads * ads * (3.0 - 2.0 * ads)  # ease in and out
	_ads_pos = _gun_rest.lerp(ADS_POS, t)
	_ads_rot_z = sin(t * PI) * 0.12  # a little tilt as it comes up
	# Through a scope you see the scope, not the gun.
	gun_mesh.visible = not (scope_kind() != "" and ads > 0.85)


## Someone else's player: record each new update, then place them where they
## were INTERP_DELAY ago, blended between the two updates around that moment.
func _interpolate_remote() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var last: Array = _snaps.back() if not _snaps.is_empty() else []
	if last.is_empty() or last[1] != net_pos or last[2] != net_rot_y or last[3] != net_head_x:
		if not last.is_empty() and (last[1] as Vector3).distance_to(net_pos) > SNAP_JUMP:
			_snaps.clear()
		_snaps.append([now, net_pos, net_rot_y, net_head_x])
		while _snaps.size() > 30:
			_snaps.pop_front()
	if _snaps.is_empty() or net_pos == Vector3.ZERO and _snaps.size() == 1:
		return
	var t := now - INTERP_DELAY
	var a: Array = _snaps[0]
	var b: Array = a
	for i in range(_snaps.size() - 1, -1, -1):
		if float(_snaps[i][0]) <= t:
			a = _snaps[i]
			b = _snaps[mini(i + 1, _snaps.size() - 1)]
			break
	var span := float(b[0]) - float(a[0])
	var k := clampf((t - float(a[0])) / span, 0.0, 1.0) if span > 0.0001 else 1.0
	position = (a[1] as Vector3).lerp(b[1], k)
	rotation.y = lerp_angle(float(a[2]), float(b[2]), k)
	head.rotation.x = lerpf(float(a[3]), float(b[3]), k)


## Local player: the gun in your hands moves. Bob as you walk, lag behind when
## you turn, kick when you fire, lower while sprinting, dip on swap and reload,
## tuck for a grenade, jab for a melee. All of it shrinks while aiming. The
## camera dips on a hard landing and shakes near blasts (without moving your aim).
func _update_viewmodel(delta: float) -> void:
	if not _vm_hooked:
		_vm_hooked = true
		Net.explosion.connect(func(at: Vector3) -> void:
			if alive and is_inside_tree():
				_shake = maxf(_shake, clampf(1.0 - at.distance_to(global_position) / 14.0, 0.0, 1.0)))
		Net.damage_taken.connect(func(_from: Vector3) -> void: _shake = maxf(_shake, 0.12))   # a nudge, not a jolt (calmer pace)
	# Recoil settles back; a melee or headshot kill holds everything still for a beat.
	var back := recoil.step(delta)
	if alive and back != Vector2.ZERO:
		head.rotation.x = clampf(head.rotation.x - deg_to_rad(back.x), deg_to_rad(-89), deg_to_rad(89))
		rotate_y(deg_to_rad(back.y))
	if hit_pause.step(delta, self):
		return
	var calm := 1.0 - ads * 0.85
	var pos := _ads_pos
	var rot := Vector3(0.0, 0.0, _ads_rot_z)
	# Walk bob: a figure-eight that follows your speed on the ground.
	var flat := Vector2(velocity.x, velocity.z).length()
	var want_bob := clampf(flat / WALK_SPEED, 0.0, 1.5) if is_on_floor() and alive else 0.0
	_bob_amt = move_toward(_bob_amt, want_bob, delta * 6.0)
	_bob_t += delta * (4.0 + flat * 0.9)
	pos += Vector3(sin(_bob_t) * 0.012, -absf(cos(_bob_t)) * 0.012, 0.0) * _bob_amt * calm
	rot.z += sin(_bob_t) * 0.012 * _bob_amt * calm
	pos.y += sin(Time.get_ticks_msec() * 0.0015) * 0.002 * calm  # breathing
	# Sway: the gun trails your turning a little, then springs back.
	var target := Vector2(clampf(_look_acc.x * 1.6, -0.12, 0.12), clampf(_look_acc.y * 1.6, -0.08, 0.08))
	_look_acc = Vector2.ZERO
	_sway = _sway.lerp(target, 1.0 - exp(-14.0 * delta))
	pos.x -= _sway.x * 0.12 * calm
	pos.y += _sway.y * 0.08 * calm
	rot.y -= _sway.x * 0.6 * calm
	rot.x -= _sway.y * 0.4 * calm
	# Sprint: gun lowered and angled.
	_sprint_amt = move_toward(_sprint_amt, 1.0 if sprinting and alive else 0.0, delta * 6.0)
	var sp := _sprint_amt * _sprint_amt * (3.0 - 2.0 * _sprint_amt)
	pos += Vector3(-0.03, -0.05, 0.03) * sp
	rot += Vector3(-0.25, 0.35, 0.15) * sp
	# Draw, reload and inspect moves, recoil and weight (scripts/art/gun_moves.gd).
	_update_gun_moves(delta, sp)
	pos += gun_moves.pos
	rot += gun_moves.rot
	# Grenade throw: duck the gun out of the way.
	_throw_t = maxf(_throw_t - delta, 0.0)
	var th := sin(clampf(1.0 - _throw_t / 0.35, 0.0, 1.0) * PI) if _throw_t > 0.0 else 0.0
	pos.y -= 0.14 * th
	rot.x -= 0.4 * th
	# Melee: a quick jab out and back.
	_melee_t = maxf(_melee_t - delta, 0.0)
	if _melee_t > 0.0:
		var e := MELEE_ANIM - _melee_t
		var m := e / 0.08 if e < 0.08 else 1.0 - (e - 0.08) / (MELEE_ANIM - 0.08)
		m = clampf(m, 0.0, 1.0)
		pos += Vector3(-0.12, 0.08, -0.35) * m
		rot += Vector3(deg_to_rad(-25.0), deg_to_rad(20.0), 0.0) * m
	# Landing: camera and gun dip, then recover.
	_land_t = maxf(_land_t - delta, 0.0)
	var dip := sin((1.0 - _land_t / 0.28) * PI) * _land_amp if _land_t > 0.0 else 0.0
	pos.y -= dip * 0.25
	camera.position.y = -dip
	# Shake (projection offset only, so your aim doesn't move).
	_shake = move_toward(_shake, 0.0, delta * 2.5)
	var sk := _shake * _shake * 0.035
	camera.h_offset = randf_range(-sk, sk) + hit_pause.offset.x
	camera.v_offset = randf_range(-sk, sk) + recoil.jolt * recoil.jolt * 0.05 * (1.0 - ads * 0.6) + hit_pause.offset.y
	camera.rotation.z = deg_to_rad(recoil.jolt_roll) * (1.0 - ads * 0.6)
	pos.z += recoil.jolt * 0.035
	# The gun poses were laid out for the old, wider 75-degree view. Pull them in
	# toward the middle so the gun sits where it did on screen (aiming is untouched).
	var squeeze := lerpf(VM_SQUEEZE, 1.0, ads)
	var gun_pos := Vector3(pos.x * squeeze, pos.y * squeeze, pos.z)
	gun_mesh.position = gun_pos
	gun_mesh.rotation = rot
	if left_gun_mesh.visible:
		var lp := LEFT_REST + (pos - _ads_pos) * Vector3(-1, 1, 1)
		left_gun_mesh.position = Vector3(lp.x * squeeze, lp.y * squeeze, lp.z)
		left_gun_mesh.rotation = Vector3(rot.x, -rot.y, -rot.z)
	viewmodel_posed.emit()


## Starts the gun's keyed moves when a swap or reload begins, then steps them.
func _update_gun_moves(delta: float, sprint: float) -> void:
	var gun_len := 0.6
	var muzzle := gun_mesh.find_child("Muzzle", true, false) as Node3D
	if muzzle:
		gun_len = -muzzle.position.z
	var short := gun_len < 0.3
	var wid: String = weapons[active]
	if _swap_t > _vm_swap_seen + 0.001:   # a gun was just drawn (swap, pickup or spawn)
		gun_moves.draw(gun_len, short, SWAP_TIME * 1.45)
	_swap_t = maxf(_swap_t - delta, 0.0)
	_vm_swap_seen = _swap_t
	var reloading := _reload_left > 0.0
	if reloading and not _vm_reload_seen:
		gun_moves.reload(wid, gun_len, short, float(Weapons.def(wid).get("reload", 1.5)))
	elif not reloading and _vm_reload_seen:
		gun_moves.cancel("reload")   # finished or cut short: springs carry it home
	_vm_reload_seen = reloading
	if alive and _just("emote"):
		_emote_i += 1
		_fx_emote.rpc(EMOTES[_emote_i % EMOTES.size()])
	if alive and _just("inspect") and not reloading and ads <= 0.01 and _swap_t <= 0.0 and not Weapons.is_melee(wid):
		gun_moves.inspect(gun_len, short)
	if ads > 0.05 or not alive:
		gun_moves.cancel("inspect")
	gun_moves.step(delta, global_basis.inverse() * velocity, is_on_floor(), ads, sprint)


## "sniper", "marksman", "rail", or "" for guns you aim with plain sights.
func scope_kind() -> String:
	return str(Weapons.def(weapons[active]).get("scope", ""))


## A gun's "zoom" was tuned as a share of the old 75-degree view. Keep each scope's
## magnification the same against today's narrower view.
static func zoom_fov(zoom: float) -> float:
	var mag := tan(deg_to_rad(75.0 * zoom) / 2.0) / tan(deg_to_rad(75.0) / 2.0)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV) / 2.0) * mag))


func _update_fov(delta: float) -> void:
	var target := BASE_FOV
	if _zoomed:
		target = zoom_fov(float(Weapons.def(weapons[active])["zoom"]))
	elif sprinting:
		target *= 1.08
	if not _zoomed:
		target -= gun_moves.view_punch   # a heavy shot punches the view in a little
	camera.fov = lerpf(camera.fov, target, 1.0 - exp(-ZOOM_SPEED * delta))


## Input from the keyboard and mouse or a controller, or from the playtest bot.
## Controller, dual-wielding: the grenade trigger fires the left gun (no
## grenades with both hands full, as with the keyboard).
func _just(action: String) -> bool:
	if bot:
		return bot.just(action)
	if action == "zoom" and left_wid != "" and Pad.using_pad and Input.is_action_just_pressed("grenade"):
		return true
	return Input.is_action_just_pressed(action)


func _held(action: String) -> bool:
	if bot:
		return bot.held(action)
	if action == "zoom" and left_wid != "" and Pad.using_pad and Input.is_action_pressed("grenade"):
		return true
	return Input.is_action_pressed(action)


## Right stick looking, with aim assist. Every frame, for the local player.
func _pad_look(delta: float) -> void:
	if bot or not alive or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var look := Pad.look_delta(delta)
	var assist_on := Keybinds.aim_assist and Pad.using_pad
	var target := _assist_target() if assist_on else Vector3.INF
	var turn := Vector2.ZERO   # this frame's turn from the stick: x left, y up
	if look != Vector2.ZERO:
		var zoom := minf(camera.fov, BASE_FOV) / BASE_FOV  # zoomed in: finer
		look *= zoom
		if target != Vector3.INF:
			look *= lerpf(ASSIST_SLOW, 1.0, _assist_miss(target))
		turn = Vector2(-look.x, -look.y * (-1.0 if Keybinds.pad_invert_y else 1.0))
		rotate_y(turn.x)
		head.rotate_x(turn.y)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))
		recoil.absorb(rad_to_deg(turn.y))
		_look_acc += look
	# The pull: only while you push a stick, and gentler the further off you are.
	if target != Vector3.INF:
		var push := Pad.stick_activity()
		var miss := _assist_miss(target)
		if push > 0.05 and miss < 1.0:
			var to := (target - camera.global_position).normalized()
			var fwd := -camera.global_transform.basis.z
			var yaw_err := atan2(-to.x, -to.z) - atan2(-fwd.x, -fwd.z)
			yaw_err = wrapf(yaw_err, -PI, PI)
			var pitch_err := asin(clampf(to.y, -1.0, 1.0)) - asin(clampf(fwd.y, -1.0, 1.0))
			var step := ASSIST_PULL * push * (1.0 - miss) * delta
			# Never fight the player: no pull against the way they are turning.
			if turn.x == 0.0 or signf(turn.x) == signf(yaw_err):
				rotate_y(clampf(yaw_err, -step, step))
			if turn.y == 0.0 or signf(turn.y) == signf(pitch_err):
				head.rotate_x(clampf(pitch_err, -step * 0.6, step * 0.6))
			head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))


## The enemy chest nearest the crosshair that aim assist may help with, or
## Vector3.INF. Skips teammates, the dead and the camouflaged, and anyone behind a wall.
func _assist_target() -> Vector3:
	var from := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var best := Vector3.INF
	var best_miss := 1.0
	for other in get_tree().get_nodes_in_group("players"):
		if other == self or not other.alive or Net.same_team(peer_id, other.peer_id) or other.is_camo():
			continue
		var chest: Vector3 = other.global_position + Vector3.UP * (1.15 if not other.crouching else 0.8)
		var dist := from.distance_to(chest)
		if dist > ASSIST_RANGE or dist < 0.5 or fwd.dot((chest - from) / dist) < 0.5:
			continue
		var miss := _assist_miss(chest)
		if miss < best_miss:
			# Chest in view, or just the head over low cover.
			var head_pt: Vector3 = other.global_position + Vector3.UP * (1.55 if not other.crouching else 1.1)
			for pt in [chest, head_pt]:
				var q := PhysicsRayQueryParameters3D.create(from, pt, WORLD_AND_PLAYERS, [get_rid()])
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if hit.is_empty() or hit["collider"] == other:
					best = pt
					best_miss = _assist_miss(pt)
					break
	return best


## How far the crosshair is from a target: 0 dead on, 1 at the edge of the
## assist zone or beyond. The zone is a fixed size in metres, so it shrinks with distance.
func _assist_miss(target: Vector3) -> float:
	var from := camera.global_position
	var to := target - from
	var dist := to.length()
	var fwd := -camera.global_transform.basis.z
	var off := (to - fwd * fwd.dot(to)).length()   # metres from the aim line, at the target
	var radius := ASSIST_RADIUS * clampf(1.0 + (20.0 - dist) / 40.0, 0.75, 1.4)
	return clampf(off / radius, 0.0, 1.0) if fwd.dot(to) > 0.0 else 1.0


## Ammo from guns on the floor. The most you can carry of a gun is a full
## magazine plus its full reserve (weapons.gd). A dual-wielded left gun of the
## same kind counts too: rounds fill the right hand first, then the left.
func ammo_room(wid: String) -> int:
	if Weapons.unlimited(wid) or Weapons.is_melee(wid):
		return 0
	var d := Weapons.def(wid)
	var full := int(d["mag"]) + int(d["reserve"])
	var room := 0
	if wid in weapons and ammo.has(wid):
		room += maxi(0, full - int(ammo[wid]["mag"]) - int(ammo[wid]["reserve"]))
	if left_wid == wid:
		room += maxi(0, full - int(left_ammo["mag"]) - int(left_ammo["reserve"]))
	return room


func _add_rounds(wid: String, n: int) -> void:
	if n <= 0:
		return
	var d := Weapons.def(wid)
	var full := int(d["mag"]) + int(d["reserve"])
	var given := 0
	if wid in weapons and ammo.has(wid):
		var st: Dictionary = ammo[wid]
		var put := mini(n, maxi(0, full - int(st["mag"]) - int(st["reserve"])))
		st["reserve"] = int(st["reserve"]) + put
		given += put
	if left_wid == wid and given < n:
		var put := mini(n - given, maxi(0, full - int(left_ammo["mag"]) - int(left_ammo["reserve"])))
		left_ammo["reserve"] = int(left_ammo["reserve"]) + put
		given += put
	ammo_picked += given


## Owner: dying drops the gun in your hands, with its rounds, for others to take.
func _drop_gun_on_death() -> void:
	var wid: String = weapons[active]
	var st: Dictionary = ammo.get(wid, {"mag": 0, "reserve": 0})
	if Weapons.unlimited(wid) and not Weapons.is_melee(wid):
		return
	if not Weapons.is_melee(wid) and int(st["mag"]) + int(st["reserve"]) <= 0:
		return
	server_drop_gun.rpc_id(1, wid, int(st["mag"]), int(st["reserve"]), global_position)


@rpc("any_peer", "call_local", "reliable")
func server_drop_gun(wid: String, mag: int, reserve: int, at: Vector3) -> void:
	if not _sender_is_owner() or alive or not wid in weapons or at.distance_to(global_position) > 4.0 or at.y < -20.0:
		return
	var d := Weapons.def(wid)
	Net.server_spawn_drop(wid, clampi(mag, 0, int(d["mag"])), clampi(reserve, 0, int(d["reserve"])), at)


## Owner: walking over a gun you already carry (in either slot, or the left hand)
## takes its rounds, whether it was dropped by a dead player or sits on a weapon spot.
func _check_floor_ammo() -> void:
	if Net.is_gun_game():
		return
	for g in get_tree().get_nodes_in_group("pickups"):
		if not g.has_method("server_give_rounds") or not g.available:
			continue
		if not (g.weapon_id in weapons or g.weapon_id == left_wid):
			continue
		if global_position.distance_to(g.global_position) < g.WALK_OVER:
			var room := ammo_room(g.weapon_id)
			if room > 0:
				server_take_floor_ammo.rpc_id(1, String(g.name), room)
				return


@rpc("any_peer", "call_local", "reliable")
func server_take_floor_ammo(gun_name: String, room: int) -> void:
	if not _sender_is_owner() or not alive:
		return
	for g in get_tree().get_nodes_in_group("pickups"):
		if String(g.name) == gun_name and g.has_method("server_give_rounds") and g.available \
				and global_position.distance_to(g.global_position) < g.WALK_OVER + 0.8:
			var take: int = g.server_give_rounds(room)
			if take > 0:
				_take_rounds.rpc_id(owner_peer(), g.weapon_id, take)
			return


@rpc("any_peer", "call_local", "reliable")
func _take_rounds(wid: String, n: int) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_add_rounds(wid, n)
		_fx_event.rpc("pick", wid)


## 0 when a reload starts, 1 when it's done (for the ammo counter).
func reload_progress() -> float:
	var total := float(Weapons.def(weapons[active]).get("reload", 1.0))
	return clampf(1.0 - _reload_left / maxf(total, 0.01), 0.0, 1.0)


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
	var wtype := Weapons.type_of(wid)
	var dt := get_physics_process_delta_time()
	_bloom_wait -= dt
	if _bloom_wait <= 0.0:
		_bloom = move_toward(_bloom, 0.0, dt * 2.2)  # spread settles once you ease off

	if _just("swap_weapon"):
		if left_wid != "":
			_set_left("")  # swapping drops the gun in your left hand
		_switch_to(1 - active)
		return

	# Zoom while the right mouse button is held (when dual-wielding it fires the left gun).
	var can_zoom := left_wid == "" and float(d["zoom"]) < 1.0 and _reload_left <= 0.0 and alive
	if bot == null and Keybinds.zoom_toggle:
		# Click to scope in, click again to come out (Keybinds.zoom_toggle, the default).
		if _just("zoom"):
			_zoom_latched = not _zoom_latched
		if not can_zoom:
			_zoom_latched = false
		_zoomed = can_zoom and _zoom_latched
	else:
		_zoomed = can_zoom and _held("zoom")
	_handle_left_gun(dt)
	# Melee Only / Swords Only, or carrying the oddball: the trigger swings instead.
	var guns_off := (Net.guns_off() or Net.holds_ball(peer_id)) and wtype != "melee"

	if sprinting and (_held("fire") or _just("grenade")):
		sprinting = false        # firing ends a sprint
		_sprint_locked = true

	# Burst rifle: the rest of the burst follows on its own.
	if _burst_left > 0:
		_burst_t -= dt
		if _burst_t <= 0.0 and _burst_wid == wid and int(st["mag"]) > 0 and alive:
			_burst_left -= 1
			_burst_t = 0.07
			_shoot(wid, st)
		elif _burst_wid != wid or int(st["mag"]) <= 0:
			_burst_left = 0

	# Minigun: spins up while fire is held, slows you down.
	if d.has("spin_up"):
		_spin = minf(_spin + dt, float(d["spin_up"])) if _held("fire") and int(st["mag"]) > 0 else maxf(_spin - dt * 2.0, 0.0)
	else:
		_spin = 0.0

	if guns_off:
		if _just("fire") and _melee_cd <= 0.0:  # Melee Only: fire swings the gun butt
			_melee_cd = MELEE_COOLDOWN
			_start_melee("")
	elif wtype == "melee":
		if _just("fire") and _melee_cd <= 0.0 and (Weapons.unlimited(wid) or int(st["mag"]) > 0):
			_melee_cd = 1.0 / float(d["rate"])
			if not Weapons.unlimited(wid):
				st["mag"] = int(st["mag"]) - 1
			_start_melee(wid)
	elif wtype == "rail":
		# Hold to charge, let go to fire once charged.
		if _held("fire") and _cooldown <= 0.0 and _reload_left <= 0.0 and int(st["mag"]) > 0:
			charge += dt
		elif charge > 0.0:
			if charge >= float(d["charge"]):
				_shoot(wid, st)
				_cooldown = 1.0 / float(d["rate"])
			charge = 0.0
		elif _just("fire") and int(st["mag"]) == 0:
			if int(st["reserve"]) <= 0:
				_dry_click()
			_start_reload(d, st)
	else:
		# Semi-auto: a click made just before the gun is ready still fires.
		if _just("fire"):
			_fire_buf = FIRE_BUFFER
		else:
			_fire_buf = maxf(_fire_buf - dt, 0.0)
		var wants: bool = _held("fire") if bool(d["auto"]) else _fire_buf > 0.0
		if wants and wtype == "bouncer" and _own_live("bouncer"):
			if _just("fire"):
				server_detonate.rpc_id(1, "bouncer")  # fire again: pop the one in the air
				_cooldown = 0.3
			_fire_buf = 0.0
		elif wants and _cooldown <= 0.0 and _reload_left <= 0.0 and _spin >= float(d.get("spin_up", 0.0)):
			_fire_buf = 0.0
			if int(st["mag"]) > 0:
				_cooldown = 1.0 / float(d["rate"])
				_shoot(wid, st)
				if d.has("burst"):
					_burst_left = int(d["burst"]) - 1
					_burst_t = 0.07
					_burst_wid = wid
			else:
				if _just("fire") and int(st["reserve"]) <= 0:
					_dry_click()
				_start_reload(d, st)

	# Empty magazine: reload by itself once the last shot is out.
	if int(st["mag"]) <= 0 and int(st["reserve"]) > 0 and _reload_left <= 0.0 and _cooldown <= 0.0 \
			and _burst_left == 0 and charge <= 0.0 and not Weapons.is_melee(wid) and not guns_off:
		_start_reload(d, st)

	if _just("reload") and not Weapons.is_melee(wid) and int(st["mag"]) < int(d["mag"]):
		_start_reload(d, st)

	if _just("ping") and not ai:
		var look := _raycast(camera.global_position, camera.global_position - camera.global_transform.basis.z * 120.0)
		if not look.is_empty():
			Net.server_ping.rpc_id(1, look["position"])
	# Holding two guns: no melee and no grenades (your hands are full).
	if _just("melee"):
		_melee_buf = MELEE_BUFFER
	else:
		_melee_buf = maxf(_melee_buf - dt, 0.0)
	if _melee_buf > 0.0 and _melee_cd <= 0.0 and left_wid == "":
		_melee_buf = 0.0
		_melee_cd = MELEE_COOLDOWN
		_cooldown = maxf(_cooldown, 0.4)
		_start_melee(wid if wtype == "melee" else "")

	if _just("grenade_switch"):
		_next_grenade_kind()

	if _just("grenade") and _grenade_cd <= 0.0 and not Net.grenades_off() and not Net.holds_ball(peer_id) and left_wid == "":
		if grenade_kind == "remote" and _own_live("remote"):
			server_detonate.rpc_id(1, "remote")  # G again sets off your remote mines
			_grenade_cd = 0.3
		elif int(grenades.get(grenade_kind, 0)) > 0:
			grenades[grenade_kind] = int(grenades[grenade_kind]) - 1
			grenade_count = grenade_total()
			_grenade_cd = GRENADE_COOLDOWN
			var g_from := camera.global_position
			var g_dir := -camera.global_transform.basis.z
			var g_name := _predict_name()
			if not multiplayer.is_server():  # a joiner sees their grenade leave the hand at once
				_make_grenade(grenade_kind, g_name, g_from + g_dir * 0.7, throw_velocity(grenade_kind, g_dir))
			server_throw.rpc_id(1, grenade_kind, g_from, g_dir, g_name)
			_throw_t = 0.35
			if int(grenades[grenade_kind]) == 0 and grenade_kind != "remote":
				_next_grenade_kind()

	if _just("equipment") and equipment != "" and _equip_cd <= 0.0 and not Net.holds_ball(peer_id):
		_use_equipment()

	# Gun Game: there are no guns to pick up, so a ladder weapon that runs dry refills.
	if Net.is_gun_game() and int(st["mag"]) + int(st["reserve"]) <= 0 and _cooldown <= 0.0 and _burst_left == 0 \
			and Weapons.type_of(wid) != "melee":
		st["reserve"] = int(Weapons.def(wid)["reserve"]) + int(Weapons.def(wid)["mag"])
	# A power weapon that is completely used up is thrown away.
	if Weapons.is_power(wid) and int(st["mag"]) + int(st["reserve"]) <= 0 and _cooldown <= 0.0 \
			and _burst_left == 0 and not (wtype == "bouncer" and _own_live("bouncer")):
		var spare := "pistol" if weapons[1 - active] != "pistol" else "rifle"
		weapons[active] = spare
		var sd := Weapons.def(spare)
		ammo[spare] = {"mag": int(sd["mag"]), "reserve": int(sd["reserve"])}
		_set_zoom(false)
		_update_gun_look()
		_show_gun.rpc(spare)

	_handle_interact(dt)


## E near a weapon: tap to swap it for the one in your hand. If both are one-handed
## guns, hold E to take it in your left hand as well (dual-wield).
func _handle_interact(dt: float) -> void:
	var p := nearby_pickup()
	if _held("interact"):
		_e_held += dt
		if not _e_used and p and can_dual(p.weapon_id) and _e_held >= DUAL_HOLD:
			_e_used = true
			server_pickup.rpc_id(1, String(p.name), true)
		elif not _e_used and p and not can_dual(p.weapon_id):
			_e_used = true  # nothing to hold for: swap right away
			server_pickup.rpc_id(1, String(p.name), false)
	else:
		if _e_held > 0.0 and not _e_used and p:
			server_pickup.rpc_id(1, String(p.name), false)
		_e_held = 0.0
		_e_used = false


## True if you could hold this pickup in your left hand alongside your current gun.
func can_dual(pick_wid: String) -> bool:
	return left_wid == "" and Weapons.is_dual(pick_wid) and Weapons.is_dual(weapons[active]) \
		and not Net.guns_off()


## Dual-wield: the zoom button fires the left gun; it reloads itself when empty.
func _handle_left_gun(dt: float) -> void:
	if left_wid == "":
		return
	_left_cd = maxf(_left_cd - dt, 0.0)
	var d := Weapons.def(left_wid)
	if _left_reload > 0.0:
		_left_reload -= dt
		if _left_reload <= 0.0:
			var take := mini(int(d["mag"]) - int(left_ammo["mag"]), int(left_ammo["reserve"]))
			left_ammo["mag"] = int(left_ammo["mag"]) + take
			left_ammo["reserve"] = int(left_ammo["reserve"]) - take
		return
	var wants: bool = _held("zoom") if bool(d["auto"]) else _just("zoom")
	if Net.guns_off() or Net.holds_ball(peer_id):
		wants = false
	if wants and _left_cd <= 0.0:
		if int(left_ammo["mag"]) > 0:
			left_ammo["mag"] = int(left_ammo["mag"]) - 1
			_left_cd = 1.0 / float(d["rate"])
			shots_fired += 1
			var origin := camera.global_position + camera.global_transform.basis.x * -0.15
			_fire_gun(left_wid, origin, -camera.global_transform.basis.z, true)
		elif int(left_ammo["reserve"]) > 0:
			_left_reload = float(d["reload"])
		elif int(left_ammo["mag"]) + int(left_ammo["reserve"]) <= 0:
			_set_left("")  # empty and nothing left: drop it
	if _just("reload") and int(left_ammo["mag"]) < int(d["mag"]) and int(left_ammo["reserve"]) > 0:
		_left_reload = float(d["reload"])


## Owner: put a gun in the left hand ("" empties it) and show everyone.
func _set_left(wid: String) -> void:
	left_wid = wid
	_left_reload = 0.0
	_left_cd = 0.0
	if wid != "":
		var d := Weapons.def(wid)
		left_ammo = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	_show_left.rpc(wid)


@rpc("any_peer", "call_local", "reliable")
func _show_left(wid: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id and sender != 1:
		return
	if wid != "" and not Weapons.has(wid):
		return
	left_wid = wid
	left_gun_mesh.visible = wid != ""
	var old := left_gun_mesh.get_node_or_null("Model")
	if old:
		old.name = "OldModel"
		old.queue_free()
	if wid != "":
		left_gun_mesh.mesh = null  # the real gun model, not a box
		var model: Node3D = GunModels.build(wid)
		model.name = "Model"
		left_gun_mesh.add_child(model)
		model.position = Vector3(0, -0.02, 0.0)
	if wid != "":
		Net.weapon_picked.emit(peer_id, wid)


func is_left_reloading() -> bool:
	return _left_reload > 0.0


func _shoot(wid: String, st: Dictionary) -> void:
	st["mag"] = int(st["mag"]) - 1
	shots_fired += 1
	_fire_gun(wid, camera.global_position, -camera.global_transform.basis.z, false)


## Owner: pick where each pellet goes, show the shot on your own screen at once
## (sound, flash, bullet trails), then tell the host.
func _fire_gun(wid: String, origin: Vector3, dir: Vector3, left: bool) -> void:
	var d := Weapons.def(wid)
	var wtype := Weapons.type_of(wid)
	var pellets := int(d.get("pellets", 1))
	var spread := float(d.get("spread", 0.0)) * spread_mult(wid)
	# Round spread: each pellet lands somewhere in a circle around where you aim.
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.5:
		side = Vector3.RIGHT
	var up := side.cross(dir).normalized()
	var dirs := PackedVector3Array()
	for i in pellets:
		var a := randf() * TAU
		var r := spread * 1.15 * sqrt(randf())
		dirs.append((dir + (side * cos(a) + up * sin(a)) * r).normalized())
	if bool(d.get("auto", false)):
		_bloom = minf(_bloom + float(d.get("bloom", 0.09)), 1.0)
		_bloom_wait = 0.12
	# Hitscan guns: you decide what you hit, on your own screen (the host checks it).
	var kinds := PackedByteArray()
	var ends := PackedVector3Array()
	var ids := PackedInt32Array()
	if not wtype in ["rocket", "bolt", "bouncer", "rail"]:
		var red := red_range(wid)
		for shot in dirs:
			var to: Vector3 = origin + shot * float(d["range"])
			var hit := _raycast(origin, to)
			var end: Vector3 = hit["position"] if hit else to
			var kind := 1 if hit else 0
			var who := 0
			var target = hit.get("collider") if hit else null
			if target == null or not target.has_method("server_take_damage"):
				target = null
				if pellets == 1:
					# Aim help: a near miss on an enemy within the gun's range still counts.
					var near := _magnet_target(origin, shot, minf(red, end.distance_to(origin)))
					if near.size() > 0:
						target = near[0]
						end = near[1]
			if target != null and target != self:
				who = int(target.peer_id)
				kind = 3 if is_headshot(target, origin, shot, end) else 2
			kinds.append(kind)
			ends.append(end)
			ids.append(who)
	if _predicts_fx():
		_reveal_t = 0.8
		Net.weapon_fired.emit(peer_id, wid)
		_muzzle_flash(left, wid)
		if is_local_human():
			gun_moves.cancel("inspect")
			gun_moves.fire(float(d["damage"]) * pellets / 45.0 if wtype != "rocket" and wtype != "bouncer" else 1.3,
				ads, bool(d.get("auto", false)))
			var kick := clampf(float(d["damage"]) * pellets / 90.0, 0.1, 1.0)
			Pad.rumble(kick * 0.6, kick * 0.5, 0.06 + kick * 0.1)
			if bot == null or bot.get_script() != BotScript:   # the gun climbs by its own pattern (scripts/recoil.gd)
				var climb := recoil.shot(wid, ads, left_gun_mesh.visible)
				head.rotation.x = clampf(head.rotation.x + deg_to_rad(climb.x), deg_to_rad(-89), deg_to_rad(89))
				rotate_y(-deg_to_rad(climb.y))
		if not wtype in ["rocket", "bolt", "bouncer", "rail", "flame"]:
			for i in ends.size():
				_draw_tracer(ends[i], kinds[i] != 0)
	var thing := ""
	if wtype in ["rocket", "bolt", "bouncer"]:
		thing = _predict_name()
		if not multiplayer.is_server():  # a joiner sees their rocket leave the barrel at once
			var nd := dir.normalized()
			if wtype == "bouncer":
				_make_grenade("bouncer", thing, origin + nd * 0.7, nd * float(d["speed"]) + Vector3.UP * 2.0)
			else:
				_make_projectile(wid, thing, origin + nd * 0.8, nd * float(d["speed"]))
	# Hit marker at once for a hit you saw (the host's answer brings the sound and kind).
	if _predicts_fx() and not multiplayer.is_server():
		for k in kinds:
			if k >= 2:
				Net.hit_predicted.emit()
				break
	server_fire.rpc_id(1, wid, origin, dir, dirs, kinds, ends, ids, thing)


## How much wider than normal your shots spread right now: automatic guns
## start tight and bloom as you hold fire; aiming tightens, jumping loosens.
func spread_mult(wid: String) -> float:
	var m := 1.0
	if bool(Weapons.def(wid).get("auto", false)):
		m = lerpf(0.45, 1.3, _bloom)
	if ads > 0.5:
		m *= 0.6
	if not is_on_floor():
		m *= 1.5
	elif crouching:
		m *= 0.85
	return m


## Out to here the crosshair turns red on an enemy, and aim help works.
static func red_range(wid: String) -> float:
	var d := Weapons.def(wid)
	if d.has("red"):
		return float(d["red"])
	match Weapons.type_of(wid):
		"melee":
			return float(d.get("lunge", LUNGE_RANGE))
		"flame":
			return 10.0
	if int(d.get("pellets", 1)) > 1:
		return 14.0
	if d.has("scope"):
		return minf(float(d["range"]), 150.0)
	return minf(float(d["range"]), 50.0)


## Aim help: the nearest enemy whose body the shot passes within MAGNET of.
## Returns [player, point on their body] or [].
const MAGNET := 0.22       # people: was 0.15, a little more help for near misses (2026-12-20, new players)
const BOT_MAGNET := 0.15   # bots keep the old amount
func _magnet_target(origin: Vector3, shot: Vector3, max_dist: float) -> Array:
	var best: Array = []
	var mg := MAGNET if bot == null else BOT_MAGNET
	var best_d := max_dist
	for other in get_tree().get_nodes_in_group("players"):
		if other == self or not other.alive or Net.same_team(peer_id, other.peer_id):
			continue
		var base: Vector3 = other.global_position
		var mid: Vector3 = base + Vector3.UP * (other.body_height() * 0.5)
		var v := mid - origin
		var along := v.dot(shot)
		if along <= 0.0 or along > best_d:
			continue
		var p := origin + shot * along
		var flat := Vector2(p.x - base.x, p.z - base.z).length()
		if flat > 0.4 + mg or p.y < base.y - mg or p.y > base.y + other.body_height() + mg:
			continue
		var q := PhysicsRayQueryParameters3D.create(origin, p, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			best_d = along
			best = [other, p]
	return best


## Did this shot hit the head? (The Big Heads modifier makes the zone huge.)
func is_headshot(target: Node, origin: Vector3, shot: Vector3, end: Vector3) -> bool:
	var top: float = target.body_height()
	if Net.has_mod("big_head"):
		return end.y - target.global_position.y > top - BIG_HEAD_ZONE
	# The shot has to pass close to the head itself, not clip a shoulder.
	var head_c: Vector3 = target.global_position + Vector3.UP * (top - 0.2)
	var v := head_c - origin
	var miss := (v - shot * v.dot(shot)).length()
	return miss < HEAD_RADIUS and end.y - target.global_position.y > top - HEAD_ZONE


## True on the computer that plays this player itself: it shows its own shots
## straight away, so the host's copies are skipped there.
func _predicts_fx() -> bool:
	return is_multiplayer_authority() and not ai


## Local player only: the click of an empty gun.
func _dry_click() -> void:
	if is_local_human():
		Net.dry_fired.emit(peer_id)  # audio.gd plays the click


## A muzzle flash and a spent casing (first person on your screen, in the hand for
## others). The look of both is in scripts/art/gun_fx.gd.
func _muzzle_flash(left := false, wid := "") -> void:
	if not is_inside_tree():
		return
	if wid == "":
		wid = weapons[active] if active < weapons.size() else ""
	var at: Node3D = left_gun_mesh if left else gun_mesh
	var offset := Vector3(0, 0, -0.25)
	var model: Node3D = null
	var look := get_node_or_null("Look")
	if left:
		var lm := left_gun_mesh.get_node_or_null("Model/Muzzle") as Node3D
		if lm:
			at = lm
			offset = Vector3(0, 0, -0.03)
	elif look:
		var g = look.get("gun")
		if g is Node3D and is_instance_valid(g):
			model = g
			var m := (g as Node3D).get_node_or_null("Muzzle") as Node3D
			if m:
				at = m
				offset = Vector3(0, 0, -0.02)
	if at == null or not at.is_visible_in_tree():
		return
	GunFx.muzzle(at, offset, wid)
	GunFx.eject(model if model else at, wid, velocity)


func _switch_to(slot: int) -> void:
	active = slot
	_swap_t = SWAP_TIME
	_reload_left = 0.0
	_cooldown = 0.35
	_burst_left = 0
	charge = 0.0
	_spin = 0.0
	_set_zoom(false)
	_update_gun_look()
	_show_gun.rpc(weapons[active])


func _next_grenade_kind() -> void:
	var kinds := Weapons.GRENADES.keys()
	var i := kinds.find(grenade_kind)
	for n in range(1, kinds.size() + 1):
		var k: String = kinds[(i + n) % kinds.size()]
		if int(grenades.get(k, 0)) > 0 or (k == "remote" and _own_live("remote")):
			grenade_kind = k
			return


## True if one of my own grenades of this kind is out in the world (on this peer).
func _own_live(kind: String) -> bool:
	for g in get_tree().get_nodes_in_group("grenades"):
		if g.thrower == peer_id and g.kind == kind and not g.is_queued_for_deletion():
			return true
	return false


func _start_reload(d: Dictionary, st: Dictionary) -> void:
	if _reload_left > 0.0 or int(st["reserve"]) <= 0 or int(st["mag"]) >= int(d["mag"]):
		return
	_reload_left = float(d["reload"])
	_set_zoom(false)
	_fx_event.rpc("reload", weapons[active])


func _set_zoom(on: bool) -> void:
	_zoomed = on
	_zoom_latched = on


## Closest available pickup within reach, or null. Used for the HUD prompt too.
func nearby_pickup() -> Node3D:
	var best: Node3D = null
	var best_d := 2.4
	if Net.is_gun_game():
		return null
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
	return multiplayer.is_server() and multiplayer.get_remote_sender_id() == owner_peer()


func _origin_ok(origin: Vector3) -> bool:
	var eye := Vector3.UP * EYE_HEIGHT
	if origin.distance_to(global_position + eye) < 3.0:
		return true
	if is_multiplayer_authority():
		return false
	# A joiner: where they last said they were, or anywhere they've been in the last
	# moment (a shot resent after a lost packet arrives after newer position updates).
	return origin.distance_to(net_pos + eye) < 3.0 or was_near(origin - eye, rewind_time() + 0.2, 3.0, 3.0, 3.0)


@rpc("any_peer", "call_local", "reliable")
func server_fire(wid: String, origin: Vector3, dir: Vector3, dirs := PackedVector3Array(),
		kinds := PackedByteArray(), ends := PackedVector3Array(), ids := PackedInt32Array(), thing := "") -> void:
	if not _sender_is_owner() or not _can_act_late() or not Weapons.has(wid):
		return
	if not _origin_ok(origin):
		Net.audit_add("fire_origin_rejected")
		if OS.has_environment("NET_DEBUG"):
			print("NETDBG origin: %s origin %s, here %s, net_pos %s" % [Net.name_of(peer_id), origin, global_position, net_pos])
		return
	var d := Weapons.def(wid)
	var wtype := Weapons.type_of(wid)
	dir = dir.normalized()
	_protect_left = 0.0  # firing ends spawn protection
	Net.stats.add(peer_id, "shots", 1)
	_fx_fired.rpc(wid)
	match wtype:
		"rocket", "bolt":
			_spawn_projectile.rpc(wid, _thing_name_from(thing), origin + dir * 0.8, dir * float(d["speed"]))
			return
		"bouncer":
			_spawn_grenade.rpc("bouncer", _thing_name_from(thing), origin + dir * 0.7, dir * float(d["speed"]) + Vector3.UP * 2.0)
			return
		"rail":
			_server_rail(wid, d, origin, dir)
			return
	var landed := false
	var pellets := int(d["pellets"])
	var spread := float(d["spread"])
	# The shooter's own pellet directions, if they stay inside the gun's widest spread.
	var use_dirs := dirs.size() == pellets
	for v in dirs:
		if v.normalized().dot(dir) < cos(spread * 3.2 + 0.002):
			use_dirs = false
	# What the shooter saw each pellet hit (they decide; we sanity-check).
	var claimed := use_dirs and kinds.size() == pellets and ends.size() == pellets and ids.size() == pellets
	if not use_dirs and dirs.size() == pellets:
		Net.audit_add("claim_spread_rejected")
	for i in pellets:
		var shot := (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		if use_dirs:
			shot = dirs[i].normalized()
		var end := origin + shot * float(d["range"])
		var impact := false
		var target: Node = null
		var headshot := false
		var decided := false
		if claimed and not _claim_ok(origin, ends[i], d):
			Net.audit_add("claim_wall_rejected")
		if claimed and _claim_ok(origin, ends[i], d):
			decided = true
			end = ends[i]
			impact = kinds[i] != 0
			if kinds[i] >= 2:
				target = _claimed_target(ids[i], end)
				headshot = kinds[i] == 3
				if target == null:
					decided = false  # not believable: check it ourselves
				else:
					Net.audit_add("claim_hit_accepted")
		if not decided:
			var hit := _raycast(origin, end)
			impact = not hit.is_empty()
			if hit:
				end = hit["position"]
				if hit["collider"] != self and hit["collider"].has_method("server_take_damage"):
					target = hit["collider"]
					headshot = is_headshot(target, origin, shot, end)
		# Bubble shields stop bullets at their skin.
		var clipped := EquipmentScript.clip_shot(get_tree(), origin, end)
		if clipped != end:
			end = clipped
			target = null
			impact = true
		if target:
			var dmg := float(d["damage"])
			var bonus: bool = headshot and (bool(d["head_always"]) or target.shield <= 0.0) and float(d["head_mult"]) > 1.0
			if bonus:
				dmg *= float(d["head_mult"])
			var cause := {"w": wid, "head": bonus, "from": origin, "dist": origin.distance_to(end)}
			if wtype == "flame":
				target.server_ignite(peer_id, float(d["burn_time"]), float(d["burn_dps"]))
			if target.server_take_damage(dmg, peer_id, cause) and wtype == "harpoon":
				target._pulled.rpc_id(target.owner_peer(), origin)
				target.server_mark_pulled(peer_id)
			landed = true
		elif impact:   # a barrel or a pane of glass? (scripts/breakables.gd)
			for b in get_tree().get_nodes_in_group("breakables"):
				b.server_shot(origin, end, peer_id, wid, float(d["damage"]))
		if wtype == "flame":
			_fx_flame.rpc(end)
		else:
			_fx_shot.rpc(end, impact)
	if landed:
		Net.stats.add(peer_id, "hits", 1)


## Host: a shot's claimed end point is within the gun's range and in plain sight
## of the shooter (no wall in between).
func _claim_ok(origin: Vector3, end: Vector3, d: Dictionary) -> bool:
	var dist := origin.distance_to(end)
	if dist > float(d["range"]) + 1.0:
		return false
	if dist < 0.3:
		return true
	var to := origin + (end - origin) * ((dist - 0.25) / dist)
	var q := PhysicsRayQueryParameters3D.create(origin, to, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Host: the player the shooter says they hit, if that's believable: alive, an
## enemy, and close to where they are here (allowing for lag).
## The shooter saw the target where it was a moment ago (their ping plus the smoothing
## delay), so check against where the target was over that time (lag compensation).
const CLAIM_SLACK := 1.5
func _claimed_target(id: int, end: Vector3) -> Node:
	var t: Node = Net.player_node(id)
	if t == null or t == self or not t.alive or not t.has_method("server_take_damage"):
		Net.audit_add("claim_target_already_dead")  # someone got there first: fair
		return null
	if not t.was_near(end, rewind_time(), 0.6 + CLAIM_SLACK, 0.6 + CLAIM_SLACK * 0.5, 2.4 + CLAIM_SLACK * 0.5):
		if OS.has_environment("NET_DEBUG"):
			print("NETDBG claim far: %s -> %s, end %s, target now %s, rewind %.2f, trail %d" % [Net.name_of(peer_id),
				Net.name_of(id), end, t.global_position, rewind_time(), t._trail.size()])
		Net.audit_add("claim_target_too_far")
		return null
	return t


## Host: how far back this player's view of others is: their round trip plus the smoothing delay.
## Twice the round trip: a shot whose packet was lost is sent again a round trip later.
const MAX_REWIND := 1.0
func rewind_time() -> float:
	return clampf(Net.rtt_of(owner_peer()) * 2.0 + INTERP_DELAY + 0.15, 0.25, MAX_REWIND)


## Host: a joiner's shot, swing or throw from just before they died here still counts
## (they couldn't know yet): a trade, rather than the host's view always winning.
var _died_at := -100.0
func _can_act_late() -> bool:
	if alive:
		return true
	var late := Time.get_ticks_msec() / 1000.0 - _died_at < rewind_time() and owner_peer() != 1
	if late:
		Net.audit_add("trade_allowed")
	return late


## Host: where this player has been over the last moments, [time, position], oldest first.
var _trail: Array = []
func _record_trail() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_trail.append([now, global_position])
	while _trail.size() > 2 and now - float(_trail[0][0]) > MAX_REWIND + 0.1:
		_trail.pop_front()


## Host: was this player within reach of a point at any time in the last `back` seconds?
## flat: sideways distance; below/above: how far under the feet / over the feet it may be.
func was_near(at: Vector3, back: float, flat: float, below: float, above: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var spots: Array = [global_position]
	for e in _trail:
		if now - float(e[0]) <= back:
			spots.append(e[1])
	for b in spots:
		var base: Vector3 = b
		if Vector2(at.x - base.x, at.z - base.z).length() <= flat and at.y >= base.y - below and at.y <= base.y + above:
			return true
	return false


## Host: railgun beam. Goes through every player in line, stops at a wall.
func _server_rail(wid: String, d: Dictionary, origin: Vector3, dir: Vector3) -> void:
	var exclude: Array[RID] = [get_rid()]
	var from := origin
	var to := origin + dir * float(d["range"])
	var end := to
	var blast := Explosion.new_blast_id()
	var landed := false
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_AND_PLAYERS, exclude)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		end = hit["position"]
		var target = hit["collider"]
		if not target.has_method("server_take_damage"):
			break
		target.server_take_damage(float(d["damage"]), peer_id, {"w": wid, "from": origin,
			"dist": origin.distance_to(end), "blast": blast})
		landed = true
		exclude.append(target.get_rid())
		from = end
	if landed:
		Net.stats.add(peer_id, "hits", 1)
	_fx_beam.rpc(end)


func _new_thing_name() -> String:
	_next_thing += 1
	return "T%d_%d" % [peer_id, _next_thing]


## Owner: a name for a grenade or rocket we show before the host hears of it.
var _next_predict := 0
func _predict_name() -> String:
	_next_predict += 1
	return "P%d_%d" % [peer_id, _next_predict]


## Host: use the owner's name for it (so their early copy lines up), if it's theirs and new.
func _thing_name_from(thing: String) -> String:
	if thing.begins_with("P%d_" % peer_id) and thing.length() < 24 and thing.substr(("P%d_" % peer_id).length()).is_valid_int() \
			and not _fx_root().has_node(thing):
		Net.audit_add("predicted_throw_or_shot")
		return thing
	if thing != "":
		Net.audit_add("predicted_name_refused")
	return _new_thing_name()


## Owner: swing, lunge at an enemy close in front, then ask the host to land the hit.
## wid "" is the plain melee (gun butt); "machete" or "pan" use that weapon.
func _start_melee(wid: String) -> void:
	var lunge_range := LUNGE_RANGE
	if wid != "":
		lunge_range = float(Weapons.def(wid)["lunge"])
	var fwd := -camera.global_transform.basis.z
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var lunge_to: Node3D = null
	var best := lunge_range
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
		_lunge_t = minf(0.3, (best - 1.2) / LUNGE_SPEED)
		delay = _lunge_t + 0.02
	_fx_melee.rpc()
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if alive:
			var reach := MELEE_RANGE if wid == "" else float(Weapons.def(wid)["range"])
			var origin := camera.global_position
			var fwd2 := -camera.global_transform.basis.z
			server_melee.rpc_id(1, origin, fwd2, wid, _melee_pick(origin, fwd2, reach + 0.5)))


## Owner: who your melee lands on, as you see it (the host checks it).
func _melee_pick(origin: Vector3, dir: Vector3, reach: float) -> int:
	var best := 0
	var best_d := reach
	for other in get_tree().get_nodes_in_group("players"):
		if other == self or not other.alive:
			continue
		var chest: Vector3 = other.global_position + Vector3.UP * (other.body_height() - 0.7)
		var to := chest - origin
		var dd := to.length()
		if dd < best_d and to.normalized().dot(dir) > MELEE_CONE - 0.1:
			var q := PhysicsRayQueryParameters3D.create(origin, chest, 1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				best = int(other.peer_id)
				best_d = dd
	return best


@rpc("any_peer", "call_local", "reliable")
func server_melee(origin: Vector3, dir: Vector3, wid: String = "", claim_id := 0) -> void:
	if not _sender_is_owner() or not _can_act_late():
		return
	if not _origin_ok(origin):
		Net.audit_add("melee_origin_rejected")
		return
	_protect_left = 0.0
	if wid != "" and not (Weapons.has(wid) and Weapons.is_melee(wid)):
		return
	var damage := MELEE_DAMAGE
	if Net.holds_ball(peer_id):
		damage = 999.0  # a whack with the oddball always kills
	var reach := MELEE_RANGE
	var back_mult := BACKSMACK_MULT  # plain melee from behind: an instant kill
	if wid != "":
		var d := Weapons.def(wid)
		damage = float(d["damage"])
		reach = float(d["range"])
		back_mult = float(d.get("back_mult", 1.0))
	dir = dir.normalized()
	# Forgiving: any enemy close in front of you, with nothing solid in between.
	var best: Node3D = null
	var best_d := reach
	for other in get_tree().get_nodes_in_group("players"):
		if other == self or not other.alive:
			continue
		var chest: Vector3 = other.global_position + Vector3.UP * (other.body_height() - 0.7)
		var to := chest - origin
		var d := to.length()
		if d < best_d and to.normalized().dot(dir) > MELEE_CONE:
			var q := PhysicsRayQueryParameters3D.create(origin, chest, 1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				best = other
				best_d = d
	# The swinger saw a hit: take it if that player is near enough here too (lag).
	if best == null and claim_id != 0:
		var t: Node = Net.player_node(claim_id)
		if t and t != self and t.alive:
			var chest: Vector3 = t.global_position + Vector3.UP * (t.body_height() - 0.7)
			var q := PhysicsRayQueryParameters3D.create(origin, chest, 1)
			# Close enough where they were when the swinger saw them (lag), or now.
			var lift: Vector3 = Vector3.UP * float(t.body_height() - 0.7)
			if t.was_near(origin - lift, rewind_time(), reach + 0.6, 1.2, 1.2) \
					and get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				best = t
				best_d = origin.distance_to(chest)
				Net.audit_add("melee_claim_used")
		else:
			Net.audit_add("melee_claim_rejected")
	if best:
		if OS.has_environment("BOT_DEBUG"):
			print("melee hit %s -> %s at %.1f m" % [Net.name_of(peer_id), Net.name_of(best.peer_id), best_d])
		var their_fwd: Vector3 = -best.global_transform.basis.z
		var from_them: Vector3 = (global_position - best.global_position)
		var back := Vector3(from_them.x, 0, from_them.z).normalized().dot(their_fwd) < -0.3
		if back:
			damage *= back_mult
		best.server_take_damage(damage, peer_id, {"w": wid if wid != "" else "melee", "back": back,
			"from": origin, "dist": best_d, "melee": true})
		_fx_shot.rpc(best.global_position + Vector3.UP * 1.1, true, false)
	else:
		var hit := _raycast(origin, origin + dir * reach)
		if hit:
			_fx_impact.rpc(hit["position"])


@rpc("any_peer", "call_local", "reliable")
func server_throw(kind: String, origin: Vector3, dir: Vector3, thing := "") -> void:
	if not _sender_is_owner() or not _can_act_late() or not Weapons.GRENADES.has(kind):
		return
	if not _origin_ok(origin):
		Net.audit_add("throw_origin_rejected")
		return
	_protect_left = 0.0
	dir = dir.normalized()
	_spawn_grenade.rpc(kind, _thing_name_from(thing), origin + dir * 0.7, throw_velocity(kind, dir))
	Net.stats.add(peer_id, "grenades", 1)
	if Net.bot:  # playtest: where and what gets thrown
		print("THROWLOG %.1f %d %s %.1f %.1f %.1f" % [Time.get_ticks_msec() / 1000.0, peer_id, kind, origin.x, origin.y, origin.z])


static func throw_velocity(kind: String, dir: Vector3) -> Vector3:
	var speed := 15.0 if kind in ["frag", "sticky"] else 9.0  # mines are lobbed short
	return dir.normalized() * speed + Vector3.UP * 3.0


## Host: set off this player's own bouncer rounds or remote mines.
@rpc("any_peer", "call_local", "reliable")
func server_detonate(kind: String) -> void:
	if not _sender_is_owner() or kind not in ["bouncer", "remote"]:
		return
	for g in get_tree().get_nodes_in_group("grenades"):
		if g.thrower == peer_id and g.kind == kind:
			g.server_detonate()


## Owner: use the equipment we carry. Works out where it goes (at our feet, on the
## floor in front, or tossed ahead) and asks the host.
func _use_equipment() -> void:
	_equip_cd = 0.6
	var eye := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var at := global_position
	match equipment:
		"cover":
			var reach := 1.4
			var hit := _raycast(eye, eye + flat * reach)
			if hit:
				reach = maxf(0.3, eye.distance_to(hit["position"]) - 0.45)
			at = _floor_below(global_position + flat * reach + Vector3.UP * 1.0, 3.0)
		"drainer":
			var to := eye + fwd * EquipmentScript.TOSS
			var hit2 := _raycast(eye, to)
			if hit2:
				to = (hit2["position"] as Vector3) - fwd * 0.4
			at = _floor_below(to, 8.0)
		"flare":
			var to2 := eye + fwd * 2.0
			var hit3 := _raycast(eye, to2)
			at = (hit3["position"] as Vector3) - fwd * 0.3 if hit3 else to2
	_throw_t = 0.35
	server_use_equipment.rpc_id(1, equipment, at, rotation.y)


## The floor under a spot (or the spot itself if there is none within `depth`).
func _floor_below(from: Vector3, depth: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * depth, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if hit else from


## Host: a player used their equipment here.
@rpc("any_peer", "call_local", "reliable")
func server_use_equipment(kind: String, at: Vector3, yaw: float) -> void:
	if not _sender_is_owner() or not alive or kind != equipment or not EquipmentScript.KINDS.has(kind):
		return
	if at.distance_to(global_position) > 9.0:
		Net.audit_add("equipment_far_rejected")
		return
	_protect_left = 0.0
	_set_equipment.rpc("")
	_spawn_equipment.rpc(kind, _new_thing_name(), at, yaw, float(EquipmentScript.KINDS[kind]["life"]))
	Net.stats.add(peer_id, "equipment", 1)
	equipment_used += 1
	if Net.bot:
		print("EQUIPLOG %.1f %d %s %.1f %.1f %.1f" % [Time.get_ticks_msec() / 1000.0, peer_id, kind, at.x, at.y, at.z])


## Host: walked over an equipment spot.
func server_give_equipment(kind: String) -> void:
	if not multiplayer.is_server() or not alive:
		return
	_set_equipment.rpc(kind)
	_fx_event.rpc("powerup", kind)
	if Net.bot:
		print("EQUIPGET %.1f %d %s" % [Time.get_ticks_msec() / 1000.0, peer_id, kind])
	Net.server_announce_to(peer_id, "%s!" % EquipmentScript.display_name(kind))


@rpc("any_peer", "call_local", "reliable")
func _set_equipment(kind: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	equipment = kind


## Everyone: a piece of equipment goes down in the world.
@rpc("any_peer", "call_local", "reliable")
func _spawn_equipment(kind: String, thing_name: String, at: Vector3, yaw: float, left: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not EquipmentScript.KINDS.has(kind) or _fx_root().has_node(thing_name):
		return
	EquipmentScript.make(_fx_root(), kind, thing_name, peer_id, at, yaw, left)


@rpc("any_peer", "call_local", "reliable")
func server_pickup(pickup_name: String, dual: bool = false) -> void:
	if not _sender_is_owner() or not alive:
		return
	var p: Node3D = null
	for node in get_tree().get_nodes_in_group("pickups"):
		if node.name == pickup_name:
			p = node
	if p == null or not p.available or p.global_position.distance_to(global_position) > 3.0:
		return
	if Net.is_gun_game():
		return  # Gun Game: only the ladder
	var m := -1
	var r := -1
	if p.has_method("is_drop"):  # a gun someone dropped: it has what they left in it
		m = int(p.mag)
		r = int(p.reserve)
	elif p.has_method("load_left"):  # a spot someone already stripped some rounds from
		var lr: Array = p.load_left()
		m = int(lr[0])
		r = int(lr[1])
	# Read the gun before taking it: taking a spot picks what comes back next and
	# shows that at once, so p.weapon_id afterwards is the NEXT gun (Joe 2026-12-20:
	# "picking up guns and different guns appearing in hands").
	var wid: String = p.weapon_id
	p.server_take()
	_give_weapon.rpc_id(owner_peer(), wid, dual, m, r)
	_fx_event.rpc("pick", wid)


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
func server_take_damage(amount: float, attacker: int, cause: Dictionary = {}) -> bool:
	if not multiplayer.is_server() or not alive:
		return false
	var atk: Node = Net.player_node(attacker)
	if Net.same_team(attacker, peer_id):
		return false  # no friendly fire in team modes
	if _protect_left > 0.0 and attacker != peer_id:
		return false  # just spawned
	if Net.has_mod("one_hit") and amount > 0.0:
		amount = 9999.0
	# Golden Frying Pan in hand: shots (not blasts or melee) from behind bounce off it.
	if weapons[active] == "pan" and attacker != peer_id and not cause.has("blast") \
			and not cause.get("melee", false) and cause.has("from"):
		var from_v: Vector3 = cause["from"] - global_position
		var facing := -global_transform.basis.z
		if Vector3(from_v.x, 0, from_v.z).normalized().dot(facing) < BACK_BLOCK:
			_fx_impact.rpc(global_position + Vector3.UP * 1.2 - facing * 0.4)
			return false
	# A bubble shield between us and whatever hurt us: nothing gets through, either way.
	if attacker != peer_id or cause.has("blast"):
		var src: Vector3 = cause.get("from", atk.global_position if atk else global_position)
		if EquipmentScript.bubble_blocks(get_tree(), src, global_position + Vector3.UP * 0.9) != null:
			return false
	if atk and atk != self and atk.damage_left > 0.0:
		amount *= DAMAGE_BOOST
	_since_damage = 0.0
	_recharging = false
	var had_shield := shield > 0.0
	var to_shield := minf(amount, shield)
	shield -= to_shield
	health -= amount - to_shield
	if had_shield and shield <= 0.0:
		_fx_shield.rpc("break")
	_vitals_dirty = true
	_vitals_timer = 0.0
	var now := Time.get_ticks_msec() / 1000.0
	if attacker != peer_id:
		_damagers[attacker] = now
		if Net.bot and not _ttk_first.has(attacker):
			_ttk_first[attacker] = [now, str(cause.get("w", "?"))]  # balance runs: time to kill
		Net.stats.add(attacker, "damage", int(round(amount)))
	var from: Vector3 = cause.get("from", atk.global_position if atk else global_position)
	_hurt.rpc_id(owner_peer(), from)
	var killed := health <= 0.0
	if attacker != peer_id:
		if not Net.is_ai(attacker) and Net.player_names.has(attacker):  # not a player who has left
			var kind := "flesh"
			if killed:
				kind = "kill"
			elif cause.get("head", false):
				kind = "head"
			elif had_shield and shield <= 0.0:
				kind = "shield_break"
			elif to_shield > 0.0:
				kind = "shield"
			_hitmarker.rpc_id(attacker, killed, kind)
	if killed:
		health = 0.0
		alive = false
		_died_at = now
		_sync_vitals.rpc(shield, health)
		# Killed by the map (water, molten steel, a cart...) soon after someone hurt
		# us: the kill goes to whoever hit us last, as if they knocked us in.
		if attacker == peer_id and Net.HAZARD_DEATHS.has(str(cause.get("w", ""))):
			var latest := now - HAZARD_CREDIT
			for id in _damagers.keys():
				if float(_damagers[id]) > latest and Net.player_names.has(id):
					latest = float(_damagers[id])
					attacker = id
			if attacker != peer_id:
				cause["pushed"] = true
		_set_dead.rpc(attacker, str(cause.get("w", "")))
		if Net.bot and _ttk_first.has(attacker):  # balance runs: first hit to kill, by that attacker
			print("TTKLOG %s %.2f %s %s" % [str(cause.get("w", "?")), now - float(_ttk_first[attacker][0]),
				str(_ttk_first[attacker][1]), "head" if cause.get("head", false) else "body"])
		_ttk_first.clear()
		var assists: Array = []
		for id in _damagers.keys():
			if id != attacker and now - float(_damagers[id]) < ASSIST_WINDOW:
				assists.append(id)
		_damagers.clear()
		if _pulled_by != 0 and now - _pulled_at < 2.5 and attacker == _pulled_by:
			cause["reeled"] = true
		_burn(0.0, 0, 0.0)
		Net.server_report_kill(attacker, peer_id, cause, assists)
		get_tree().create_timer(float(Net.settings.get("respawn_time", RESPAWN_TIME))).timeout.connect(_server_respawn)
	return true


## Host: set on fire (flamethrower). Burning hurts a little every quarter second.
func server_ignite(attacker: int, seconds: float, dps: float) -> void:
	if alive and multiplayer.is_server():
		_burn(seconds, attacker, dps)


func _burn(seconds: float, by: int, dps: float) -> void:
	_burn_by = by
	_burn_dps = dps
	if seconds == 0.0 or seconds - burn_left > 0.5:  # do not resend for every flame tick
		_sync_burn.rpc(seconds)


## Host: remember who harpooned us (for the "Reeled In" medal).
func server_mark_pulled(by: int) -> void:
	_pulled_by = by
	_pulled_at = Time.get_ticks_msec() / 1000.0


## Host to owner: you were harpooned; get dragged toward the shooter.
@rpc("any_peer", "call_local", "reliable")
func _pulled(toward: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	var to := toward - global_position
	_pull_dir = Vector3(to.x, 0, to.z).normalized()
	_pull_t = minf(PULL_TIME, maxf(0.0, Vector3(to.x, 0, to.z).length() - 2.0) / PULL_SPEED)


@rpc("any_peer", "call_local", "reliable")
func _sync_burn(seconds: float) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		burn_left = seconds


## Host: grenades from a pickup.
## Grenades and mines carried, all kinds together (at most Weapons.MAX_GRENADES).
func grenade_total() -> int:
	var t := 0
	for k in grenades.keys():
		t += int(grenades[k])
	return t


func server_give_grenades(kind: String, n: int) -> void:
	if multiplayer.is_server() and alive:
		_add_grenades.rpc_id(owner_peer(), kind, n)


@rpc("any_peer", "call_local", "reliable")
func _add_grenades(kind: String, n: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.GRENADES.has(kind):
		return
	var had := int(grenades.get(kind, 0))
	var room := Weapons.MAX_GRENADES - grenade_total()
	grenades[kind] = mini(had + mini(n, maxi(room, 0)), int(Weapons.GRENADES[kind]["max"]))
	grenade_count = grenade_total()
	if had == 0 and int(grenades.get(grenade_kind, 0)) == 0:
		grenade_kind = kind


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
	if (Net.bot or Net.play_logs) and alive and Net.match_running:  # playtest heatmaps: where everyone spends time
		_pos_log_t -= delta
		if _pos_log_t <= 0.0:
			_pos_log_t = 1.0
			print("POSLOG %.1f %d %.1f %.1f %.1f" % [Time.get_ticks_msec() / 1000.0, peer_id, global_position.x, global_position.y, global_position.z])
	_protect_left = maxf(_protect_left - delta, 0.0)
	if alive and burn_left > 0.0:
		_burn_acc += delta
		if _burn_acc >= 0.25:
			server_take_damage(_burn_dps * _burn_acc, _burn_by, {"w": "flamer", "burn": true,
				"from": global_position})
			_burn_acc = 0.0
	if alive and not get_tree().get_nodes_in_group("equipment_live").is_empty():
		var chest := global_position + Vector3.UP * 0.9
		if shield > 0.0 and EquipmentScript.drained_at(get_tree(), chest):
			shield = maxf(0.0, shield - EquipmentScript.DRAIN_RATE * delta)
			_since_damage = 0.0
			_recharging = false
			_vitals_dirty = true
			if shield <= 0.0:
				_fx_shield.rpc("break")
		elif EquipmentScript.regen_at(get_tree(), global_position):
			if shield < MAX_SHIELD:
				shield = minf(MAX_SHIELD, shield + EquipmentScript.REGEN_SHIELD * delta)
			elif health < MAX_HEALTH:
				health = minf(MAX_HEALTH, health + EquipmentScript.REGEN_HEALTH * delta)
			_vitals_dirty = true
	if alive:
		_since_damage += delta
		if _since_damage > SHIELD_DELAY:
			if shield < MAX_SHIELD:  # an overshield (above MAX_SHIELD) never recharges
				if not _recharging:
					_recharging = true
					_fx_shield.rpc("recharge")
				shield = minf(MAX_SHIELD, shield + SHIELD_RATE * delta)
				_vitals_dirty = true
				if shield >= MAX_SHIELD:
					_recharging = false
					_ttk_first.clear()
					_fx_shield.rpc("full")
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
	_set_equipment.rpc_id(id, equipment)
	for e in get_tree().get_nodes_in_group("equipment_live"):
		if e.thrower == peer_id and e.life > 0.2:
			_spawn_equipment.rpc_id(id, e.kind, String(e.name), e.global_position, e.rotation.y, e.life)
	if not alive:
		_set_dead.rpc_id(id)
	# Grenades and mines of ours already out in the world (a late joiner would
	# otherwise never see a mine that can still kill them).
	for g in get_tree().get_nodes_in_group("grenades"):
		if g.thrower != peer_id or g._done:
			continue
		_spawn_grenade.rpc_id(id, g.kind, String(g.name), g.global_position, g.linear_velocity)
		if g._fixed:
			var ride_id: int = g._ride.peer_id if g._ride and is_instance_valid(g._ride) else 0
			g._stick.rpc_id(id, ride_id, g._offset, g.global_position)


func _server_respawn() -> void:
	if not is_inside_tree():
		return
	shield = MAX_SHIELD
	health = MAX_HEALTH
	alive = true
	_protect_left = SPAWN_PROTECT
	_since_damage = 99.0
	_damagers.clear()
	camo_left = 0.0
	speed_left = 0.0
	damage_left = 0.0
	_sync_powerups.rpc(0.0, 0.0, 0.0)
	if equipment != "":
		_set_equipment.rpc("")   # equipment is lost when you die
	if Net.bot and OS.has_environment("EQUIP_TEST"):   # testing: everyone spawns with a random piece
		_set_equipment.rpc(EquipmentScript.ORDER.pick_random())
	var main := get_tree().current_scene
	var pos: Vector3 = main.pick_spawn_point(peer_id) if main.has_method("pick_spawn_point") else Vector3(0, 2, 0)
	_respawn.rpc(pos)
	_sync_vitals.rpc(shield, health)


@rpc("any_peer", "call_local", "reliable")
func _sync_vitals(s: float, h: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var lost := (shield + health) - (s + h)
	if lost > 0.5 and alive and h > 0.0 and is_local_human() and (bot == null or bot.get_script() != BotScript):
		var nudge := recoil.flinch(lost, s > 0.0)   # flinch when shot (scripts/recoil.gd)
		head.rotation.x = clampf(head.rotation.x + deg_to_rad(nudge.x), deg_to_rad(-89), deg_to_rad(89))
		rotate_y(-deg_to_rad(nudge.y))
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
	if multiplayer.get_remote_sender_id() == 1 and not ai:
		Net.damage_taken.emit(from)


@rpc("any_peer", "call_local", "reliable")
func _set_dead(killer: int = 0, how: String = "") -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	alive = false
	killed_by = killer
	killed_with = how
	dead_at = Time.get_ticks_msec() / 1000.0
	if is_local_human():
		_start_killcam()
		Pad.rumble(0.7, 1.0, 0.45)
	if is_multiplayer_authority():
		_drop_gun_on_death()
	visible = false
	collision_layer = 0
	Net.player_died.emit(peer_id)
	if is_multiplayer_authority():
		_set_zoom(false)
		crouching = false
		_slide_t = 0.0
		_pull_t = 0.0
		_set_left("")
		_burst_left = 0
		charge = 0.0
		_spin = 0.0


@rpc("any_peer", "call_local", "reliable")
func _respawn(pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	alive = true
	global_position = pos  # every peer, so no "ghost" is left at the death spot
	recoil.clear()
	_snaps.clear()
	net_pos = position
	collision_layer = 2
	visible = true
	_last_step_pos = pos
	Net.player_spawned.emit(peer_id)
	if (Net.bot or Net.play_logs) and multiplayer.is_server():  # playtest logs: spawn kills and spawn camps
		print("SPAWNLOG %.1f %d %.1f %.1f %.1f" % [Time.get_ticks_msec() / 1000.0, peer_id, pos.x, pos.y, pos.z])
	if is_local_human():
		_end_killcam()
	if is_multiplayer_authority():
		velocity = Vector3.ZERO
		head.rotation.x = 0.0
		rotation.y = spawn_yaw(pos)
		_reload_left = 0.0
		stamina = STAMINA_MAX
		for id in Weapons.DATA.keys():
			var d := Weapons.def(id)
			ammo[id] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
		_spawn_loadout()


@rpc("any_peer", "call_local", "reliable")
func _give_weapon(wid: String, dual: bool = false, mag: int = -1, reserve: int = -1) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.has(wid):
		return
	var d := Weapons.def(wid)
	var dropped := mag >= 0  # from a dropped gun: only what was left in it
	if dual and can_dual(wid):
		_set_left(wid)
		if dropped:
			left_ammo = {"mag": mag, "reserve": reserve}
		pickups_taken += 1
		return
	if wid in weapons:
		if dropped:
			_add_rounds(wid, mag + reserve)
		else:
			var st: Dictionary = ammo[wid]
			st["reserve"] = int(d["reserve"])
			st["mag"] = int(d["mag"])
		return
	weapons[active] = wid
	ammo[wid] = {"mag": mag, "reserve": reserve} if dropped else {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	_reload_left = 0.0
	_swap_t = SWAP_TIME
	pickups_taken += 1
	_set_zoom(false)
	_update_gun_look()
	_show_gun.rpc(wid)


## Gun Game (host -> owner): put the new ladder weapon in both hands' slots, fully loaded.
@rpc("any_peer", "call_local", "reliable")
func _gg_weapon(wid: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.has(wid):
		return
	var d := Weapons.def(wid)
	weapons.assign([wid, wid])
	active = 0
	_set_left("")
	ammo[wid] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	_reload_left = 0.0
	_swap_t = SWAP_TIME
	_set_zoom(false)
	_update_gun_look()
	_show_gun.rpc(wid)


# ---------------------------------------------------------------- effects

@rpc("any_peer", "call_local", "reliable")
func _hitmarker(kill: bool, kind: String = "") -> void:
	if multiplayer.get_remote_sender_id() == 1:
		Net.hit_confirmed.emit()
		if kind != "":
			Net.hit_landed.emit(kind)
		if kill:
			Net.kill_confirmed.emit()


## Everyone: this player's shield popped ("break"), started refilling
## ("recharge") or is full again ("full").
@rpc("any_peer", "call_local", "reliable")
func _fx_shield(kind: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	match kind:
		"break":
			Net.shield_broken.emit(peer_id)
			_shield_flash(global_position + Vector3.UP * body_height() * 0.6, true)
		"recharge":
			Net.shield_recharging.emit(peer_id)
			var lk := get_node_or_null("Look")
			if lk and lk.has_method("shield_refill"):
				lk.shield_refill()
		"full":
			Net.shield_full.emit(peer_id)


## A blue shimmer over the body when shots hit a shield; a bigger burst when it pops.
func _shield_flash(at: Vector3, burst := false) -> void:
	if not is_inside_tree():
		return
	var gold := shield > MAX_SHIELD
	var col := Color(1.0, 0.8, 0.3) if gold else Color(0.45, 0.8, 1.0)
	var lk := get_node_or_null("Look")
	if lk and lk.has_method("shield_hit") and lk.shield_hit(at, burst, gold):
		_shield_spark(at, col, burst)   # the shimmer runs over the fighter's own body
		return
	var shell := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.5
	cm.height = body_height() + 0.15
	cm.radial_segments = 12
	cm.rings = 4
	shell.mesh = cm
	var m := _flat(Color(col.r, col.g, col.b, 0.55 if burst else 0.3), true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.material_override = m
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	shell.position = Vector3.UP * (body_height() * 0.5)
	var tw := shell.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.35 if burst else 0.15)
	if burst:
		tw.parallel().tween_property(shell, "scale", Vector3.ONE * 1.35, 0.35)
	tw.tween_callback(shell.queue_free)
	_shield_spark(at, col, burst)


func _shield_spark(at: Vector3, col: Color, burst: bool) -> void:
	var spark := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35 if burst else 0.1
	sm.height = sm.radius * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	spark.mesh = sm
	spark.material_override = _flat(col.lightened(0.4), true)
	_fx_root().add_child(spark)
	spark.global_position = at
	get_tree().create_timer(0.07 if not burst else 0.12).timeout.connect(spark.queue_free)


## Everyone: a shot went off (sound hook, and camo flickers).
@rpc("any_peer", "call_local", "unreliable")
func _fx_fired(wid: String) -> void:
	if multiplayer.get_remote_sender_id() != 1 or _predicts_fx():
		return  # the shooter already showed it
	_reveal_t = 0.8
	Net.weapon_fired.emit(peer_id, wid)
	_muzzle_flash(false, wid)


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


## Owner: weapons and grenades you spawn with (custom game start pack).
func _spawn_loadout() -> void:
	var pack: Dictionary = Net.start_pack_of(peer_id)
	weapons.assign(pack["weapons"])
	active = 0
	_set_left("")
	if pack.get("dual", false) and Weapons.is_dual(weapons[0]):
		_set_left(weapons[0])
	_reset_grenades()
	_apply_test_loadout()
	_update_gun_look()
	_show_gun.rpc(weapons[active])


## Testing only (--loadout=random or a weapon id): spawn with that weapon and some of every grenade.
func _apply_test_loadout() -> void:
	if Net.test_loadout == "":
		return
	var pick := Net.test_loadout
	if not Weapons.has(pick):
		pick = str(Weapons.DATA.keys().filter(func(w) -> bool: return w not in ["rifle", "pistol"]).pick_random())
	weapons = [pick, "rifle"]
	active = 0
	if Net.bot:
		print("LOADOUT %.1f %d %s" % [Time.get_ticks_msec() / 1000.0, peer_id, pick])
	for k in Weapons.GRENADES.keys():
		grenades[k] = 1  # one of each: 4 in all
	grenade_count = grenade_total()
	_update_gun_look()


func _reset_grenades() -> void:
	for k in Weapons.GRENADES.keys():
		grenades[k] = int(Weapons.GRENADES[k]["start"])
	grenades["frag"] = mini(int(Net.settings.get("start_grenades", grenades["frag"])), Weapons.MAX_GRENADES)
	if Net.grenades_off():
		grenades["frag"] = 0
	grenade_kind = "frag"
	grenade_count = grenade_total()


## Everyone: a rocket or crossbow bolt. thing_name is the same on every peer.
@rpc("any_peer", "call_local", "reliable")
func _spawn_projectile(wid: String, thing_name: String, pos: Vector3, vel: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not Weapons.has(wid):
		return
	if _fx_root().has_node(thing_name):
		return  # our own shot, already flying here since we fired it
	_make_projectile(wid, thing_name, pos, vel)


func _make_projectile(wid: String, thing_name: String, pos: Vector3, vel: Vector3) -> void:
	var r := ProjectileScript.new()
	r.name = thing_name
	r.wid = wid
	r.shooter = peer_id
	r.shooter_rid = get_rid()
	r.velocity = vel
	r.position = pos
	_fx_root().add_child(r)


## Everyone: railgun beam from the gun to where it stopped.
@rpc("any_peer", "call_local", "reliable")
func _fx_beam(end: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var start := head.global_transform * Vector3(0.26, -0.2, -0.75)
	var length := start.distance_to(end)
	if length < 0.1:
		return
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.08, length)
	beam.mesh = bm
	beam.material_override = _flat(Color(0.4, 0.85, 1.0), true)
	_fx_root().add_child(beam)
	beam.global_transform = Transform3D(Basis.looking_at((end - start).normalized(), Vector3.UP), (start + end) * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(beam, "scale", Vector3(0.1, 0.1, 1.0), 0.35)
	tw.tween_callback(beam.queue_free)


## Everyone: a puff of flame along a flamethrower shot.
@rpc("any_peer", "call_local", "unreliable")
func _fx_flame(end: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	# Rolling fire (the rendered fireball flipbook) that pours out of the nozzle,
	# swells and turns to smoke; it used to be one flat orange ball (Joe, 2026-12-20).
	var start := head.global_transform * Vector3(0.26, -0.2, -0.9)
	var to := end - start
	var dist := maxf(to.length(), 0.5)
	var dir := to / dist
	# a jet of fire along the whole shot, small at the nozzle and swelling with distance
	var pts := PackedVector3Array()
	for k in 7:
		var t := pow((k + randf() * 0.6) / 7.0, 1.3)
		pts.append(to * t)
	var p := FlameTex.burst(_fx_root(), start, FlameTex.quad(0.5), FlameTex.flipbook_mat("fireball"), 7, 0.34)
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = pts
	p.direction = dir
	p.spread = 10.0
	p.initial_velocity_min = dist * 0.8
	p.initial_velocity_max = dist * 1.6
	p.damping_min = dist * 2.0
	p.damping_max = dist * 3.0
	p.gravity = Vector3(0, 2.5, 0)   # flames lick upward as they slow
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.anim_speed_min = 1.0
	p.anim_speed_max = 1.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.scale_amount_curve = FlameTex.curve([[0.0, 0.5], [0.4, 1.4], [1.0, 2.0]])
	p.color_ramp = FlameTex.ramp([[0.0, Color(1.0, 0.95, 0.75, 1.0)], [0.3, Color(1.0, 0.62, 0.22, 0.95)],
			[0.7, Color(0.8, 0.28, 0.08, 0.6)], [1.0, Color(0.15, 0.12, 0.1, 0.0)]])
	# a bright tongue right at the nozzle, so the jet visibly leaves the gun
	var tg := FlameTex.burst(_fx_root(), start, FlameTex.quad(0.35), FlameTex.particle_mat(FlameTex.fire(5), false, true), 3, 0.14)
	tg.local_coords = false
	tg.direction = dir
	tg.spread = 6.0
	tg.initial_velocity_min = dist * 2.0
	tg.initial_velocity_max = dist * 3.0
	tg.scale_amount_curve = FlameTex.curve([[0.0, 0.6], [1.0, 1.8]])
	tg.color_ramp = FlameTex.ramp([[0.0, Color(0.7, 0.8, 1.0, 0.9)], [0.3, Color(1.0, 0.8, 0.4, 0.9)], [1.0, Color(1.0, 0.4, 0.1, 0.0)]])
	if randf() < 0.35:   # a little dark smoke off the tail
		var sm := FlameTex.burst(_fx_root(), end.lerp(start, 0.3), FlameTex.quad(0.8), FlameTex.flipbook_mat("smoke", true), 1, 0.9)
		sm.gravity = Vector3(0, 1.2, 0)
		sm.anim_speed_min = 1.0
		sm.anim_speed_max = 1.0
		sm.scale_amount_curve = FlameTex.curve([[0.0, 0.6], [1.0, 1.8]])
		sm.color_ramp = FlameTex.ramp([[0.0, Color(0.3, 0.27, 0.25, 0.0)], [0.25, Color(0.3, 0.27, 0.25, 0.45)], [1.0, Color(0.3, 0.27, 0.25, 0.0)]])
	# a warm flicker on nearby walls, one light per flamer, reused
	var lt: OmniLight3D = get_node_or_null("FlameLight")
	if lt == null:
		lt = OmniLight3D.new()
		lt.name = "FlameLight"
		lt.light_color = Color(1.0, 0.55, 0.2)
		lt.omni_range = 6.0
		lt.shadow_enabled = false
		add_child(lt)
	lt.global_position = start.lerp(end, 0.45)
	lt.light_energy = randf_range(1.0, 1.5)
	lt.visible = true
	lt.set_meta("off_at", Time.get_ticks_msec() + 120)


@rpc("any_peer", "call_local", "unreliable")
func _fx_shot(end: Vector3, impact: bool, from_gun := true) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if from_gun and _predicts_fx():
		return  # the shooter drew it already
	_draw_tracer(end, impact)


## A bullet trail from the gun to where the shot landed, and blood or dust there.
func _draw_tracer(end: Vector3, impact: bool) -> void:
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
		var surface := "world"
		var hit_p: Node = _player_at(end)
		if hit_p and hit_p.shield > 0.0:
			surface = "shield"
			hit_p._shield_flash(end)  # shields shimmer instead of bleeding
		elif Net.has_mod("paintball"):   # paint instead of blood and bullet holes
			PaintFx.hit(self, start, end, COLORS[Net.slot_of(peer_id) % COLORS.size()])
		else:
			if hit_p:
				surface = "flesh"
			Look.hit_fx(self, start, end)  # blood on players, holes and sparks on walls
			if not hit_p and not _old_feel:
				surface = SurfaceFx.last_kind   # stone, metal, wood, sand, cloth or glass: its own sound
		Net.bullet_impact.emit(end, surface)


## The player whose body this point is on, if any.
func _player_at(at: Vector3) -> Node:
	for other in get_tree().get_nodes_in_group("players"):
		var base: Vector3 = other.global_position
		if Vector2(at.x - base.x, at.z - base.z).length() < 0.65 and at.y > base.y - 0.1 and at.y < base.y + 2.1:
			return other
	return null



@rpc("any_peer", "call_local", "reliable")
func _spawn_grenade(kind: String, thing_name: String, pos: Vector3, vel: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not GrenadeScript.KINDS.has(kind):
		return
	if _fx_root().has_node(thing_name):
		return  # our own throw, already in the air here
	_make_grenade(kind, thing_name, pos, vel)


func _make_grenade(kind: String, thing_name: String, pos: Vector3, vel: Vector3) -> void:
	var g := GrenadeScript.new()
	g.name = thing_name
	g.kind = kind
	g.thrower = peer_id
	g.thrown_from = pos
	_fx_root().add_child(g)
	g.global_position = pos
	g.linear_velocity = vel


## Taunts, in the order the emote key cycles through them.
const EMOTES := ["wave", "shrug", "bow", "fistpump"]
var _emote_i := -1


## Everyone: this player taunts (their body plays the move; others see it).
@rpc("any_peer", "call_local", "reliable")
func _fx_emote(move: String) -> void:
	if multiplayer.get_remote_sender_id() != owner_peer() or not move in EMOTES:
		return
	Net.emoted.emit(peer_id, move)


## Everyone: the gun jabs forward so a melee is visible.
@rpc("any_peer", "call_local", "reliable")
func _fx_melee() -> void:
	if multiplayer.get_remote_sender_id() != owner_peer():
		return
	Net.melee_swung.emit(peer_id)
	if is_local_human():
		_melee_t = MELEE_ANIM  # the jab is drawn by _update_viewmodel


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



## First spawn of the match: face open space (see spawn_yaw). Waits a few physics
## frames first: the map's CSG blocks get their collision a frame or more after
## they're added, and rays cast before that see open space everywhere, so you
## could start the match nose to a wall (Joe, 2026-12-21). Not if you've turned.
func _face_open_space() -> void:
	var start := rotation.y
	for i in 10:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	if absf(angle_difference(rotation.y, start)) < 0.001:
		rotation.y = spawn_yaw(global_position)


## The way to face after spawning at pos: towards open space and the middle of the
## map, never into a wall (Joe 2026-12-20: "often you respawn facing walls").
## Looks 16 ways at eye height; each scores its clear distance (up to 25 m) plus a
## pull towards the map's centre, where the fighting is.
func spawn_yaw(pos: Vector3) -> float:
	if not is_inside_tree():
		return rotation.y
	var space := get_world_3d().direct_space_state
	var eye := pos + Vector3.UP * EYE_HEIGHT
	var to_mid := Vector3(-pos.x, 0.0, -pos.z)
	to_mid = to_mid.normalized() if to_mid.length() > 1.0 else Vector3.ZERO
	var best := rotation.y
	var best_score := -INF
	for i in 16:
		var yaw := TAU * i / 16.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * 25.0, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		var clear := 25.0 if hit.is_empty() else eye.distance_to(hit["position"])
		var score := clear + 6.0 * dir.dot(to_mid)
		if clear < 3.0:
			score -= 20.0   # a wall right in your face: never
		if score > best_score:
			best_score = score
			best = yaw
	return best
