extends "res://scripts/art/map_kit.gd"
## Office: "Head Office". Two open-plan floors around a tall atrium with a
## grand stair, cubicles everywhere, glass meeting rooms upstairs, the boss's
## corner office, a break room, a server closet and an enclosed fire stair.
## Identity: sightlines. Lots of see-through partitions (the glass in this
## building is long gone above waist height, so you can shoot through the
## frames but not walk through them), low cubicle walls, and the atrium you can
## see across from either floor.
## Twist (movement never changes): every ~70 s the automatic blinds come down
## on every meeting room and the atrium rail for 25 s. Blinds hide you but
## don't stop bullets, so for a while nobody can see who's in which room.

const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Atmos := preload("res://scripts/art/atmos.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
## Photographic Meshy surfaces and props (map upgrade 2026-12-19); false = the old code-drawn look.
const REAL := true

const BX := 20.0     # building half size
const BZ := 15.0
const UP := 4.5      # upstairs floor
const TOP := 9.0     # roof
const AX := 6.0      # atrium half size
const AZ := 5.0
const SILL := 1.2    # solid lower part of glass partitions
const HEAD := 2.2    # solid head rail starts here (doors are full height)
## East wing (6-player update): mail room downstairs, archive upstairs, its own stair.
const WX := 32.0     # east wing reaches out to here
const WZ := 7.0      # east wing half depth
const WING_DOOR_Z := 2.0
## Expansion (Joe, 2026-12-20: "more expansive"): a loading yard outside the north
## wall and a walkable roof with a skylight over the atrium, joined by two outside stairs.
const DOCK_W := 5.0          # dock door in the north wall, centred on x = 0
const DOCK_SPLIT := 10.0     # the north wall is built in two runs, split here
const BACK_DOOR_X := 18.75   # break room back door
const YARD_Z := -29.0        # yard's far wall
const YARD_X0 := -22.0
const YARD_X1 := 33.0
const ROOF := TOP + 0.5      # roof deck height

## Team bases (Capture the Flag; team sides split around these).
## Round 4 (Joe): flags further apart. Red in the lobby corner, blue in the east wing
## mail room (two ways in: the wing door and the archive stair). Was 37 m apart, now 49 m.
const FLAG_BASES := [Vector3(-17, 0.2, 12), Vector3(29.5, 0.2, -3)]

const BOT_ROUTES := {
	"lobby": [Vector3(-10, 0, 11), Vector3(10, 0, 11)],
	"atrium stair": [Vector3(-5.5, 0, 3.8), Vector3(6.4, UP, 3.8), Vector3(10, UP, 0)],
	"fire stair": [Vector3(-17.8, 0, -4), Vector3(-17.8, UP, -12.8), Vector3(-15, UP, -7)],
	"west desks": [Vector3(-14, 0, -6), Vector3(-9, 0, 6)],
	"east desks": [Vector3(14, 0, 6), Vector3(9, 0, -6)],
	"upstairs loop": [Vector3(-10, UP, -7), Vector3(10, UP, -7), Vector3(10, UP, 7), Vector3(-10, UP, 7)],
	"corner office": [Vector3(10, UP, 7), Vector3(10, UP, 9.5), Vector3(16, UP, 12)],
	"east wing": [Vector3(17, 0, 2), Vector3(23, 0, 2), Vector3(21.8, 0, -5.8), Vector3(30.5, UP, -5.8), Vector3(27, UP, 3), Vector3(17, UP, -2)],
	"yard": [Vector3(0, 0, -12), Vector3(0, 0, -20), Vector3(-12, 0, -26), Vector3(16, 0, -26), Vector3(26, 0, -14), Vector3(18.75, 0, -12)],
	"roof west": [Vector3(-6, 0, -17), Vector3(-17.5, UP + 0.25, -17.4), Vector3(-6.75, ROOF, -17.4), Vector3(-12, ROOF, -6), Vector3(-12, ROOF, 6)],
	"roof east": [Vector3(30.75, UP, -5.8), Vector3(31.2, UP, -8.5), Vector3(20.0, ROOF, -8.4), Vector3(12, ROOF, 0), Vector3(0, ROOF, 9), Vector3(-6, ROOF, -9)],
	"skylight": [Vector3(0, ROOF, -7.5), Vector3(0, UP, 0), Vector3(0, 0, 3)],
}

var look_views := [
	[Vector3(-12, 1.7, 12), Vector3(4, 4, -2)],              # lobby toward the atrium
	[Vector3(-9, UP + 1.7, -7), Vector3(10, UP + 0.5, 7)],   # across the upstairs floor
	[Vector3(5, UP + 1.7, 6.5), Vector3(-4, 0.5, -3)],       # over the atrium rail
	[Vector3(-12, UP + 1.7, -7.5), Vector3(-9, UP + 1.0, -12)], # into a meeting room
	[Vector3(9, UP + 1.7, 9.6), Vector3(17, UP + 1, 13)],    # the corner office
	[Vector3(14, 1.7, -6), Vector3(-10, 1.2, 4)],            # ground floor cubicles
	[Vector3(17, 1.7, 3.5), Vector3(30, 1.2, -2)],           # through the door into the mail room
	[Vector3(21, UP + 1.7, 5.5), Vector3(31, UP + 0.6, -5)],  # east wing archive, stair down
	[Vector3(-19, 1.7, -24.6), Vector3(10, 2, -17)],         # expansion: the loading yard
	[Vector3(-16, ROOF + 1.7, -12), Vector3(10, ROOF, 8)],    # expansion: across the roof
	[Vector3(-3, ROOF + 1.7, -7), Vector3(0, 0, 2)],          # expansion: down the skylight
]

var carpet: Material
var carpet2: Material
var wall_m: Material
var slab_m: Material     # walls and slabs whose underside is a tiled ceiling
var accent_m: Material   # core walls
var sill_m: Material     # solid part under the partition glass
var desk: Material
var partition: Material
var frame: Material
var blind_m: Material
var glass: StandardMaterial3D
# What scripts/art/detail/office.gd dresses: windows [centre, inward, size], partition runs
# [middle at floor level, direction, length], desks [corner of each cubicle].
var windows: Array = []
var glass_runs: Array = []
var desks: Array = []
var partitions: Array = []   # whole upstairs partition walls [from, to]
var blinds: Array = []   # [CSGBox3D, top_y, full height]
var light_k := 1.0   # round 4: REAL look boosts the tubes (ambient is lower)
var lights: Array[Light3D] = []
var env: Environment


func _ready() -> void:
	carpet = PT.material(PT.sand([Color("4a5260"), Color("525a68"), Color("4e5664")], 141), 2.0)
	carpet2 = PT.material(PT.sand([Color("5a4a4e"), Color("625256"), Color("5e4e52")], 142), 2.0)
	wall_m = PT.material(PT.plaster([Color("d8d6d0"), Color("e0ded8"), Color("d0cec8")], Color("a8a6a0"), 143), 3.0)
	desk = PT.material(PT.planks([Color("b8a888"), Color("c2b292"), Color("ccbc9c")], Color("8a7a5a"), 144), 1.0)
	partition = PT.material(PT.sand([Color("6a7480"), Color("727c88"), Color("7a8490")], 145), 1.0)
	frame = PT.material(PT.metal([Color("9aa0a8"), Color("a4aab2"), Color("aeb4bc")], Color("6a7078"), 146), 1.0)
	blind_m = PT.material(PT.planks([Color("e8e4d8"), Color("dedad0"), Color("f0ece0")], Color("b8b4a8"), 147), 0.4)
	if REAL:
		# Graphics swarm (2026-12-22): own clean textures (tools/office_textures.py). White walls,
		# deep teal core walls, walnut under the glass, blue and grey carpet tiles: the wear now
		# comes from what was left lying about, not from dirt on every surface.
		carpet = RM.surface("office", "carpet", 2.0, {"grime": 0.3, "macro": 0.35, "tint": Color(1.4, 1.3, 1.2)})
		carpet2 = RM.surface("office", "carpet2", 2.0, {"grime": 0.1, "macro": 0.35, "tint": Color(1.15, 1.13, 1.1)})
		wall_m = RM.surface("office", "wall", 3.0, {"grime": 0.12, "macro": 0.14, "tint": Color(0.94, 0.94, 0.92)})
		slab_m = RM.surface("office", "wall", 3.0, {"grime": 0.12, "macro": 0.14, "under": "ceiling", "tint": Color(0.94, 0.94, 0.92)})
		accent_m = RM.surface("office", "wall", 3.0, {"grime": 0.25, "macro": 0.3, "roughness": 0.5, "tint": Color(0.20, 0.40, 0.45)})
		desk = RM.surface("office", "veneer", 1.6, {"grime": 0.15, "roughness": 0.55, "tint": Color(0.86, 0.8, 0.74)})
		sill_m = RM.surface("office", "veneer", 1.6, {"grime": 0.15, "roughness": 0.45, "tint": Color(0.60, 0.43, 0.30)})
		partition = RM.surface("office", "partition", 1.2, {"grime": 0.2})
		frame = RM.surface("office", "paintsteel", 2.0, {"grime": 0.3, "tint": Color(0.85, 0.87, 0.9)})
		var bm := StandardMaterial3D.new()   # slatted blinds, mapped in the world so they don't stretch as they drop
		bm.albedo_texture = RM.tex("office", "blind.jpg")
		bm.uv1_triplanar = true
		bm.uv1_world_triplanar = true
		bm.uv1_scale = Vector3.ONE / 0.8
		bm.roughness = 0.7
		blind_m = bm
		for m in [slab_m, carpet, carpet2]:   # the fine grain layer would draw their tile lines again, small and slanted
			(m as ShaderMaterial).set_shader_parameter("detail", 0.0)
	else:
		slab_m = wall_m
		accent_m = wall_m
		sill_m = frame
	glass = glass_mat(Color(0.7, 0.85, 0.95, 0.08))
	_environment()
	_shell()
	_atrium()
	_ground_floor()
	_upstairs()
	_east_wing()
	_yard()
	_roof()
	_skyline()
	_pickups()
	_spawns()
	if REAL:
		_clutter()
	train_stop(Vector3(-4.5, 0.1, 13.8), 90)  # Hitari-san's Line 9
	phases = [["open", 40.0], ["lowering", 3.0], ["closed", 25.0], ["raising", 3.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("3a6aa8")
	sm.sky_horizon_color = Color("b8c8d8")
	sm.ground_bottom_color = Color("4a4e54")
	sm.ground_horizon_color = Color("8a949e")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 0.95)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	Atmos.gi(env)   # round 4: bounce light
	Atmos.soften.call_deferred(self)   # round 4: soft shadows
	SoundZones.add(self, [
		{"at": Vector3(-17.8, 4.5, -8.5), "size": Vector3(3.5, 9, 10), "echo": "stair", "wet": 0.55, "music": -5.0, "muffle": 2500.0},
		{"at": Vector3(26, UP + 2.2, 0), "size": Vector3(12, 4.4, 14), "echo": "room", "wet": 0.3, "music": -8.0, "muffle": 1200.0},
		{"at": Vector3(26, 2.2, 0), "size": Vector3(12, 4.4, 14), "echo": "room", "wet": 0.35, "music": -6.0, "muffle": 1800.0},
		{"at": Vector3(0, 4.5, 0), "size": Vector3(40, 9, 30), "echo": "room", "wet": 0.18},
	])   # round 4: echo and music by area
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -50, 0)
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)
	if REAL:   # map upgrade: less washed out, deeper shadows
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.9
		env.ambient_light_energy = 0.32
		env.ssao_intensity = 1.1
		env.adjustment_enabled = true
		env.adjustment_saturation = 0.95
		env.adjustment_contrast = 1.06
		# round 2 (loading art): long abandoned. Grey overcast daylight through dirty windows,
		# dust hanging in the air, half the ceiling lights dead.
		# Colour fix (audit 2, 2026-12-20): the old green-grey cast read as a green filter, so
		# daylight is now neutral overcast and the tubes cool white, like Halo 3 / Reach offices.
		sm.sky_top_color = Color("8c9298")
		sm.sky_horizon_color = Color("c6c8ca")
		# Graphics swarm: the storm is clearing. A low warm sun from the south-west comes in
		# through the windows (detail/office.gd) and the skylight, against cool ceiling panels.
		sun.rotation_degrees = Vector3(-27, -50, 0)
		sun.light_color = Color(1.0, 0.91, 0.78)
		sun.light_energy = 1.9
		sun.light_volumetric_fog_energy = 0.45
		env.ambient_light_color = Color(0.82, 0.84, 0.88)
		env.ambient_light_energy = 0.23   # round 4: less flat fill, lamps do more
		light_k = 1.8
		env.tonemap_exposure = 0.82
		Atmos.air(env, {"density": 0.025, "albedo": Color(0.85, 0.85, 0.86), "anisotropy": 0.55, "length": 48.0, "ambient": 0.2})
		Atmos.grade(env, 0.8, 1.08)


