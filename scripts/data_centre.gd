extends "res://scripts/art/map_kit.gd"
## Data centre: "Server Farm". A cold, humming hall of server racks in long
## rows, a cooling plant full of chillers and pipes on the west side, and a
## loading dock with the control room (NOC) up on a mezzanine to the east,
## whose window looks down over the whole hall.
## Identity: lanes. Long straight aisles between racks you can't see over,
## crossed by two cross aisles, so fights are about pre-aiming corners and
## controlling the main aisle.
## Twist (movement never changes): every ~75 s a security lockdown. Alarms,
## red lights, then steel shutters slam down for 18 s: across the main aisle
## and over the middle doors into each wing. The hall turns into a maze until
## the shutters lift again.

const Nav := preload("res://scripts/bot_nav.gd")
const Atmos := preload("res://scripts/art/atmos.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const HeroMachines := preload("res://scripts/art/hero_machines.gd")
const REAL := true   # batch 3: photo surfaces and Meshy props

const HX := 30.0     # building half length
const HZ := 20.0     # building half width
const HH := 8.0      # ceiling
const WING := 20.0   # wing walls at x = ±WING
const RACK_H := 2.4
const ROWS := [-13.0, -9.0, -5.0, 5.0, 9.0, 13.0]
const GAPS := [[-6.5, -4.0], [4.0, 6.5]]   # cross aisles through the rows
const NOC_Y := 4.0
const SHUT_H := 3.4
## Expansion (Joe, 2026-12-20: "more expansive"): cable gantries over the rack rows
## (a second level joined to the aisle walk and the NOC) and a cooling-tower yard
## outside the west wall.
const GANT_Y := 3.2      # gantry deck height (same as the aisle walk)
const GANT_Z := 11.0     # north and south gantries run over the outer aisles
const YX := -46.0        # cooling yard reaches west to here

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-27, 0.2, -17), Vector3(28, 0.2, 18)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const TELEPORTERS := [[Vector3(-24, 0, 18), Vector3(28, 0, -14)]]

const BOT_ROUTES := {
	"main aisle": [Vector3(-17, 0, 0), Vector3(17, 0, 0)],
	"north aisle": [Vector3(-17, 0, -11), Vector3(17, 0, -11)],
	"south aisle": [Vector3(-17, 0, 11), Vector3(17, 0, 11)],
	"west cross": [Vector3(-5.2, 0, -16), Vector3(-5.2, 0, 16)],
	"east cross": [Vector3(5.2, 0, 16), Vector3(5.2, 0, -16)],
	"cooling plant": [Vector3(-21, 0, -14), Vector3(-25, 0, 0), Vector3(-21, 0, 14)],
	"noc": [Vector3(25, 0, 10), Vector3(25, NOC_Y, -7), Vector3(23, NOC_Y, -14)],
	"north gantry": [Vector3(-14, 0, -2.6), Vector3(-5.25, GANT_Y, -2.6), Vector3(-5.25, GANT_Y, -GANT_Z), Vector3(17, GANT_Y, -GANT_Z), Vector3(23, NOC_Y, -GANT_Z)],
	"south gantry": [Vector3(14, 0, -2.6), Vector3(5.25, GANT_Y, -2.6), Vector3(5.25, GANT_Y, GANT_Z), Vector3(-16, GANT_Y, GANT_Z)],
	"cooling yard": [Vector3(-27, 0, -8.5), Vector3(-34, 0, -8.5), Vector3(-42, 0, -3), Vector3(-42, 0, 14), Vector3(-34, 0, 9.5), Vector3(-27, 0, 9.5)],
	"chiller deck": [Vector3(-33, 0, -5), Vector3(-33, GANT_Y, -14), Vector3(-42, GANT_Y, -16)],
}

var look_views := [
	[Vector3(-17, 1.7, 0), Vector3(17, 1.5, 0)],             # down the main aisle
	[Vector3(-17, 1.7, -7), Vector3(17, 1.2, -7)],           # a rack aisle
	[Vector3(22, NOC_Y + 1.7, -13), Vector3(0, 1, 0)],       # from the NOC window
	[Vector3(-21.5, 1.7, 18), Vector3(-26, 1.5, -8)],         # cooling plant
	[Vector3(28, 1.7, 17), Vector3(22, 3, -6)],              # loading dock and stairs
	[Vector3(-12, 1.7, 2.5), Vector3(14, 1.5, -1)],          # main aisle (lockdown shows shutters)
	[Vector3(-16, GANT_Y + 1.7, 11), Vector3(16, 2, 0)],       # expansion: along the south gantry
	[Vector3(-34, 1.7, 18), Vector3(-40, 3, -10)],           # expansion: the cooling yard
	[Vector3(-44, GANT_Y + 1.7, -17), Vector3(-32, 1, 10)],  # expansion: from the chiller deck
]

var tile: Material
var wall_m: Material
var rack: Material
var dark: Material
var pipe: Material
var stripe: Material
## Wave 2 (2026-12-22): Server Farm's own surfaces, drawn by tools/tex_data_centre.py.
var deck_m: Material    # tread plate: gantries, ramps, landings
var steel_m: Material   # painted sheet panels: housings, plinths, blocks
var ceil_m: Material    # profiled roof deck
var tank_m: Material
var rack_rows: Array = []                 # [x0, x1, z] of each rack block, for scripts/art/detail/data_centre.gd
var rack_mats: Array[ShaderMaterial] = [] # cabinets: their lights go red in the lockdown
var leds: Array[StandardMaterial3D] = []
const STATUS_TEX := preload("res://assets/textures/data_centre/status_screen.png")
var _status_screens: Array[StandardMaterial3D] = []
var lights: Array[Light3D] = []
var _light_base := {}
var alarms: Array[OmniLight3D] = []
var shutters: Array = []   # [CSGBox3D, open_y, closed_y]
var env: Environment
var hm: Node3D   # hero machines (cooling towers, generator); null with --no-heroes


