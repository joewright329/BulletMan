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

const HX := 30.0     # building half length
const HZ := 20.0     # building half width
const HH := 8.0      # ceiling
const WING := 20.0   # wing walls at x = ±WING
const RACK_H := 2.4
const ROWS := [-13.0, -9.0, -5.0, 5.0, 9.0, 13.0]
const GAPS := [[-6.5, -4.0], [4.0, 6.5]]   # cross aisles through the rows
const NOC_Y := 4.0
const SHUT_H := 3.4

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
}

var look_views := [
	[Vector3(-17, 1.7, 0), Vector3(17, 1.5, 0)],             # down the main aisle
	[Vector3(-17, 1.7, -7), Vector3(17, 1.2, -7)],           # a rack aisle
	[Vector3(22, NOC_Y + 1.7, -13), Vector3(0, 1, 0)],       # from the NOC window
	[Vector3(-21.5, 1.7, 18), Vector3(-26, 1.5, -8)],         # cooling plant
	[Vector3(28, 1.7, 17), Vector3(22, 3, -6)],              # loading dock and stairs
	[Vector3(-12, 1.7, 2.5), Vector3(14, 1.5, -1)],          # main aisle (lockdown shows shutters)
]

var tile: Material
var wall_m: Material
var rack: Material
var dark: Material
var pipe: Material
var stripe: Material
var leds: Array[StandardMaterial3D] = []
var lights: Array[Light3D] = []
var _light_base := {}
var alarms: Array[OmniLight3D] = []
var shutters: Array = []   # [CSGBox3D, open_y, closed_y]
var env: Environment


func _ready() -> void:
	tile = PT.material(PT.metal([Color("8a9098"), Color("949aa2"), Color("9ea4ac")], Color("5a6068"), 91), 1.2)
	wall_m = PT.material(PT.plaster([Color("b4bac0"), Color("bec4ca"), Color("c8ced4")], Color("8a9096"), 92), 3.0)
	rack = PT.material(PT.grate([Color("1e2228"), Color("24282e"), Color("2a2e34")], Color("0e1014"), 93), 0.6)
	dark = PT.material(PT.metal([Color("2e3238"), Color("363a40"), Color("3e4248")], Color("1a1c20"), 94), 2.0)
	pipe = PT.material(PT.metal([Color("3a6a8a"), Color("427494"), Color("4a7e9e")], Color("22404e"), 95), 1.0)
	stripe = PT.material(PT.hazard(), 1.0)
	_environment()
	_shell()
	_racks()
	_cooling()
	_noc()
	_shutters()
	_pickups()
	_spawns()
	train_stop(Vector3(-28.5, 0, 6), 0)  # Hitari-san's Line 9
	phases = [["open", 50.0], ["alarm", 4.0], ["closing", 1.2], ["locked", 18.0], ["opening", 1.5]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.05)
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
	Atmos.air(env, {"density": 0.03, "albedo": Color(0.55, 0.72, 1.0), "anisotropy": 0.5, "length": 48.0, "ambient": 0.25})
	Atmos.grade(env, 0.85, 1.06)
	we.environment = env
	add_child(we)


func _light(parent: Node3D, pos: Vector3, col: Color, energy: float, range_: float, shadows := false) -> void:
	var l := lamp(parent, pos, col, energy, range_, shadows)
	lights.append(l)
	_light_base[l] = energy


func _shell() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(HX * 2 + 2, 1, HZ * 2 + 2), tile)
	box(self, Vector3(0, HH + 0.25, 0), Vector3(HX * 2 + 2, 0.5, HZ * 2 + 2), dark)
	wall(self, Vector3(-HX, 0, -HZ), Vector3(HX, 0, -HZ), HH, 0.5, wall_m)
	wall(self, Vector3(-HX, 0, HZ), Vector3(HX, 0, HZ), HH, 0.5, wall_m)
	wall(self, Vector3(-HX, 0, -HZ), Vector3(-HX, 0, HZ), HH, 0.5, wall_m)
	wall(self, Vector3(HX, 0, -HZ), Vector3(HX, 0, HZ), HH, 0.5, wall_m)
	# west wing wall: three doors (north, middle, south)
	_door_wall(-WING, [-15.0, 0.0, 15.0])
	# east wing wall: doors at ground level, a long window for the NOC above
	_door_wall(WING, [-15.0, 0.0, 15.0], true)
	# ceiling: cable trays and light strips over each aisle
	for z in [-11.0, -7.0, 0.0, 7.0, 11.0]:
		box(self, Vector3(0, HH - 0.6, z), Vector3(WING * 2 - 1, 0.15, 0.6), dark, false)
		box(self, Vector3(0, HH - 0.75, z), Vector3(WING * 2 - 1, 0.05, 0.25), glow(Color(0.85, 0.92, 1.0), 1.2), false)
	for x in [-14.0, 0.0, 14.0]:
		for z in [-9.0, 0.0, 9.0]:
			_light(self, Vector3(x, HH - 1.2, z), Color(0.85, 0.92, 1.0), 0.9 if z != 0.0 else 1.3, 11.0, x == 0.0 and z == 0.0)
	for x in [-HX + 1.0, HX - 1.0, 0.0]:
		var a := lamp(self, Vector3(x, HH - 1.0, -HZ + 1.0 if x != 0.0 else 0.0), Color(1.0, 0.1, 0.05), 0.0, 26.0)
		alarms.append(a)