var _light_n := 0
var fx   # round 3: flickering tubes, drips, hum (LifeFx)


func _ceiling_light(pos: Vector3) -> void:
	_light_n += 1
	if REAL and _light_n % 3 == 0:   # round 2: a dead tube, no light
		box(self, pos + Vector3(0, 0.05, 0), Vector3(1.8, 0.08, 0.6), glow(Color(0.5, 0.5, 0.5), 0.0), false)
		return
	var tube_m := glow(Color(0.95, 0.98, 1.0), 0.9 if REAL else 1.5)
	var l := lamp(self, pos + Vector3(0, -0.4, 0), Color(0.96, 0.98, 1.0) if REAL else Color(1.0, 0.98, 0.94), 0.75 if REAL else 0.9, 9.0)
	if REAL and (_light_n % 5 == 1 or _light_n % 11 == 4):   # round 3: a failing tube that stutters
		if fx == null:
			fx = LifeFx.new()
			add_child(fx)
		box(self, pos + Vector3(0, 0.06, 0), Vector3(1.8, 0.08, 0.6), tube_m, false)
		fx.flicker(l, tube_m, "dying" if _light_n % 11 == 4 else "flicker")
		if _light_n % 10 == 1:
			fx.sound("hum", pos, -2.0, 8.0)
		return
	box(self, pos + Vector3(0, 0.05, 0), Vector3(1.8, 0.08, 0.6), tube_m, false)
	lights.append(l)


## A strip of window on the inside of an outer wall (looks only; never throws a shadow, so
## the sun can come in where the detail script opens the wall for it).
func _window(at: Vector3, size: Vector3) -> void:
	var b := box(self, at, size, _view_mat(), false)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inward := Vector3(0, 0, -signf(at.z)) if size.z < 0.1 else Vector3(-1 if at.x > 0.0 else 1, 0, 0)
	windows.append([at, inward, size])