func _ready() -> void:
	tile = PT.material(PT.metal([Color("8a9098"), Color("949aa2"), Color("9ea4ac")], Color("5a6068"), 91), 1.2)
	wall_m = PT.material(PT.plaster([Color("b4bac0"), Color("bec4ca"), Color("c8ced4")], Color("8a9096"), 92), 3.0)
	rack = PT.material(PT.grate([Color("1e2228"), Color("24282e"), Color("2a2e34")], Color("0e1014"), 93), 0.6)
	dark = PT.material(PT.metal([Color("2e3238"), Color("363a40"), Color("3e4248")], Color("1a1c20"), 94), 2.0)
	pipe = PT.material(PT.metal([Color("3a6a8a"), Color("427494"), Color("4a7e9e")], Color("22404e"), 95), 1.0)
	stripe = PT.material(PT.hazard(), 1.0)
	if REAL:
		tile = _own("dc_floor", 4.8, {"grime": 0.3, "macro": 0.3})
		wall_m = _own("dc_wall", 8.0, {"grime": 0.35, "macro": 0.25})   # 8 m = floor to ceiling
		deck_m = _own("dc_deck", 1.2, {"grime": 0.3, "macro": 0.4})
		steel_m = _own("dc_steel", 2.4, {"grime": 0.35, "macro": 0.3})
		ceil_m = _own("dc_ceil", 3.0, {"grime": 0.2})
		stripe = _own("dc_hazard", 1.6, {"grime": 0.3})
		tank_m = _own("dc_plate", 2.4, {"grime": 0.5, "macro": 0.4, "tint": Color(2.0, 2.05, 2.05)})
		rack = RM.surface("data_centre", "rack", 1.2, {"grime": 0.2})
		pipe = RM.surface("data_centre", "pipe", 2.0, {"grime": 0.5})
		dark = steel_m   # rails, hangers, housings: one material, so they are drawn together
	hm = HeroMachines.attach(self) if REAL else null
	_environment()
	_shell()
	_racks()
	_cooling()
	_noc()
	_gantries()
	_cooling_yard()
	_shutters()
	if REAL:
		_clutter()
	_pickups()
	_spawns()
	train_stop(Vector3(-28.5, 0, 6), 0)  # Hitari-san's Line 9
	phases = [["open", 50.0], ["alarm", 4.0], ["closing", 1.2], ["locked", 18.0], ["opening", 1.5]]
	start_phases()


# ---------------------------------------------------------------- look

## One of the map's own drawn surfaces. They carry their own fine grain, so the shader's
## close-up repeat of the picture is turned right down.
func _own(name_: String, metres: float, opts := {}) -> ShaderMaterial:
	var m := RM.surface("data_centre", name_, metres, opts)
	m.set_shader_parameter("detail", 0.0)
	return m


func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY   # night over the yard: cloud lit by the city, a far skyline
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/data_centre_sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.fog_sky_affect = 0.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.8, 0.95)
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.2, 0.26, 0.32)
	env.fog_density = 0.01
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): cold blue haze from the cooling
	Atmos.air(env, {"density": 0.03, "albedo": Color(0.55, 0.72, 1.0), "anisotropy": 0.5, "length": 48.0, "ambient": 0.25, "sky": 0.12})
	Atmos.grade(env, 0.85, 1.06)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3(25, NOC_Y + 1.8, -13), "size": Vector3(9.5, 3.6, 13.5), "echo": "room", "wet": 0.25, "music": -4.0, "muffle": 3000.0},
		{"at": Vector3(-25, HH / 2.0, 0), "size": Vector3(10, HH, HZ * 2), "echo": "hall", "wet": 0.4, "music": -3.0},
		{"at": Vector3(25, HH / 2.0, 0), "size": Vector3(10, HH, HZ * 2), "echo": "hall", "wet": 0.35},
		{"at": Vector3(0, HH / 2.0, 0), "size": Vector3(WING * 2, HH, HZ * 2), "echo": "room", "wet": 0.35},
	])   # echo and music by area
	add_child(we)


## Floors, the roof and flat stripes throw no shadow anyone sees: left out of the lamps' shadow passes (speed).
func _no_shadow(b: CSGBox3D) -> void:
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _light(parent: Node3D, pos: Vector3, col: Color, energy: float, range_: float, shadows := false) -> void:
	var l := lamp(parent, pos, col, energy, range_, shadows)
	lights.append(l)
	_light_base[l] = energy


