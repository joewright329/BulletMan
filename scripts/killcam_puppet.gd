extends Node3D
## A stand-in fighter for killcam replays (killcam_replay.gd). It offers the same
## parts and fields player_look.gd reads from a real player (body_mesh, head,
## gun_mesh, weapons, alive, crouching...), so the replay wears the very same
## look as the match: the same fighter, colour, hat and battle grime, the gun in
## their hands (hand IK), the same walk, run, crouch and slide moves, and the
## death fall at the end. The replay sets its fields from the recording each frame.

const Look := preload("res://scripts/art/player_look.gd")
const EYE_HEIGHT := 1.6
const CROUCH_EYE := 1.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2

var peer_id := 0          # not the real id: the live game's signals must not move a stand-in
var real_id := 0
var alive := true
var crouching := false
var sprinting := false
var velocity := Vector3.ZERO
var weapons: Array = [""]
var active := 0
var head: Node3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var left_gun_mesh: MeshInstance3D
var look: Node
var _floor := true
var _h := STAND_HEIGHT
var _crouch_amt := 0.0


## id: the player this stands in for. Dresses as that player's live look does.
func setup(id: int, char_id: String, color: Color, hat: String, dirt: float) -> void:
	real_id = id
	peer_id = -100000 - id
	set_meta("character", char_id)
	set_meta("hat", hat if hat != "" else "none")
	body_mesh = MeshInstance3D.new()
	body_mesh.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	body_mesh.material_override = mat
	add_child(body_mesh)
	visor = MeshInstance3D.new()
	add_child(visor)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_HEIGHT
	add_child(head)
	gun_mesh = MeshInstance3D.new()
	gun_mesh.position = Vector3(0.22, -0.2, -0.42)
	head.add_child(gun_mesh)
	left_gun_mesh = MeshInstance3D.new()
	left_gun_mesh.visible = false
	head.add_child(left_gun_mesh)
	look = Look.attach(self)
	look.set_process(false)   # the replay moves it, at replay speed
	look.set("_dirt", dirt)


func is_on_floor() -> bool:
	return _floor


func body_height() -> float:
	return _h


func is_local_human() -> bool:
	return false


## One recorded moment (replay_recorder.gd sample()); dt = replay time since the last.
func pose(s: Dictionary, dt: float) -> void:
	global_position = s["pos"]
	rotation = Vector3(0, float(s["yaw"]), 0)
	head.rotation.x = float(s["pitch"])
	crouching = bool(s.get("crouch", false))
	sprinting = bool(s.get("sprint", false))
	_floor = bool(s.get("floor", true))
	_h = float(s.get("h", STAND_HEIGHT))
	var wid := str(s.get("wid", ""))
	if wid != str(weapons[0]):
		weapons = [wid]
	# Crouch looks, as player.gd does them.
	_crouch_amt = move_toward(_crouch_amt, 1.0 if crouching else 0.0, dt * 8.0)
	var c := _crouch_amt
	head.position.y = lerpf(EYE_HEIGHT, CROUCH_EYE, c)
	var squash := lerpf(1.0, CROUCH_HEIGHT / STAND_HEIGHT, c)
	body_mesh.scale.y = squash
	body_mesh.position.y = 0.9 * squash
	body_mesh.transparency = float(s.get("camo", 0.0))
	gun_mesh.transparency = body_mesh.transparency


## Moves the look on by dt (replay time, so slow motion slows the moves too).
func step(dt: float) -> void:
	if look and dt > 0.0:
		look._process(dt)