## A see-through partition from a to b (along x or z): solid sill and head rail,
## open between them, with a blind that drops into the gap. door_at < 0 = no door.
func _glass_wall(a: Vector3, b: Vector3, door_at := -1.0, door_w := 1.6) -> void:
	partitions.append([a, b])
	var along := b - a
	var length := along.length()
	var dir := along / length
	var pieces := [[0.0, length]]
	if door_at >= 0.0:
		var m := length * door_at
		pieces = [[0.0, m - door_w / 2.0], [m + door_w / 2.0, length]]
	var h := (TOP - UP if a.y >= UP else UP) - 0.3
	for pc in pieces:
		var l0: float = pc[0]
		var l1: float = pc[1]
		if l1 - l0 < 0.05:
			continue
		var mid := a + dir * ((l0 + l1) / 2.0)
		var len_v := _len(dir, l1 - l0)
		var th := _thick(dir, 0.12)
		box(self, mid + Vector3(0, SILL / 2.0, 0), len_v + th + Vector3(0, SILL, 0), sill_m)
		box(self, mid + Vector3(0, (HEAD + h) / 2.0, 0), len_v + th + Vector3(0, h - HEAD, 0), wall_m)
		box(self, mid + Vector3(0, (SILL + HEAD) / 2.0, 0), len_v + _thick(dir, 0.02) + Vector3(0, HEAD - SILL, 0), glass, false)
		glass_runs.append([mid, dir, l1 - l0])
		var bl := box(self, mid + Vector3(0, HEAD - 0.1, 0), len_v + _thick(dir, 0.05) + Vector3(0, 0.2, 0), blind_m, false)
		blinds.append([bl, mid.y + HEAD, HEAD - SILL])
	# lintel over the door
	if door_at >= 0.0:
		var dm := a + dir * (length * door_at)
		box(self, dm + Vector3(0, (2.6 + h) / 2.0, 0), _len(dir, door_w) + _thick(dir, 0.12) + Vector3(0, h - 2.6, 0), wall_m)


func _shell() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(BX * 2 + 30, 1, BZ * 2 + 30), RM.surface("office", "concrete", 3.0, {"two_scale": 0.5}) if REAL else PT.material(PT.blocks([Color("5a5c60"), Color("626468")], Color("3a3c40"), 148), 2.0))
	box(self, Vector3(0, 0.05, 0), Vector3(BX * 2, 0.1, BZ * 2), carpet)
	_roof_slab()   # expansion: walkable roof with a skylight over the atrium
	# outer walls with ribbon windows (glow strips outside are the view)
	box(self, Vector3(0, TOP / 2.0, BZ), Vector3(BX * 2 + 0.6, TOP, 0.5), wall_m)
	for y in [2.2, UP + 2.2]:
		_window(Vector3(0, y, BZ - 0.27), Vector3(BX * 2 - 1, 1.6, 0.04))
	# Expansion (2026-12-20): the north wall opens onto the loading yard: a wide dock
	# door in the middle and the break room's back door in the corner.
	wall(self, Vector3(-BX - 0.3, 0, -BZ), Vector3(DOCK_SPLIT, 0, -BZ), UP, 0.5, wall_m, DOCK_W, 3.6, (BX + 0.3) / (BX + 0.3 + DOCK_SPLIT))
	wall(self, Vector3(DOCK_SPLIT, 0, -BZ), Vector3(BX + 0.3, 0, -BZ), UP, 0.5, wall_m, 1.8, 2.7, (BACK_DOOR_X - DOCK_SPLIT) / (BX + 0.3 - DOCK_SPLIT))
	box(self, Vector3(0, (UP + TOP) / 2.0, -BZ), Vector3(BX * 2 + 0.6, TOP - UP, 0.5), wall_m)
	_window(Vector3(0, UP + 2.2, -(BZ - 0.27)), Vector3(BX * 2 - 1, 1.6, 0.04))
	for seg in [[-BX + 0.5, -DOCK_W / 2.0 - 0.4], [DOCK_W / 2.0 + 0.4, BACK_DOOR_X - 1.3], [BACK_DOOR_X + 1.3, BX - 0.5]]:
		_window(Vector3((seg[0] + seg[1]) / 2.0, 2.2, -(BZ - 0.27)), Vector3(seg[1] - seg[0], 1.6, 0.04))
	box(self, Vector3(-BX, TOP / 2.0, 0), Vector3(0.5, TOP, BZ * 2 + 0.6), wall_m)
	for y in [2.2, UP + 2.2]:
		_window(Vector3(-(BX - 0.27), y, 0), Vector3(0.04, 1.6, BZ * 2 - 1))
	# east wall: doors through to the east wing (one downstairs, two upstairs)
	# Layout pass 2: a second ground-floor door into the east wing at z = -3.5, so
	# the wing (and the east flag) is no longer held from one doorway (round 3).
	wall(self, Vector3(BX, 0, -BZ - 0.3), Vector3(BX, 0, -1.0), UP, 0.5, wall_m, 1.8, 2.7, (BZ + 0.3 - 3.5) / (BZ - 0.7))
	wall(self, Vector3(BX, 0, -1.0), Vector3(BX, 0, BZ + 0.3), UP, 0.5, wall_m, 2.2, 2.7, (1.0 + WING_DOOR_Z) / (BZ + 1.3))
	wall(self, Vector3(BX, UP, -BZ - 0.3), Vector3(BX, UP, 1.0), TOP - UP, 0.5, wall_m, 1.8, 2.5, (BZ + 0.3 - 2.0) / (BZ + 1.3))
	wall(self, Vector3(BX, UP, 1.0), Vector3(BX, UP, BZ + 0.3), TOP - UP, 0.5, wall_m, 1.8, 2.5, 3.0 / (BZ - 0.7))
	# only where it is really an outside wall (behind the middle part is the east wing)
	for seg in [[2.2, -BZ + 0.5, -WZ - 0.4], [2.2, WZ + 0.4, BZ - 0.5], [UP + 2.2, -BZ + 0.5, -WZ - 0.4], [UP + 2.2, WZ + 0.4, BZ - 0.5]]:
		_window(Vector3(BX - 0.27, seg[0], (seg[1] + seg[2]) / 2.0), Vector3(0.04, 1.6, seg[2] - seg[1]))
	# upstairs floor slab with the atrium hole and the fire-stair hole
	var y := UP - 0.15
	var slabs := [[Vector3(0, y, -(AZ + BZ) / 2.0), Vector3(BX * 2, 0.3, BZ - AZ)],
			[Vector3(0, y, (AZ + BZ) / 2.0), Vector3(BX * 2, 0.3, BZ - AZ)],
			[Vector3((AX + BX) / 2.0, y, 0), Vector3(BX - AX, 0.3, AZ * 2)],
			[Vector3(-(AX + BX) / 2.0 + 1.25, y, 0), Vector3(BX - AX - 2.5, 0.3, AZ * 2)]]
	for sl in slabs:
		box(self, sl[0], sl[1], slab_m)
		box(self, sl[0] + Vector3(0, 0.155, 0), sl[1] * Vector3(1, 0, 1) + Vector3(0, 0.01, 0), carpet2, false)
	# fire stair in the west, boxed in on the ground floor, open at the top
	if REAL:   # round 2: real steps over the same slope
		stairs(self, Vector3(-BX + 1.25, 0, 5.0), Vector3(-BX + 1.25, UP, -4.9), 2.2, frame, frame)
	else:
		wedge(self, Vector3(-BX + 1.25, 0, 5.0), Vector3(-BX + 1.25, UP, -4.9), 2.2, frame)
	wall(self, Vector3(-BX + 2.5, 0, -BZ), Vector3(-BX + 2.5, 0, 6.5), UP - 0.3, 0.2, accent_m, 1.6, 2.5, 0.92)
	box(self, Vector3(-BX + 1.25, UP - 0.15, -7.5), Vector3(2.5, 0.3, 5.0), frame)  # top landing
	box(self, Vector3(-BX + 2.55, UP + 0.5, 0), Vector3(0.1, 1.0, 9.8), frame)  # railing at the top
	box(self, Vector3(-BX + 1.25, 0.9, -12.5), Vector3(2.0, 1.8, 1.0), frame, false)  # exit sign wall
	box(self, Vector3(-BX + 1.25, 2.6, 6.4), Vector3(0.8, 0.3, 0.05), glow(Color(0.2, 1.0, 0.4), 2.5), false)  # exit sign