func _shell() -> void:
	_no_shadow(box(self, Vector3(0, -0.5, 0), Vector3(HX * 2 + 2, 1, HZ * 2 + 2), tile))
	_no_shadow(box(self, Vector3(0, HH + 0.25, 0), Vector3(HX * 2 + 2, 0.5, HZ * 2 + 2), ceil_m))
	wall(self, Vector3(-HX, 0, -HZ), Vector3(HX, 0, -HZ), HH, 0.5, wall_m)
	wall(self, Vector3(-HX, 0, HZ), Vector3(HX, 0, HZ), HH, 0.5, wall_m)
	# expansion: west wall doors out to the cooling yard
	wall(self, Vector3(-HX, 0, -HZ), Vector3(-HX, 0, 0.5), HH, 0.5, wall_m, 3.0, 3.2, (HZ - 8.5) / (HZ + 0.5))
	wall(self, Vector3(-HX, 0, 0.5), Vector3(-HX, 0, HZ), HH, 0.5, wall_m, 3.0, 3.2, 9.0 / (HZ - 0.5))
	wall(self, Vector3(HX, 0, -HZ), Vector3(HX, 0, HZ), HH, 0.5, wall_m)
	# west wing wall: three doors (north, middle, south)
	_door_wall(-WING, [-15.0, 0.0, 15.0])
	# east wing wall: doors at ground level, a long window for the NOC above
	_door_wall(WING, [-15.0, 0.0, 15.0], true, -GANT_Z)
	# ceiling: cable trays and light strips over each aisle
	for z in [-11.0, -7.0, 0.0, 7.0, 11.0]:
		box(self, Vector3(0, HH - 0.6, z), Vector3(WING * 2 - 1, 0.15, 0.6), dark, false)
		box(self, Vector3(0, HH - 0.75, z), Vector3(WING * 2 - 1, 0.05, 0.25), glow(Color(0.85, 0.92, 1.0), 1.2), false)
	for x in [-14.0, 0.0, 14.0]:
		for z in [-9.0, 0.0, 9.0]:
			_light(self, Vector3(x, HH - 1.2, z), Color(0.66, 0.84, 1.0), 2.7 if z != 0.0 else 3.2, 12.0, x == 0.0 and z == 0.0)
	for x in [-HX + 1.0, HX - 1.0, 0.0]:
		var a := lamp(self, Vector3(x, HH - 1.0, -HZ + 1.0 if x != 0.0 else 0.0), Color(1.0, 0.1, 0.05), 0.0, 26.0)
		alarms.append(a)


## A wing wall at x with 3.2 m doors at the given z values; window = add the NOC window.
func _door_wall(x: float, doors: Array, window := false, gap_z := INF) -> void:
	var edges: Array = [-HZ]
	for z in doors:
		edges.append(z - 1.6)
		edges.append(z + 1.6)
	edges.append(HZ)
	for i in range(0, edges.size(), 2):
		var z0: float = edges[i]
		var z1: float = edges[i + 1]
		if window and z0 < -8.0:
			# below the window, the window gap from 5 m to 7 m, then wall above
			var zc := (z0 + z1) / 2.0
			if gap_z > z0 and gap_z < z1:   # expansion: the north gantry's doorway into the NOC
				box(self, Vector3(x, 2.5, (z0 + gap_z - 1.2) / 2.0), Vector3(0.5, 5.0, gap_z - 1.2 - z0), wall_m)
				box(self, Vector3(x, 2.5, (gap_z + 1.2 + z1) / 2.0), Vector3(0.5, 5.0, z1 - gap_z - 1.2), wall_m)
				box(self, Vector3(x, GANT_Y / 2.0, gap_z), Vector3(0.5, GANT_Y, 2.4), wall_m)
			else:
				box(self, Vector3(x, 2.5, zc), Vector3(0.5, 5.0, z1 - z0), wall_m)
			box(self, Vector3(x, 7.5, zc), Vector3(0.5, 1.0, z1 - z0), wall_m)
			box(self, Vector3(x, 6.0, zc), Vector3(0.1, 2.0, z1 - z0), glass_mat(Color(0.6, 0.8, 1.0, 0.12)), false)
		else:
			box(self, Vector3(x, HH / 2.0, (z0 + z1) / 2.0), Vector3(0.5, HH, z1 - z0), wall_m)
	for z in doors:
		box(self, Vector3(x, (3.2 + HH) / 2.0, z), Vector3(0.5, HH - 3.2, 3.2), wall_m)
		_no_shadow(box(self, Vector3(x, 3.3, z), Vector3(0.6, 0.12, 3.2), stripe, false))


