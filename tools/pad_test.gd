extends Node
## Controller test (run with "-- --pad-test --host --fill-to=2 --bot-fill --map=desert"
## under xvfb-run): fakes controller input and prints PASS / FAIL lines for
## menu navigation, remapping, stick looking, aim assist slow-down and pull,
## and the Start pause / B resume. Quits when done.

const Keybinds := preload("res://scripts/keybinds.gd")

var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PADTEST PASS  " if ok else "PADTEST FAIL  ") + what)
	if not ok:
		_fails += 1


func _press(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(clock: float) -> void:
	while Time.get_ticks_msec() / 1000.0 < clock:
		await get_tree().process_frame


func _local() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_local_human():
			return p
	return null


func _run() -> void:
	# --- remapping, on the Controls screen code
	Keybinds.reset_defaults()
	var panel: Node = load("res://scripts/ui/controls_panel.gd").new()
	add_child(panel)
	await get_tree().process_frame
	panel._start_listening("jump", 2)
	await _until(panel._listen_from + 0.05)
	await _press(JOY_BUTTON_X)
	_check(Keybinds.pad_bindings["jump"] == "joy:%d" % JOY_BUTTON_X, "X bound to jump")
	_check(Keybinds.pad_bindings["reload"] == "", "reload lost X")
	var has_x := false
	for e in InputMap.action_get_events("jump"):
		has_x = has_x or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_X)
	_check(has_x, "jump action has the X button")
	panel._start_listening("fire", 2)
	await _until(panel._listen_from + 0.05)
	var trig := InputEventJoypadMotion.new()
	trig.axis = JOY_AXIS_TRIGGER_LEFT
	trig.axis_value = 0.9
	Input.parse_input_event(trig)
	await get_tree().process_frame
	_check(Keybinds.pad_bindings["fire"] == "axis:%d" % JOY_AXIS_TRIGGER_LEFT, "left trigger bound to fire")
	trig.axis_value = 0.0
	Input.parse_input_event(trig)
	Keybinds.reset_defaults()
	_check(Keybinds.pad_bindings["reload"] == "joy:%d" % JOY_BUTTON_X, "reset puts X back on reload")
	panel.queue_free()

	# --- menu: the controller picks a button and moves down
	await _wait(0.5)
	Pad._set_using(true)
	await _wait(0.4)
	var f: Control = get_viewport().gui_get_focus_owner()
	_check(f != null, "menu has a focused button: %s" % (f.get("text") if f else "none"))
	await _press(JOY_BUTTON_DPAD_DOWN)
	var f2: Control = get_viewport().gui_get_focus_owner()
	_check(f2 != null and f2 != f, "D-pad down moved to: %s" % (f2.get("text") if f2 else "none"))
	_check(Keybinds.hint("jump") == "[A]", "hint shows controller button: %s" % Keybinds.hint("jump"))

	# Pictures of the Controls screen and the lobby with the controller cursor (PAD_SHOT=<folder>).
	if OS.has_environment("PAD_SHOT"):
		var menu: Node = get_parent().menu
		menu.show_screen("controls")
		await _wait(0.6)
		await _press(JOY_BUTTON_DPAD_DOWN)
		await _wait(0.3)
		get_viewport().get_texture().get_image().save_png(OS.get_environment("PAD_SHOT") + "/controls-screen.png")
		menu.show_screen("lobby")
		await _wait(0.6)
		await _press(JOY_BUTTON_DPAD_DOWN)
		await _wait(0.3)
		get_viewport().get_texture().get_image().save_png(OS.get_environment("PAD_SHOT") + "/lobby.png")

	# --- in a match
	get_parent().start_match()
	var me: Node = null
	for i in 400:
		me = _local()
		if me and me.alive and me.camera:
			break
		await _wait(0.1)
	if me == null:
		_check(false, "match started")
		_finish()
		return
	await _wait(1.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await get_tree().process_frame
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "mouse captured in match")
	Pad._set_using(true)
	Keybinds.aim_assist = false
	# Stick look, nobody near the crosshair.
	_park_enemies(me, Vector3(0, 0, 40), true)
	var y0: float = me.rotation.y
	Pad.test_stick = {"right": Vector2(0.6, 0)}
	await _wait(0.5)
	Pad.test_stick = {}
	var turned := wrapf(y0 - me.rotation.y, -PI, PI)
	_check(turned > 0.3 and turned < 0.8, "right stick turns right (%.2f rad in 0.5 s)" % turned)
	var p0: float = me.head.rotation.x
	Pad.test_stick = {"right": Vector2(0, -0.8)}
	await _wait(0.3)
	Pad.test_stick = {}
	_check(me.head.rotation.x > p0 + 0.1, "stick up looks up (%.2f rad)" % (me.head.rotation.x - p0))
	me.head.rotation.x = 0.0

	# Aim assist: an enemy 12 m ahead, 0.6 m to the right of the crosshair.
	Keybinds.aim_assist = true
	_face_open(me)
	var fwd: Vector3 = -me.global_transform.basis.z
	var right: Vector3 = me.global_transform.basis.x
	var spot: Vector3 = me.global_position + fwd * 12.0 + right * 0.6
	var enemy := _park_enemies(me, spot, false)
	await _wait(0.2)
	var cam: Camera3D = me.camera
	var chest: Vector3 = enemy.global_position + Vector3.UP * 1.15
	var miss0: float = me._assist_miss(chest)

	_check(me._assist_target() != Vector3.INF, "assist finds the enemy (miss %.2f)" % miss0)
	# Pull: only while a stick is pushed.
	await _wait(0.5)
	var miss_idle: float = me._assist_miss(chest)
	_check(absf(miss_idle - miss0) < 0.02, "no pull with sticks still (%.2f -> %.2f)" % [miss0, miss_idle])
	Pad.test_stick = {"left": Vector2(0, -0.7)}
	await _wait(0.6)
	Pad.test_stick = {}
	var miss_pull: float = me._assist_miss(chest)
	_check(miss_pull < miss0 - 0.1, "pull toward the enemy while moving (%.2f -> %.2f)" % [miss0, miss_pull])
	# Slow-down: on target, the same stick turns less than off target.
	me.look_at(Vector3(chest.x, me.global_position.y, chest.z))
	me.head.rotation.x = 0.0
	await get_tree().process_frame
	var ya: float = me.rotation.y
	Pad.test_stick = {"right": Vector2(0.45, 0)}
	await _wait(0.15)
	Pad.test_stick = {}
	var on_turn := absf(wrapf(ya - me.rotation.y, -PI, PI))
	Keybinds.aim_assist = false
	me.look_at(Vector3(chest.x, me.global_position.y, chest.z))
	await get_tree().process_frame
	ya = me.rotation.y
	Pad.test_stick = {"right": Vector2(0.45, 0)}
	await _wait(0.15)
	Pad.test_stick = {}
	var off_turn := absf(wrapf(ya - me.rotation.y, -PI, PI))
	_check(on_turn < off_turn * 0.85, "slow-down over the enemy (%.3f vs %.3f rad)" % [on_turn, off_turn])
	# Keyboard and mouse player: no assist.
	Keybinds.aim_assist = true
	Pad._set_using(false)
	_check(Keybinds.hint("jump") == "[Space]", "keyboard hint back: %s" % Keybinds.hint("jump"))

	# Start pauses, B resumes.
	Pad._set_using(true)
	await _press(JOY_BUTTON_START)
	await _wait(0.1)
	_check(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "Start pauses")
	await _wait(0.5)
	var pf: Control = get_viewport().gui_get_focus_owner()
	_check(pf != null and pf.is_visible_in_tree(), "pause menu has a focused button: %s" % (pf.get("text") if pf else "none"))
	await _press(JOY_BUTTON_B)
	await _wait(0.1)
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "B resumes")
	await _press(JOY_BUTTON_START)
	await _wait(0.1)
	await _press(JOY_BUTTON_START)
	await _wait(0.1)
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Start again resumes")
	_finish()


