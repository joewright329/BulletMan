extends "res://scripts/art/map_kit.gd"
## Haunted house: "Hollow Manor". A big old two-storey house with a steep
## barn-style roof and two glowing attic windows that look like eyes, in an
## overgrown garden of dead trees and gravestones behind an iron fence.
## Inside: a grand stair hall open to the landing above, parlour, library,
## dining room and kitchen downstairs, bedrooms upstairs, an outside back stair.
## Identity: room-to-room fights. Doorways, corners and a balcony over the hall,
## with the foggy garden as the only open ground.
## Twist (movement never changes): the house is haunted. Every ~70 s the lights
## flicker and die and the house rearranges itself for 18 s: two doors slam
## shut, while a bookcase in the library and the back of the dining-room
## fireplace sink away to open secret passages. Then it settles back.

const Nav := preload("res://scripts/bot_nav.gd")
const Atmos := preload("res://scripts/art/atmos.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const REAL := true   # batch 3: photo surfaces and Meshy props

const HX := 12.0     # house half width
const HZ := 8.0      # house half depth (front door faces +z)
const UP := 3.8      # upstairs floor height
const TOP := 7.0     # top of upstairs walls (roof starts here)
const GX := 26.0     # garden fence
const GZ0 := -22.0
const GZ1 := 26.0
## West wing (6-player update): a glass conservatory with a roof terrace on top.
const CX0 := -21.5   # conservatory outer wall
const CZ0 := -7.0
const CZ1 := 5.0
## Expansion (Joe, 2026-12-20: "more expansive"): a cellar under the house, a third
## level, with stairs from the kitchen, bulkhead steps up into the back garden and a
## ramp up into the east side yard.
const CELLAR := -3.2        # cellar floor
const CELLAR_X := 10.5      # cellar half width
const CELLAR_Z := 6.5       # cellar half depth
const NORTH_X := -4.5       # bulkhead steps (back garden)
const NORTH_TOP := -14.5
const EAST_Z := -5.0        # east ramp (side yard)
const EAST_TOP := 17.0
const KITCHEN_Z := 2.0      # kitchen stair, top at x0, foot at x1
const KITCHEN_X0 := 4.2
const KITCHEN_X1 := 10.2

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(22, 0.2, 22), Vector3(-22, 0.2, -18)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const TELEPORTERS := [[Vector3(-24, 0, 16), Vector3(24, 0, -18)]]

const BOT_ROUTES := {
	"front yard": [Vector3(-18, 0, 16), Vector3(18, 0, 16)],
	"through the hall": [Vector3(0, 0, 12), Vector3(0, 0, 6.5), Vector3(-1.8, 0, -6), Vector3(0, 0, -12)],
	"grand stair": [Vector3(0, 0, 6), Vector3(0, UP, -4), Vector3(-6, UP, -5.5)],
	"west rooms": [Vector3(-14, 0, -4), Vector3(-7.5, 0, -4), Vector3(-1.5, 0, -4)],
	"east rooms": [Vector3(14, 0, -4), Vector3(7.5, 0, -2), Vector3(1.5, 0, -4)],
	"back stair": [Vector3(13.3, 0, 7), Vector3(13.3, UP, -3.5), Vector3(8, UP, -5)],
	"back garden": [Vector3(-18, 0, -14), Vector3(18, 0, -14)],
	"conservatory": [Vector3(-24, 0, -1), Vector3(-19.8, 0, -1), Vector3(-19.8, 0, -4), Vector3(-13, 0, -4), Vector3(-9, 0, -4)],
	"cellar": [Vector3(4, 0, 3.5), Vector3(KITCHEN_X1, CELLAR, KITCHEN_Z), Vector3(-3, CELLAR, 0), Vector3(NORTH_X, CELLAR, -7.5), Vector3(NORTH_X, 0, -16)],
	"cellar east": [Vector3(-3, CELLAR, 0), Vector3(9, CELLAR, -4.5), Vector3(EAST_TOP + 1.5, 0, EAST_Z)],
	"terrace": [Vector3(-22.5, 0, -8.2), Vector3(-13.7, UP, -8.2), Vector3(-13.2, UP, -5), Vector3(-16, UP, 2), Vector3(-10, UP, 2)],
}

var look_views := [
	[Vector3(-6, 1.7, 22), Vector3(0, 6, 0)],               # the house from the front garden
	[Vector3(0, 1.7, 6.5), Vector3(0, 3.5, -5)],            # grand stair hall
	[Vector3(-1.5, UP + 1.7, -4), Vector3(0, 0.5, 6)],      # from the landing over the hall
	[Vector3(-10, 1.7, 6.5), Vector3(-6, 1.2, -6)],         # library (bookcase opens when haunted)
	[Vector3(10, 1.7, -6.5), Vector3(8, 1.2, 6)],           # dining room and the fireplace
	[Vector3(23, 1.7, -20.5), Vector3(0, 3, -6)],             # back garden
	[Vector3(-24.5, 1.7, 7), Vector3(-15, 1.2, -3)],         # the conservatory from the side garden
	[Vector3(-20.5, UP + 1.7, 4), Vector3(-12.5, UP + 0.8, -6)],  # on the terrace, stair top and upstairs door
	[Vector3(-9, CELLAR + 1.7, 5), Vector3(6, CELLAR + 0.8, -3)],  # expansion: the cellar
	[Vector3(NORTH_X, 1.7, -18), Vector3(NORTH_X, -2.5, -6)],      # expansion: the bulkhead steps
]

var siding: Material
var trim: Material
var floor_m: Material
var wallpaper: Material
var wallpaper2: Material
var roof_m: Material
var fence: Material
var _fences: Array = []   # fence boxes: drawn as wrought-iron bars (_iron_fences)
var dirt: Material
var stone: Material
var dark_wood: Material
var floor_up: Material    # upstairs floors: coffered ceiling on the underside
var deck: Material        # weathered boards outdoors (porch, terrace)
var top_ceiling: Material
var hedge_m: Material
var styled := {}          # name -> block the detail script (scripts/art/detail/haunted_house.gd) redraws
var moving: Array = []   # [CSGBox3D, rest_y, gone_y, kind] kind "door" closes on haunt, "secret" opens
var flicker: Array[OmniLight3D] = []
var _flicker_base := {}
var eyes: StandardMaterial3D
var ghost: OmniLight3D
var moon: DirectionalLight3D
var env: Environment


func _ready() -> void:
	siding = PT.material(PT.planks([Color("6a5e4e"), Color("74685a"), Color("7e7262")], Color("3a3428"), 121), 2.0)
	trim = PT.material(PT.plaster([Color("c8c0b0"), Color("d2cabc")], Color("8a8272"), 122), 1.0)
	floor_m = PT.material(PT.planks([Color("4a3424"), Color("54402c"), Color("5e4832")], Color("24180e"), 123), 1.2)
	wallpaper = PT.material(PT.plaster([Color("5a3a3e"), Color("643f44"), Color("6e464a")], Color("3a2226"), 124), 1.5)
	wallpaper2 = PT.material(PT.plaster([Color("3e4a3a"), Color("465242"), Color("4e5a4a")], Color("222a20"), 125), 1.5)
	roof_m = PT.material(PT.blocks([Color("2e2a2a"), Color("363232"), Color("3e3a3a")], Color("1a1818"), 126), 1.0)
	fence = wire_mat(Color("2a2a2e"), 0.5)
	dirt = PT.material(PT.sand([Color("2e3424"), Color("363c2a"), Color("2a2a20"), Color("3a3a2a")], 128), 3.0)
	stone = PT.material(PT.blocks([Color("6a6a66"), Color("74746e"), Color("7e7e78")], Color("3a3a36"), 129), 1.5)
	dark_wood = PT.material(PT.planks([Color("2e2018"), Color("36261c"), Color("3e2c20")], Color("1a120c"), 130), 1.0)
	eyes = glow(Color(1.0, 0.7, 0.25), 3.0)
	if REAL:
		siding = RM.surface("haunted_house", "siding", 2.5, {"grime": 0.7})
		trim = RM.surface("haunted_house", "trim", 1.5, {"grime": 0.6})
		floor_m = RM.surface("haunted_house", "floor", 1.8, {"grime": 0.5})
		wallpaper = RM.surface("haunted_house", "wallpaper", 2.0, {"grime": 0.6})
		wallpaper2 = RM.surface("haunted_house", "wallpaper2", 2.0, {"grime": 0.6})
		roof_m = RM.surface("haunted_house", "roof", 2.5, {"grime": 0.4})
		dirt = RM.surface("haunted_house", "dirt", 4.0, {"two_scale": 0.6, "grime": 0.3, "macro": 0.5})
		stone = RM.surface("haunted_house", "stone", 2.0, {"grime": 0.6})
		dark_wood = RM.surface("haunted_house", "darkwood", 1.8, {"grime": 0.5})
		floor_up = RM.surface("haunted_house", "floor", 1.8, {"grime": 0.5, "under": "coffer", "under_tile": 2.4})
		deck = RM.surface("haunted_house", "floor", 1.8, {"grime": 0.6, "tint": Color(0.72, 0.8, 0.86), "roughness": 0.75})
		top_ceiling = RM.surface("haunted_house", "darkwood", 1.8, {"under": "coffer", "under_tile": 2.4})
	else:
		floor_up = floor_m
		deck = floor_m
		top_ceiling = dark_wood
	var hm := StandardMaterial3D.new()
	hm.albedo_texture = preload("res://assets/textures/haunted_house/hedge.jpg")
	hm.normal_enabled = true
	hm.normal_texture = preload("res://assets/textures/haunted_house/hedge_n.png")
	hm.uv1_triplanar = true
	hm.uv1_world_triplanar = true
	hm.uv1_scale = Vector3.ONE / 1.3
	hm.roughness = 0.85
	hm.metallic_specular = 0.25
	hedge_m = hm
	_environment()
	_garden()
	_conservatory()
	_house_shell()
	_ground_floor()
	_cellar()
	_upstairs()
	_roof()
	_iron_fences()
	if REAL:
		_set_pieces()
		_clutter()
	_pickups()
	_spawns()
	train_stop(Vector3(-23, 0, 19), 0)  # Hitari-san's Line 9
	phases = [["calm", 48.0], ["stir", 4.0], ["haunt", 18.0], ["settle", 3.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("0a0e1a")
	sm.sky_horizon_color = Color("2a3440")
	sm.ground_bottom_color = Color("0a0c0a")
	sm.ground_horizon_color = Color("2a3036")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.68, 0.9)
	env.ambient_light_energy = 0.47
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.25, 0.3, 0.32)
	env.fog_density = 0.025
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): cold moonlit mist
	Atmos.air(env, {"density": 0.035, "albedo": Color(0.65, 0.72, 0.8), "anisotropy": 0.5, "length": 56.0, "sky": 0.3, "ambient": 0.35})
	Atmos.grade(env, 0.7, 1.08)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3((CX0 - HX) / 2.0, UP / 2.0, (CZ0 + CZ1) / 2.0), "size": Vector3(-HX - CX0, UP, CZ1 - CZ0), "echo": "room", "wet": 0.3, "music": -3.0},
		{"at": Vector3(0, UP / 2.0, 0), "size": Vector3(HX * 2, UP, HZ * 2), "echo": "room", "wet": 0.35, "music": -5.0, "muffle": 2500.0},
		{"at": Vector3(0, (UP + TOP) / 2.0, 0), "size": Vector3(HX * 2, TOP - UP, HZ * 2), "echo": "room", "wet": 0.3, "music": -6.0, "muffle": 2000.0},
	])   # echo and music by area
	add_child(we)
	moon = DirectionalLight3D.new()
	# graphics swarm: the moon stands over the front garden, a little to one side, so it rakes
	# across the front of the house and falls in through the front windows
	moon.rotation_degrees = Vector3(-40, 25, 0)
	moon.light_color = Color(0.58, 0.72, 1.0)
	moon.light_energy = 0.95
	moon.shadow_enabled = true
	add_child(moon)
	ghost = lamp(self, Vector3(0, 2.5, 0), Color(0.4, 1.0, 0.6), 0.0, 30.0)


