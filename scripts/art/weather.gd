extends Node
## Weather and timed events (next-round upgrade 9, Joe approved 2026-12-19). Every couple
## of minutes a map gets a short spell of its own weather: a dust storm in the Desert, a
## blizzard at Polar Outpost, a downpour in the Jungle, lightning over Hollow Manor, clouds
## over the Lagoon, a power dip in the Office, Server Farm, Sunken Base and Deep Shaft.
##
## Looks and sound only, and mild enough to stay fair: haze thickens but you can still see
## across the map, lights dip but never go out, the gun stays lit. Movement, gravity and
## jumping never change. The timing comes from the clock, so every player gets the same
## spell at the same moment with no network traffic. Lobby setting "weather" turns it off.

const Gfx := preload("res://scripts/gfx.gd")

## map: [kind, seconds between spells, seconds a spell lasts]
const EVENTS := {
	"desert": ["dust", 150.0, 30.0],
	"antarctica": ["snow", 140.0, 35.0],
	"rainforest": ["rain", 130.0, 35.0],
	"haunted_house": ["lightning", 120.0, 30.0],
	"beach": ["clouds", 160.0, 30.0],
	"office": ["power", 150.0, 18.0],
	"data_centre": ["power", 170.0, 18.0],
	"underwater": ["power", 160.0, 16.0],
	"mine": ["power", 140.0, 16.0],
}
const RAMP := 5.0   # seconds to build up and to clear

var map_id := ""
var env: Environment
var sun: DirectionalLight3D
var _base := {}
var _parts: GPUParticles3D
var _snd: AudioStreamPlayer
var _flash := 0.0
var _next_flash := 0.0
var _k := 0.0
var _idle := true
var _rng := RandomNumberGenerator.new()
var forced := -1.0   # tests: hold the spell at this strength (--weather=1)


static func attach(map: Node3D, id: String) -> void:
	if not EVENTS.has(id):
		return
	var w: Node = load("res://scripts/art/weather.gd").new()
	w.name = "Weather"
	w.map_id = id
	map.add_child(w)


func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name() == "headless":
		return
	var net := get_node_or_null("/root/Net")
	if net and not bool(net.settings.get("weather", true)):
		return
	for a in OS.get_cmdline_user_args():
		if a == "--no-weather":
			return
		if a.begins_with("--weather="):
			forced = float(a.substr(10))
	for i in 6:
		await get_tree().process_frame
	var map := get_parent()
	for we in map.find_children("*", "WorldEnvironment", true, false):
		env = (we as WorldEnvironment).environment
		break
	for l in map.find_children("*", "DirectionalLight3D", true, false):
		sun = l
		break
	if env == null:
		return
	_base = {"exposure": env.tonemap_exposure, "fog": env.fog_density, "vfog": env.volumetric_fog_density,
		"fog_col": env.fog_light_color, "vfog_col": env.volumetric_fog_albedo, "sun": sun.light_energy if sun else 1.0}
	_rng.seed = hash(map_id)
	var kind: String = EVENTS[map_id][0]
	_parts = _make_particles(kind)
	if _parts:
		map.add_child(_parts)
	var snd := {"dust": "wind", "snow": "wind", "rain": "steam", "lightning": "wind", "clouds": "wind", "power": "hum"}
	_snd = AudioStreamPlayer.new()
	_snd.stream = load("res://assets/audio/spots/%s.ogg" % snd[kind])
	if _snd.stream is AudioStreamOggVorbis:
		(_snd.stream as AudioStreamOggVorbis).loop = true
	if AudioServer.get_bus_index("Ambience") >= 0:
		_snd.bus = "Ambience"
	_snd.volume_db = -60.0
	add_child(_snd)
	set_process(true)


## 0..1: how far into a spell we are, from the shared clock.
func strength() -> float:
	if forced >= 0.0:
		return forced
	var e: Array = EVENTS[map_id]
	var period: float = e[1]
	var length: float = e[2]
	var t := fmod(Time.get_unix_time_from_system() + float(hash(map_id) % 997), period)
	if t > length:
		return 0.0
	return clampf(minf(t, length - t) / RAMP, 0.0, 1.0)


