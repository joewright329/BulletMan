extends Node3D
## Living sound for every map (audit 3 free fixes, Joe approved 2026-12-21). Sound only:
## nothing here collides or changes the game.
##
##   events    one-off sounds (thunder, a gull, a hull groan, a phone, a rockfall...) played
##             every few seconds from a random direction around you, near, mid or far away.
##             The ambience beds no longer bake these in, so a 40 s bed never repeats the
##             same moment twice in a match.
##   water     lapping on big water (Sunny Lagoon, the Sunken Base pit), a rushing stream
##             along long thin water (the Jungle river) and drips on small pools.
##   machines  a loop on every prop that should make a noise: generators, chillers, server
##             racks, consoles, pumps, winches, the Foundry ladle, the radio masts...
##
## Sounds come from tools/music/immersion_sfx.py (assets/audio/events, assets/audio/spots).
## Off on headless servers and with --no-sound / --no-sound-life. SOUND_DEBUG=1 prints what
## was placed and every event played.

const EVENT_DIR := "res://assets/audio/events/%s_%d.ogg"
const SPOT_DIR := "res://assets/audio/spots/%s.ogg"
const WaterCheck := preload("res://scripts/art/step_fx.gd")

## How far away each kind of event plays: [min m, max m, height min, height max].
const RANGES := {"near": [5.0, 14.0, 0.5, 3.0], "mid": [14.0, 32.0, 1.0, 8.0], "far": [40.0, 90.0, 6.0, 30.0]}

## map: {"every": [min s, max s], "events": [[name, dB, range], ...]}
const EVENTS := {
	"desert": {"every": [5.0, 12.0], "events": [["wind_gust", -6, "mid"], ["bird", -10, "mid"], ["creak", -12, "near"], ["flyby", -12, "far"], ["hiss", -14, "near"]]},
	"underwater": {"every": [4.0, 10.0], "events": [["metal_groan", -4, "mid"], ["sonar", -12, "far"], ["whale", -8, "far"], ["bubbles", -8, "near"], ["clank", -12, "mid"], ["creak", -10, "mid"]]},
	"space": {"every": [4.0, 10.0], "events": [["metal_groan", -8, "mid"], ["radio", -12, "near"], ["airlock", -10, "mid"], ["beep", -14, "near"], ["servo", -12, "mid"], ["clank", -12, "mid"]]},
	"rainforest": {"every": [3.0, 8.0], "events": [["bird", -6, "mid"], ["bird", -8, "near"], ["frog", -8, "near"], ["thunder", -4, "far"], ["wood_snap", -10, "mid"], ["mosquito", -16, "near"], ["drip", -12, "near"]]},
	"antarctica": {"every": [4.0, 10.0], "events": [["wind_gust", -4, "mid"], ["ice_crack", -6, "mid"], ["radio", -14, "near"], ["metal_groan", -12, "mid"], ["creak", -12, "mid"], ["flyby", -14, "far"]]},
	"steel_mill": {"every": [3.0, 8.0], "events": [["clank", -4, "mid"], ["hammer", -6, "mid"], ["hiss", -8, "near"], ["metal_groan", -8, "mid"], ["cart", -10, "mid"], ["pigeons", -12, "near"]]},
	"data_centre": {"every": [5.0, 12.0], "events": [["beep", -12, "near"], ["servo", -12, "near"], ["airlock", -12, "mid"], ["clank", -14, "mid"], ["ding", -16, "mid"], ["radio", -16, "near"]]},
	"mine": {"every": [4.0, 10.0], "events": [["rockfall", -6, "mid"], ["drip", -8, "near"], ["creak", -6, "mid"], ["cart", -8, "mid"], ["wood_snap", -10, "mid"], ["clank", -12, "far"]]},
	"wet_market": {"every": [3.0, 8.0], "events": [["crowd", -10, "mid"], ["shutter", -10, "mid"], ["pigeons", -8, "near"], ["bell", -14, "mid"], ["car_horn", -16, "far"], ["clank", -12, "mid"]]},
	"haunted_house": {"every": [5.0, 12.0], "events": [["owl", -8, "mid"], ["wolf", -10, "far"], ["thunder", -4, "far"], ["creak", -6, "near"], ["wood_snap", -10, "mid"]]},
	"office": {"every": [5.0, 12.0], "events": [["phone", -12, "near"], ["printer", -14, "near"], ["siren", -14, "far"], ["car_horn", -16, "far"], ["ding", -12, "mid"], ["flyby", -14, "far"]]},
	"beach": {"every": [3.0, 8.0], "events": [["gull", -6, "mid"], ["wave_crash", -6, "mid"], ["boat_horn", -10, "far"], ["wind_gust", -10, "mid"], ["bird", -12, "mid"]]},
	"casino": {"every": [3.0, 7.0], "events": [["slot_win", -8, "mid"], ["chips", -8, "near"], ["crowd", -8, "mid"], ["bell", -12, "mid"], ["ding", -12, "mid"]]},
}