func _racks() -> void:
	var h := holder("Racks", Vector3.ZERO)
	for z in ROWS:
		var segs := [[-17.5, GAPS[0][0]], [GAPS[0][1], GAPS[1][0]], [GAPS[1][1], 17.5]]
		for sg in segs:
			var x0: float = sg[0]
			var x1: float = sg[1]
			var rb := box(h, Vector3((x0 + x1) / 2.0, RACK_H / 2.0, z), Vector3(x1 - x0, RACK_H, 1.2), rack)
			if REAL:
				_rack_row(h, rb, x0, x1, z)
			box(h, Vector3((x0 + x1) / 2.0, RACK_H + 0.05, z), Vector3(x1 - x0, 0.1, 1.3), steel_m)
			if REAL:
				continue   # the cabinets carry their own lights
			# blinking LED strips on both faces
			for f in [-1.0, 1.0]:
				var m := glow(Color(0.2, 0.9, 1.0) if int(z) % 2 else Color(0.3, 1.0, 0.45), 2.0)
				leds.append(m)
				for y in ([0.35, 2.3] if REAL else [0.6, 1.3, 2.0]):   # real racks: thin status rails top and bottom
					box(h, Vector3((x0 + x1) / 2.0, y, z + f * 0.61), Vector3(x1 - x0 - 0.4, 0.012 if REAL else 0.05, 0.02), m, false)
	# a few crash carts and a toppled rack in the aisles (low cover)
	for p in [Vector3(-12, 0, -7), Vector3(10, 0, 7), Vector3(-2, 0, 11), Vector3(14, 0, -11)]:
		var cc := box(h, p + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 0.6), dark)
		if REAL:
			dress(cc, "data_centre", "trolley")
	var tr := box(h, Vector3(0, 0.45, 2.0), Vector3(3.2, 0.9, 1.2), rack)
	var pb := box(h, Vector3(-10, 0.45, -1.6), Vector3(1.4, 0.9, 1.4), dark)
	if REAL and Props.scene("data_centre", "rack") != null:   # a toppled rack pair lying on its back
		var tb: AABB = Props.bounds("data_centre", "rack")
		if tb.size.x >= tb.size.z:
			tr.visible = false
			var t := Props.place(h, "data_centre", "rack", Vector3(1.6, 0.45, 2.0), {"fit": Vector3(0.9, 3.2, 1.2)})
			t.rotation_degrees.z = 90.0
	if REAL:
		dress(pb, "data_centre", "pallet")
	# Layout pass 2: a raised grating over the north side of the main aisle,
	# 3.2 m up with a ramp at each end. Height with a cost: you see over the
	# racks, and everyone in the aisle sees you (round 3: no height in the halls).
	var gr := box(h, Vector3(0, 3.05, -2.6), Vector3(28.0, 0.3, 2.0), deck_m)   # expansion: 2.0 wide (was 1.6) so bots can path along it
	gr.name = "AisleWalk"
	box(h, Vector3(0, 3.7, -3.58), Vector3(28.0, 1.0, 0.06), dark, false)   # thin rail on the rack side (looks only)
	wedge(h, Vector3(-19.0, 0, -2.6), Vector3(-14.0, 3.2, -2.6), 2.0, deck_m)
	wedge(h, Vector3(19.0, 0, -2.6), Vector3(14.0, 3.2, -2.6), 2.0, deck_m)


func _cooling() -> void:
	var h := holder("Cooling", Vector3(-25, 0, 0))
	# chiller units (big cover blocks) and tanks
	for z in [-12.0, -4.0, 6.0]:
		var ch := box(h, Vector3(1.0, 1.4, z), Vector3(4.0, 2.8, 3.0), pipe)
		var cl := box(h, Vector3(1.0, 2.9, z), Vector3(3.0, 0.2, 2.0), dark, false)
		# landmark (next round): the middle unit is a giant rooftop-style chiller tower, looks only above the block
		var big: bool = REAL and z == -4.0 and Props.scene("data_centre", "lm_server_chiller") != null and not "--no-landmarks" in OS.get_cmdline_user_args()
		if REAL and (dress(ch, "data_centre", "lm_server_chiller", {"grow": 1.3, "h": 3.8}) if big else dress(ch, "data_centre", "chiller")) != null:
			cl.visible = false
	for z in [-16.5, 13.5]:
		var t := CSGCylinder3D.new()
		t.radius = 1.4
		t.height = 5.0
		t.position = Vector3(-2.5, 2.5, z)
		t.material = tank_m
		t.use_collision = true
		h.add_child(t)
	# pipes along the ceiling and down the walls (looks only)
	for z in ([] if REAL else [-18.0, -1.0, 17.0]):   # real pipes: scripts/art/detail/data_centre.gd
		box(h, Vector3(0, HH - 1.4, z), Vector3(9.5, 0.4, 0.4), pipe, false)
	for x in ([] if REAL else [-3.5, 3.5]):
		box(h, Vector3(x, HH - 1.4, 0), Vector3(0.4, 0.4, HZ * 2 - 1), pipe, false)
	# a raised maintenance platform with steps (height variety)
	box(h, Vector3(-2.5, 0.75, 1.0), Vector3(4.0, 1.5, 6.0), steel_m)
	wedge(h, Vector3(1.5, 0, 2.6), Vector3(-0.5, 1.5, 2.6), 2.0, deck_m)
	_light(h, Vector3(0, HH - 1.8, -9), Color(1.0, 0.74, 0.44), 1.9, 11.0)
	_light(h, Vector3(0, HH - 1.8, 9), Color(1.0, 0.74, 0.44), 1.9, 11.0)