func _atrium() -> void:
	# grand stair along the south edge of the atrium
	if REAL:   # round 2: real steps over the same slope
		stairs(self, Vector3(-AX + 0.5, 0, AZ - 1.2), Vector3(AX + 0.3, UP, AZ - 1.2), 2.2, desk, frame)
	else:
		wedge(self, Vector3(-AX + 0.5, 0, AZ - 1.2), Vector3(AX + 0.3, UP, AZ - 1.2), 2.2, desk)
	# atrium rail upstairs: see-through panels with blinds, gap where the stair arrives
	_glass_wall(Vector3(-AX, UP, -AZ), Vector3(AX, UP, -AZ))
	_glass_wall(Vector3(-AX, UP, AZ), Vector3(AX - 0.2, UP, AZ))
	_glass_wall(Vector3(-AX, UP, -AZ), Vector3(-AX, UP, AZ), 0.5, 2.0)
	_glass_wall(Vector3(AX, UP, -AZ), Vector3(AX, UP, AZ - 2.4), AZ / (AZ * 2.0 - 2.4), 2.0)
	# Layout pass 3 (heavy): a glass-sided bridge straight across the atrium at the
	# upstairs level. Height with a cost: it looks down on the lobby and the whole
	# lobby and both galleries can shoot at it (round 3: no height in the open plan).
	box(self, Vector3(0, UP - 0.15, 0), Vector3(AX * 2, 0.3, 2.0), frame)
	for zs in [-1.0, 1.0]:
		box(self, Vector3(0, UP + 0.5, zs * 0.95), Vector3(AX * 2 - 0.4, 1.0, 0.06), glass_mat(Color(0.75, 0.85, 0.9, 0.18)))
	# lobby sculpture and planters on the atrium floor (cover)
	var orb := CSGSphere3D.new()
	orb.radius = 1.1
	orb.position = Vector3(0, 1.6, -1.5)
	orb.material = glow(Color(0.95, 0.75, 0.3), 0.6)
	if REAL:   # round 3: a tarnished bronze sculpture, not a glowing ball
		var bronze := StandardMaterial3D.new()
		bronze.albedo_color = Color(0.62, 0.44, 0.22)
		bronze.metallic = 0.6
		bronze.roughness = 0.38
		orb.material = bronze
	orb.use_collision = true
	add_child(orb)
	box(self, Vector3(0, 0.4, -1.5), Vector3(1.6, 0.8, 1.6), frame)
	for p in [Vector3(-4.5, 0, -3.8), Vector3(4.5, 0, -3.8)]:
		var pl := box(self, p + Vector3(0, 0.45, 0), Vector3(1.2, 0.9, 1.2), wall_m)
		if REAL:
			pl.visible = false
			Props.place(self, "office", "plant", p, {"fit": Vector3(1.3, 2.4, 1.3), "metal": false})
			continue
		box(self, p + Vector3(0, 1.3, 0), Vector3(1.0, 0.8, 1.0), PT.material(PT.sand([Color("2e5a26"), Color("3a6a2c")], 149), 0.6), false)
	lamp(self, Vector3(0, TOP - 1.0, 0), Color(1.0, 0.98, 0.94), 1.5, 14.0, true)