## Prop name contains -> [loop, dB, audible range m, only on these maps (optional)]. First match wins.
const MACHINES := [
	["generator", "generator", -4.0, 18.0], ["chiller", "chiller", -4.0, 20.0], ["af_crac", "chiller", -6.0, 14.0],
	["rack", "server", -8.0, 10.0, ["data_centre", "office"]], ["ups", "neon", -12.0, 6.0], ["console", "console", -10.0, 8.0],
	["lm_sub_dome", "pump", -2.0, 30.0], ["sub", "bubbles", -6.0, 12.0], ["coral", "bubbles", -12.0, 8.0],
	["lm_mine_headframe", "winch", -6.0, 16.0], ["winch", "winch", -6.0, 12.0], ["spool", "winch", -10.0, 8.0],
	["lm_foundry_ladle", "furnace", 0.0, 26.0], ["lm_foundry_crane", "winch", -6.0, 30.0], ["mould", "furnace", -10.0, 10.0],
	["weather", "anemometer", -8.0, 10.0], ["mast", "radio", -10.0, 10.0], ["ap_antenna", "radio", -10.0, 10.0],
	["plane", "creak", -12.0, 10.0], ["lm_manor_tree", "creak", -6.0, 16.0], ["pod", "reactor", -12.0, 10.0],
	["lm_space_dish", "reactor", -6.0, 30.0], ["lm_server_chiller", "chiller", -2.0, 24.0],
	["windpump", "creak", -8.0, 14.0], ["watertower", "drip", -10.0, 8.0], ["heli", "creak", -12.0, 10.0],
	["slot", "slots", -10.0, 9.0], ["roulette", "slots", -12.0, 8.0], ["fountain", "water_flow", -8.0, 10.0],
	["chandelier", "neon", -16.0, 6.0], ["vending", "neon", -10.0, 6.0], ["copier", "console", -12.0, 6.0],
	["cooler", "bubbles", -16.0, 4.0], ["boat", "creak", -12.0, 10.0], ["wreck", "creak", -10.0, 12.0],
	["nets", "flap", -14.0, 8.0], ["parasol", "flap", -14.0, 8.0], ["piano", "creak", -14.0, 6.0],
	["candles", "sizzle", -20.0, 4.0], ["lantern", "neon", -18.0, 5.0], ["noodlecart", "sizzle", -8.0, 8.0],
	["tent", "flap", -10.0, 10.0], ["lm_desert_tower", "wind", -6.0, 24.0], ["lm_beach_lighthouse", "wind", -6.0, 30.0],
]
## What water sounds like where it isn't open water: fish tanks bubble, the mine sump drips.
const WATER_KIND := {"wet_market": "bubbles", "mine": "drip"}
const MAX_MACHINES := 14
const MAX_PER_LOOP := 3
const SPACING := 8.0

var map_id := ""
var _next := 3.0
var _rng := RandomNumberGenerator.new()
var _pool: Array[AudioStreamPlayer3D] = []
var _pool_i := 0
var _streams := {}          # path -> AudioStream (or null when missing)
var _debug := false


static func attach(map: Node3D, id: String) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.has("--no-sound") or args.has("--no-sound-life"):
		return
	var s: Node3D = (load("res://scripts/art/sound_life.gd") as GDScript).new()
	s.name = "SoundLife"
	s.map_id = id
	map.add_child(s)


func _ready() -> void:
	_rng.randomize()
	_debug = OS.get_environment("SOUND_DEBUG") == "1"
	for i in 4:
		var p := AudioStreamPlayer3D.new()
		p.bus = _bus()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
		add_child(p)
		_pool.append(p)
	# Props, water and landmarks are all in place a moment after the map is built.
	get_tree().create_timer(1.5).timeout.connect(_place_loops)


func _bus() -> String:
	return "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master"


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


