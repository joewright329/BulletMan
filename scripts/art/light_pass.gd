## Lighting pass for all 13 maps (visual audit vs Halo 3 / Reach, 2026-12-19; Joe approved).
## Added to every map by Maps.build, so no map script needs to know about it. Once the map
## has built its WorldEnvironment it adds:
##   - reflections: screen-space reflections plus one box-projected reflection probe over
##     the play space, so tile, metal, glass and wet floors pick up the room
##   - bounce light, contact shadows and soft shadow lamps on maps that don't have them yet
##   - bloom on every map, kept subtle
##   - per-map exposure fixes: Polar Outpost and Orbital Station no longer wash out,
##     Sunken Base and High Roller are easier to read
##   - a small fill light that rides with the camera, so the first-person gun never goes
##     black in a dark room
## This builds the High version; the graphics setting (scripts/gfx.gd, Low / Medium / High)
## then turns it down to suit the computer, and can turn it back up mid-match.
extends Node

const Atmos := preload("res://scripts/art/atmos.gd")
const Gfx := preload("res://scripts/gfx.gd")
const BakedGI := preload("res://scripts/art/baked_gi.gd")

## Per map: exposure (multiplier), aces (switch to ACES with this white), fog (volumetric
## fog density multiplier), probe [centre, size, interior], fill (gun fill light energy).
const TUNE := {
	"desert": {"probe": [Vector3(0, 9, 0), Vector3(110, 20, 110), false], "fill": 0.25},
	"underwater": {"exposure": 1.3, "fog": 0.55, "probe": [Vector3(0, 4.5, 0), Vector3(80, 15, 80), true], "fill": 0.7},
	"space": {"exposure": 0.8, "contrast": 1.02, "white": 8.0, "sun": 0.7, "aces": 6.0, "probe": [Vector3(0, 6, 0), Vector3(84, 14, 54), true], "fill": 0.35},
	"rainforest": {"probe": [Vector3(0, 8, 0), Vector3(80, 18, 80), false], "fill": 0.35},
	"antarctica": {"exposure": 0.54, "contrast": 1.2, "saturation": 1.03, "ambient": 0.78, "ambient_tint": Color(0.9, 0.96, 1.06), "fog": 0.75, "sun": 0.9, "probe": [Vector3(0, 8, 0), Vector3(90, 18, 90), false], "fill": 0.25},
	"steel_mill": {"probe": [Vector3(0, 6, 0), Vector3(80, 14, 80), true], "fill": 0.5},
	"data_centre": {"exposure": 0.9, "neutral": 0.6, "probe": [Vector3(0, 5, 0), Vector3(70, 12, 70), true], "fill": 0.4},
	"mine": {"exposure": 1.45, "fog": 0.5, "ambient": 1.6, "neutral": 0.7, "cool_fill": [[Vector3(0, 8.5, 0), 2.6, 18.0], [Vector3(-19, 3.5, 19), 1.2, 10.0], [Vector3(19, 3.5, -19), 1.2, 10.0], [Vector3(0, 2.5, -15), 1.0, 9.0], [Vector3(0, 2.5, 15), 1.0, 9.0]], "probe": [Vector3(0, 5, 0), Vector3(80, 16, 80), true], "fill": 0.6},
	"wet_market": {"exposure": 0.84, "neutral": 0.55, "fog": 0.7, "white": 3.0, "probe": [Vector3(5, 6, -4), Vector3(82, 13, 56), true], "fill": 0.35},
	"haunted_house": {"probe": [Vector3(0, 3.5, 0), Vector3(60, 15, 60), true], "fill": 0.6},
	"office": {"exposure": 1.22, "ambient": 1.25, "gi": 0.55, "probe": [Vector3(6, 4.5, 0), Vector3(66, 9.5, 31), true], "fill": 0.45},
	"beach": {"probe": [Vector3(0, 8, 0), Vector3(90, 18, 90), false], "fill": 0.2},
	"casino": {"exposure": 1.15, "fog": 0.75, "probe": [Vector3(4, 5, -4), Vector3(66, 10, 52), true], "fill": 0.75},
}

## Photo skies (next round, 2026-12-19): [texture in assets/textures/sky, horizon_v, energy].
const SKY := {
	"desert": [0.49, 1.0], "rainforest": [0.5, 0.95], "beach": [0.77, 1.0],
	"antarctica": [0.47, 0.9], "haunted_house": [0.46, 1.1], "steel_mill": [0.49, 0.9],
	"office": [0.5, 1.1],
}

var map_id := ""
var _fill: OmniLight3D
var _tune := {}