func _light(pos: Vector3, energy := 1.2, range_ := 8.0) -> void:
	# a warm pool that falls off before the corners; the fittings are in detail/haunted_house.gd
	var l := lamp(self, pos, Color(1.0, 0.66, 0.36), energy * 2.0, range_)
	l.omni_attenuation = 1.25
	flicker.append(l)
	_flicker_base[l] = energy * 2.0


func _garden() -> void:
	# expansion: the ground has holes for the cellar under the house and its two stair trenches
	_ground([-GX - 1, GZ0 - 1, GX + 1, GZ1 + 1], [[-HX - 0.2, -HZ - 0.2, HX + 0.2, HZ + 0.2], [NORTH_X - 1.2, NORTH_TOP, NORTH_X + 1.2, -HZ - 0.2], [HX + 0.2, EAST_Z - 1.1, EAST_TOP, EAST_Z + 1.1]], 0.0, 1.0, dirt)
	# iron fence all round (with stone posts), front gate gap stays closed off
	# (chest high, so you look out into the woods; an invisible wall stops you)
	_fences.append(box(self, Vector3(0, 0.8, GZ1), Vector3(GX * 2, 1.6, 0.3), fence))
	_fences.append(box(self, Vector3(0, 0.8, GZ0), Vector3(GX * 2, 1.6, 0.3), fence))
	_fences.append(box(self, Vector3(GX, 0.8, (GZ0 + GZ1) / 2.0), Vector3(0.3, 1.6, GZ1 - GZ0), fence))
	_fences.append(box(self, Vector3(-GX, 0.8, (GZ0 + GZ1) / 2.0), Vector3(0.3, 1.6, GZ1 - GZ0), fence))
	for x in range(-24, 25, 8):
		for z in [GZ0, GZ1]:
			box(self, Vector3(x, 1.0, z), Vector3(0.6, 2.0, 0.6), stone)
	barrier_ring(GX, (GZ1 - GZ0) / 2.0, 40.0, 0.0, (GZ0 + GZ1) / 2.0)
	_ground([-120, -120, 120, 120], [[-GX - 1, GZ0 - 1, GX + 1, GZ1 + 1]], -0.02, 1.0, dirt, false)   # the woods floor, round the garden
	# dark woods beyond the fence (looks only)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1313
	for i in 30:
		var side := i % 4
		var along := rng.randf_range(-30, 30)
		var p: Vector3 = [Vector3(along, 0, GZ1 + 4), Vector3(along, 0, GZ0 - 4), Vector3(GX + 4, 0, along), Vector3(-GX - 4, 0, along)][side]
		_dead_tree(p, rng, false)
	# dead trees, gravestones and a path in the front yard
	for p in [Vector3(-17, 0, 14), Vector3(15, 0, 19), Vector3(-20, 0, -14), Vector3(19, 0, -8)]:
		_dead_tree(p, rng, true)
	box(self, Vector3(0, 0.02, 17), Vector3(2.4, 0.04, 18), stone, false)
	for p in [Vector3(-10, 0, 18), Vector3(-7, 0, 21), Vector3(-12, 0, 22), Vector3(9, 0, 13), Vector3(12, 0, 16), Vector3(6, 0, 21),
			Vector3(-23, 0, 12), Vector3(-19, 0, 8), Vector3(21, 0, 3)]:
		var gs := box(self, p + Vector3(0, 0.6, 0), Vector3(0.9, 1.2 + fmod(absf(p.x), 0.5), 0.25), stone)
		if REAL:
			dress(gs, "haunted_house", "graves", {"metal": false, "grow": 1.3})
	# hedges (hide you, don't stop bullets) and the old well
	for h in [[Vector3(-17, 0, 10), Vector3(1.4, 1.6, 5)], [Vector3(17, 0, -1), Vector3(1.4, 1.6, 5)], [Vector3(6, 0, -17), Vector3(7, 1.6, 1.4)]]:
		box(self, h[0] + Vector3(0, h[1].y / 2.0, 0), h[1], hedge_m, false)
	var well := CSGCylinder3D.new()
	well.radius = 1.2
	well.height = 1.0
	well.position = Vector3(-8, 0.5, -15)
	well.material = stone
	well.use_collision = true
	add_child(well)
	# garden shed in the back
	var s := holder("Shed", Vector3(17, 0, -16))
	wall(s, Vector3(-3, 0, -2.5), Vector3(3, 0, -2.5), 2.8, 0.25, stone)
	wall(s, Vector3(-3, 0, 2.5), Vector3(3, 0, 2.5), 2.8, 0.25, stone, 1.6, 2.2, 0.3)
	wall(s, Vector3(-3, 0, -2.5), Vector3(-3, 0, 2.5), 2.8, 0.25, stone, 1.6, 2.2, 0.5)
	wall(s, Vector3(3, 0, -2.5), Vector3(3, 0, 2.5), 2.8, 0.25, stone)
	box(s, Vector3(0, 2.95, 0), Vector3(6.6, 0.3, 5.6), stone)
	var sc := box(s, Vector3(1.5, 0.5, -1.4), Vector3(2, 1.0, 0.8), floor_m)
	if REAL:
		dress(sc, "haunted_house", "chest", {"metal": false})
	lamp(s, Vector3(0, 2.3, 0), Color(1.0, 0.7, 0.4), 0.7, 5.0)


