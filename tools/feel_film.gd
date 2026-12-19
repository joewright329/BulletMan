extends Node
## Dev helper: films the gun feel (recoil patterns, camera kick, surface hits, a barrel,
## a headshot and a melee kill with the hit pause). Record with Movie Maker:
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 960x540 --fixed-fps 30 --write-movie /tmp/feel.avi -- --map=steel_mill --feel-film [--old-feel]
## --old-feel films the same thing with the old feel, for a before/after.

const Weapons := preload("res://scripts/weapons.gd")
const PlayerScript := preload("res://scripts/player.gd")
const FpAnim := preload("res://tools/fp_anim.gd")

var main: Node
var me: Node
var drv: Node
var dummy: Node
var stand := Vector3.ZERO
var target := Vector3.ZERO   # the barrel we face
var wall := Vector3.ZERO     # a spot on the wall beside it to shoot at


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _mark(what: String) -> void:
	print("SEG %s %d" % [what, Engine.get_frames_drawn()])


func _run() -> void:
	await _wait(0.3)
	main._on_host()
	await _wait(1.0)
	if main.has_method("start_match"):
		main.start_match()
		await _wait(4.5)
	me = main.players.get_node_or_null("1")
	if me == null:
		print("FEEL FILM: no player")
		get_tree().quit(1)
		return
	drv = FpAnim.Driver.new()
	me.add_child(drv)
	me.bot = drv
	dummy = PlayerScript.new()
	dummy.setup(2)
	main.players.add_child(dummy)
	dummy.set_multiplayer_authority(1)
	await _wait(0.3)
	_pick_spot()
	for w in ["rifle", "smg", "shotgun", "revolver", "sniper"]:
		await _gun(w)
	if not OS.get_cmdline_user_args().has("--old-feel"):
		await _barrel()
	await _headshot()
	await _melee()
	_mark("end")
	await _wait(0.3)
	get_tree().quit()


## Stand in front of a barrel, facing it, with a wall behind it to shoot at.
func _pick_spot() -> void:
	var br := main.get_node_or_null("World/Map/Breakables")
	if br == null:
		br = get_tree().get_first_node_in_group("breakables")
	var space: PhysicsDirectSpaceState3D = me.get_world_3d().direct_space_state
	var pick := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--barrel="):
			pick = a.substr(9)
	var items: Array = br.items.filter(func(it): return it["kind"] == "barrel") if br else []
	var it: Dictionary = items[int(pick)] if pick != "" and int(pick) < items.size() else (items[0] if not items.is_empty() else {})
	if it.is_empty():
		stand = Vector3(0, 0.3, 0)
		target = Vector3(0, 1, -8)
		wall = target
		return
	target = (it["body"] as Node3D).global_position + Vector3.UP * 0.5
	var away := Vector3.ZERO
	for k in 16:
		var d := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
		var q := PhysicsRayQueryParameters3D.create(target, target + d * 7.0, 1)
		q.exclude = [(it["body"] as CollisionObject3D).get_rid()]
		if space.intersect_ray(q).is_empty():
			away += d
	away = away.normalized()
	stand = target + away * 6.5
	stand.y = (it["body"] as Node3D).global_position.y + 0.3
	var side := away.cross(Vector3.UP)
	wall = target - away * 0.6 + side * 2.2 + Vector3.UP * 0.6


func _place() -> void:
	me._protect_left = 0.0
	me.global_position = stand
	me.velocity = Vector3.ZERO
	_aim(wall)


func _aim(at: Vector3) -> void:
	var eye: Vector3 = me.camera.global_position
	var d := (at - eye).normalized()
	me.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	me.head.rotation = Vector3(asin(clampf(d.y, -1, 1)), 0, 0)


func _give(wid: String) -> void:
	var ws: Array[String] = [wid, "pistol" if wid != "pistol" else "smg"]
	me.weapons = ws
	for w in me.weapons:
		var wd := Weapons.def(w)
		me.ammo[w] = {"mag": int(wd["mag"]), "reserve": int(wd["reserve"])}
	me._switch_to(0)


func _gun(wid: String) -> void:
	var d := Weapons.def(wid)
	_give(wid)
	_place()
	await _wait(0.9)
	_mark("fire_" + wid)
	if bool(d.get("auto", false)):
		drv.hold["fire"] = true
		await _wait(1.6)
		drv.hold.erase("fire")
		await _wait(0.9)   # let go: the aim settles back
	else:
		for i in 3:
			drv.once["fire"] = true
			await _wait(maxf(1.0 / float(d.get("rate", 2.0)), 0.3) + 0.15)
		await _wait(0.6)


func _barrel() -> void:
	_give("rifle")
	_place()
	_aim(target)
	await _wait(0.7)
	_mark("barrel")
	drv.hold["fire"] = true
	await _wait(1.2)
	drv.hold.erase("fire")
	await _wait(2.6)
	var br := get_tree().get_first_node_in_group("breakables")
	if br:
		print("FILM barrels alive: ", br.items.filter(func(it): return it["alive"]).size(), "/", br.items.size())


func _dummy_at(at: Vector3, low: bool) -> void:
	if not dummy.alive:
		await _wait(3.3)
	dummy._server_respawn()
	await _wait(0.1)
	dummy._protect_left = 0.0
	dummy.global_position = at
	var d: Vector3 = (stand - at) * Vector3(1, 0, 1)
	dummy.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	dummy.shield = 0.0
	if low:
		dummy.health = 20.0
	await _wait(0.2)


func _headshot() -> void:
	_give("sniper")
	_place()
	var at := stand + (wall - stand).normalized() * Vector3(1, 0, 1) * 7.0
	at.y = stand.y - 0.3
	await _dummy_at(at, false)
	_aim(dummy.global_position + Vector3.UP * (dummy.body_height() - 0.15))
	await _wait(0.6)
	_mark("headshot")
	var was: bool = dummy.alive
	drv.once["fire"] = true
	await _wait(0.12)
	if was and not dummy.alive:
		Net.kill_detail.emit(2, "head")   # the target isn't on the roster, so say it here
	print("FILM headshot killed: ", was and not dummy.alive)
	await _wait(2.2)


func _melee() -> void:
	_give("rifle")
	_place()
	var at := stand + (wall - stand).normalized() * Vector3(1, 0, 1) * 1.4
	at.y = stand.y - 0.3
	await _dummy_at(at, true)
	_aim(dummy.global_position + Vector3.UP * 1.1)
	await _wait(0.5)
	_mark("melee")
	var was: bool = dummy.alive
	drv.once["melee"] = true
	await _wait(0.3)
	if was and not dummy.alive:
		Net.kill_detail.emit(2, "melee")
	print("FILM melee killed: ", was and not dummy.alive)
	await _wait(2.0)
