extends Node3D
## Echo that fits the room (Joe, 2026-12-19). Every gunshot and blast also plays a "tail"
## shaped by the space it happened in, found by feeling around with rays:
##   - a small room or corridor: a tight, quick ring
##   - a big hall or cavern: a long, wide boom
##   - outdoors (open sky): no ring, but a slap-back off far walls and a long, dull roll
##     that carries across the map, so distant fights rumble.
## The map's own sound zones (sound_zones.gd) already put echo on their hand-picked rooms,
## so points inside a zone are skipped here. Sound only: nothing in the game changes.
## Attached by Maps.build; silent on a headless server.

const TAIL_BUSES := {
	# bus: [reverb room size, damping, predelay ms, wet, low-pass Hz]
	"Tail_room": [0.35, 0.55, 8.0, 0.9, 6000.0],
	"Tail_hall": [0.9, 0.3, 35.0, 1.0, 4500.0],
	"Tail_open": [0.95, 0.85, 60.0, 0.45, 1500.0],
}
const RAYS := 10
const REACH := 45.0
const CELL := 3.0          # probes are cached per 3 m cell
const POOL := 12

var _cache := {}
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _n3 := 0
var _n2 := 0
var _last := {}            # shooter -> msec of the last tail
var _on := true


static func attach(map: Node3D) -> void:
	var e: Node3D = load("res://scripts/art/room_echo.gd").new()
	e.name = "RoomEcho"
	map.add_child(e)


func _ready() -> void:
	_on = DisplayServer.get_name() != "headless" and not ("--no-sound" in OS.get_cmdline_user_args()) \
			and not ("--no-echo" in OS.get_cmdline_user_args()) and not ("--old-feel" in OS.get_cmdline_user_args())
	if not _on:
		return
	_make_buses()
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.max_distance = 140.0
		p.unit_size = 14.0          # tails carry further than the dry shot
		p.attenuation_filter_cutoff_hz = 2500.0
		p.attenuation_filter_db = -18.0
		add_child(p)
		_pool3d.append(p)
	for i in 4:
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		_pool2d.append(p2)
	Net.weapon_fired.connect(_on_fire)
	Net.explosion.connect(_on_blast)


func _make_buses() -> void:
	for bus: String in TAIL_BUSES:
		if AudioServer.get_bus_index(bus) != -1:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master")
		var p: Array = TAIL_BUSES[bus]
		if bus == "Tail_open":
			var d := AudioEffectDelay.new()   # slap-back off the far walls and hills
			d.dry = 0.0
			d.tap1_active = true
			d.tap1_delay_ms = 190.0
			d.tap1_level_db = -4.0
			d.tap1_pan = 0.3
			d.tap2_active = true
			d.tap2_delay_ms = 430.0
			d.tap2_level_db = -9.0
			d.tap2_pan = -0.35
			d.feedback_active = true
			d.feedback_delay_ms = 610.0
			d.feedback_level_db = -16.0
			d.feedback_lowpass = 1200.0
			AudioServer.add_bus_effect(i, d)
		var r := AudioEffectReverb.new()
		r.room_size = p[0]
		r.damping = p[1]
		r.predelay_msec = p[2]
		r.wet = p[3]
		r.dry = 1.0 if bus == "Tail_open" else 0.0
		r.hipass = 0.1
		AudioServer.add_bus_effect(i, r)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = p[4]
		AudioServer.add_bus_effect(i, lp)


## What kind of space a point is in: "room", "hall" or "open", and how strong (0..1).
func probe(at: Vector3) -> Array:
	var key := Vector3i(floori(at.x / CELL), floori(at.y / CELL), floori(at.z / CELL))
	if _cache.has(key):
		return _cache[key]
	var space := get_world_3d().direct_space_state
	var o := at + Vector3.UP * 1.2
	var hits := 0
	var sum := 0.0
	for k in RAYS:
		var a := TAU * k / RAYS
		var q := PhysicsRayQueryParameters3D.create(o, o + Vector3(cos(a), 0.05, sin(a)) * REACH, 1)
		var h := space.intersect_ray(q)
		if h.is_empty():
			sum += REACH
		else:
			hits += 1
			sum += o.distance_to(h.position)
	var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + Vector3.UP * 40.0, 1))
	var avg := sum / RAYS
	var roof := not up.is_empty()
	var res: Array
	if roof and hits >= RAYS - 2:
		var height := o.distance_to(up.position) if roof else 40.0
		var size := avg + height * 0.6
		res = ["room", 0.75] if size < 9.0 else ["hall", clampf(size / 25.0, 0.6, 1.0)]
	else:
		# open sky: the more walls within reach, the stronger the slap-back
		res = ["open", clampf(0.45 + float(hits) / RAYS * 0.55, 0.45, 1.0)]
	_cache[key] = res
	return res


func _in_zone(at: Vector3) -> bool:
	var z := get_parent().get_node_or_null("SoundZones")
	if z == null:
		return false
	for zd in z.get("zones"):
		if str(zd.get("echo", "")) == "":
			continue
		var half: Vector3 = zd["size"] * 0.5
		var d: Vector3 = (at - zd["at"]).abs()
		if d.x <= half.x and d.y <= half.y and d.z <= half.z:
			return true
	return false


func _on_fire(id: int, wid: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, 0)) < 110:   # fast guns: a tail every ~0.1 s is plenty
		return
	_last[id] = now
	var n := Net.player_node(id)
	if not (n is Node3D):
		return
	var sfx: Dictionary = Audio.get("_sfx") if Audio.get("_sfx") != null else {}
	var key := "fire_" + wid
	if not sfx.has(key):
		key = "fire_rifle"
	if not sfx.has(key) or wid in ["machete", "pan", "flamer"]:
		return
	var me := multiplayer.has_multiplayer_peer() and id == multiplayer.get_unique_id()
	_tail(sfx[key], (n as Node3D).global_position, me, 0.0)


func _on_blast(at: Vector3) -> void:
	var sfx: Dictionary = Audio.get("_sfx") if Audio.get("_sfx") != null else {}
	if sfx.has("explosion"):
		_tail(sfx["explosion"], at, false, 3.0)


func _tail(stream: AudioStream, at: Vector3, mine: bool, db: float) -> void:
	if not Audio.sound_on or _in_zone(at):
		return
	var env := probe(at)
	var bus := "Tail_" + str(env[0])
	var lvl := float(env[1])
	var base := {"room": -7.0, "hall": -4.0, "open": -6.0}[env[0]] as float
	var v := base + db + linear_to_db(lvl)
	if mine:
		var p := _pool2d[_n2]
		_n2 = (_n2 + 1) % _pool2d.size()
		p.bus = bus
		p.stream = stream
		p.volume_db = v - 3.0
		p.pitch_scale = randf_range(0.94, 1.0)
		p.play()
	else:
		var p3 := _pool3d[_n3]
		_n3 = (_n3 + 1) % POOL
		p3.bus = bus
		p3.stream = stream
		p3.volume_db = v
		p3.pitch_scale = randf_range(0.92, 1.0)
		p3.global_position = at
		p3.play()