## West wing (added for 6 players): a glass conservatory off the library's
## French doors, full of dead plants and a tea set laid for two, with a roof
## terrace on top. An outside stair climbs to the terrace and a new door leads
## from it into the west bedroom, so the west side gets its own up-down loop.
## The glass is long gone: you can shoot through the frames but not climb through.
func _conservatory() -> void:
	var x1 := -HX - 0.2
	var cx := (CX0 + x1) / 2.0
	var cz := (CZ0 + CZ1) / 2.0
	var lx := x1 - CX0
	var lz := CZ1 - CZ0
	var sill := 1.1
	var head := 2.3
	box(self, Vector3(cx, 0.05, cz), Vector3(lx, 0.1, lz), stone)
	var glass := glass_mat(Color(0.6, 0.8, 0.65, 0.1))
	# [from, to, door centre or NAN]
	for side in [[Vector3(CX0, 0, CZ0), Vector3(x1, 0, CZ0), NAN], [Vector3(CX0, 0, CZ1), Vector3(x1, 0, CZ1), -17.0],
			[Vector3(CX0, 0, CZ0), Vector3(CX0, 0, CZ1), -1.0]]:
		var a: Vector3 = side[0]
		var b: Vector3 = side[1]
		var dir := (b - a).normalized()
		var length := a.distance_to(b)
		var door: float = side[2]
		var dm := -1.0
		if not is_nan(door):
			dm = (door - a.x) if absf(dir.x) > 0.5 else (door - a.z)
		var pieces := [[0.0, length]] if dm < 0.0 else [[0.0, dm - 1.4], [dm + 1.4, length]]
		for pc in pieces:
			var p0: float = pc[0]
			var p1: float = pc[1]
			var mid := a + dir * ((p0 + p1) / 2.0)
			var lv := _len(dir, p1 - p0)
			box(self, mid + Vector3(0, sill / 2.0, 0), lv + _thick(dir, 0.3) + Vector3(0, sill, 0), stone)
			box(self, mid + Vector3(0, (sill + head) / 2.0, 0), lv + _thick(dir, 0.03) + Vector3(0, head - sill, 0), glass, false)
		box(self, (a + b) / 2.0 + Vector3(0, (head + UP) / 2.0, 0), _len(dir, length) + _thick(dir, 0.3) + Vector3(0, UP - head, 0), siding)
		# iron mullions every 1.5 m (thin: they don't block much)
		var n := int(length / 1.5)
		for i in n + 1:
			var at := float(i) / n * length
			if dm >= 0.0 and absf(at - dm) < 1.6:
				continue
			box(self, a + dir * at + Vector3(0, (sill + head) / 2.0, 0), Vector3(0.12, head - sill, 0.12), trim)
	# roof terrace (walkable) with a low railing, open where the stair arrives
	box(self, Vector3(cx, UP - 0.15, cz), Vector3(lx + 0.3, 0.3, lz + 0.3), deck)
	_fences.append(box(self, Vector3(CX0, UP + 0.5, cz), Vector3(0.12, 1.0, lz), fence))
	_fences.append(box(self, Vector3(cx, UP + 0.5, CZ1), Vector3(lx, 1.0, 0.12), fence))
	_fences.append(box(self, Vector3(CX0 + (lx - 3.4) / 2.0, UP + 0.5, CZ0), Vector3(lx - 3.4, 1.0, 0.12), fence))
	# outside stair along the north side up to a little landing by the house
	stairs(self, Vector3(CX0 + 0.5, 0, CZ0 - 1.2), Vector3(x1 - 1.0, UP, CZ0 - 1.2), 2.2, dark_wood)
	box(self, Vector3(x1 - 0.5, UP - 0.15, CZ0 - 1.15), Vector3(1.0, 0.3, 2.3), dark_wood)
	box(self, Vector3((CX0 + x1) / 2.0 + 0.25, UP + 0.5, CZ0 - 2.3), Vector3(lx - 0.5, 1.0, 0.1), dark_wood)
	# inside: a dry fountain, dead potted palms, and tea for two that's still warm
	var f := CSGCylinder3D.new()
	f.radius = 1.3
	f.height = 0.7
	f.position = Vector3(-17, 0.35, -1)
	f.material = stone
	f.use_collision = true
	add_child(f)
	box(self, Vector3(-17, 1.1, -1), Vector3(0.3, 0.9, 0.3), stone)
	var pot := PT.material(PT.planks([Color("6a3a22"), Color("743e26")], Color("2a160c"), 132), 1.0)
	var dead := PT.material(PT.sand([Color("3a3020"), Color("44381e"), Color("4a3e24")], 133), 0.6)
	for p in [Vector3(-20.6, 0, -6.1), Vector3(-20.6, 0, 4.1), Vector3(-13.2, 0, 4.1), Vector3(-13.2, 0, -6.1)]:
		box(self, p + Vector3(0, 0.4, 0), Vector3(0.8, 0.8, 0.8), pot)
		var fr := box(self, p + Vector3(0, 1.6, 0), Vector3(1.4, 1.6, 0.15), dead, false)
		fr.rotation = Vector3(0.3, p.x, 0.25)
		if REAL:
			fr.visible = false   # drawn as dead palm fronds
	box(self, Vector3(-14.2, 0.4, 1.4), Vector3(1.2, 0.8, 1.2), dark_wood)   # tea table
	for x in [-14.5, -13.9]:
		var cup := box(self, Vector3(x, 0.86, 1.4), Vector3(0.12, 0.12, 0.12), glow(Color(0.95, 0.93, 0.88), 0.2), false)
		cup.rotation.y = x
	for p in [Vector3(-15.3, 0, 1.4), Vector3(-13.1, 0, 1.4)]:
		var ac := box(self, p + Vector3(0, 0.45, 0), Vector3(0.7, 0.9, 0.7), wallpaper)  # two armchairs
		if REAL:
			dress(ac, "haunted_house", "armchair", {"metal": false, "h": 1.3, "yaw": 90.0 if p.x < -14.0 else -90.0})
	_light(Vector3(cx, UP - 0.7, cz), 0.9, 9.0)