func _cubicles(x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	# rows of desks with low solid partitions (crouch cover)
	var x := x0
	while x + 3.0 <= x1:
		var z := z0
		while z + 3.2 <= z1:
			box(self, Vector3(x + 1.5, y + 0.65, z + 1.6), Vector3(3.0, 1.3, 0.1), partition)
			box(self, Vector3(x + 0.05, y + 0.65, z + 1.6), Vector3(0.1, 1.3, 3.0), partition)
			desks.append(Vector3(x, y, z))
			var dk := box(self, Vector3(x + 1.5, y + 0.38, z + 0.6), Vector3(2.6, 0.76, 0.8), desk)
			if REAL:   # a Meshy desk with its clutter over the same solid block
				dk.visible = false
				Props.place(self, "office", "desk", Vector3(x + 1.5, y, z + 0.6), {"fit": Vector3(2.6, 1.35, 0.85), "metal": false})
			else:
				box(self, Vector3(x + 1.5, y + 1.0, z + 0.4), Vector3(0.6, 0.4, 0.05), glow(Color(0.4, 0.7, 1.0), 0.8), false)
			z += 3.2 + 1.4
		x += 3.0 + 1.6


func _ground_floor() -> void:
	# lobby (south): reception desk and seating
	var rd := box(self, Vector3(0, 0.55, 10.5), Vector3(6.0, 1.1, 1.0), desk)
	if REAL:
		rd.visible = false
		Props.place(self, "office", "reception", Vector3(0, 0, 10.5), {"fit": Vector3(6.0, 1.2, 1.0), "yaw": 180.0, "metal": false})
	box(self, Vector3(0, 2.2, BZ - 0.3), Vector3(5.0, 1.0, 0.1), glow(Color(0.9, 0.95, 1.0), 1.2), false)  # company sign
	for x in [-11.0, 11.0]:
		var so := box(self, Vector3(x, 0.4, 12.0), Vector3(3.0, 0.8, 1.0), carpet2)
		if REAL:
			so.visible = false
			Props.place(self, "office", "sofa", Vector3(x, 0, 12.0), {"fit": Vector3(3.0, 0.85, 1.0), "yaw": 180.0, "metal": false})
	# open-plan desks west and east of the atrium
	_cubicles(-16.5, -7.0, -9.0, 4.5, 0.0)
	_cubicles(7.5, 18.5, -9.0, 4.5, 0.0)
	# north: server closet (west) and break room (east) with solid walls
	wall(self, Vector3(-16.5, 0, -10.5), Vector3(-5.0, 0, -10.5), UP - 0.3, 0.2, accent_m, 1.6, 2.5, 0.7)
	wall(self, Vector3(-5.0, 0, -10.5), Vector3(-5.0, 0, -BZ), UP - 0.3, 0.2, accent_m)
	for x in [-14.5, -11.5, -8.5]:
		var rk := box(self, Vector3(x, 1.1, -13.4), Vector3(1.0, 2.2, 1.2), frame)
		if REAL:
			rk.visible = false
			Props.place(self, "office", "rack", Vector3(x, 0, -13.4), {"fit": Vector3(1.0, 2.2, 1.2)})
			continue
		box(self, Vector3(x, 1.1, -12.78), Vector3(0.8, 1.8, 0.02), glow(Color(0.3, 1.0, 0.5), 1.5), false)
	wall(self, Vector3(5.0, 0, -10.5), Vector3(BX, 0, -10.5), UP - 0.3, 0.2, accent_m, 1.6, 2.5, 0.25)
	wall(self, Vector3(5.0, 0, -10.5), Vector3(5.0, 0, -BZ), UP - 0.3, 0.2, accent_m)
	box(self, Vector3(12.5, 0.5, -13.8), Vector3(9.0, 1.0, 1.2), desk)          # kitchen counter
	box(self, Vector3(11.0, 0.4, -12.0), Vector3(2.4, 0.8, 1.2), desk)          # table
	box(self, Vector3(6.0, 1.0, -14.2), Vector3(1.0, 2.0, 1.0), wall_m)        # fridge (moved off the back door)
	for x in [-12.0, 0.0, 12.0]:
		for z in [-7.0, 7.0]:
			_ceiling_light(Vector3(x, UP - 0.35, z))


func _upstairs() -> void:
	var y := UP
	# meeting rooms north and south (glass fronts and sides, doors facing the floor)
	for s in [-1.0, 1.0]:
		for xs in [[-15.0, -6.0], [6.0, 15.0]]:
			var x0: float = xs[0]
			var x1: float = xs[1]
			var front: float = s * 9.5
			_glass_wall(Vector3(x0, y, front), Vector3(x1, y, front), 0.5)
			_glass_wall(Vector3(x0, y, front), Vector3(x0, y, s * BZ))
			_glass_wall(Vector3(x1, y, front), Vector3(x1, y, s * BZ))
			var cx := (x0 + x1) / 2.0
			var cz: float = s * 12.3
			var mt := box(self, Vector3(cx, y + 0.38, cz), Vector3(5.0, 0.76, 2.0), desk)   # meeting table
			if REAL:
				mt.visible = false
				var set_ := Props.place(self, "office", "meeting", Vector3(cx, y, cz), {"fit": Vector3(5.4, 1.05, 2.6), "metal": false})
				for mi in set_.find_children("*", "MeshInstance3D", true, false):   # satin, not a mirror: every lamp burnt a white ball into it
					for k in (mi as MeshInstance3D).mesh.get_surface_count():
						var sm := (mi as MeshInstance3D).get_active_material(k) as BaseMaterial3D
						if sm:
							sm.roughness_texture = null
							sm.roughness = 0.5
			box(self, Vector3(cx, y + 1.6, s * (BZ - 0.5)), Vector3(2.4, 1.3, 0.05), glow(Color(0.4, 0.6, 1.0), 0.8), false)  # screen
	# the corner office gets a leather sofa and a big desk
	var cs := box(self, Vector3(18.0, y + 0.45, 12.0), Vector3(1.0, 0.9, 3.0), carpet2)
	if REAL:
		cs.visible = false
		Props.place(self, "office", "sofa", Vector3(18.0, y, 12.0), {"fit": Vector3(3.0, 0.9, 1.0), "yaw": -90.0, "metal": false})
	# open-plan desks upstairs, east and west of the atrium
	_cubicles(-16.5, -7.5, -8.0, 8.0, y)
	_cubicles(7.5, 18.5, -8.0, 8.0, y)
	for x in [-12.0, 0.0, 12.0]:
		for z in [-7.0, 7.0]:
			_ceiling_light(Vector3(x, TOP - 0.35, z))
	for x in [-10.5, 10.5]:
		for z in [-12.3, 12.3]:
			_ceiling_light(Vector3(x, TOP - 0.35, z))


## East wing (added for 6 players): a mail room downstairs and the archive
## upstairs, with its own stair along the north wall, so there's a second loop
## between the floors away from the atrium. Solid walls, no glass: this is the
## close-quarters side of the building.
func _east_wing() -> void:
	var cx := (BX + WX) / 2.0
	var lx := WX - BX
	box(self, Vector3(cx, 0.05, 0), Vector3(lx, 0.1, WZ * 2), carpet2)
	box(self, Vector3(cx, TOP + 0.25, 0), Vector3(lx + 0.5, 0.5, WZ * 2 + 0.5), slab_m)
	box(self, Vector3(cx, TOP / 2.0, WZ), Vector3(lx, TOP, 0.5), wall_m)
	box(self, Vector3(cx, UP / 2.0, -WZ), Vector3(lx, UP, 0.5), wall_m)
	# expansion: an upstairs door from the archive stair's landing out to the roof stair
	wall(self, Vector3(BX, UP, -WZ), Vector3(WX, UP, -WZ), TOP - UP, 0.5, wall_m, 1.8, 2.5, (30.75 - BX) / lx)
	box(self, Vector3(WX, TOP / 2.0, 0), Vector3(0.5, TOP, WZ * 2 + 0.5), wall_m)
	for y in [2.2, UP + 2.2]:
		_window(Vector3(WX - 0.27, y, 0), Vector3(0.04, 1.6, WZ * 2 - 1))
		_window(Vector3(cx + 1.0, y, WZ - 0.27), Vector3(lx - 4.0, 1.6, 0.04))
	# upstairs floor with the stairwell cut out along the north wall
	var y := UP - 0.15
	box(self, Vector3(cx, y, (WZ - 4.6) / 2.0), Vector3(lx, 0.3, WZ + 4.6), slab_m)
	box(self, Vector3(cx, y + 0.155, (WZ - 4.6) / 2.0), Vector3(lx, 0.01, WZ + 4.6), carpet, false)
	box(self, Vector3(WX - 1.25, y, -5.8), Vector3(2.5, 0.3, 2.4), frame)   # top landing
	if REAL:   # round 2: real steps over the same slope
		stairs(self, Vector3(22.5, 0, -5.8), Vector3(WX - 2.5, UP, -5.8), 2.2, frame, frame)
	else:
		wedge(self, Vector3(22.5, 0, -5.8), Vector3(WX - 2.5, UP, -5.8), 2.2, frame)
	box(self, Vector3((BX + WX - 2.5) / 2.0, UP + 0.5, -4.55), Vector3(WX - 2.5 - BX, 1.0, 0.1), frame)  # stairwell rail
	box(self, Vector3(BX + 0.3, UP + 0.5, -5.8), Vector3(0.1, 1.0, 2.4), frame)
	# mail room: sorting racks and trolleys (cover), pigeonholes on the wall
	for p in [Vector3(25.5, 0, 0.5), Vector3(29.0, 0, 3.0)]:
		box(self, p + Vector3(0, 0.9, 0), Vector3(0.8, 1.8, 3.0), desk)
		for k in 3:
			box(self, p + Vector3(0.42, 0.45 + k * 0.5, 0), Vector3(0.02, 0.06, 2.8), frame, false)
	for p in [Vector3(23.0, 0, 4.8), Vector3(30.5, 0, -1.8)]:
		box(self, p + Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 0.8), frame)          # mail trolley
		box(self, p + Vector3(0, 1.08, 0), Vector3(1.1, 0.16, 0.7), blind_m, false)  # parcels
	box(self, Vector3(cx + 1.0, 1.6, WZ - 0.3), Vector3(6.0, 2.0, 0.3), partition, false)  # pigeonholes
	box(self, Vector3(cx + 1.0, 2.75, WZ - 0.46), Vector3(3.0, 0.3, 0.02), glow(Color(1.0, 0.8, 0.3), 1.2), false)
	# archive: rows of filing cabinets (cover) and a photocopier that never stops
	for p in [Vector3(24.5, UP, 2.5), Vector3(28.0, UP, 0.0), Vector3(28.0, UP, 5.0)]:
		box(self, p + Vector3(0, 0.7, 0), Vector3(2.6, 1.4, 0.7), frame)
	box(self, Vector3(31.0, UP + 0.6, 5.8), Vector3(1.2, 1.2, 0.9), wall_m)
	box(self, Vector3(31.0, UP + 1.22, 5.8), Vector3(1.0, 0.04, 0.7), glow(Color(0.4, 1.0, 0.6), 1.5), false)
	for p in [Vector3(26.0, UP - 0.35, 1.5), Vector3(26.0, TOP - 0.35, 1.5)]:
		_ceiling_light(p)


## Roof deck over the main building, with an open skylight over the atrium
## (expansion 2026-12-20). The east wing keeps its own roof at the same height.
func _roof_slab() -> void:
	var t := 0.5
	var y := TOP + t / 2.0
	var w := BX * 2 + 1
	box(self, Vector3(0, y, -(AZ + BZ + 0.5) / 2.0), Vector3(w, t, BZ + 0.5 - AZ), slab_m)
	box(self, Vector3(0, y, (AZ + BZ + 0.5) / 2.0), Vector3(w, t, BZ + 0.5 - AZ), slab_m)
	box(self, Vector3(-(AX + BX + 0.5) / 2.0, y, 0), Vector3(BX + 0.5 - AX, t, AZ * 2), slab_m)
	box(self, Vector3((AX + BX + 0.5) / 2.0, y, 0), Vector3(BX + 0.5 - AX, t, AZ * 2), slab_m)


func _mat(kit: String, name: String, metres: float, opts: Dictionary, fallback: Material) -> Material:
	return RM.surface(kit, name, metres, opts) if REAL else fallback