## A wing wall at x with 3.2 m doors at the given z values; window = add the NOC window.
func _door_wall(x: float, doors: Array, window := false) -> void:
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
			box(self, Vector3(x, 2.5, zc), Vector3(0.5, 5.0, z1 - z0), wall_m)
			box(self, Vector3(x, 7.5, zc), Vector3(0.5, 1.0, z1 - z0), wall_m)
			box(self, Vector3(x, 6.0, zc), Vector3(0.1, 2.0, z1 - z0), glass_mat(Color(0.6, 0.8, 1.0, 0.12)), false)
		else:
			box(self, Vector3(x, HH / 2.0, (z0 + z1) / 2.0), Vector3(0.5, HH, z1 - z0), wall_m)
	for z in doors:
		box(self, Vector3(x, (3.2 + HH) / 2.0, z), Vector3(0.5, HH - 3.2, 3.2), wall_m)
		box(self, Vector3(x, 3.3, z), Vector3(0.6, 0.12, 3.2), stripe, false)


func _racks() -> void:
	var h := holder("Racks", Vector3.ZERO)
	for z in ROWS:
		var segs := [[-17.5, GAPS[0][0]], [GAPS[0][1], GAPS[1][0]], [GAPS[1][1], 17.5]]
		for sg in segs:
			var x0: float = sg[0]
			var x1: float = sg[1]
			box(h, Vector3((x0 + x1) / 2.0, RACK_H / 2.0, z), Vector3(x1 - x0, RACK_H, 1.2), rack)
			box(h, Vector3((x0 + x1) / 2.0, RACK_H + 0.05, z), Vector3(x1 - x0, 0.1, 1.3), dark)
			# blinking LED strips on both faces
			for f in [-1.0, 1.0]:
				var m := glow(Color(0.2, 0.9, 1.0) if int(z) % 2 else Color(0.3, 1.0, 0.45), 2.0)
				leds.append(m)
				for y in [0.6, 1.3, 2.0]:
					box(h, Vector3((x0 + x1) / 2.0, y, z + f * 0.61), Vector3(x1 - x0 - 0.4, 0.05, 0.02), m, false)
	# a few crash carts and a toppled rack in the aisles (low cover)
	for p in [Vector3(-12, 0, -7), Vector3(10, 0, 7), Vector3(-2, 0, 11), Vector3(14, 0, -11)]:
		box(h, p + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 0.6), dark)
	box(h, Vector3(0, 0.45, 2.0), Vector3(3.2, 0.9, 1.2), rack)
	box(h, Vector3(-10, 0.45, -1.6), Vector3(1.4, 0.9, 1.4), dark)


func _cooling() -> void:
	var h := holder("Cooling", Vector3(-25, 0, 0))
	# chiller units (big cover blocks) and tanks
	for z in [-12.0, -4.0, 6.0]:
		box(h, Vector3(1.0, 1.4, z), Vector3(4.0, 2.8, 3.0), pipe)
		box(h, Vector3(1.0, 2.9, z), Vector3(3.0, 0.2, 2.0), dark, false)
	for z in [-16.5, 13.5]:
		var t := CSGCylinder3D.new()
		t.radius = 1.4
		t.height = 5.0
		t.position = Vector3(-2.5, 2.5, z)
		t.material = wall_m
		t.use_collision = true
		h.add_child(t)
	# pipes along the ceiling and down the walls (looks only)
	for z in [-18.0, -1.0, 17.0]:
		box(h, Vector3(0, HH - 1.4, z), Vector3(9.5, 0.4, 0.4), pipe, false)
	for x in [-3.5, 3.5]:
		box(h, Vector3(x, HH - 1.4, 0), Vector3(0.4, 0.4, HZ * 2 - 1), pipe, false)
	# a raised maintenance platform with steps (height variety)
	box(h, Vector3(-2.5, 0.75, 1.0), Vector3(4.0, 1.5, 6.0), dark)
	wedge(h, Vector3(1.5, 0, 2.6), Vector3(-0.5, 1.5, 2.6), 2.0, dark)
	_light(h, Vector3(0, HH - 1.8, -9), Color(0.7, 0.85, 1.0), 1.0, 10.0)
	_light(h, Vector3(0, HH - 1.8, 9), Color(0.7, 0.85, 1.0), 1.0, 10.0)