## Turn to the direction with the most open floor ahead (no wall within 14 m at chest height).
func _face_open(me: Node) -> void:
	var best := 0.0
	var best_d := 0.0
	var space: PhysicsDirectSpaceState3D = me.get_world_3d().direct_space_state
	for i in 36:
		var a := TAU * i / 36.0
		var dir := Vector3(-sin(a), 0, -cos(a))
		var from: Vector3 = me.global_position + Vector3.UP * 0.9
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 30.0, 1, [me.get_rid()])
		var hit := space.intersect_ray(q)
		var d := 30.0 if hit.is_empty() else from.distance_to(hit["position"])
		if d > best_d:
			best_d = d
			best = a
	me.rotation.y = best
	me.head.rotation.x = 0.0


## Freeze the other players at a spot (so the aim tests hold still). Returns one of them.
func _park_enemies(me: Node, spot: Vector3, far: bool) -> Node:
	var first: Node = null
	for p in get_tree().get_nodes_in_group("players"):
		if p == me:
			continue
		p.set_physics_process(false)
		p.global_position = spot if first == null else spot + Vector3(0, 0, 60)
		if far:
			p.global_position = me.global_position + Vector3(80, 0, 80)
		if first == null:
			first = p
	return first


func _finish() -> void:
	print("PADTEST DONE  %d failed" % _fails)
	Keybinds.reset_defaults()
	get_tree().quit()
