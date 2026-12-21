extends Node
## Dev helper: films the first-person gun and hands. Hosts a match, then plays a
## fixed script of inputs (draw, fire, reload, inspect, walk, strafe, jump) on
## each gun and prints the frame each part starts on. Record with Movie Maker:
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/fp.avi -- --fp-anim [--guns=rifle,pistol]

const Weapons := preload("res://scripts/weapons.gd")

var main: Node
var me: Node
var drv: Driver
var FACE := 90.0
var SPOT := Vector3(-30, 0.3, 4)


## Stands in for the playtest bot: the player asks it for its inputs each tick.
class Driver extends Node:
	var move := Vector2.ZERO
	var want := {}
	var prev := {}
	var hold := {}
	var once := {}
	var _frame := -1
	func think(_delta: float) -> void:
		# One-off presses last a whole drawn frame, so code reading input in
		# _process sees them too.
		var f := Engine.get_process_frames()
		if f == _frame:
			return
		_frame = f
		prev = want
		want = hold.duplicate()
		for k in once:
			want[k] = true
		once.clear()
	func held(a: String) -> bool:
		return want.has(a)
	func just(a: String) -> bool:
		return want.has(a) and not prev.has(a)
	func on_launched(_k: String) -> void:
		pass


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
		await _wait(4.5)   # past the 3-2-1 countdown
	me = main.players.get_node_or_null("1")
	if me == null:
		print("FP ANIM: no player")
		get_tree().quit(1)
		return
	drv = Driver.new()
	me.add_child(drv)
	me.bot = drv
	if me.get("hud"):
		me.hud.visible = false
	var guns := ["rifle", "pistol", "shotgun", "sniper", "rocket"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--guns="):
			guns = Array(a.substr(7).split(","))
		elif a.begins_with("--face="):
			FACE = float(a.substr(7))
		elif a.begins_with("--spot="):
			var v := a.substr(7).split(",")
			SPOT = Vector3(float(v[0]), float(v[1]), float(v[2]))
		elif a == "--faces":   # pick a view: one still per direction
			for f in [0, 45, 90, 135, 180, 225, 270, 315]:
				FACE = f
				_place()
				for i in 8: await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png("/tmp/fp/face_%d.png" % f)
			get_tree().quit()
			return
	for wid in guns:
		await _film(wid)
	_mark("end")
	await _wait(0.2)
	get_tree().quit()


func _place() -> void:
	if "_protect_left" in me:
		me._protect_left = 0.0
	me.global_position = SPOT
	me.velocity = Vector3.ZERO
	me.rotation = Vector3(0, deg_to_rad(FACE), 0)
	me.head.rotation = Vector3(deg_to_rad(-4), 0, 0)


func _film(wid: String) -> void:
	var d := Weapons.def(wid)
	var ws: Array[String] = [wid, "pistol" if wid != "pistol" else "smg"]
	me.weapons = ws
	for w in me.weapons:
		var wd := Weapons.def(w)
		me.ammo[w] = {"mag": int(wd["mag"]), "reserve": int(wd["reserve"])}
	_place()
	me._switch_to(0)
	_mark("draw_" + wid)
	await _wait(1.3)
	if OS.has_environment("FP_STILLS"):   # close-up stills: held, then mid-inspect
		var dir := OS.get_environment("FP_STILLS")
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/idle_%s.png" % [dir, wid])
		drv.once["inspect"] = true
		await _wait(float(OS.get_environment("FP_INSPECT_AT")) if OS.has_environment("FP_INSPECT_AT") else 1.1)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/inspect_%s.png" % [dir, wid])
		await _wait(1.6)
		return
	if OS.has_environment("FP_ONLY_RELOAD"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/fp/idle_%s.png" % wid)
		me.ammo[wid]["mag"] = 3
		_mark("reload_" + wid)
		drv.once["reload"] = true
		for i in int((float(d.get("reload", 1.5)) + 0.3) * 30.0 / 4.0):
			for f in 4: await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("/tmp/fp/r_%s_%02d.png" % [wid, i])
		return
	_mark("fire_" + wid)
	var shots := 3 if not bool(d.get("auto", false)) else 0
	if shots > 0:
		for i in shots:
			drv.once["fire"] = true
			await _wait(maxf(1.0 / float(d.get("rate", 2.0)), 0.25) + 0.05)
	else:
		drv.hold["fire"] = true
		await _wait(0.9)
		drv.hold.erase("fire")
	await _wait(0.5)
	_mark("reload_" + wid)
	drv.once["reload"] = true
	await _wait(float(d.get("reload", 1.5)) + 0.6)
	_mark("inspect_" + wid)
	drv.once["inspect"] = true
	await _wait(2.6)
	_mark("move_" + wid)
	drv.move = Vector2(0, -1)
	await _wait(1.0)
	drv.move = Vector2(1, 0)
	await _wait(0.8)
	drv.move = Vector2(-1, 0)
	await _wait(0.8)
	drv.move = Vector2(0, -1)
	drv.once["jump"] = true
	await _wait(1.1)
	drv.move = Vector2.ZERO
	_mark("turn_" + wid)
	for i in 30:   # a quick look left then right, so the sway shows
		var k := 1.0 if i < 12 else -1.0
		me.rotate_y(0.035 * k)
		if "_look_acc" in me:
			me._look_acc += Vector2(-0.035 * k, 0)
		await get_tree().process_frame
	await _wait(0.6)
