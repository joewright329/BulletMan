extends Node
## Graphics settings check: once a match is running, switches High -> Medium -> Low ->
## High live, measures frames per second on each and saves a screenshot of each.
## Prints "GFX BENCH level fps slowest_ms" lines. On the cloud's software renderer the
## numbers only compare the levels with each other; real computers are many times faster.
##   godot --path . -- --host --bot --map=wet_market --gfx-bench=/tmp/shots
## Without --host it pictures the title menu's Graphics screen and quits.

const Gfx := preload("res://scripts/gfx.gd")

var folder := ""
var settle := 4.0   # seconds after each switch
var measure := 10.0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := get_parent()
	if not "--host" in OS.get_cmdline_user_args():   # no match: picture the menu's Graphics screen
		main.menu.show_screen("graphics")
		for i in 10:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg(folder + "/menu_graphics.jpg", 0.85)
		get_tree().quit()
		return
	while get_tree().current_scene.find_child("LightPass", true, false) == null:
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(6.0).timeout
	for l in ["high", "high-nofilm", "medium", "low", "high"]:
		Gfx.set_level(get_tree(), l.get_slice("-", 0))
		if l.ends_with("-nofilm"):   # the film finish's own cost
			var film: Node = get_tree().current_scene.find_child("FilmFx", true, false)
			if film:
				film.configure({})
		await get_tree().create_timer(settle).timeout
		var frames := 0
		var worst := 0.0
		var t0 := Time.get_ticks_usec()
		var last := t0
		while (Time.get_ticks_usec() - t0) / 1e6 < measure:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
			frames += 1
		var fps := frames / ((Time.get_ticks_usec() - t0) / 1e6)
		print("GFX BENCH %s %.2f fps, slowest %d ms" % [l, fps, roundi(worst)])
		if folder != "":
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%d.jpg" % [folder, l, Time.get_ticks_msec()], 0.85)
	get_tree().quit()
