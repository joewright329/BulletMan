extends Node
## Menu check: every lobby setting steps forward and back through its list in a fixed
## order (Joe 2026-12-21: the arena list jumped about). Clicks the real buttons.
##   xvfb-run -a godot --path . --rendering-driver opengl3 -- --menu-cycle-check
## As a server party leader: start "godot --headless --path . -- --server --port=25680", then
## add --join=127.0.0.1:25680 to the line above. Needs a window (xvfb): headless gets no clicks.

var main: Node
var fails := 0


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Clicks the button at `fx` across it (0.15: the ◀ end, 0.85: the ▶ end).
func _click(b: Button, button: int, fx := 0.85) -> void:
	var r := b.get_global_rect()
	var pos := Vector2(r.position.x + r.size.x * fx, r.get_center().y)
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	get_viewport().push_input(mv)
	await _frames(2)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		e.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if pressed else 0
		get_viewport().push_input(e)
		await _frames(2)
	await get_tree().create_timer(0.3).timeout  # a server answers a moment later


func _run() -> void:
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--join=")):
		# Joined a dedicated server: wait until we're the party leader (we pick through the server).
		for i in 60:
			if main.lobby.dedicated and main.lobby.leader_id == multiplayer.get_unique_id():
				break
			await get_tree().create_timer(0.25).timeout
		print("party leader on a server: ", main.lobby.can_control())
	else:
		main._on_host()
	await _frames(20)
	var ls: Control = main.menu.lobby_screen
	for key in ["map", "mode", "bot_skill", "playlist"]:   # rows on screen at 1280x720
		var b: Button = ls._setting_buttons.get(key)
		if b == null or not b.is_visible_in_tree():
			print("SKIP ", key)
			continue
		var seen: Array = [ls._label_for(key)]
		for i in 4:
			await _click(b, MOUSE_BUTTON_LEFT)
			seen.append(ls._label_for(key))
		for i in 4:   # the ◀ end steps back
			await _click(b, MOUSE_BUTTON_LEFT, 0.15)
			seen.append(ls._label_for(key))
		await _click(b, MOUSE_BUTTON_RIGHT)   # right-click: back one
		seen.append(ls._label_for(key))
		await _click(b, MOUSE_BUTTON_LEFT)    # and forward again
		seen.append(ls._label_for(key))
		var n: int = ls._choices(key).size()
		var ok: bool = seen[0] != seen[1] and seen[0] == seen[8] and seen[1] == seen[7] and seen[2] == seen[6] \
			and seen[9] == ls._choices(key)[posmod(ls._choices(key).map(func(c): return str(c[1])).find(seen[0]) - 1, n)][1] \
			and seen[10] == seen[0]
		print("%s  %s  %s" % ["PASS" if ok else "FAIL", key, " > ".join(seen)])
		if not ok:
			fails += 1
	print("MENU CYCLE CHECK: %s" % ("ALL PASS" if fails == 0 else "%d FAIL" % fails))
	get_tree().quit()