func _noc() -> void:
	var h := holder("NOC", Vector3.ZERO)
	# mezzanine floor over the north half of the east wing, stairs up from the south
	box(h, Vector3(25.0, NOC_Y - 0.15, -13.0), Vector3(9.5, 0.3, 13.5), tile)
	for p in [Vector3(21, 0, -6.6), Vector3(29, 0, -6.6)]:
		box(h, p + Vector3(0, NOC_Y / 2.0, 0), Vector3(0.4, NOC_Y, 0.4), steel_m)
	wedge(h, Vector3(26.0, 0, 6.0), Vector3(26.0, NOC_Y, -6.3), 2.4, deck_m)
	box(h, Vector3(22.9, NOC_Y + 0.5, -6.35), Vector3(3.6, 1.0, 0.12), steel_m)  # railing beside the stairs
	box(h, Vector3(28.5, NOC_Y + 0.5, -6.35), Vector3(2.4, 1.0, 0.12), steel_m)
	# control desks and a wall of screens
	var d1 := box(h, Vector3(23.4, NOC_Y + 0.45, -13.0), Vector3(1.0, 0.9, 8.0), dark)   # expansion: moved 1.2 m east for the gantry ramp
	var d2 := box(h, Vector3(26.0, NOC_Y + 0.45, -16.0), Vector3(4.0, 0.9, 1.0), dark)
	if REAL and Props.scene("data_centre", "desk") != null:   # three desks along the long block, facing the room
		d1.visible = false
		var db: AABB = Props.bounds("data_centre", "desk")
		var long_x := db.size.x >= db.size.z
		for i in 3:
			var c := Vector3(23.4, NOC_Y, -13.0 - 8.0 / 3.0 + i * 8.0 / 3.0)
			Props.place(h, "data_centre", "desk", c, {"fit": Vector3(2.6, 0.9, 1.0) if long_x else Vector3(1.0, 0.9, 2.6), "yaw": 90.0 if long_x else 0.0})
			Props.place(h, "data_centre", "chair", c + Vector3(1.1, 0, 0.3), {"height": 1.1, "yaw": 80.0 + i * 25.0})
		dress(d2, "data_centre", "desk")
	var scr := glow(Color(0.25, 0.7, 1.0), 1.6)
	# Immersion round: status read-outs that scroll (the wall was a plain blue glow).
	scr.albedo_texture = STATUS_TEX
	scr.emission = Color(0.9, 0.95, 1.0)
	scr.emission_texture = STATUS_TEX
	scr.uv1_triplanar = true
	scr.uv1_scale = Vector3(1.0, 0.6, 1.0 / 3.0)
	scr.emission_energy_multiplier = 0.55
	scr.albedo_color = Color(0.02, 0.03, 0.05)   # the read-out is all light, no room light on it
	_status_screens.append(scr)
	box(h, Vector3(HX - 0.3, NOC_Y + 2.0, -13.0), Vector3(0.1, 2.0, 9.0), scr, false)
	_light(h, Vector3(25, NOC_Y + 3.0, -13), Color(0.8, 0.9, 1.0), 1.0, 9.0)
	lights[-1].light_specular = 0.0   # the window mirrored it as a big white ball over the hall
	# loading dock below: crates, a pallet jack and the roll-up door
	# layout pass 2: two more pallet stacks break up the long east aisle
	for p in [Vector3(23, 0, 3), Vector3(27.5, 0, 12), Vector3(22.5, 0, 16), Vector3(28.9, 0, -1),
			Vector3(22.5, 0, -11), Vector3(22.0, 0, 8.5)]:
		var dk := box(h, p + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.6), PT.material(PT.planks([Color("8a6a44"), Color("94744c")], Color("4a3a22"), 96), 1.0))
		if REAL:
			dress(dk, "data_centre", "pallet", {"metal": false})
	if not REAL:   # a real roller door: scripts/art/detail/data_centre.gd
		box(h, Vector3(HX - 0.3, 2.0, 10.0), Vector3(0.1, 4.0, 6.0), stripe, false)
	_light(h, Vector3(25, HH - 1.5, 10), Color(1.0, 0.76, 0.48), 2.3, 13.0, true)
	# service wall lights in the wings
	for w in [Vector3(29.68, 3.4, 5.0), Vector3(29.68, 3.4, 15.0), Vector3(20.32, 3.6, 11.5), Vector3(-29.68, 3.6, -9.0), Vector3(-20.32, 3.6, -7.5), Vector3(-20.32, 3.6, 8.0), Vector3(29.68, 3.0, -13.0)]:
		box(h, w, Vector3(0.08, 0.16, 0.9), glow(Color(1.0, 0.72, 0.38), 2.2), false)


## Cable gantries (expansion 2026-12-20): grated walkways over the outer rack aisles,
## joined to the aisle walk by two cross bridges over the cross aisles, with a ramp
## up through the wing wall into the NOC. A second floor over the whole hall: you
## see down every aisle, and every aisle can see you. Drop off anywhere.
func _gantries() -> void:
	var h := holder("Gantries", Vector3.ZERO)
	var y := GANT_Y - 0.15
	for s in [-1.0, 1.0]:
		box(h, Vector3(0, y, s * GANT_Z), Vector3(35.0, 0.3, 2.4), deck_m)
		for x in [-17.5, -8.0, 8.0, 17.5]:   # hangers up to the ceiling (looks only)
			box(h, Vector3(x, (GANT_Y + HH) / 2.0, s * GANT_Z), Vector3(0.08, HH - GANT_Y, 0.08), dark, false)
		box(h, Vector3(0, GANT_Y + 0.95, s * (GANT_Z + 1.18)), Vector3(35.0, 0.06, 0.06), dark, false)
		box(h, Vector3(0, 2.9, s * GANT_Z), Vector3(34.0, 0.12, 0.5), glow(Color(0.5, 0.8, 1.0), 0.6), false)   # under-lights
	for x in [-5.25, 5.25]:   # cross bridges over the cross aisles, through the aisle walk
		box(h, Vector3(x, y, 0), Vector3(2.4, 0.3, GANT_Z * 2), deck_m)
	# ramp from the north gantry's east end up through the wing wall into the NOC
	wedge(h, Vector3(17.5, GANT_Y - 0.05, -GANT_Z), Vector3(21.5, NOC_Y, -GANT_Z), 2.0, deck_m)
	for p in [Vector3(-12, GANT_Y + 2.0, -GANT_Z), Vector3(12, GANT_Y + 2.0, GANT_Z)]:
		_light(h, p, Color(0.7, 0.85, 1.0), 0.6, 7.0)


