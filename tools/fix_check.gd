extends Node
## Checks for Joe's playtest list (2026-12-20). Hosts a solo match and prints PASS/FAIL:
## firing while scoped (click-to-zoom), every weapon spot puts its own gun in your
## hands (and the model you see matches), two quick melees both swing.
##   godot --headless --path . -- --fix-check [--map=ID]

const Weapons := preload("res://scripts/weapons.gd")

var main: Node
var me: Node
var fails := 0


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _shown_gun() -> String:
	for n in me.gun_mesh.get_children():
		if str(n.name).begins_with("Gun_"):
			return str(n.name).trim_prefix("Gun_")
	return "?"


func _give(wid: String) -> void:
	var d := Weapons.def(wid)
	me.weapons[me.active] = wid
	me.ammo[wid] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	me._switch_to(me.active)
	await _wait(0.8)


func _run() -> void:
	await _wait(0.3)
	main._on_host()
	await _wait(1.0)
	if main.has_method("start_match"):
		main.start_match()
		await _wait(3.0)
	me = main.players.get_node_or_null("1")
	if me == null:
		print("FIX CHECK: no player")
		get_tree().quit(1)
		return
	me._protect_left = 99.0
	while Net.is_frozen():   # the start countdown
		await _wait(0.2)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # the player only reads input while it has the mouse
	# 1. Scoped guns fire with the zoom clicked on (no button held).
	for wid in ["sniper", "longhorn", "rifle"]:
		await _give(wid)
		await _tap("zoom")
		await _wait(0.5)
		var zoomed: bool = me.ads > 0.8
		var before: int = me.shots_fired
		await _tap("fire")
		await _wait(0.3)
		_check("scoped fire " + wid, zoomed and me.shots_fired > before, "ads %.2f shots %d->%d" % [me.ads, before, me.shots_fired])
		await _tap("zoom")
		await _wait(0.4)
		_check("zoom off again " + wid, me.ads < 0.2, "ads %.2f" % me.ads)
	# 2. Melee twice, the second press early: both swing.
	await _give("rifle")
	var swings := [0]
	Net.melee_swung.connect(func(pid: int) -> void: if pid == 1: swings[0] += 1)
	await _tap("melee")
	await _wait(0.35)
	await _tap("melee")   # before the wait is over: it should still swing when ready
	await _wait(0.6)
	_check("double melee", swings[0] == 2, "%d swings" % swings[0])
	# 3. Every weapon spot: take it, the right gun is in your hand and on screen.
	for p in get_tree().get_nodes_in_group("pickups"):
		if not p.available or p.has_method("is_drop"):
			continue
		await _give("pistol" if p.weapon_id != "pistol" else "rifle")
		var want: String = p.weapon_id
		me.global_position = p.global_position + Vector3(0, 0.2, 0.8)
		me.velocity = Vector3.ZERO
		await _wait(0.2)
		var near: Node = me.nearby_pickup()
		var prompt: String = near.weapon_id if near else "none"
		await _tap("interact")
		await _wait(0.6)
		var held: String = me.weapons[me.active]
		_check("pick up " + str(p.name), held == want and _shown_gun() == want and prompt == want,
			"spot %s, prompt %s, in hand %s, model %s" % [want, prompt, held, _shown_gun()])
	print("FIX CHECK DONE: %d failed" % fails)
	get_tree().quit(1 if fails else 0)