## Loading yard (expansion 2026-12-20): an open-air yard behind the building, reached
## by the dock door, the break room's back door and the roof stairs. A shipping
## container to climb, a box truck at the dock, pallets, dumpsters and a guard booth.
func _yard() -> void:
	var asphalt := _mat("office", "asphalt", 4.0, {"grime": 0.5, "macro": 0.6}, carpet2)
	var kerb := _mat("office", "concrete", 3.0, {"grime": 0.7, "macro": 0.5, "tint": Color(0.86, 0.86, 0.85)}, wall_m)
	var brick := _mat("office", "brick", 3.0, {"grime": 0.5, "macro": 0.4, "tint": Color(0.82, 0.80, 0.80)}, wall_m)
	var steel := _mat("office", "paintsteel", 2.0, {"grime": 0.4, "macro": 0.3, "tint": Color(0.62, 0.66, 0.7)}, frame)
	var green := _mat("office", "container", 2.0, {"grime": 0.4, "tint": Color(0.32, 0.46, 0.42)}, partition)
	var oxide := _mat("office", "container", 2.0, {"grime": 0.35, "tint": Color(0.72, 0.30, 0.20)}, partition)
	if REAL:
		for m in [green, oxide]:
			(m as ShaderMaterial).set_shader_parameter("detail", 0.0)
	var cx := (YARD_X0 + YARD_X1) / 2.0
	var lx := YARD_X1 - YARD_X0
	box(self, Vector3(cx, 0.02, (YARD_Z - BZ) / 2.0), Vector3(lx, 0.04, -BZ - YARD_Z), asphalt, false)
	box(self, Vector3((BX + YARD_X1) / 2.0, 0.02, (-BZ - WZ) / 2.0), Vector3(YARD_X1 - BX, 0.04, BZ - WZ), asphalt, false)
	# perimeter wall (3.2 m, can't be climbed) with an invisible fence above it
	var H := 3.2
	box(self, Vector3(cx, H / 2.0, YARD_Z - 0.25), Vector3(lx + 0.5, H, 0.5), brick)
	box(self, Vector3(YARD_X0 - 0.25, H / 2.0, (YARD_Z - BZ) / 2.0), Vector3(0.5, H, -BZ - YARD_Z), brick)
	box(self, Vector3((YARD_X0 - BX) / 2.0, H / 2.0, -BZ), Vector3(-BX - YARD_X0 + 0.6, H, 0.5), brick)
	box(self, Vector3(YARD_X1 + 0.25, H / 2.0, (YARD_Z - WZ) / 2.0), Vector3(0.5, H, -WZ - YARD_Z), brick)
	box(self, Vector3((WX + YARD_X1) / 2.0, H / 2.0, -WZ), Vector3(YARD_X1 - WX + 0.5, H, 0.5), brick)
	barrier(Vector3(cx, 20.0, YARD_Z - 0.6), Vector3(lx + 2, 40, 0.6))
	barrier(Vector3(YARD_X0 - 0.6, 20.0, (YARD_Z - BZ) / 2.0), Vector3(0.6, 40, -BZ - YARD_Z + 2))
	barrier(Vector3(YARD_X1 + 0.6, 20.0, (YARD_Z - WZ) / 2.0), Vector3(0.6, 40, -WZ - YARD_Z + 2))
	barrier(Vector3((YARD_X0 - BX) / 2.0 - 0.5, 20.0, -BZ + 0.1), Vector3(-BX - YARD_X0 + 1.5, 40, 0.4))
	# dock: a raised loading platform east of the door (cover, and 1.2 m of height)
	box(self, Vector3(6.5, 0.6, -16.6), Vector3(6.0, 1.2, 3.2), kerb)
	stairs(self, Vector3(12.8, 0, -16.6), Vector3(9.5, 1.2, -16.6), 2.0, kerb, steel)
	for x in [3.8, 9.2]:
		box(self, Vector3(x, 0.6, -18.25), Vector3(0.5, 0.9, 0.1), PT.material(PT.hazard(), 1.0), false)
	# box truck backed up to the dock
	var truck := box(self, Vector3(6.5, 1.55, -22.0), Vector3(2.6, 3.1, 7.0), steel)
	if REAL:
		truck.visible = false
		Props.place(self, "desert", "truck", Vector3(6.5, 0, -22.0), {"fit": Vector3(2.6, 3.1, 7.0), "yaw": 90.0})
	# shipping container (climb it from the crates) and pallets
	box(self, Vector3(-12.0, 1.3, -22.5), Vector3(6.1, 2.6, 2.5), oxide)
	for k in 5:
		box(self, Vector3(-15.0 + k * 1.5, 2.62, -21.24), Vector3(0.08, 0.04, 0.02), steel, false)
	for c in [[Vector3(-8.2, 0.6, -22.0), Vector3(1.2, 1.2, 1.2)], [Vector3(-8.0, 0.6, -23.3), Vector3(1.2, 1.2, 1.2)], [Vector3(-8.1, 1.8, -22.6), Vector3(1.1, 1.2, 1.1)]]:
		var cr := box(self, c[0], c[1], steel)
		if REAL:
			cr.visible = false
			Props.place(self, "desert", "crates", c[0] - Vector3(0, c[1].y / 2.0, 0), {"fit": c[1]})
	for p in [Vector3(-3.5, 0, -21.0), Vector3(-2.0, 0, -26.0), Vector3(16.0, 0, -24.5), Vector3(24.0, 0, -12.0)]:
		var pl := box(self, p + Vector3(0, 0.6, 0), Vector3(1.3, 1.2, 1.3), desk)
		if REAL:
			pl.visible = false
			Props.place(self, "data_centre", "pallet", p, {"fit": Vector3(1.3, 1.2, 1.3)})
	# dumpsters and jersey barriers
	for p in [Vector3(-17.5, 0.8, -27.2), Vector3(-14.5, 0.8, -27.2), Vector3(28.0, 0.8, -10.0)]:
		box(self, p, Vector3(2.2, 1.6, 1.5), green)
		box(self, p + Vector3(0, 0.85, 0), Vector3(2.3, 0.1, 1.6), steel, false)
	for b in [[Vector3(1.0, 0.45, -24.5), 3.0, true], [Vector3(14.5, 0.45, -20.0), 3.0, false], [Vector3(22.0, 0.45, -24.0), 3.0, true], [Vector3(-18.0, 0.45, -20.0), 3.0, false]]:
		box(self, b[0], Vector3(b[1], 0.9, 0.6) if b[2] else Vector3(0.6, 0.9, b[1]), kerb)
	# guard booth by the (shut) gate
	box(self, Vector3(29.5, 1.4, -26.0), Vector3(3.0, 2.8, 3.0), brick)
	box(self, Vector3(29.5, 2.9, -26.0), Vector3(3.6, 0.2, 3.6), steel, false)
	box(self, Vector3(29.5, 1.6, -24.48), Vector3(2.2, 0.9, 0.04), glass, false)
	box(self, Vector3(20.0, 1.6, YARD_Z + 0.05), Vector3(7.0, 3.2, 0.1), _mat("office", "container", 2.0, {"grime": 0.5, "tint": Color(0.5, 0.52, 0.54)}, steel), false)  # shut gate
	# yard lights on the walls
	for p in [Vector3(-12, 3.0, YARD_Z + 0.4), Vector3(6, 3.0, YARD_Z + 0.4), Vector3(22, 3.0, YARD_Z + 0.4), Vector3(26, UP - 0.4, -WZ - 0.4)]:
		box(self, p, Vector3(0.6, 0.2, 0.3), glow(Color(1.0, 0.85, 0.6), 1.5), false)
		lamp(self, p + Vector3(0, -0.3, 0.6 if p.z < -20 else -0.6), Color(1.0, 0.86, 0.66), 0.9, 12.0)
	# West stair: two flights up the north wall from the yard to the roof
	stairs(self, Vector3(-8.0, 0, -16.3), Vector3(-17.5, UP + 0.25, -16.3), 2.0, steel, steel)
	box(self, Vector3(-19.25, UP + 0.1, -17.45), Vector3(3.5, 0.3, 4.3), steel)          # half landing
	stairs(self, Vector3(-17.5, UP + 0.25, -18.5), Vector3(-8.0, ROOF, -18.5), 2.0, steel, steel)
	box(self, Vector3(-6.75, ROOF - 0.15, -17.45), Vector3(2.5, 0.3, 4.3), steel)        # top landing
	for p in [Vector3(-20.8, 0, -19.4), Vector3(-17.7, 0, -19.4), Vector3(-5.7, 0, -19.4)]:
		box(self, p + Vector3(0, (UP if p.x < -10 else ROOF) / 2.0, 0), Vector3(0.25, UP if p.x < -10 else ROOF, 0.25), steel)
	box(self, Vector3(-19.25, UP + 0.75, -19.55), Vector3(3.5, 1.0, 0.06), steel)           # landing rail
	# East stair: from the archive's new door down the outside of the wing to the roof
	box(self, Vector3(31.25, UP - 0.15, -8.5), Vector3(2.5, 0.3, 2.6), steel)            # door landing
	stairs(self, Vector3(30.0, UP, -8.4), Vector3(20.6, ROOF, -8.4), 2.0, steel, steel)
	box(self, Vector3(32.4, UP / 2.0, -9.6), Vector3(0.25, UP, 0.25), steel)
	box(self, Vector3(26.0, (UP + ROOF) / 4.0, -9.3), Vector3(0.25, (UP + ROOF) / 2.0, 0.25), steel)