## Cooling yard (expansion 2026-12-20): outside the west wall at night. Two cooling
## towers (tall cover), a generator container you can climb, a pipe rack, and a
## raised chiller deck in the north-west corner that looks over the whole yard.
func _cooling_yard() -> void:
	var conc := _own("dc_yard", 8.0, {"grime": 0.3, "macro": 0.35}) if REAL else tile
	var ywall := RM.surface("office", "concrete", 3.4, {"grime": 0.8, "macro": 0.6, "tint": Color(0.95, 0.98, 1.04)}) if REAL else wall_m
	var cx := (YX - HX) / 2.0
	var lx := -HX - YX
	_no_shadow(box(self, Vector3((YX - 0.5 - HX - 1.0) / 2.0, -0.5, 0), Vector3(-HX - 1.0 - YX + 0.5, 1, HZ * 2 + 1), conc))
	# walls (3.4 m) and an invisible fence above
	box(self, Vector3(YX, 1.7, 0), Vector3(0.5, 3.4, HZ * 2 + 0.5), ywall)
	for s in [-1.0, 1.0]:
		box(self, Vector3(cx, 1.7, s * HZ), Vector3(lx, 3.4, 0.5), ywall)
		barrier(Vector3(cx, 20.0, s * (HZ + 0.4)), Vector3(lx + 2, 40.0, 0.5))
		barrier(Vector3(cx, 3.4 + 20.0, s * HZ), Vector3(lx + 2, 40.0, 0.9))   # nobody stands on the wall top
	barrier(Vector3(YX - 0.4, 20.0, 0), Vector3(0.5, 40.0, HZ * 2 + 2))
	barrier(Vector3(-HX - 0.4, HH + 20.0, 0), Vector3(0.5, 40.0, HZ * 2 + 2))   # can't get on the hall roof
	# cooling towers
	for z in [-7.0, 9.0]:
		var t := CSGCylinder3D.new()
		t.radius = 3.0
		t.height = 6.5
		t.sides = 20
		t.position = Vector3(-38.0, 3.25, z)
		t.material = pipe
		t.use_collision = true
		add_child(t)
		var lip := CSGCylinder3D.new()
		lip.radius = 3.3
		lip.height = 0.4
		lip.position = Vector3(-38.0, 6.6, z)
		lip.material = dark
		add_child(lip)
		if hm != null:   # hero machine: a real cooling tower with its fan turning
			hm.tower(t, lip, dark, 0.0)
		var sk := box(self, Vector3(-38.0, 0.6, z + 3.4), Vector3(2.0, 1.2, 0.8), steel_m)   # pump skid (low cover)
		sk.visible = not REAL or DisplayServer.get_name() == "headless"   # drawn as pumps: scripts/art/detail/data_centre.gd
	# generator container, crates to climb it
	var gb := box(self, Vector3(-42.5, 1.3, 0.5), Vector3(2.6, 2.6, 6.5), dark)
	if hm != null:   # hero machine: the backup generator, running
		hm.generator(gb, dress)
	for c in [Vector3(-40.6, 0.6, 3.0), Vector3(-40.6, 0.6, 1.8)]:
		var cr := box(self, c, Vector3(1.2, 1.2, 1.2), pipe)
		if REAL:
			dress(cr, "data_centre", "pallet", {"metal": false})
	# pipe rack along the wall (looks only above, solid legs)
	for z in [-16.0, -10.0, -2.0, 4.0, 12.0, 17.0]:
		box(self, Vector3(-31.2, 2.0, z), Vector3(0.3, 4.0, 0.3), steel_m)
	for k in (0 if REAL else 3):
		box(self, Vector3(-31.2, 3.3 + k * 0.35, 0), Vector3(0.3, 0.3, HZ * 2 - 2), pipe, false)
	# chiller deck in the north-west corner, stair up from the south
	box(self, Vector3(-41.0, GANT_Y - 0.15, -16.5), Vector3(9.5, 0.3, 6.5), deck_m)
	for p in [Vector3(-45.5, 0, -13.5), Vector3(-36.5, 0, -13.5)]:
		box(self, p + Vector3(0, GANT_Y / 2.0, 0), Vector3(0.4, GANT_Y, 0.4), steel_m)
	stairs(self, Vector3(-33.0, 0, -6.5), Vector3(-33.0, GANT_Y, -13.3), 2.0, deck_m, dark)
	box(self, Vector3(-34.4, GANT_Y - 0.15, -15.5), Vector3(4.6, 0.3, 4.5), deck_m)
	for p in [Vector3(-43.0, GANT_Y, -18.0), Vector3(-39.5, GANT_Y, -15.0)]:
		var ch := box(self, p + Vector3(0, 1.0, 0), Vector3(2.6, 2.0, 1.8), pipe)
		if REAL:
			dress(ch, "data_centre", "chiller")
		barrier(p + Vector3(0, 3.5, 0), Vector3(2.6, 3.0, 1.8))   # no standing on top: it's a step up onto the cooling tower (glitch hunter)
	box(self, Vector3(-41.0, GANT_Y + 0.5, -13.3), Vector3(7.0, 1.0, 0.08), steel_m, false)   # deck rail (looks only)
	# sodium yard lights
	for p in [Vector3(-45.5, 4.5, -4.0), Vector3(-45.5, 4.5, 14.0), Vector3(-31.0, 5.5, -14.0), Vector3(-31.0, 5.5, 10.0)]:
		box(self, p, Vector3(0.5, 0.2, 0.8), glow(Color(1.0, 0.7, 0.35), 2.0), false)
		lamp(self, p + Vector3(0.8 if p.x < -40.0 else -0.8, -0.4, 0), Color(1.0, 0.68, 0.36), 1.9, 16.0)
	if REAL:
		var fx: Node3D = LifeFx.new()
		add_child(fx)
		for z in [-7.0, 9.0]:
			fx.steam(Vector3(-38.0, 6.8, z), 2.2, Color(0.85, 0.9, 1.0, 0.16), false)   # plumes off the towers
			fx.sound("fan", Vector3(-38.0, 6.0, z), -4.0, 16.0)