static func attach(map: Node3D, id: String) -> void:
	var lp: Node = load("res://scripts/art/light_pass.gd").new()
	lp.name = "LightPass"
	lp.map_id = id
	map.add_child(lp)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_tune = TUNE.get(map_id, {})
	await get_tree().process_frame   # the map builds its environment in its own _ready
	var map := get_parent() as Node3D
	var env: Environment = null
	for we in map.find_children("*", "WorldEnvironment", true, false):
		env = (we as WorldEnvironment).environment
		break
	if env == null:
		return
	if SKY.has(map_id) and env.sky and not OS.get_cmdline_user_args().has("--old-sky"):
		var sk: Array = SKY[map_id]
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/photo_sky.gdshader")
		sm.set_shader_parameter("sky_tex", load("res://assets/textures/sky/%s.jpg" % map_id))
		sm.set_shader_parameter("horizon_v", sk[0])
		sm.set_shader_parameter("energy", sk[1])
		env.sky.sky_material = sm
		# let the photo show through the haze instead of fogging it out
		env.fog_sky_affect = minf(env.fog_sky_affect, 0.35)
		env.volumetric_fog_sky_affect = minf(env.volumetric_fog_sky_affect, 0.35)
	# reflections
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	var pr: Array = _tune.get("probe", [Vector3(0, 8, 0), Vector3(90, 18, 90), false])
	var probe := ReflectionProbe.new()
	probe.name = "RoomReflections"
	probe.size = pr[1]
	probe.box_projection = true
	# Reflections only: the probe must not replace the map's own ambient light (an interior
	# probe did, and lit rooms went white or black), so it is never "interior" and adds no ambient.
	probe.interior = false
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.intensity = 0.8
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.enable_shadows = true
	probe.max_distance = 0.0
	probe.mesh_lod_threshold = 4.0
	map.add_child(probe)
	probe.global_position = pr[0]
	# baked bounce light over the same box, on indoor maps (High graphics)
	if pr[2] or _tune.has("gi"):
		BakedGI.attach(map, pr[0], pr[1], float(_tune.get("gi", 1.0)))
	# bounce light and soft shadow lamps where a map hasn't had them yet
	if not env.ssil_enabled:
		Atmos.gi(env)
		Atmos.soften(map)
	# bloom, subtle, on every map
	if not env.glow_enabled:   # maps that already glow keep their own tuning
		env.glow_enabled = true
		env.glow_intensity = 0.5
		env.glow_bloom = 0.02
		env.glow_hdr_threshold = 1.2
	# exposure fixes
	if _tune.has("aces"):
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_white = float(_tune["aces"])
	env.tonemap_exposure *= float(_tune.get("exposure", 1.0))
	env.ambient_light_energy *= float(_tune.get("ambient", 1.0))
	if _tune.has("contrast") or _tune.has("saturation"):   # levelling pass: flat maps get some punch
		if not env.adjustment_enabled:
			env.adjustment_enabled = true
			env.adjustment_brightness = 1.0
			env.adjustment_contrast = 1.0
			env.adjustment_saturation = 1.0
		env.adjustment_contrast *= float(_tune.get("contrast", 1.0))
		env.adjustment_saturation *= float(_tune.get("saturation", 1.0))
	# audit 2 (2026-12-19): pull strong colour casts back toward grey, tint the ambient, cool fills
	if _tune.has("neutral"):
		var k := float(_tune["neutral"])
		env.volumetric_fog_albedo = _grey(env.volumetric_fog_albedo, k)
		env.volumetric_fog_emission = _grey(env.volumetric_fog_emission, k)
		env.fog_light_color = _grey(env.fog_light_color, k)
		env.ambient_light_color = _grey(env.ambient_light_color, k)
	if _tune.has("ambient_tint"):
		env.ambient_light_color = env.ambient_light_color * (_tune["ambient_tint"] as Color)
	if _tune.has("white"):
		env.tonemap_white = float(_tune["white"])
	if _tune.has("sun"):   # harsh sunlit panels / snow: a softer key light
		for dl in map.find_children("*", "DirectionalLight3D", true, false):
			(dl as DirectionalLight3D).light_energy *= float(_tune["sun"])
	for cf in _tune.get("cool_fill", []):
		var l := OmniLight3D.new()
		l.light_color = Color(0.62, 0.78, 1.0)
		l.light_energy = float(cf[1])
		l.omni_range = float(cf[2])
		l.shadow_enabled = false
		map.add_child(l)
		l.global_position = cf[0]
	if env.volumetric_fog_enabled and _tune.has("fog"):
		env.volumetric_fog_density *= float(_tune["fog"])
	if env.fog_enabled and _tune.has("fog"):
		env.fog_density *= float(_tune["fog"])
	# graphics setting: maps soften their lamps a frame late, so wait for that too
	await get_tree().process_frame
	if is_inside_tree():
		Gfx.apply_map(map)


static func _grey(c: Color, k: float) -> Color:
	var l := c.get_luminance()
	return c.lerp(Color(l, l, l, c.a), k)


## Gun fill light: a dim, short, shadowless light just in front of whichever camera is
## active, so the first-person gun and hands stay readable in the dark.
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _fill == null or not is_instance_valid(_fill):
		_fill = OmniLight3D.new()
		_fill.name = "GunFill"
		_fill.light_color = Color(1.0, 0.96, 0.9)
		_fill.light_energy = float(_tune.get("fill", 0.4))
		_fill.omni_range = 1.4
		_fill.omni_attenuation = 2.0
		_fill.shadow_enabled = false
		_fill.light_specular = 0.3
	if _fill.get_parent() != cam:
		if _fill.get_parent():
			_fill.get_parent().remove_child(_fill)
		cam.add_child(_fill)
		_fill.position = Vector3(-0.15, 0.25, 0.1)