## The roof (expansion 2026-12-20): a third level. Parapets you can hop on the yard
## side (drop down into the yard), invisible fences on the street sides, a lift motor
## room, AC units, a water tank, planters and solar panels for cover, and the skylight
## over the atrium: jump the curb and drop to the bridge or the lobby floor.
func _roof() -> void:
	var deck := _mat("office", "concrete", 3.0, {"grime": 0.9, "macro": 0.8, "tint": Color(0.8, 0.8, 0.79)}, wall_m)
	var steel := _mat("office", "paintsteel", 2.0, {"grime": 0.4, "macro": 0.3, "tint": Color(0.62, 0.66, 0.7)}, frame)
	var y := ROOF
	# in four pieces: one sheet used to pave over the open skylight, so the sun never came in
	for s in [-1.0, 1.0]:
		box(self, Vector3(0, y + 0.01, s * (AZ + BZ + 0.5) / 2.0), Vector3(BX * 2 + 1, 0.02, BZ + 0.5 - AZ), deck, false)
		box(self, Vector3(s * (AX + BX + 0.5) / 2.0, y + 0.01, 0), Vector3(BX + 0.5 - AX, 0.02, AZ * 2), deck, false)
	box(self, Vector3((BX + WX) / 2.0 + 0.25, y + 0.01, 0), Vector3(WX - BX - 0.5, 0.02, WZ * 2 + 0.5), deck, false)
	var P := 1.1   # parapet height
	var e := BX + 0.25
	var n := -BZ - 0.25
	# north (yard) side: hop over and drop into the yard; gap for the west stair
	box(self, Vector3((-e - 8.0) / 2.0, y + P / 2.0, n), Vector3(e - 8.0, P, 0.4), wall_m)
	box(self, Vector3((-5.5 + e) / 2.0, y + P / 2.0, n), Vector3(e + 5.5, P, 0.4), wall_m)
	box(self, Vector3(e, y + P / 2.0, (n - 9.4) / 2.0), Vector3(0.4, P, -9.4 - n), wall_m)       # east, over the yard nook
	box(self, Vector3((BX + WX) / 2.0 + 0.25, y + P / 2.0, -WZ - 0.05), Vector3(WX - BX + 0.5, P, 0.4), wall_m)
	# street sides: parapet plus a fence nobody can jump
	for wpart in [[Vector3(0, 0, BZ + 0.25), Vector3(BX * 2 + 1, 0, 0.4)], [Vector3(-e, 0, 0), Vector3(0.4, 0, BZ * 2 + 1)],
			[Vector3(e, 0, (WZ + BZ) / 2.0 + 0.25), Vector3(0.4, 0, BZ - WZ + 0.5)], [Vector3(WX + 0.25, 0, 0), Vector3(0.4, 0, WZ * 2 + 0.5)],
			[Vector3((BX + WX) / 2.0 + 0.25, 0, WZ + 0.25), Vector3(WX - BX + 0.5, 0, 0.4)]]:
		box(self, wpart[0] + Vector3(0, y + P / 2.0, 0), wpart[1] + Vector3(0, P, 0), wall_m)
		barrier(wpart[0] + Vector3(0, y + 20.0, 0), wpart[1] + Vector3(0, 40.0, 0))
	# skylight curb round the atrium hole (hop over it to drop in)
	var c := 0.85
	for s in [-1.0, 1.0]:
		box(self, Vector3(0, y + c / 2.0, s * (AZ + 0.15)), Vector3(AX * 2 + 0.6, c, 0.3), steel)
		box(self, Vector3(s * (AX + 0.15), y + c / 2.0, 0), Vector3(0.3, c, AZ * 2), steel)
	for k in 5:   # the skylight's old glazing bars, glass long gone
		box(self, Vector3(-AX + 1.0 + k * 2.5, y + 0.05, 0), Vector3(0.12, 0.12, AZ * 2), steel, false)
	# lift motor room (tall cover, its door faces the skylight)
	wall(self, Vector3(-16.0, y, 8.0), Vector3(-10.0, y, 8.0), 3.0, 0.3, wall_m, 1.6, 2.4, 0.7)
	wall(self, Vector3(-16.0, y, 12.0), Vector3(-10.0, y, 12.0), 3.0, 0.3, wall_m)
	wall(self, Vector3(-16.0, y, 8.0), Vector3(-16.0, y, 12.0), 3.0, 0.3, wall_m)
	wall(self, Vector3(-10.0, y, 8.0), Vector3(-10.0, y, 12.0), 3.0, 0.3, wall_m)
	box(self, Vector3(-13.0, y + 3.1, 10.0), Vector3(6.4, 0.2, 4.4), steel)
	# Bot test 2026-12-20 (glitch hunter): a jump from the street parapet reached the
	# motor room's roof, a perch over three spawns. Fill it with an invisible block.
	barrier(Vector3(-13.0, y + 3.2 + 1.5, 10.0), Vector3(6.6, 3.0, 4.6))
	box(self, Vector3(-14.5, y + 0.9, 10.5), Vector3(1.6, 1.8, 1.6), steel)   # winch
	lamp(self, Vector3(-13.0, y + 2.6, 10.0), Color(1.0, 0.8, 0.55), 0.6, 6.0)
	# AC units, vents and the water tank
	for a in [[Vector3(8.0, y, -10.5), Vector3(3.2, 1.8, 2.0)], [Vector3(14.0, y, -10.5), Vector3(3.2, 1.8, 2.0)], [Vector3(-14.0, y, -9.0), Vector3(2.0, 1.8, 3.2)], [Vector3(26.0, y, 4.0), Vector3(3.2, 1.8, 2.0)]]:
		box(self, a[0] + Vector3(0, a[1].y / 2.0, 0), a[1], steel)
		box(self, a[0] + Vector3(0, a[1].y + 0.05, 0), Vector3(1.0, 0.1, 1.0), glow(Color(0.2, 0.2, 0.22), 0.0), false)
	for v in [Vector3(-4.0, y, -10.5), Vector3(4.0, y, 10.5), Vector3(-2.0, y, 12.5), Vector3(17.5, y, 2.0)]:
		box(self, v + Vector3(0, 0.7, 0), Vector3(0.9, 1.4, 0.9), steel)
	for lx in [12.6, 15.4]:
		for lz in [8.6, 11.4]:
			box(self, Vector3(lx, y + 1.0, lz), Vector3(0.3, 2.0, 0.3), steel)
	var tank := CSGCylinder3D.new()
	tank.radius = 1.9
	tank.height = 2.8
	tank.sides = 16
	tank.position = Vector3(14.0, y + 3.4, 10.0)
	tank.material = steel
	tank.use_collision = true
	add_child(tank)
	# rooftop garden: planters (crouch cover) and solar panels on the wing
	for p in [[Vector3(-5.0, y, -12.5), Vector3(4.0, 0.9, 1.2)], [Vector3(6.0, y, 12.5), Vector3(4.0, 0.9, 1.2)], [Vector3(-8.5, y, 2.0), Vector3(1.2, 0.9, 4.0)], [Vector3(9.0, y, -2.0), Vector3(1.2, 0.9, 4.0)]]:
		box(self, p[0] + Vector3(0, p[1].y / 2.0, 0), p[1], deck)
		if REAL:
			Props.place(self, "office", "deadplant", p[0] + Vector3(0, p[1].y, 0), {"fit": Vector3(1.0, 1.0, 1.0), "metal": false})
	for z in [-3.5, 0.0]:
		var sp := box(self, Vector3(25.0, y + 0.55, z), Vector3(7.0, 0.1, 2.0), glass_mat(Color(0.1, 0.15, 0.3, 0.9)))
		sp.rotation_degrees.x = -20.0
		box(self, Vector3(25.0, y + 0.3, z + 0.6), Vector3(7.0, 0.6, 0.2), steel)