# ---------------------------------------------------------------- lockdown twist

func _shutters() -> void:
	var m := PT.material(PT.metal([Color("6a6e72"), Color("74787c"), Color("7e8286")], Color("3a3c3e"), 97), 1.0)
	if REAL:
		m = _own("dc_steel", 2.4, {"grime": 0.3})
	# over the middle door of each wing wall
	for x in [-WING, WING]:
		_shutter(Vector3(x, 0, 0), Vector3(0.3, SHUT_H, 3.4), m)
	# across the main aisle, in two places, with a housing above each
	for x in [-10.0, 10.0]:
		_shutter(Vector3(x, 0, 0), Vector3(0.3, SHUT_H, 8.8), m)
		box(self, Vector3(x, HH - 0.5, 0), Vector3(0.8, 1.0, 9.2), steel_m, false)
		_no_shadow(box(self, Vector3(x, 0.01, 0), Vector3(0.6, 0.02, 8.8), stripe, false))


func _shutter(base: Vector3, size: Vector3, m: Material) -> void:
	var b := box(self, base + Vector3(0, size.y / 2.0, 0), size, m)
	var closed_y := base.y + size.y / 2.0
	var open_y := HH - 0.2 + size.y / 2.0  # tucked up into the ceiling
	b.position.y = open_y
	shutters.append([b, open_y, closed_y])


## Bots (bot_nav.gd): one navmesh with the shutters up, one with them down.
func bot_nav_variants() -> Array:
	return ["open", "locked"]


func bot_nav_variant() -> String:
	var st := phase_name()
	var frac := clampf(_ph_t / float(phases[_ph][1]), 0.0, 1.0) if not phases.is_empty() else 0.0
	if st == "locked" or (st == "closing" and frac > 0.5) or (st == "opening" and frac < 0.5):
		return "locked"
	return "open"


func bot_nav_begin(v: String) -> Array:
	var movers := shutters.map(func(s) -> CSGBox3D: return s[0])
	var blocks: Array = []
	if v == "locked":
		for s in shutters:
			var b: CSGBox3D = s[0]
			blocks.append([b, Vector3(b.position.x, float(s[2]), b.position.z)])
	return [movers, Nav.stand_in(self, movers, blocks)]


func bot_nav_end(tmp: Array) -> void:
	Nav.stand_in_end(tmp[0], tmp[1])


func _on_phase(state: String, frac: float, _delta: float) -> void:
	var shut := 0.0
	var red := 0.0
	match state:
		"open": shut = 0.0
		"alarm": red = 1.0
		"closing":
			shut = frac
			red = 1.0
		"locked":
			shut = 1.0
			red = 1.0
		"opening":
			shut = 1.0 - frac
			red = 1.0 - frac
	for s in shutters:
		(s[0] as CSGBox3D).position.y = lerpf(float(s[1]), float(s[2]), shut)
	for l in lights:
		l.light_energy = lerpf(float(_light_base[l]), float(_light_base[l]) * 0.25, red)
	var flash := red > 0.5 and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.5
	for a in alarms:
		a.light_energy = 2.5 if flash else 0.0
	# rack lights flicker while the system is in lockdown
	var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.01)
	for m in leds:
		m.emission_energy_multiplier = lerpf(2.0, 0.6 + blink, red)
	for m in rack_mats:
		m.set_shader_parameter("alarm", red * (0.55 + 0.45 * blink))
	for m in _status_screens:   # read-outs creep upwards
		m.uv1_offset.y = fmod(Time.get_ticks_msec() * 0.00003, 1.0)


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(17.5, 0.0, -17.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(23.5, 0.0, -2.0)],  # 6-player spot
		["NOCPower", "power", "long", Vector3(25.5, NOC_Y, -10)],
		["CoolingPower", "power", "close", Vector3(-5.25, 0, 0.0)],  # layout pass 1: centre, contested
		["Cooling", "standard", "close", Vector3(-27.5, 1.5, 1.0)],
		["MainAisle", "standard", "any", Vector3(0, 0, -1.5)],
		["WestCross", "heavy", "close", Vector3(-5.25, 0, -15.5)],
		["EastCross", "heavy", "close", Vector3(5.25, 0, 15.5)],
		["NorthAisle", "standard", "long", Vector3(-15, 0, -16.5)],
		["SouthAisle", "standard", "long", Vector3(15, 0, 16.5)],
		["Dock", "standard", "close", Vector3(25, 0, 14)],
		["Gantry", "standard", "long", Vector3(0, GANT_Y, GANT_Z)],        # expansion: south gantry
		["CoolingYard", "heavy", "any", Vector3(-42.5, 2.6, 0.5)],       # expansion: on the generator
		["ChillerDeck", "standard", "long", Vector3(-38.0, GANT_Y, -18.5)], # expansion: yard deck
	], [
		["Overshield", "any", Vector3(0, 0, 18)],
		["Camo", "camo", Vector3(-24, 0, -8)],
		["SpeedBoost", "any", Vector3(0, 0, -18)],
		["DamageBoost", "any", Vector3(27, NOC_Y, -18)],
		["Grenades", "nade", Vector3(-22, 0, 17)],
	])