func _process(delta: float) -> void:
	var target := strength()
	_k = target if forced >= 0.0 else move_toward(_k, target, delta / RAMP * 2.0)
	var k := smoothstep(0.0, 1.0, _k)
	var kind: String = EVENTS[map_id][0]
	if k <= 0.0 and _idle:
		return   # between spells: leave the map's own settings alone
	_idle = k <= 0.0   # one last pass at 0 puts everything back
	match kind:
		"dust":
			_haze(k, 3.0, Color(0.85, 0.62, 0.4))
			_dim_sun(k, 0.55)
		"snow":
			_haze(k, 2.6, Color(0.85, 0.9, 1.0))
			_dim_sun(k, 0.5)
		"rain":
			_haze(k, 1.6, Color(0.5, 0.58, 0.55))
			_dim_sun(k, 0.45)
			env.tonemap_exposure = float(_base.exposure) * lerpf(1.0, 0.85, k)
		"clouds":
			_dim_sun(k, 0.4)
			env.tonemap_exposure = float(_base.exposure) * lerpf(1.0, 0.88, k)
		"lightning":
			_haze(k, 1.4, Color(0.5, 0.55, 0.7))
			_lightning(delta, k)
		"power":
			_power(delta, k)
	if _parts:
		_parts.emitting = k > 0.05
		_parts.amount_ratio = k
		var cam := get_viewport().get_camera_3d()
		if cam:
			_parts.global_position = cam.global_position + Vector3(0, 4, 0)
	if _snd:
		var want := lerpf(-60.0, -14.0 if kind != "power" else -20.0, k)
		_snd.volume_db = want
		if k > 0.02 and not _snd.playing:
			_snd.play()
		elif k <= 0.02 and _snd.playing:
			_snd.stop()


func _haze(k: float, mult: float, col: Color) -> void:
	if env.fog_enabled:
		env.fog_density = float(_base.fog) * lerpf(1.0, mult, k)
		env.fog_light_color = (_base.fog_col as Color).lerp(col, k * 0.6)
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = float(_base.vfog) * lerpf(1.0, mult, k)
		env.volumetric_fog_albedo = (_base.vfog_col as Color).lerp(col, k * 0.6)


func _dim_sun(k: float, to: float) -> void:
	if sun:
		sun.light_energy = float(_base.sun) * lerpf(1.0, to, k)


func _lightning(delta: float, k: float) -> void:
	_next_flash -= delta
	if k > 0.5 and _next_flash <= 0.0:
		_flash = 0.18
		_next_flash = _rng.randf_range(3.0, 8.0)
	_flash = maxf(_flash - delta, 0.0)
	var f := 1.0 + (1.4 if _flash > 0.09 or (_flash > 0.0 and _flash < 0.04) else 0.0)
	env.tonemap_exposure = float(_base.exposure) * f
	if sun:
		sun.light_energy = float(_base.sun) * (1.0 + (f - 1.0) * 3.0)


## Lights dip and stutter, never out: the gun fill light keeps the gun readable.
func _power(delta: float, k: float) -> void:
	_next_flash -= delta
	if k > 0.3 and _next_flash <= 0.0:
		_flash = _rng.randf_range(0.05, 0.25)
		_next_flash = _rng.randf_range(0.4, 2.5)
	_flash = maxf(_flash - delta, 0.0)
	var dip := lerpf(1.0, 0.62, k) * (0.8 if _flash > 0.0 else 1.0)
	env.tonemap_exposure = float(_base.exposure) * dip


func _make_particles(kind: String) -> GPUParticles3D:
	if not kind in ["dust", "snow", "rain"]:
		return null
	var p := GPUParticles3D.new()
	p.name = "WeatherParticles"
	p.amount = Gfx.count({"dust": 1400, "snow": 2600, "rain": 3000}[kind])
	p.lifetime = {"dust": 2.5, "snow": 5.0, "rain": 1.0}[kind]
	p.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 30, 60))
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 6, 22)
	var quad := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	match kind:
		"dust":
			pm.direction = Vector3(1, 0, 0.3)
			pm.spread = 12.0
			pm.initial_velocity_min = 14.0
			pm.initial_velocity_max = 22.0
			pm.gravity = Vector3(0, -0.5, 0)
			pm.color = Color(0.82, 0.62, 0.42, 0.35)
			pm.scale_min = 0.6
			pm.scale_max = 1.6
			quad.size = Vector2(0.5, 0.08)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
			pm.particle_flag_align_y = true
		"snow":
			pm.direction = Vector3(0.6, -1, 0.2)
			pm.spread = 25.0
			pm.initial_velocity_min = 2.0
			pm.initial_velocity_max = 5.0
			pm.gravity = Vector3(1.5, -1.5, 0.3)
			pm.color = Color(1, 1, 1, 0.85)
			pm.scale_min = 0.5
			pm.scale_max = 1.2
			quad.size = Vector2(0.05, 0.05)
		"rain":
			pm.direction = Vector3(0.1, -1, 0)
			pm.spread = 3.0
			pm.initial_velocity_min = 16.0
			pm.initial_velocity_max = 20.0
			pm.gravity = Vector3(0, -9.8, 0)
			pm.color = Color(0.75, 0.8, 0.85, 0.35)
			quad.size = Vector2(0.015, 0.5)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	quad.material = mat
	p.process_material = pm
	p.draw_pass_1 = quad
	return p