var _view: Material = null


## What the window strips show: a hazy city photo (levelling pass), or plain glow.
func _view_mat() -> Material:
	if _view == null:
		_view = glow(Color(0.75, 0.85, 1.0), 0.9)
		if REAL:
			var vm := ShaderMaterial.new()
			vm.shader = preload("res://shaders/window_view.gdshader")
			vm.set_shader_parameter("view_tex", preload("res://assets/textures/sky/office.jpg"))
			vm.set_shader_parameter("level_h", UP)
			vm.set_shader_parameter("energy", 1.15)
			_view = vm
	return _view


## Other office towers outside the windows (looks only).
func _skyline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var tower := RM.surface("office", "tower", 16.0, {"grime": 0.0, "roughness": 0.35, "macro": 0.2, "tint": Color(0.60, 0.70, 0.84)}) if REAL else PT.material(PT.grate([Color("5a6a7a"), Color("627282"), Color("6a7a8a")], Color("aac0d8"), 150), 3.0)
	for i in 18:
		var ang := i * TAU / 18.0 + rng.randf_range(-0.1, 0.1)
		var d := rng.randf_range(45, 70)
		var h := rng.randf_range(20, 60)
		var w := rng.randf_range(8, 16)
		var t := box(self, Vector3(cos(ang) * d, h / 2.0, sin(ang) * d), Vector3(w, h, w), tower, false)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the low sun must reach the windows


# ---------------------------------------------------------------- blinds twist

func _on_phase(state: String, frac: float, _delta: float) -> void:
	var down := 0.0
	match state:
		"open": down = 0.0
		"lowering": down = frac
		"closed": down = 1.0
		"raising": down = 1.0 - frac
	for b in blinds:
		var bl: CSGBox3D = b[0]
		var h := lerpf(0.2, float(b[2]), down)
		bl.size.y = h
		bl.position.y = float(b[1]) - h / 2.0
	for l in lights:
		l.light_energy = lerpf(0.9, 0.6, down) * light_k


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(7.0, 0.1, 13.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(4.0, 0.1, -9.5)],  # 6-player spot
		["CornerOffice", "power", "any", Vector3(12.0, UP, 13.6)],
		["ServerRoom", "power", "close", Vector3(-11.0, 0, -12.2)],
		["AtriumNorth", "standard", "long", Vector3(0, UP, -7.0)],
		["UpWest", "standard", "close", Vector3(-12.0, UP, 9.0)],
		["Lobby", "standard", "any", Vector3(-6.0, 0, 11.5)],
		["BreakRoom", "heavy", "close", Vector3(15.0, 0, -12.0)],
		["MeetingNW", "heavy", "long", Vector3(-10.5, UP, -13.8)],
		["FireStair", "standard", "close", Vector3(-BX + 1.25, UP, -9.0)],
		["MailRoom", "standard", "close", Vector3(27.0, 0, -2.0)],   # east wing
		["Archive", "heavy", "any", Vector3(30.0, UP, 2.5)],       # east wing
		["Container", "standard", "long", Vector3(-12.0, 2.6, -22.5)],   # expansion: yard, on the container
		["Rooftop", "standard", "long", Vector3(-13.0, ROOF, 10.0)],      # expansion: roof, in the lift motor room (not a power spot: one railgun per map)
	], [
		["Overshield", "any", Vector3(0, 0, 2.5)],
		["Camo", "camo", Vector3(-10.5, UP, 13.8)],
		["SpeedBoost", "any", Vector3(17.0, 0, 7.0)],
		["DamageBoost", "any", Vector3(10.5, UP, -13.8)],
		["Grenades", "nade", Vector3(-17.0, 0, 9.0)],
	])


func _spawns() -> void:
	# Spawn fix (2026-12-21): nothing spawns on the atrium edges or by the dock door any more,
	# where most fights are (bot heatmaps: were 3,UP,8.5 / -3,UP,-8 / 14,UP,8.3 / 11.5,UP,-6.5 /
	# 1,0,-14). Three quiet corners instead.
	for p in [Vector3(-14, 0.2, 12), Vector3(14, 0.2, 12), Vector3(-15.0, 0.2, -6), Vector3(17.5, 0.2, -8),
			Vector3(-14, UP + 0.2, -8.3), Vector3(-17.5, UP + 0.2, 12.5), Vector3(17.5, UP + 0.2, -12.5), Vector3(-17.5, 0.2, -12.5)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for extra in [Vector3(1.0, 0.3, 13.0), Vector3(14.5, 0.3, -2.0)]:
		spawn(extra)
	# east wing
	for wing in [Vector3(30.5, 0.3, 5.5), Vector3(23.0, UP + 0.3, 5.5)]:
		spawn(wing)
	# expansion: loading yard and roof
	for ex in [Vector3(-4.0, 0.3, -27.0), Vector3(25.0, 0.3, -20.0), Vector3(-17.0, ROOF + 0.3, -3.0), Vector3(4.0, ROOF + 0.3, -13.0), Vector3(16.0, ROOF + 0.3, 13.0)]:
		spawn(ex)


## Round 2 (loading art): long abandoned. Paper everywhere, office chairs left where they
## rolled, dead plants, archive boxes, filing cabinets, a water cooler, bits of fallen
## ceiling. Looks only; players pass through.
func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 41
	c.area = Rect2(-BX + 0.5, -BZ + 0.5, BX + WX - 1, BZ * 2 - 1)
	c.levels = [0.0, UP]
	c.props = [
		["office", "chair", 22, {"height": 1.05}, "floor"],
		["office", "deadplant", 10, {"height": 1.2}, "corner"],
		["office", "boxes", 12, {"height": 0.7, "metal": false}, "wall"],
		["office", "filing", 8, {"height": 1.35}, "wall"],
		["office", "cooler", 3, {"height": 1.3}, "wall"],
		["office", "debris", 12, {"height": 0.15, "metal": false}, "floor"],
		["office", "ceiling", 4, {"height": 0.7, "metal": false}, "floor"],
		["office", "copier", 3, {"height": 1.3}, "wall"],
		["office", "vending", 2, {"height": 1.9}, "wall"],
	]
	c.decals = [
		["papers", 70, 0.8, 1.6, {"alpha": 0.95}],
		["water", 14, 1.0, 2.2, {"alpha": 0.45}],
		["leaves", 8, 1.0, 1.8, {"alpha": 0.6}],
	]
	c.wall_decals = [["water", 8, 1.4, 2.4, {"alpha": 0.25, "height": 2.6}]]
	add_child(c)
	c.done.connect(_leaks.bind(c))


## Round 3: the roof leaks. Drips fall from the ceiling onto some of the water stains.
func _leaks(c: Node) -> void:
	if fx == null:
		fx = LifeFx.new()
		add_child(fx)
	var spots: Array = c.decal_spots.get("water", [])
	for i in mini(6, spots.size()):
		var p: Vector3 = spots[i]
		var ceiling := UP - 0.05 if p.y < UP - 1.0 else TOP - 0.05
		fx.drips(Vector3(p.x, ceiling, p.z), ceiling - p.y, i < 4)
