extends Node
## Test range: hosts a match, puts a dummy target in front of you, and checks
## every weapon and throwable does what it should. Prints PASS/FAIL lines.
##   godot --headless --path . -- --weapon-test

const Weapons := preload("res://scripts/weapons.gd")
const PlayerScript := preload("res://scripts/player.gd")

var main: Node
var me: Node
var dummy: Node
var fails := 0


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	await _wait(0.3)
	main._on_host()
	await _wait(1.0)
	if main.has_method("start_match"):  # hosting opens the lobby first
		main.start_match()
		await _wait(2.0)
	me = main.players.get_node_or_null("1")
	if me == null:
		print("WEAPON TEST: no player to test with (did the match start?)")
		fails += 1
		print("WEAPON TEST DONE: %d failed" % fails)
		get_tree().quit()
		return
	dummy = PlayerScript.new()
	dummy.setup(2)
	main.players.add_child(dummy)
	dummy.set_multiplayer_authority(1)  # no real peer behind it
	await _wait(0.3)
	var spot := Vector3(-34, 0.2, -2)    # open sand near the west wall
	for w in Weapons.DATA.keys():
		await _test_weapon(w, spot)
	for g in ["frag", "sticky", "prox", "remote"]:
		await _test_grenade(g, spot)
	await _test_pan_block(spot)
	await _test_headshots(spot)
	await _test_backsmack(spot)
	print("WEAPON TEST DONE: %d failed" % fails)
	get_tree().quit(1 if fails else 0)


func _place(spot: Vector3, dist: float) -> void:
	me.global_position = spot
	me.rotation = Vector3.ZERO
	me.head.rotation = Vector3.ZERO
	me.velocity = Vector3.ZERO
	if not dummy.alive:
		await _wait(3.3)  # let its own respawn timer run, so it cannot reset a later test
	dummy._server_respawn()
	await _wait(0.1)
	dummy._protect_left = 0.0  # skip spawn protection for the test
	dummy.global_position = spot + Vector3(0, 0, -dist)
	dummy.rotation = Vector3.ZERO
	dummy.burn_left = 0.0
	await _wait(0.15)


func _total(p: Node) -> float:
	return p.shield + p.health if p.alive else -1.0


func _check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func _test_weapon(w: String, spot: Vector3) -> void:
	var d := Weapons.def(w)
	var t := Weapons.type_of(w)
	var dist := 2.0 if t == "melee" else (5.0 if t == "flame" else (12.0 if t in ["rocket", "bouncer", "bolt"] else 8.0))
	await _place(spot, dist)
	var before := _total(dummy)
	var origin: Vector3 = me.camera.global_position
	var aim: Vector3 = (dummy.global_position + Vector3.UP * 1.1 - origin).normalized()
	if t == "melee":
		me.server_melee.rpc_id(1, origin, aim, w)
	else:
		for i in (3 if t in ["flame", "hitscan"] else 1):
			me.server_fire.rpc_id(1, w, origin, aim)
			await _wait(0.05)
	if t == "bouncer":
		await _wait(0.3)
		me.server_detonate.rpc_id(1, "bouncer")   # fire again pops it early
	await _wait(2.0 if t in ["bolt", "rocket", "bouncer", "flame"] else 0.3)
	var after := _total(dummy)
	var detail := "%.0f -> %.0f" % [before, after]
	_check(w, after < before, detail)
	if t == "harpoon":
		_check("harpoon marks pull", dummy._pulled_by == 1, "")
	if t == "flame":
		_check("flamer burns", after < before - 6.0 * 3, detail)


func _test_grenade(kind: String, spot: Vector3) -> void:
	await _place(spot, 7.0)
	var before := _total(dummy)
	var origin: Vector3 = me.camera.global_position
	var aim: Vector3 = (dummy.global_position - origin).normalized()
	me.server_throw.rpc_id(1, kind, origin, aim)
	match kind:
		"remote":
			await _wait(2.5)
			me.server_detonate.rpc_id(1, "remote")
			await _wait(0.4)
		"prox":
			await _wait(2.0)
			print("  prox mine at %s" % (_live(kind).global_position if _live(kind) else "gone"))
			dummy.global_position = _live(kind).global_position + Vector3(1, 0, 0) if _live(kind) else dummy.global_position
			await _wait(0.6)
		_:
			await _wait(3.0)
	var after := _total(dummy)
	_check("grenade " + kind, after < before, "%.0f -> %.0f, left over: %s" % [before, after, _live(kind) != null])


func _live(kind: String) -> Node3D:
	for g in get_tree().get_nodes_in_group("grenades"):
		if g.kind == kind and not g.is_queued_for_deletion():
			return g
	return null


## Holding the pan, a shot from behind does nothing; from the front it hurts.
func _test_pan_block(spot: Vector3) -> void:
	await _place(spot, 8.0)
	dummy.weapons[dummy.active] = "pan"
	dummy.rotation.y = 0.0            # dummy faces -z, away from me (I'm behind it)
	var origin: Vector3 = me.camera.global_position
	var aim: Vector3 = (dummy.global_position + Vector3.UP * 1.1 - origin).normalized()
	var before := _total(dummy)
	me.server_fire.rpc_id(1, "revolver", origin, aim)
	await _wait(0.2)
	_check("pan blocks back shot", is_equal_approx(_total(dummy), before), "%.0f -> %.0f" % [before, _total(dummy)])
	dummy.rotation.y = PI              # now facing me
	await _wait(0.1)
	me.server_fire.rpc_id(1, "revolver", origin, aim)
	await _wait(0.2)
	_check("pan front shot hurts", _total(dummy) < before, "%.0f -> %.0f" % [before, _total(dummy)])
	dummy.weapons[dummy.active] = "rifle"


## Shields down: a Six-Shooter shot to the head kills, one clipping the shoulder doesn't.
func _test_headshots(spot: Vector3) -> void:
	for case in [["head", Vector3(0, 1.6, 0), true], ["shoulder", Vector3(0.36, 1.48, 0), false]]:
		await _place(spot, 8.0)
		dummy.shield = 0.0
		var origin: Vector3 = me.camera.global_position
		var aim: Vector3 = (dummy.global_position + case[1] - origin).normalized()
		me.server_fire.rpc_id(1, "revolver", origin, aim, PackedVector3Array([aim]))
		await _wait(0.2)
		_check("revolver %s with shields down" % case[0], (not dummy.alive) == case[2], "alive: %s" % dummy.alive)


## A plain melee from behind kills outright.
func _test_backsmack(spot: Vector3) -> void:
	await _place(spot, 1.6)
	dummy.rotation.y = 0.0  # facing away from me
	var origin: Vector3 = me.camera.global_position
	var aim: Vector3 = (dummy.global_position + Vector3.UP * 1.1 - origin).normalized()
	me.server_melee.rpc_id(1, origin, aim, "")
	await _wait(0.2)
	_check("melee from behind kills", not dummy.alive, "alive: %s" % dummy.alive)
