extends Node3D
## A fixed 20-second firefight played through the Audio autoload, to hear the sound mix
## (and record it: same script on two builds = a fair before/after).
##   xvfb-run -a godot --path . --audio-driver Dummy --fixed-fps 30 --write-movie /tmp/mix.avi res://tools/mix_demo.tscn
## then take the sound out with ffmpeg. MIX_MAP=<map id> picks the music and ambience (default mine).
## 0-3 s music + ambience; 3-8 s your rifle against an SMG 15 m away, a grenade bouncing in at 4.5 s,
## your shield breaking at 6 s with hit markers; 8-11 s bullets hitting metal, stone, wood, glass,
## flesh; 11 s a blast, then a minigun with your shield recharging and a kill; 15-20 s quiet again.

var _t := 0.0
var _events: Array = []   # [time, Callable]
var _cam: Camera3D


func _ready() -> void:
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.current = true
	var map := OS.get_environment("MIX_MAP")
	if map == "":
		map = "mine"
	Audio.play_music(map)
	Audio._update_ambience(map)
	var at := func(x: float, z: float) -> Vector3: return Vector3(x, 0, z)
	for i in 50:   # your rifle: 10 a second
		_ev(3.0 + i * 0.1, func() -> void: Audio.play("fire_rifle", -3.0))
	for i in 30:   # enemy SMG, front right
		_ev(3.3 + i * 0.13, func() -> void: Audio.play_at("fire_smg", at.call(9, -12), 0.0))
	for i in 3:    # a grenade lands and bounces 6 m away
		_ev(4.5 + i * 0.35, func() -> void: Audio.play_at("grenade_clink_%d" % i, at.call(-3, -5), -4.0 - i * 3.0))
	_ev(6.0, func() -> void: Audio.play("shield_broken", -2.0))
	for i in 5:
		_ev(5.2 + i * 0.4, func() -> void: Audio.play("hit_marker", -6.0))

	var surf := ["metal", "stone", "wood", "glass", "flesh", "sand", "metal", "stone", "wood", "glass"]
	for i in surf.size():
		var s: String = surf[i]
		_ev(8.0 + i * 0.3, func() -> void: Net.bullet_impact.emit(at.call(2, -8), s))
	_ev(11.0, func() -> void: Audio.play_at("explosion", at.call(6, -10), 4.0))
	for i in 60:   # enemy minigun 20 m away
		_ev(11.5 + i * 0.05, func() -> void: Audio.play_at("fire_minigun", at.call(-12, -16), 0.0))
	_ev(12.5, func() -> void: Audio.play("shield_recharging", -10.0))
	_ev(13.2, func() -> void: Audio.play("kill_confirm", -4.0))
	_ev(13.6, func() -> void: Audio.play("shield_full", -10.0))
	_ev(20.0, func() -> void: get_tree().quit())
	if OS.get_environment("MIX_BUSES") != "":
		for b in AudioServer.bus_count:
			var fx := []
			for e in AudioServer.get_bus_effect_count(b):
				fx.append(AudioServer.get_bus_effect(b, e).get_class() + ":" + str(AudioServer.is_bus_effect_enabled(b, e)))
			print("BUS ", AudioServer.get_bus_name(b), " ", AudioServer.get_bus_volume_db(b), " -> ", AudioServer.get_bus_send(b), " ", fx)


func _ev(t: float, f: Callable) -> void:
	_events.append([t, f])


func _process(delta: float) -> void:
	_t += delta
	while not _events.is_empty():
		var best := 0
		for i in _events.size():
			if _events[i][0] < _events[best][0]:
				best = i
		if _events[best][0] > _t:
			break
		var f: Callable = _events[best][1]
		_events.remove_at(best)
		f.call()
