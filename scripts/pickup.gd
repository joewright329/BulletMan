extends Node3D

const Weapons := preload("res://scripts/weapons.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const PadKit := preload("res://scripts/art/pad_kit.gd")
## A weapon on a fixed spot that comes back RESPAWN seconds after it is taken.
## Players press E nearby; the host decides who gets it.
## Power weapons (see weapons.gd) also show a respawn countdown on everyone's HUD.
## A spot can have a pool of weapons: each time it comes back, the host picks one
## at random (never the same twice in a row), so every match plays a bit differently.
## Like Halo: walk over it while you carry the same gun and you strip its rounds
## (up to what you can carry). The gun stays on its spot with what is left, and
## only goes (and starts its respawn timer) once it has nothing left.

var weapon_id := "shotgun"
var pool: Array = []    # weapon ids this spot can hold
var respawn := 25.0
var available := true
var ready_at := 0.0     # seconds (Time.get_ticks_msec / 1000) when it comes back, on every peer
var _gen := 0           # bumped on every respawn (and a new match)
## Host: taken and waiting to come back. Checked against the same clock as the HUD
## countdown (seconds_left), so the countdown and the respawn can never disagree
## (bot test round 3: a game timer fell behind the wall clock and the HUD sat on 0:00).
var _waiting := false
var _mesh: Node3D        # holds the floating gun model
var _pad: Node3D         # the stand and its light (scripts/art/pad_kit.gd)
var _glow: OmniLight3D
var _shown := ""
var _label: Label3D
const WALK_OVER := 1.3      # metres: walking this close takes the ammo (same as a dropped gun)
## Host: rounds still in the gun on the spot, -1 = a full load (mag + reserve).
var rounds := -1
## Floating name over the pickup. Off: Joe wants no words on the maps (2026-12-18);
## the HUD still shows the pick-up prompt and power weapon countdowns.
const SHOW_NAME := false
const GLOW := 0.9


func setup(id: String, weapon_or_pool: Variant, respawn_time: float) -> void:
	name = id
	pool = weapon_or_pool if weapon_or_pool is Array else [weapon_or_pool]
	pool = preload("res://scripts/loadout.gd").for_map(pool)   # this map's own weapons
	weapon_id = str(pool[0])
	respawn = respawn_time
	add_to_group("pickups")
	var top := 0.35
	_pad = PadKit.new()
	add_child(_pad)
	_pad.setup(0.65, top, 0.4)
	_mesh = Node3D.new()
	_mesh.position.y = top + 0.4
	add_child(_mesh)
	_glow = OmniLight3D.new()
	# Over the gun, so it lights the gun and the stand rather than a disc of floor.
	_glow.omni_range = 2.2
	_glow.light_energy = GLOW
	_glow.light_specular = 0.6
	_glow.position.y = top + 0.95
	add_child(_glow)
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
	_label.text = display_name()
	var tier: Color = PadKit.TIER_POWER if is_power() else PadKit.TIER_NORMAL
	_glow.light_color = tier.lerp(Color.WHITE, 0.5)
	_pad.set_tint(tier, 0.8 if is_power() else 0.55)
	if _shown == weapon_id:
		return
	_shown = weapon_id
	for c in _mesh.get_children():
		c.queue_free()
	# The real gun, centred over the stand (grip is at the model's origin).
	var gun: Node3D = Guns.build(weapon_id)
	var bb := AABB()
	var first := true
	for c in gun.get_children():
		if c is MeshInstance3D:
			var b: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()
			bb = b if first else bb.merge(b)
			first = false
	gun.position = -bb.get_center()
	gun.scale = Vector3.ONE * 1.3   # a touch bigger than in hand, so it reads across the map
	gun.position *= 1.3
	_mesh.add_child(gun)
	PadKit.highlight(gun, tier.lerp(Color.WHITE, 0.4), 0.42)


## Host: the next weapon from the pool, not the same as the last one.
func _pick_next() -> String:
	if pool.size() <= 1:
		return weapon_id
	var choices := pool.filter(func(w) -> bool: return w != weapon_id)
	return str(choices.pick_random())


func _process(delta: float) -> void:
	if _waiting and seconds_left() <= 0.0 and multiplayer.is_server():
		server_spawn_now()
	visible = not Net.is_gun_game()  # Gun Game: no weapons lying about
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


## Host: rounds the gun on the spot still holds.
func rounds_left() -> int:
	if rounds >= 0:
		return rounds
	var d := Weapons.def(weapon_id)
	return int(d["mag"]) + int(d["reserve"])


## Host: hand over up to `n` rounds to someone who carries this gun. Returns how many.
## When the spot is stripped bare it is taken, so its respawn timer starts.
func server_give_rounds(n: int) -> int:
	if not multiplayer.is_server() or not available or Net.is_gun_game() \
			or Weapons.unlimited(weapon_id) or Weapons.is_melee(weapon_id):
		return 0
	var left := rounds_left()
	var take := mini(n, left)
	rounds = left - take
	if rounds <= 0:
		server_take()
	return take


## Host: what pressing E on it hands over, as [mag, reserve]; [-1, -1] = a full load.
func load_left() -> Array:
	if rounds < 0:
		return [-1, -1]
	var m := mini(rounds, int(Weapons.def(weapon_id)["mag"]))
	return [m, rounds - m]


## Host only.
func server_take() -> void:
	if not multiplayer.is_server() or not available:
		return
	rounds = -1
	# Pick what comes back now, so the countdown can say what it will be.
	set_available.rpc(false, respawn, _pick_next())
	_waiting = true  # comes back when seconds_left() runs out (checked every frame)


## Host only: put it back right away (respawn timer ran out, or a new match).
func server_spawn_now() -> void:
	if not multiplayer.is_server():
		return
	_gen += 1
	_waiting = false
	rounds = -1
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
	_pad.set_live(v)
	_glow.light_energy = GLOW if v else 0.0
	_label.visible = v and SHOW_NAME
