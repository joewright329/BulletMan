extends Node3D
## A gun dropped where a player died, with whatever ammo was left in it.
## There are no ammo packs: this (and the weapon spots) is where ammo comes from.
## Press E to take it like any pickup. If you already carry the same gun, just
## walk over it to take its rounds. Gone after LIFETIME seconds.
## Joins the "pickups" group, so the HUD prompt, bots and E all treat it like one.

const Weapons := preload("res://scripts/weapons.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const PadKit := preload("res://scripts/art/pad_kit.gd")
const LIFETIME := 25.0
const WALK_OVER := 1.3      # metres: walking this close takes the ammo

var weapon_id := "rifle"
var mag := 0
var reserve := 0
var available := true
var respawn := 0.0
var _born := 0.0
var _model: Node3D


func setup(id: String, wid: String, m: int, r: int, at: Vector3) -> void:
	name = id
	weapon_id = wid
	mag = m
	reserve = r
	position = at
	add_to_group("pickups")
	add_to_group("drops")


func _ready() -> void:
	_born = Time.get_ticks_msec() / 1000.0
	_model = Guns.build(weapon_id)
	if _model:
		_model.position = Vector3(0, 0.25, 0)
		_model.rotation_degrees = Vector3(0, randf() * 360.0, 90)
		add_child(_model)
		PadKit.highlight(_model, PadKit.TIER_POWER if is_power() else PadKit.TIER_NORMAL, 0.45)
	var glow := OmniLight3D.new()
	glow.light_color = (PadKit.TIER_POWER if is_power() else PadKit.TIER_NORMAL).lerp(Color.WHITE, 0.5)
	glow.light_energy = 0.6
	glow.omni_range = 1.6
	glow.position.y = 0.4
	add_child(glow)


func _process(_delta: float) -> void:
	var age := Time.get_ticks_msec() / 1000.0 - _born
	if _model:
		_model.position.y = 0.25 + sin(age * 3.0) * 0.05
		_model.visible = age < LIFETIME - 5.0 or fmod(age, 0.4) < 0.25  # blinks before it goes
	if multiplayer.is_server() and age > LIFETIME:
		_server_remove()


## Host: hand over up to `n` rounds (to someone who carries this gun). Returns how many.
func server_give_rounds(n: int) -> int:
	if not available or Weapons.unlimited(weapon_id) or Weapons.is_melee(weapon_id):
		return 0
	var take := mini(n, mag + reserve)
	var from_mag := mini(take, mag)
	mag -= from_mag
	reserve -= take - from_mag
	if mag + reserve <= 0:
		_server_remove()
	return take


# The same calls as a weapon spot (pickup.gd), so everything treats it alike.
func is_power() -> bool:
	return Weapons.is_power(weapon_id)


func display_name() -> String:
	return str(Weapons.def(weapon_id)["name"])


func seconds_left() -> float:
	return 0.0


func is_drop() -> bool:
	return true


## Host: someone pressed E on it.
func server_take() -> void:
	if available:
		_server_remove()


## A new match: the floor is cleared.
func server_spawn_now() -> void:
	_server_remove()


func server_send_state_to(_id: int) -> void:
	pass


func _server_remove() -> void:
	if not available:
		return
	available = false
	_remove.rpc()


@rpc("authority", "call_local", "reliable")
func _remove() -> void:
	available = false
	queue_free()