# ------------------------------------------------------------------ one-off events
func _process(delta: float) -> void:
	var cfg: Dictionary = EVENTS.get(map_id, {})
	if cfg.is_empty():
		return
	_next -= delta
	if _next > 0.0:
		return
	var every: Array = cfg["every"]
	_next = _rng.randf_range(every[0], every[1])
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var list: Array = cfg["events"]
	var ev: Array = list[_rng.randi() % list.size()]
	var s := _stream(EVENT_DIR % [ev[0], _rng.randi() % 3])
	if s == null:
		return
	var r: Array = RANGES[ev[2]]
	var ang := _rng.randf() * TAU
	var dist := _rng.randf_range(r[0], r[1])
	var at := cam.global_position + Vector3(cos(ang) * dist, _rng.randf_range(r[2], r[3]), sin(ang) * dist)
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stop()
	p.stream = s
	p.global_position = at
	p.volume_db = float(ev[1]) + _rng.randf_range(-2.0, 1.0)
	p.pitch_scale = _rng.randf_range(0.92, 1.08)
	p.unit_size = r[1] * 0.6     # loud enough at its own distance; quieter if you walk away
	p.max_distance = r[1] * 3.0
	p.play()
	if _debug:
		print("SOUNDLIFE event %s %.0f m %s" % [ev[0], dist, ev[2]])


# ------------------------------------------------------------------ placed loops
func _place_loops() -> void:
	var map := get_parent()
	if map == null:
		return
	var placed: Array = []    # [loop name, position]
	# Machines: props tagged by Props.place with their file name.
	for n in map.find_children("*", "Node3D", true, false):
		if placed.size() >= MAX_MACHINES:
			break
		if not n.has_meta("prop"):
			continue
		var prop := str(n.get_meta("prop"))
		for m: Array in MACHINES:
			if m.size() > 4 and not (m[4] as Array).has(map_id):
				continue
			if prop.contains(m[0]):
				var pos: Vector3 = (n as Node3D).global_position + Vector3(0, 1.0, 0)
				if _room_for(placed, m[1], pos):
					_loop(m[1], pos, m[2], m[3])
					placed.append([m[1], pos])
				break
	# Water: lapping on wide water, a stream along long thin water, drips on small pools.
	var waters := 0
	for w in map.find_children("*", "GeometryInstance3D", true, false):
		if not WaterCheck.is_water(w) or waters >= 8:
			continue
		var box := _box(w as GeometryInstance3D)
		var top := box.end.y
		var sx := box.size.x
		var sz := box.size.z
		if WATER_KIND.has(map_id):
			var kind: String = WATER_KIND[map_id]
			var c0 := box.get_center()
			if _room_for(placed, kind, c0):
				_loop(kind, Vector3(c0.x, top + 0.2, c0.z), -12.0, 8.0)
				placed.append([kind, c0])
				waters += 1
		elif sx * sz < 30.0:
			_loop("drip", Vector3(box.get_center().x, top + 0.3, box.get_center().z), -8.0, 8.0)
			waters += 1
		elif maxf(sx, sz) > 3.0 * minf(sx, sz):
			var along := Vector3(1, 0, 0) if sx > sz else Vector3(0, 0, 1)
			var length := maxf(sx, sz)
			var count := clampi(int(length / 12.0), 1, 4)
			for k in count:
				var c := box.get_center() + along * (length * ((k + 0.5) / count - 0.5))
				_loop("water_flow", Vector3(c.x, top + 0.3, c.z), -6.0, 14.0)
				waters += 1
		else:
			var c := box.get_center()
			for off in [Vector3(-sx * 0.45, 0, 0), Vector3(sx * 0.45, 0, 0), Vector3(0, 0, -sz * 0.45), Vector3(0, 0, sz * 0.45)]:
				_loop("water_lap", Vector3(c.x, top + 0.2, c.z) + off, -6.0, 16.0)
				waters += 1
	if _debug:
		print("SOUNDLIFE %s machines=%d water=%d %s" % [map_id, placed.size(), waters, placed])


func _room_for(placed: Array, loop: String, pos: Vector3) -> bool:
	var same := 0
	for p: Array in placed:
		if p[0] == loop:
			same += 1
			if (p[1] as Vector3).distance_to(pos) < SPACING:
				return false
	return same < MAX_PER_LOOP


func _box(w: GeometryInstance3D) -> AABB:
	if w is CSGBox3D:
		var s: Vector3 = (w as CSGBox3D).size
		return w.global_transform * AABB(-s / 2.0, s)
	return w.global_transform * (w as VisualInstance3D).get_aabb()


func _loop(name: String, pos: Vector3, db: float, range_: float) -> void:
	var s := _stream(SPOT_DIR % name)
	if s == null:
		return
	if "loop" in s:
		s.loop = true
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = db
	p.max_distance = range_
	p.unit_size = range_ / 4.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	p.bus = _bus()
	add_child(p)
	p.global_position = pos
	p.play(_rng.randf_range(0.0, 3.0))