func _noc() -> void:
	var h := holder("NOC", Vector3.ZERO)
	# mezzanine floor over the north half of the east wing, stairs up from the south
	box(h, Vector3(25.0, NOC_Y - 0.15, -13.0), Vector3(9.5, 0.3, 13.5), tile)
	for p in [Vector3(21, 0, -6.6), Vector3(29, 0, -6.6)]:
		box(h, p + Vector3(0, NOC_Y / 2.0, 0), Vector3(0.4, NOC_Y, 0.4), dark)
	wedge(h, Vector3(26.0, 0, 6.0), Vector3(26.0, NOC_Y, -6.3), 2.4, dark)
	box(h, Vector3(22.9, NOC_Y + 0.5, -6.35), Vector3(3.6, 1.0, 0.12), dark)  # railing beside the stairs
	box(h, Vector3(28.5, NOC_Y + 0.5, -6.35), Vector3(2.4, 1.0, 0.12), dark)
	# control desks and a wall of screens
	box(h, Vector3(22.2, NOC_Y + 0.45, -13.0), Vector3(1.0, 0.9, 8.0), dark)
	box(h, Vector3(26.0, NOC_Y + 0.45, -16.0), Vector3(4.0, 0.9, 1.0), dark)
	var scr := glow(Color(0.25, 0.7, 1.0), 1.6)
	leds.append(scr)
	box(h, Vector3(HX - 0.3, NOC_Y + 2.0, -13.0), Vector3(0.1, 2.0, 9.0), scr, false)
	_light(h, Vector3(25, NOC_Y + 3.0, -13), Color(0.8, 0.9, 1.0), 1.0, 9.0)
	# loading dock below: crates, a pallet jack and the roll-up door
	for p in [Vector3(23, 0, 3), Vector3(27.5, 0, 12), Vector3(22.5, 0, 16), Vector3(28.9, 0, -1)]:
		box(h, p + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.6), PT.material(PT.planks([Color("8a6a44"), Color("94744c")], Color("4a3a22"), 96), 1.0))
	box(h, Vector3(HX - 0.3, 2.0, 10.0), Vector3(0.1, 4.0, 6.0), stripe, false)
	_light(h, Vector3(25, HH - 1.5, 10), Color(1.0, 0.92, 0.8), 1.2, 12.0, true)


# ---------------------------------------------------------------- lockdown twist

func _shutters() -> void:
	var m := PT.material(PT.metal([Color("6a6e72"), Color("74787c"), Color("7e8286")], Color("3a3c3e"), 97), 1.0)
	# over the middle door of each wing wall
	for x in [-WING, WING]:
		_shutter(Vector3(x, 0, 0), Vector3(0.3, SHUT_H, 3.4), m)
	# across the main aisle, in two places, with a housing above each
	for x in [-10.0, 10.0]:
		_shutter(Vector3(x, 0, 0), Vector3(0.3, SHUT_H, 8.8), m)
		box(self, Vector3(x, HH - 0.5, 0), Vector3(0.8, 1.0, 9.2), dark, false)
		box(self, Vector3(x, 0.01, 0), Vector3(0.6, 0.02, 8.8), stripe, false)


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


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(17.5, 0.0, -17.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(23.5, 0.0, -2.0)],  # 6-player spot
		["NOCPower", "power", "long", Vector3(24, NOC_Y, -10)],
		["CoolingPower", "power", "close", Vector3(-27.5, 1.5, 1.0)],
		["MainAisle", "standard", "any", Vector3(0, 0, -1.5)],
		["WestCross", "heavy", "close", Vector3(-5.25, 0, -15.5)],
		["EastCross", "heavy", "close", Vector3(5.25, 0, 15.5)],
		["NorthAisle", "standard", "long", Vector3(-15, 0, -16.5)],
		["SouthAisle", "standard", "long", Vector3(15, 0, 16.5)],
		["Dock", "standard", "close", Vector3(25, 0, 14)],
	], [
		["Overshield", "any", Vector3(0, 0, 18)],
		["Camo", "camo", Vector3(-24, 0, -8)],
		["SpeedBoost", "any", Vector3(0, 0, -18)],
		["DamageBoost", "any", Vector3(27, NOC_Y, -18)],
		["Grenades", "nade", Vector3(-22, 0, 17)],
	])


func _spawns() -> void:
	for p in [Vector3(-27, 0.2, -17), Vector3(-27, 0.2, 17), Vector3(28, 0.2, 18), Vector3(23, 0.2, 8),
			Vector3(-17, 0.2, 3), Vector3(17, 0.2, -3), Vector3(0, 0.2, 18), Vector3(0, 0.2, -18)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for extra in [Vector3(22.0, 0.2, -18.5), Vector3(-14.0, 0.2, 19.0), Vector3(11.5, 0.2, 7.0), Vector3(5.5, 0.2, -8.0)]:
		spawn(extra)