func _dead_tree(p: Vector3, rng: RandomNumberGenerator, solid: bool) -> void:
	var t := CSGCylinder3D.new()
	t.radius = rng.randf_range(0.3, 0.55)
	t.height = rng.randf_range(6.0, 10.0)
	t.sides = 6
	t.position = p + Vector3(0, t.height / 2.0, 0)
	t.material = dark_wood
	t.use_collision = solid
	add_child(t)
	var branches: Array[Node3D] = []
	for i in 3:
		var b := box(self, p + Vector3(0, t.height * rng.randf_range(0.5, 0.9), 0), Vector3(rng.randf_range(2.0, 3.5), 0.18, 0.18), dark_wood, false)
		b.rotation = Vector3(0, rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
		branches.append(b)
	if REAL and Props.scene("haunted_house", "tree") != null:   # a real dead tree round the same trunk
		t.visible = false
		for b in branches:
			b.visible = false
		Props.place(self, "haunted_house", "tree", p, {"height": t.height + 1.5, "yaw": rng.randf() * 360.0, "metal": false})


## Exterior walls on both floors, porch, back stair and its balcony.
func _house_shell() -> void:
	# ground floor (front door, back door, west French doors, east kitchen door)
	# Layout pass 2: a side door from the front yard into the library and one from
	# the back garden into the dining room, so the hall is one of three ways through
	# (round 3: nearly every manor kill was in the central hall).
	wall(self, Vector3(-HX, 0, HZ), Vector3(-3, 0, HZ), UP, 0.4, siding, 1.6, 2.5, 0.639)
	wall(self, Vector3(-3, 0, HZ), Vector3(3, 0, HZ), UP, 0.4, siding, 2.4, 2.9)
	wall(self, Vector3(3, 0, HZ), Vector3(HX, 0, HZ), UP, 0.4, siding)
	wall(self, Vector3(-HX, 0, -HZ), Vector3(-3, 0, -HZ), UP, 0.4, siding)
	wall(self, Vector3(-3, 0, -HZ), Vector3(3, 0, -HZ), UP, 0.4, siding, 2.0, 2.6)
	wall(self, Vector3(3, 0, -HZ), Vector3(HX, 0, -HZ), UP, 0.4, siding, 1.6, 2.5, 0.361)
	wall(self, Vector3(-HX, 0, -HZ), Vector3(-HX, 0, HZ), UP, 0.4, siding, 2.4, 2.7, 0.25)
	wall(self, Vector3(HX, 0, -HZ), Vector3(HX, 0, HZ), UP, 0.4, siding, 2.0, 2.6, 0.25)
	# upstairs (one door out to the back stair balcony on the east side)
	var up := Vector3(0, UP, 0)
	wall(self, Vector3(-HX, 0, HZ) + up, Vector3(HX, 0, HZ) + up, TOP - UP, 0.4, siding)
	wall(self, Vector3(-HX, 0, -HZ) + up, Vector3(HX, 0, -HZ) + up, TOP - UP, 0.4, siding)
	wall(self, Vector3(-HX, 0, -HZ) + up, Vector3(-HX, 0, HZ) + up, TOP - UP, 0.4, siding, 1.6, 2.4, 0.625)  # out to the terrace
	wall(self, Vector3(HX, 0, -HZ) + up, Vector3(HX, 0, HZ) + up, TOP - UP, 0.4, siding, 1.8, 2.5, 0.19)
	# glowing windows on the outside walls (looks only)
	var win := glow(Color(1.0, 0.75, 0.35), 1.2)
	for x in [-8.0, -4.5, 4.5, 8.0]:
		for z in [HZ + 0.22, -HZ - 0.22]:
			for y in [1.8, UP + 1.7]:
				if not REAL:   # the photo-look windows themselves: detail/haunted_house.gd
					box(self, Vector3(x, y, z), Vector3(1.0, 1.4, 0.05), win, false)
					continue
				if y > 2.0:
					continue
				var lamp := OmniLight3D.new()   # the glow spills out onto the ground
				lamp.light_color = Color(1.0, 0.72, 0.4)
				lamp.light_energy = 0.8
				lamp.omni_range = 4.5
				lamp.light_specular = 0.0   # or it shows as a ball in the glass
				lamp.position = Vector3(x, y - 0.2, z + (0.6 if z > 0 else -0.6))
				add_child(lamp)
	# front porch with posts and a little roof
	box(self, Vector3(0, 0.15, HZ + 1.8), Vector3(8, 0.3, 3.6), deck)
	for x in [-3.6, 3.6]:
		box(self, Vector3(x, 1.6, HZ + 3.4), Vector3(0.25, 3.2, 0.25), trim)
	box(self, Vector3(0, 3.3, HZ + 1.8), Vector3(8.4, 0.2, 3.8), roof_m)
	# back stair outside the east wall up to a balcony and the upstairs door
	stairs(self, Vector3(HX + 1.3, 0, 7.0), Vector3(HX + 1.3, UP, -3.0), 2.2, dark_wood)
	box(self, Vector3(HX + 1.3, UP - 0.15, -5.0), Vector3(2.2, 0.3, 4.0), dark_wood)
	box(self, Vector3(HX + 2.45, UP + 0.5, -5.0), Vector3(0.1, 1.0, 4.0), dark_wood)
	box(self, Vector3(HX + 1.3, UP + 0.5, -7.0), Vector3(2.2, 1.0, 0.1), dark_wood)
	for z in [-6.8, -3.2]:
		box(self, Vector3(HX + 2.3, UP / 2.0, z), Vector3(0.2, UP, 0.2), dark_wood)


## Solid ground for the garden with holes cut for the cellar (expansion 2026-12-20):
## the house footprint (the cellar is under it) and the two stair trenches.
## rect = [x0, z0, x1, z1]; holes the same. Cells between all the edges are kept
## unless they fall inside a hole, merged along x so the box count stays small.
func _ground(rect: Array, holes: Array, top: float, thick: float, mat: Material, solid := true) -> void:
	var xs: Array = [rect[0], rect[2]]
	var zs: Array = [rect[1], rect[3]]
	for hh in holes:
		xs.append_array([hh[0], hh[2]])
		zs.append_array([hh[1], hh[3]])
	xs.sort()
	zs.sort()
	for j in zs.size() - 1:
		var z0: float = zs[j]
		var z1: float = zs[j + 1]
		if z1 - z0 < 0.01:
			continue
		var run_x0 := INF
		for i in xs.size():
			var keep := false
			if i < xs.size() - 1 and xs[i + 1] - xs[i] > 0.01:
				var cx := (float(xs[i]) + float(xs[i + 1])) / 2.0
				var cz := (z0 + z1) / 2.0
				keep = true
				for hh in holes:
					if cx > hh[0] and cx < hh[2] and cz > hh[1] and cz < hh[3]:
						keep = false
			if keep and run_x0 == INF:
				run_x0 = xs[i]
			elif not keep and run_x0 != INF and (i == xs.size() - 1 or xs[i + 1] - xs[i] > 0.01):
				var x1: float = xs[i]
				box(self, Vector3((run_x0 + x1) / 2.0, top - thick / 2.0, (z0 + z1) / 2.0), Vector3(x1 - run_x0, thick, z1 - z0), mat, solid)
				run_x0 = INF


## The cellar (expansion 2026-12-20): a third level under the whole house. Stone
## walls, brick piers, wine racks, barrels and a coal heap (cover), lit by a few
## guttering lamps. Three ways in: the kitchen stair, the bulkhead steps up into
## the back garden, and a ramp up into the east side yard under the back stair.
func _cellar() -> void:
	var y := CELLAR
	var cx := CELLAR_X
	var cz := CELLAR_Z
	var brick := RM.surface("haunted_house", "stone", 1.6, {"grime": 0.9, "macro": 0.6, "tint": Color(0.75, 0.72, 0.68)}) if REAL else stone
	var earth := RM.surface("haunted_house", "dirt", 2.5, {"grime": 0.6, "tint": Color(0.7, 0.68, 0.64)}) if REAL else dirt
	box(self, Vector3(0, y - 0.2, 0), Vector3(cx * 2 + 0.8, 0.4, cz * 2 + 0.8), earth)
	# walls round the cellar, openings for the north passage and the east ramp
	var hgt := -0.3 - y
	var ym := y + hgt / 2.0
	box(self, Vector3(-cx - 0.2, ym, 0), Vector3(0.4, hgt, cz * 2 + 0.8), brick)
	box(self, Vector3(0, ym, cz + 0.2), Vector3(cx * 2 + 0.8, hgt, 0.4), brick)
	box(self, Vector3((-cx - 0.4 + NORTH_X - 1.2) / 2.0, ym, -cz - 0.2), Vector3(NORTH_X - 1.2 + cx + 0.4, hgt, 0.4), brick)
	box(self, Vector3((NORTH_X + 1.2 + cx + 0.4) / 2.0, ym, -cz - 0.2), Vector3(cx + 0.4 - NORTH_X - 1.2, hgt, 0.4), brick)
	box(self, Vector3(cx + 0.2, ym, (-cz - 0.4 + EAST_Z - 1.1) / 2.0), Vector3(0.4, hgt, EAST_Z - 1.1 + cz + 0.4), brick)
	box(self, Vector3(cx + 0.2, ym, (EAST_Z + 1.1 + cz + 0.4) / 2.0), Vector3(0.4, hgt, cz + 0.4 - EAST_Z - 1.1), brick)
	# north passage under the back wall, then the bulkhead steps up into the garden
	var nz0 := -cz - 0.4
	box(self, Vector3(NORTH_X, y - 0.2, (nz0 - 8.5) / 2.0), Vector3(2.4, 0.4, 8.5 + nz0), earth)
	stairs(self, Vector3(NORTH_X, y, -8.5), Vector3(NORTH_X, 0, NORTH_TOP), 2.4, brick, dark_wood)
	for s in [-1.0, 1.0]:
		box(self, Vector3(NORTH_X + s * 1.4, y / 2.0, (nz0 + NORTH_TOP) / 2.0), Vector3(0.4, -y, nz0 - NORTH_TOP), brick)
	box(self, Vector3(NORTH_X, -0.15, (nz0 - HZ - 0.2) / 2.0), Vector3(3.2, 0.3, HZ + 0.2 + nz0), brick)   # lintel under the back wall
	for s in [-1.0, 1.0]:   # the old bulkhead doors, flung open
		var dd := box(self, Vector3(NORTH_X + s * 1.9, 0.08, NORTH_TOP + 2.5), Vector3(1.2, 0.12, 3.0), dark_wood, false)
		dd.rotation_degrees.z = s * 18.0
	# east ramp: out under the back stair into the side yard
	stairs(self, Vector3(cx, y, EAST_Z), Vector3(EAST_TOP, 0, EAST_Z), 2.2, earth, dark_wood)
	for s in [-1.0, 1.0]:
		box(self, Vector3((cx + EAST_TOP) / 2.0, y / 2.0, EAST_Z + s * 1.3), Vector3(EAST_TOP - cx, -y, 0.4), brick)
	box(self, Vector3((cx + HX + 0.2) / 2.0 + 0.2, -0.15, EAST_Z), Vector3(HX + 0.2 - cx, 0.3, 3.0), brick)   # lintel under the east wall
	# kitchen stair down along z = KITCHEN_Z, with a low wall round the stairwell
	stairs(self, Vector3(KITCHEN_X1, y, KITCHEN_Z), Vector3(KITCHEN_X0, 0.1, KITCHEN_Z), 2.0, dark_wood, dark_wood)
	box(self, Vector3((KITCHEN_X0 + 0.6 + KITCHEN_X1) / 2.0, 0.6, KITCHEN_Z + 1.1), Vector3(KITCHEN_X1 - KITCHEN_X0 - 0.6, 1.0, 0.12), dark_wood)
	box(self, Vector3(KITCHEN_X1 + 0.05, 0.6, KITCHEN_Z), Vector3(0.12, 1.0, 2.2), dark_wood)
	# brick piers (cover) holding up the house
	for p in [Vector3(-6, 0, -2.5), Vector3(-6, 0, 2.5), Vector3(0, 0, -2.5), Vector3(0, 0, 2.5), Vector3(6, 0, -2.5)]:
		box(self, Vector3(p.x, ym, p.z), Vector3(0.9, hgt, 0.9), brick)
	# wine racks along the west wall, barrels, a coal heap by the boiler
	for z in [-3.5, 3.5]:
		var wr := box(self, Vector3(-cx + 0.4, y + 1.0, z), Vector3(0.7, 2.0, 3.0), dark_wood)
		if REAL:
			dress(wr, "haunted_house", "bookcase", {"metal": false, "yaw": 90.0})
	box(self, Vector3(-3.0, y + 0.7, -4.8), Vector3(3.0, 1.4, 0.6), dark_wood)   # a free-standing wine rack
	for b in [Vector3(3.0, y, -4.5), Vector3(4.1, y, -5.2), Vector3(-7.5, y, 5.0), Vector3(2.5, y, 4.8)]:
		var bc := CSGCylinder3D.new()
		bc.radius = 0.5
		bc.height = 1.1
		bc.position = b + Vector3(0, 0.55, 0)
		bc.material = dark_wood
		bc.use_collision = true
		add_child(bc)
		if REAL:
			bc.visible = false
			Props.place(self, "mine", "barrel", b, {"fit": Vector3(1.0, 1.1, 1.0), "metal": false})
	box(self, Vector3(8.5, y + 0.5, -1.0), Vector3(2.2, 1.0, 2.0), PT.material(PT.sand([Color("1a1a1c"), Color("222224")], 132), 0.5))   # coal heap
	box(self, Vector3(9.4, y + 1.1, 4.8), Vector3(1.6, 2.2, 1.6), stone)   # the boiler
	box(self, Vector3(9.4, y + 0.6, 4.0), Vector3(0.6, 0.4, 0.05), glow(Color(1.0, 0.4, 0.1), 1.5), false)
	if REAL:
		Props.place(self, "haunted_house", "candles", Vector3(-3.0, y + 1.4, -4.8), {"height": 0.5, "metal": false})
		Props.place(self, "haunted_house", "chest", Vector3(-8.5, y, -5.0), {"height": 0.8, "metal": false})
	for p in [Vector3(-6, y + 2.5, 0), Vector3(3, y + 2.5, 0), Vector3(NORTH_X, y + 2.5, -7.5), Vector3(9.0, y + 2.4, -3.5)]:
		_light(p, 1.1, 7.5)


func _door(pos: Vector3, size: Vector3, kind: String) -> void:
	# kind "door": open normally (sunk out of sight), slams shut when haunted
	# kind "secret": a wall panel normally, sinks away when haunted
	var b := box(self, pos + Vector3(0, size.y / 2.0, 0), size, dark_wood if kind == "door" else wallpaper2)
	var rest := pos.y + size.y / 2.0
	var gone := pos.y - size.y / 2.0 - 0.05
	b.position.y = gone if kind == "door" else rest
	moving.append([b, rest, gone, kind])


func _ground_floor() -> void:
	# expansion: a thicker floor over the cellar, with the kitchen stairwell cut out
	_ground([-HX - 0.2, -HZ - 0.2, HX + 0.2, HZ + 0.2], [[KITCHEN_X0, KITCHEN_Z - 1.0, KITCHEN_X1 + 0.2, KITCHEN_Z + 1.0]], 0.1, 0.4, RM.surface("haunted_house", "floor", 1.8, {"grime": 0.5, "under": "darkwood", "under_tile": 1.8}) if REAL else floor_m)
	var h := 3.5
	# hall walls (x = ±3): parlour door slams, kitchen door slams, the others stay open
	for x in [-3.0, 3.0]:
		wall(self, Vector3(x, 0, -HZ), Vector3(x, 0, 0), h, 0.3, wallpaper, 1.8, 2.5)
		wall(self, Vector3(x, 0, 0), Vector3(x, 0, HZ), h, 0.3, wallpaper, 1.8, 2.5)
	_door(Vector3(-3, 0, -4), Vector3(0.15, 2.5, 1.8), "door")
	_door(Vector3(3, 0, 4), Vector3(0.15, 2.5, 1.8), "door")
	# room dividers (z = 0): library|parlour has the bookcase, dining|kitchen the fireplace
	wall(self, Vector3(-HX, 0, 0), Vector3(-3, 0, 0), h, 0.3, wallpaper2, 1.8, 2.5, 0.5)
	wall(self, Vector3(3, 0, 0), Vector3(HX, 0, 0), h, 0.3, wallpaper2, 1.8, 2.5, 0.5)
	_door(Vector3(-7.5, 0, 0), Vector3(1.8, 2.5, 0.3), "secret")
	_door(Vector3(7.5, 0, 0), Vector3(1.8, 2.5, 0.3), "secret")
	# bookshelves either side of the secret bookcase, fireplace surround on the dining side
	for x in [-10.0, -5.0]:
		var bk := box(self, Vector3(x, 1.4, 0.45), Vector3(2.4, 2.8, 0.5), dark_wood)
		if REAL:
			dress(bk, "haunted_house", "bookcase", {"metal": false, "yaw": 0.0})
	if not REAL:   # else a real hearth: detail/haunted_house.gd
		box(self, Vector3(7.5, 1.6, -0.45), Vector3(3.2, 3.2, 0.5), stone, false)
		box(self, Vector3(7.5, 0.5, -0.75), Vector3(1.6, 1.0, 0.1), glow(Color(1.0, 0.45, 0.15), 2.0), false)
	# furniture (cover)
	styled.sofa = box(self, Vector3(-8.5, 0.45, -5.5), Vector3(3.0, 0.9, 1.0), wallpaper)       # parlour sofa
	var pn := box(self, Vector3(-9.5, 0.6, -2.0), Vector3(1.6, 1.2, 0.8), dark_wood)        # piano
	var ld := box(self, Vector3(-7.5, 0.4, 5.0), Vector3(1.2, 0.8, 1.2), dark_wood)         # library desk
	if REAL:
		dress(pn, "haunted_house", "piano", {"metal": false, "grow": 1.15})
		dress(ld, "haunted_house", "chest", {"metal": false})
	styled.table = box(self, Vector3(7.5, 0.45, -4.5), Vector3(4.0, 0.9, 1.6), dark_wood)        # dining table
	styled.counter = box(self, Vector3(9.8, 0.5, 6.6), Vector3(4.0, 1.0, 1.0), trim)               # kitchen counter
	styled.larder = box(self, Vector3(5.0, 0.9, 7.3), Vector3(1.2, 1.8, 0.7), trim)               # old fridge
	# grand stair up to the landing
	stairs(self, Vector3(0, 0, 5.0), Vector3(0, UP, -3.0), 2.4, dark_wood)
	_light(Vector3(0, 5.5, 2.0), 1.5, 11.0)   # the great chandelier
	_light(Vector3(-7.5, 2.9, -4.0))
	_light(Vector3(-7.5, 2.9, 4.0))
	_light(Vector3(7.5, 2.9, -4.0))
	_light(Vector3(7.5, 2.9, 4.0))


func _upstairs() -> void:
	# floors: west and east wings full depth, the landing at the back of the hall
	box(self, Vector3(-7.5, UP - 0.15, 0), Vector3(9.0, 0.3, HZ * 2), floor_up)
	box(self, Vector3(7.5, UP - 0.15, 0), Vector3(9.0, 0.3, HZ * 2), floor_up)
	box(self, Vector3(0, UP - 0.15, -5.5), Vector3(6.0, 0.3, 5.0), floor_up)
	# walls between the landing and the wings, with bedroom doors
	for s in [-1.0, 1.0]:
		wall(self, Vector3(s * 3, UP, -HZ), Vector3(s * 3, UP, -3), TOP - UP, 0.3, wallpaper, 1.6, 2.4, 0.5)
		# railings around the open gallery over the hall
		box(self, Vector3(s * 3, UP + 0.5, 2.5), Vector3(0.12, 1.0, 11.0), dark_wood)
		box(self, Vector3(s * 2.1, UP + 0.5, -3), Vector3(1.8, 1.0, 0.12), dark_wood)
		# bedroom dividers with a slamming door in the west one
		wall(self, Vector3(s * 3, UP, 0), Vector3(s * HX, UP, 0), TOP - UP, 0.3, wallpaper2, 1.6, 2.4, 0.5)
	_door(Vector3(-7.5, UP, 0), Vector3(1.6, 2.4, 0.15), "door")
	# beds, wardrobes, a rocking chair
	var b1 := box(self, Vector3(-8.5, UP + 0.4, -5.5), Vector3(2.0, 0.8, 2.6), wallpaper)
	var b2 := box(self, Vector3(8.5, UP + 0.4, 5.0), Vector3(2.0, 0.8, 2.6), wallpaper2)
	var w1 := box(self, Vector3(-11.2, UP + 1.1, 5.0), Vector3(0.8, 2.2, 2.0), dark_wood)
	var w2 := box(self, Vector3(10.6, UP + 1.1, -6.6), Vector3(1.6, 2.2, 0.8), dark_wood)
	var rc := box(self, Vector3(-6.0, UP + 0.5, 4.5), Vector3(0.8, 1.0, 0.8), dark_wood)
	if REAL:
		dress(b1, "haunted_house", "bed", {"metal": false, "h": 2.4})
		dress(b2, "haunted_house", "bed", {"metal": false, "h": 2.4, "yaw": 180.0})
		dress(w1, "haunted_house", "bookcase", {"metal": false, "yaw": 90.0})
		dress(w2, "haunted_house", "bookcase", {"metal": false})
		dress(rc, "haunted_house", "armchair", {"metal": false, "h": 1.3})
	box(self, Vector3(0, TOP - 0.1, 0), Vector3(HX * 2, 0.2, HZ * 2), top_ceiling)  # ceiling
	_light(Vector3(-7.5, TOP - 0.6, -4.0))
	_light(Vector3(7.5, TOP - 0.6, 4.0))
	_light(Vector3(0, TOP - 0.6, -5.5), 1.0, 8.0)


## Steep barn-style roof with a front gable and two glowing "eye" windows.
func _roof() -> void:
	var r := CSGPolygon3D.new()
	r.polygon = PackedVector2Array([Vector2(-HX - 0.8, 0), Vector2(-HX + 1.5, 3.2), Vector2(-3.5, 5.6),
			Vector2(3.5, 5.6), Vector2(HX - 1.5, 3.2), Vector2(HX + 0.8, 0)])
	r.depth = HZ * 2 + 1.0
	r.material = roof_m
	r.position = Vector3(0, TOP, HZ + 0.5)
	add_child(r)
	# gable end (front) and the eyes
	var g := CSGPolygon3D.new()
	g.polygon = PackedVector2Array([Vector2(-HX + 0.2, 0), Vector2(-HX + 1.8, 3.0), Vector2(-3.4, 5.4),
			Vector2(3.4, 5.4), Vector2(HX - 1.8, 3.0), Vector2(HX - 0.2, 0)])
	g.depth = 0.3
	g.material = siding
	g.position = Vector3(0, TOP, HZ + 0.6)
	add_child(g)
	# Lid over the wall tops and roof (layout pass 1): the glitch hunt reached
	# the 7 m wall tops from the balconies and camped the whole yard from there.
	barrier(Vector3(0, TOP + 3.55, 0.5), Vector3(HX * 2 + 1.6, 7.0, HZ * 2 + 2.0))
	for x in [-2.6, 2.6]:
		var e := box(self, Vector3(x, TOP + 3.0, HZ + 0.65), Vector3(1.6, 1.1, 0.05), eyes, false)
		e.rotation.z = 0.35 * signf(x)


# ---------------------------------------------------------------- haunting twist

## Bots (bot_nav.gd): one navmesh for the calm house, one for the haunted one
## (doors slammed, secret panels sunk away).
func bot_nav_variants() -> Array:
	return ["calm", "haunt"]


func bot_nav_variant() -> String:
	var st := phase_name()
	var frac := clampf(_ph_t / float(phases[_ph][1]), 0.0, 1.0) if not phases.is_empty() else 0.0
	var haunt := 0.0
	match st:
		"stir": haunt = frac
		"haunt": haunt = 1.0
		"settle": haunt = 1.0 - frac
	return "haunt" if haunt > 0.6 else "calm"


func bot_nav_begin(v: String) -> Array:
	var movers := moving.map(func(m) -> CSGBox3D: return m[0])
	var blocks: Array = []
	for m in moving:
		var b: CSGBox3D = m[0]
		var blocking: bool = (m[3] == "door") == (v == "haunt")
		if blocking:
			blocks.append([b, Vector3(b.position.x, float(m[1]), b.position.z)])
	return [movers, Nav.stand_in(self, movers, blocks)]


func bot_nav_end(tmp: Array) -> void:
	Nav.stand_in_end(tmp[0], tmp[1])


func _on_phase(state: String, frac: float, _delta: float) -> void:
	var haunt := 0.0
	match state:
		"calm": haunt = 0.0
		"stir": haunt = frac
		"haunt": haunt = 1.0
		"settle": haunt = 1.0 - frac
	var t := Time.get_ticks_msec() / 1000.0
	# lights: steady when calm, stutter while stirring, nearly out when haunted
	var stutter := 1.0
	if state == "stir" or state == "settle":
		stutter = 1.0 if fmod(t * 7.3, 1.0) > 0.45 else 0.1
	for l in flicker:
		l.light_energy = float(_flicker_base[l]) * lerpf(1.0, 0.08, haunt) * stutter
	ghost.light_energy = haunt * (1.2 + 0.5 * sin(t * 3.0))
	eyes.emission = Color(1.0, 0.7, 0.25).lerp(Color(0.4, 1.0, 0.5), haunt)
	eyes.emission_energy_multiplier = 3.0 + haunt * 4.0
	env.fog_light_color = Color(0.25, 0.3, 0.32).lerp(Color(0.2, 0.35, 0.28), haunt)
	# doors slam shut and secret panels sink only once it's properly haunted
	var shut := clampf((haunt - 0.5) * 4.0, 0.0, 1.0)
	for m in moving:
		var b: CSGBox3D = m[0]
		var closed := shut if m[3] == "door" else 1.0 - shut
		b.position.y = lerpf(float(m[2]), float(m[1]), closed)


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(25.0, 0.0, 14.5)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(25.0, 0.0, -2.0)],  # 6-player spot
		["LandingPower", "power", "any", Vector3(0, UP, -6.5)],
		["CellarPower", "power", "close", Vector3(17, 0, -16)],  # layout pass 1: out of the cellar camp, into the yard shed
		["WestBedroom", "standard", "close", Vector3(-6, UP, -2.0)],
		["EastBedroom", "standard", "close", Vector3(6, UP, 2.0)],
		["Dining", "heavy", "close", Vector3(10, 0, -6.5)],
		["Shed", "heavy", "any", Vector3(-7.5, 0, 6.5)],
		["FrontYard", "standard", "long", Vector3(-15, 0, 21)],
		["Balcony", "standard", "long", Vector3(HX + 1.3, UP, -6)],
		["Conservatory", "standard", "close", Vector3(-19.5, 0, -4.0)],   # west wing
		["Terrace", "standard", "long", Vector3(-19.5, UP, 3.0)],         # west wing roof
		["WineCellar", "heavy", "close", Vector3(-7.5, CELLAR, 0.0)],     # expansion: the cellar
	], [
		["Overshield", "any", Vector3(0, 0, 20)],
		["Camo", "camo", Vector3(-20, 0, -18)],
		["SpeedBoost", "any", Vector3(-21, 0, 10)],
		["DamageBoost", "any", Vector3(9, UP, -2.5)],
		["Grenades", "nade", Vector3(-1.8, 0, -6.5)],
	])