func _spawns() -> void:
	# Spawn fix (2026-12-21): spawns sit along the outer walls, the NOC and the cooling yard.
	# The main aisle and the inner rack aisles are where the fights are (bot heatmaps), so
	# nothing spawns there any more (were -17,3 / 17,0 / 11.5,7 / 5.5,-8 / gantry 12,-11).
	for p in [Vector3(-27, 0.2, -18.5), Vector3(-27, 0.2, 17), Vector3(28, 0.2, 18), Vector3(23, 0.2, 8),
			Vector3(0, 0.2, 18), Vector3(0, 0.2, -18), Vector3(22.0, 0.2, -18.5), Vector3(-14.0, 0.2, 19.0),
			Vector3(12.0, 0.2, -17.5), Vector3(-13.0, 0.2, -17.5), Vector3(13.0, 0.2, 17.5), Vector3(-24.0, 0.2, -6.0),
			Vector3(27.5, NOC_Y + 0.2, -10.0)]:
		spawn(p)
	# expansion: cooling yard and the chiller deck
	for ex in [Vector3(-44.0, 0.2, 12.0), Vector3(-34.0, 0.2, 18.0), Vector3(-44.0, 0.2, -8.0), Vector3(-42.0, GANT_Y + 0.2, -15.0)]:
		spawn(ex)


# ---------------------------------------------------------------- batch 3 dressing (looks only)

## Wave 2: the cabinets themselves (doors, servers, blinking lights) are drawn together by
## scripts/art/detail/data_centre.gd. Here: the dark body behind the fronts, which throws the
## shadow, and markers that keep the server hum on each pair (sound_life.gd finds them by name).
func _rack_row(h: Node3D, rb: CSGBox3D, x0: float, x1: float, z: float) -> void:
	rb.visible = false
	rack_rows.append([x0, x1, z])
	box(h, Vector3((x0 + x1) / 2.0, RACK_H / 2.0, z), Vector3(x1 - x0 - 0.02, RACK_H, 0.94), dark, false)
	var n := maxi(1, int(round((x1 - x0) / 1.2)))
	for i in n:
		var p := Node3D.new()
		p.set_meta("prop", "rack")
		p.position = Vector3(x0 + (x1 - x0) * (i + 0.5) / n, 0, z)
		h.add_child(p)


## Audit 2: overhead cable trays above the rack aisles (looks only, well above head height).
func _cable_trays() -> void:
	if Props.scene("data_centre", "af_tray") == null:
		return
	var b: AABB = Props.bounds("data_centre", "af_tray")
	var turn := b.size.z > b.size.x
	for z in [-11.0, -7.0, 7.0, 11.0]:
		for x in [-10.0, 0.0, 10.0]:
			Props.place(self, "data_centre", "af_tray", Vector3(x, HH - 2.6, z), {"fit": Vector3(0.5, 1.2, 9.6) if turn else Vector3(9.6, 1.2, 0.5), "yaw": 90.0 if turn else 0.0, "shadow": false})


func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 101
	c.area = Rect2(-HX + 1, -HZ + 1, HX * 2 - 2, HZ * 2 - 2)
	c.levels = [0.0, NOC_Y]
	c.props = [
		["data_centre", "ups", 4, {"height": 2.0}, "wall"],
		["data_centre", "pipes", 4, {"height": 2.6}, "wall"],
		["data_centre", "vent", 3, {"height": 1.4}, "wall"],
		["data_centre", "cables", 6, {"height": 0.35}, "floor"],
		["data_centre", "chair", 3, {"height": 1.1}, "floor"],
		# audit 2 (2026-12-19): more of a working machine room along the walls
		["data_centre", "af_panel", 5, {"height": 2.4}, "wall"],
		["data_centre", "af_crac", 3, {"height": 2.5}, "wall"],
		["data_centre", "af_gas", 2, {"height": 2.0}, "wall"],
		["data_centre", "af_ups", 2, {"height": 2.1}, "wall"],
		["data_centre", "af_cart", 3, {"height": 1.05}, "floor"],
	]
	_cable_trays()
	c.decals = [
		["grime", 20, 1.0, 2.2, {"alpha": 0.35}],
		["dustprints", 18, 1.0, 2.0, {"alpha": 0.4}],
		["water", 8, 1.0, 2.0, {"alpha": 0.35}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	for z in [-12.0, -4.0, 6.0]:
		fx.steam(Vector3(-24, 3.2, z), 1.2, Color(0.85, 0.92, 1.0, 0.14), false)   # cold mist off the chillers
		fx.sound("fan", Vector3(-24, 3.0, z), -6.0, 12.0)
	for x in [-10.0, 10.0]:
		fx.sound("hum", Vector3(x, 1.5, 0), -4.0, 10.0)
	if lights.size() > 4:
		fx.flicker(lights[4], null, "flicker")