func _spawns() -> void:
	for p in [Vector3(-22, 0.2, 22), Vector3(22, 0.2, 22), Vector3(-22, 0.2, -18), Vector3(22, 0.2, -10),
			Vector3(-8, 0.2, -6.5), Vector3(8, 0.2, 5.0), Vector3(-9, UP + 0.2, 2.5), Vector3(9, UP + 0.2, -2.5)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for wing in [Vector3(-19.5, 0.2, 2.0), Vector3(-15.5, UP + 0.2, -4.5)]:   # conservatory and terrace
		spawn(wing)
	for extra in [Vector3(5.5, 0.2, -20.0), Vector3(-24.5, 0.2, 2.5), Vector3(-3.5, 0.2, 25.0), Vector3(25.0, 0.2, 5.5)]:
		spawn(extra)
	# expansion: the cellar
	for ex in [Vector3(-8.5, CELLAR + 0.2, -1.0), Vector3(5.0, CELLAR + 0.2, 5.0)]:
		spawn(ex)


# ---------------------------------------------------------------- batch 3 dressing (looks only)

func _set_pieces() -> void:
	# a weeping angel among the graves, gas lamps along the path, candelabras on the dining table
	Props.place(self, "haunted_house", "angel", Vector3(-15.5, 0, 23.5), {"height": 2.8, "yaw": 150.0, "metal": false})
	Props.place(self, "haunted_house", "graves", Vector3(-20, 0, 23), {"height": 1.2, "yaw": 20.0, "metal": false})
	Props.place(self, "haunted_house", "graves", Vector3(18, 0, 23.5), {"height": 1.1, "yaw": -30.0, "metal": false})
	for p in [Vector3(-2.2, 0, 12), Vector3(2.2, 0, 19), Vector3(-2.2, 0, 24.5)]:
		Props.place(self, "haunted_house", "lamp", p, {"height": 3.2, "yaw": p.z * 10.0})
		var gl := lamp(self, p + Vector3(0, 2.9, 0), Color(1.0, 0.72, 0.4), 0.6, 6.0)
		flicker.append(gl)
		_flicker_base[gl] = 0.6
	for x in [6.6, 8.4]:
		Props.place(self, "haunted_house", "candles", Vector3(x, 0.9, -4.5), {"height": 0.6})


func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 131
	c.area = Rect2(-GX + 1, GZ0 + 1, GX * 2 - 2, GZ1 - GZ0 - 2)
	c.levels = [0.0, UP]
	c.props = [
		["haunted_house", "candles", 4, {"height": 1.3}, "corner"],
		["haunted_house", "chest", 3, {"height": 0.7, "metal": false}, "wall"],
		["haunted_house", "armchair", 2, {"height": 1.3, "metal": false}, "corner"],
	]
	c.decals = [
		["leaves", 30, 1.2, 2.6, {"alpha": 0.8}],
		["grime", 22, 1.0, 2.4, {"alpha": 0.5}],
		["water", 12, 1.0, 2.2, {"alpha": 0.45}],
		["mould", 12, 0.8, 1.8, {"alpha": 0.5}],
		["dustprints", 14, 1.0, 2.0, {"alpha": 0.45}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	for p in [Vector3(-9, TOP - 0.3, 6), Vector3(9, TOP - 0.3, -6)]:
		fx.drips(p, TOP - UP - 0.3, true)
	fx.sound("creak", Vector3(0, UP, 0), -4.0, 14.0)
	fx.sound("wind", Vector3(0, 3, 20), -6.0, 30.0)
	fx.dust_gusts(Vector3(0, 0.6, 2), Vector3(GX - 2, 0.6, 20), Color(0.7, 0.75, 0.8, 0.12), Vector3(1.0, 0.0, 0.4))   # ground mist


## Immersion round (2026-12-21): the fences were see-through perforated sheets.
## Now each fence box keeps its collision but is drawn as wrought iron: two rails,
## upright bars every 13 cm with spear tips, and a heavier post every 2.4 m.
func _iron_fences() -> void:
	if DisplayServer.get_name() == "headless" or "--old-fence" in OS.get_cmdline_user_args():
		return
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.07, 0.07, 0.075)
	iron.metallic = 0.6
	iron.roughness = 0.55
	var bars: Array[Transform3D] = []
	var tips: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	for b in _fences:
		var box := b as CSGBox3D
		if box == null:
			continue
		box.visible = false   # collision stays
		var along_x: bool = box.size.x >= box.size.z
		var length: float = box.size.x if along_x else box.size.z
		var h: float = box.size.y
		var c: Vector3 = box.global_position
		var bot := c.y - h / 2.0
		var dir := Vector3.RIGHT if along_x else Vector3.BACK
		var basis_rail := Basis.IDENTITY if along_x else Basis(Vector3.UP, PI / 2.0)
		for ry in [0.12, h - 0.1]:
			rails.append(Transform3D(basis_rail.scaled(Vector3(length, 1.0, 1.0)), Vector3(c.x, bot + ry, c.z)))
		var n := int(length / 0.13)
		for i in n + 1:
			var p := c + dir * (-length / 2.0 + length * float(i) / float(maxi(n, 1)))
			bars.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, h - 0.04, 1.0)), Vector3(p.x, bot + (h - 0.04) / 2.0, p.z)))
			tips.append(Transform3D(Basis.IDENTITY, Vector3(p.x, bot + h + 0.04, p.z)))
		var np := int(length / 2.4)
		for i in np + 1:
			var p := c + dir * (-length / 2.0 + length * float(i) / float(maxi(np, 1)))
			posts.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, h + 0.15, 1.0)), Vector3(p.x, bot + (h + 0.15) / 2.0, p.z)))
	var bar := CylinderMesh.new()
	bar.top_radius = 0.012
	bar.bottom_radius = 0.012
	bar.height = 1.0
	bar.radial_segments = 6
	# Speed: ~1,750 bars all cast shadows. A middle ring changes nothing on a straight bar,
	# and the end caps sit on the ground or under the spear tips and never show: without
	# them each bar is 12 triangles instead of 36.
	bar.rings = 0
	bar.cap_top = false
	bar.cap_bottom = false
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.028
	tip.height = 0.1
	tip.radial_segments = 4
	tip.rings = 0
	var post := BoxMesh.new()
	post.size = Vector3(0.07, 1.0, 0.07)
	var rail := BoxMesh.new()
	rail.size = Vector3(1.0, 0.035, 0.03)
	for pair in [[bar, bars], [tip, tips], [post, posts], [rail, rails]]:
		var list: Array = pair[1]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = iron
		add_child(mi)
