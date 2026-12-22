extends "res://scripts/art/map_kit.gd"
## Beach and lagoon: "Sunny Lagoon". A bright, cheerful beach wrapped round a
## turquoise lagoon: beach huts and a snack shack on the sand, a lifeguard
## tower, a long wooden pier, a palm-topped island in the middle with a rope
## bridge from the pier, a lighthouse on the rocky point and a shipwreck.
## Identity: open and sunny. Long sight lines across the water, the island as
## the prize in the middle, and the huts, shack and wreck for close fights.
## Twist (movement never changes): the tide. At low tide a sandbar appears and
## you can run straight from the beach to the island; when the tide comes in
## it floods (deep water hurts you), so the only way out is the long pier.

const Atmos := preload("res://scripts/art/atmos.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const REAL := true   # batch 3: photo surfaces and Meshy props

const LX := 30.0         # lagoon spans x = ±LX
const BEACH_Z := 5.0     # top of the beach slope
const SLOPE_Z := -3.0    # where the slope meets the lagoon floor
const FLOOR := -4.0      # lagoon floor
const BAR := -2.0        # sandbar top
const ISLE := 0.5        # island top
const LOW := -2.4        # water at low tide
const HIGH := -0.2       # water at high tide
const PIER := 0.8
const PIER_X := -18.0
const DROWN_DPS := 30.0
const BREATH := 2.0       # seconds under water before it starts to hurt

var _under: Dictionary = {}  # host: peer id -> seconds with head under water

## Lagoon floor (deep water at any tide). Island and sandbar sit higher, so stay walkable.
const BOT_AVOID := [AABB(Vector3(-30, -5.0, -34), Vector3(60, 2.5, 31))]

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-38, 0.2, 28), Vector3(38, 0.2, 28)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const JUMP_PADS := [[Vector3(-8, -4, 2), Vector3(-8, 3, 12)], [Vector3(32, 0, -26), Vector3(40, 6.8, -20)]]

const BOT_ROUTES := {
	"beach": [Vector3(-26, 0, 14), Vector3(26, 0, 14)],
	"sandbar": [Vector3(0, 0, 6), Vector3(0, BAR, -2), Vector3(0, ISLE, -12)],
	"pier": [Vector3(PIER_X, 0, 10), Vector3(PIER_X, PIER, 3), Vector3(PIER_X, PIER, -17), Vector3(-7, ISLE, -16)],
	"lighthouse": [Vector3(34, 0, 0), Vector3(38, 0, -9), Vector3(38, 6, -14)],
	"huts": [Vector3(-10, 0, 23), Vector3(10, 0, 23)],
	"lifeguard": [Vector3(-8, 0, 18), Vector3(-8, 3, 12.5)],
}

var look_views := [
	[Vector3(-14, 1.7, 16), Vector3(0, 0, -14)],             # beach view over the lagoon
	[Vector3(0, ISLE + 1.7, -11), Vector3(-18, 1, -17)],     # island toward the pier
	[Vector3(PIER_X, PIER + 1.7, 4), Vector3(PIER_X, 0, -20)], # along the pier
	[Vector3(36, 7.7, -12), Vector3(0, 0, -10)],             # from the lighthouse
	[Vector3(-20, 1.7, 26), Vector3(10, 2, 18)],             # huts and snack shack
	[Vector3(4, 1.7, 7), Vector3(0, -1, -8)],                # the sandbar (tide shows it)
]

var sand: Material
var wet_sand: Material
var rock: Material
var wood: Material
var palm_leaf: Material
var hut_mats: Array[Material] = []
var water: StandardMaterial3D
var water_box: CSGBox3D
var water_y := LOW
var env: Environment
var thatch: Material
var _palms: Array[Node3D] = []


func _ready() -> void:
	sand = PT.material(PT.sand([Color("c9a463"), Color("d4b06e"), Color("bd965a"), Color("dcba7a")], 151), 3.0)
	wet_sand = PT.material(PT.sand([Color("a88e5a"), Color("b09662"), Color("9e8452")], 152), 3.0)
	rock = PT.material(PT.plaster([Color("7a6a58"), Color("846e5c"), Color("6e604e")], Color("4a3e30"), 153), 2.5)
	wood = PT.material(PT.planks([Color("b08a5a"), Color("ba9462"), Color("c49e6a")], Color("6a4e2e"), 154), 1.2)
	palm_leaf = PT.material(PT.sand([Color("3aa040"), Color("46b04a"), Color("52bc54")], 155), 1.0)
	for c in [[Color("e8584a"), Color("f0f0e8")], [Color("4a9ae8"), Color("f0f0e8")], [Color("f0c040"), Color("f0f0e8")], [Color("58c878"), Color("f0f0e8")]]:
		hut_mats.append(PT.material(PT.planks([c[0], c[0].lightened(0.1), c[1]], c[0].darkened(0.4), 156 + hut_mats.size()), 1.0))
	thatch = wood
	if REAL:
		sand = RM.surface("beach", "sand", 4.0, {"two_scale": 0.7, "grime": 0.0, "macro": 0.4, "tint": Color(0.95, 0.9, 0.85)})
		wet_sand = RM.surface("beach", "wetsand", 4.0, {"two_scale": 0.6, "grime": 0.0})
		rock = RM.surface("beach", "slabs", 2.6, {"grime": 0.25, "macro": 0.4, "tint": Color(1.12, 1.06, 0.98)})   # sea wall of cut blocks
		wood = RM.surface("beach", "deck", 1.5, {"grime": 0.3})
		thatch = RM.surface("beach", "thatch", 1.5, {"grime": 0.3})
		hut_mats.clear()
		for c in [Color(0.92, 0.42, 0.34), Color(0.4, 0.68, 0.88), Color(0.98, 0.78, 0.36), Color(0.45, 0.8, 0.68)]:
			hut_mats.append(RM.surface("beach", "paintboard", 1.5, {"grime": 0.25, "macro": 0.15, "tint": c}))   # cheerful paint on lapped boards
	water = StandardMaterial3D.new()
	water.albedo_color = Color(0.05, 0.6, 0.72, 0.75)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.08
	water.metallic_specular = 0.9
	water.emission_enabled = true
	water.emission = Color(0.02, 0.15, 0.2)
	if REAL:   # deeper, less candy-blue lagoon
		water.albedo_color = Color(0.08, 0.45, 0.5, 0.78)
		water.emission = Color(0.01, 0.08, 0.1)
	_environment()
	_land()
	_island()
	_pier()
	_lighthouse()
	_beach_stuff()
	if REAL:
		_set_pieces()
		_clutter()
	_pickups()
	_spawns()
	train_stop(Vector3(-20, 0, 24), 0)  # Hitari-san's Line 9
	phases = [["low", 30.0], ["rising", 6.0], ["high", 28.0], ["falling", 6.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("2a7ae0")
	sm.sky_horizon_color = Color("a8e0ff")
	sm.ground_bottom_color = Color("1a6a8a")
	sm.ground_horizon_color = Color("a8e0ff")
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.9)
	env.ambient_light_energy = 0.5
	env.tonemap_exposure = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.9, 1.0)
	env.fog_density = 0.0015
	env.fog_sky_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.2
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): warm sea haze; less candy-coloured
	Atmos.air(env, {"density": 0.006, "albedo": Color(1.0, 0.95, 0.85), "anisotropy": 0.5, "length": 90.0, "sky": 0.3})
	Atmos.grade(env, 0.85, 1.04)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	var zones := []
	for x in [-12.0, -6.0, 6.0, 12.0]:
		zones.append({"at": Vector3(x, 1.4, 25), "size": Vector3(3.2, 2.8, 3.2), "echo": "room", "wet": 0.25, "music": -4.0, "muffle": 3500.0})
	zones.append({"at": Vector3(22, 1.5, 20), "size": Vector3(6, 3, 4), "echo": "room", "wet": 0.2, "music": -3.0, "muffle": 4000.0})
	SoundZones.add(self, zones)   # echo and music by area
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.light_color = Color(1.0, 0.97, 0.88)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)


func _land() -> void:
	# beach (south), headlands east and west, the lagoon floor and the beach slope into it
	box(self, Vector3(0, -2, (BEACH_Z + 36) / 2.0), Vector3(92, 4, 36 - BEACH_Z), sand)
	for s in [-1.0, 1.0]:
		box(self, Vector3(s * (LX + 46) / 2.0, -2, -14.5), Vector3(46 - LX, 4, 39), sand)
		box(self, Vector3(s * (LX + 46) / 2.0 + s * 4.0, 1.0, -22), Vector3(8, 2, 16), rock)  # rocky point
	box(self, Vector3(0, FLOOR - 1, -14.5), Vector3(LX * 2, 2, 39), wet_sand)
	wedge(self, Vector3(0, FLOOR, SLOPE_Z), Vector3(0, 0, BEACH_Z), LX * 2, wet_sand)
	# sandbar from the slope out to the island ramp
	box(self, Vector3(0, BAR - 1.0, -2.0), Vector3(4.0, 2.0, 6.0), wet_sand)
	# reef and ocean beyond the lagoon, cliffs at the back of the beach
	# a low, broken reef just breaking the surface, open sea beyond it
	var rrng := RandomNumberGenerator.new()
	rrng.seed = 163
	for x in range(-44, 45, 4):
		var top := rrng.randf_range(-0.6, 1.4)
		var r := box(self, Vector3(x + rrng.randf_range(-1, 1), (top - 4.0) / 2.0, -34.0 + rrng.randf_range(-1.5, 1.5)), Vector3(rrng.randf_range(3, 5.5), top + 4.0, rrng.randf_range(2, 4)), rock)
		r.rotation.y = rrng.randf_range(-0.4, 0.4)
		if REAL:
			dress(r, "beach", "rocks", {"metal": false, "grow": 1.1, "tint": Color(1.7, 1.55, 1.4)})
	# Behind the beach: grassy dunes and palm groves going on inland; at the
	# sides, boulders down to the sea. An invisible wall keeps you in.
	box(self, Vector3(0, -2.02, 80), Vector3(300, 4, 90), sand, false)
	for s in [-1.0, 1.0]:
		box(self, Vector3(s * 100, -2.02, -14.5), Vector3(110, 4, 39), sand, false)
	barrier_ring(45.0, 34.5, 40.0, 0.0, 0.5)
	var grass := PT.material(PT.sand([Color("5a8a3a"), Color("6a9a42"), Color("7aaa4a")], 161), 1.0)
	if REAL:
		grass = RM.surface("beach", "grass", 3.0, {"grime": 0.0, "macro": 0.4})
	var rng := RandomNumberGenerator.new()
	rng.seed = 162
	var x := -46.0
	while x < 46.0:  # dune line along the back
		var w := rng.randf_range(4.0, 8.0)
		var hgt := rng.randf_range(0.8, 2.2)
		box(self, Vector3(x + w / 2.0, hgt / 2.0, 35.5 + rng.randf_range(0, 1.5)), Vector3(w, hgt, 3.0), sand)
		box(self, Vector3(x + w / 2.0, hgt + 0.1, 36.5), Vector3(w * 0.8, 0.3, 2.0), grass, false)
		x += w * 0.9
	for s in [-1.0, 1.0]:  # boulders down the sides
		var z := -34.0
		while z < 36.0:
			var k := rng.randf_range(2.0, 4.0)
			var b := box(self, Vector3(s * (45.5 + rng.randf_range(0, 1.5)), k * 0.4, z), Vector3(k * 1.2, k, k), rock)
			b.rotation.y = rng.randf() * TAU
			# Glitch fix (2026-12-21): the boulders poke up to 2 m inside the invisible wall and
			# could be climbed to 3.5 m over 2-4 spawns. An invisible block on top of each.
			barrier(Vector3(b.position.x, (k * 0.9 + 40.0) / 2.0, b.position.z), Vector3(k * 1.2 + 0.2, 40.0 - k * 0.9, k + 0.2)).rotation.y = b.rotation.y
			if REAL:
				dress(b, "beach", "rocks", {"metal": false, "grow": 1.15, "tint": Color(1.7, 1.55, 1.4)})
			z += k * 0.8
	for i in 26:  # palm groves inland and on the headlands
		var p := Vector3(rng.randf_range(-80, 80), 0, rng.randf_range(40, 75))
		if i % 3 == 0:
			p = Vector3(rng.randf_range(50, 80) * (1 if i % 2 else -1), 0, rng.randf_range(-30, 30))
		_palm(p, rng.randf_range(-0.25, 0.25), rng.randf_range(6.0, 9.0))
	for i in 7:  # hills far inland
		far_shape(Vector3(rng.randf_range(-140, 140), 0, rng.randf_range(110, 160)), rng.randf_range(25, 40), rng.randf_range(18, 35), grass)
	water_box = box(self, Vector3(0, LOW, -197.5), Vector3(700, 0.05, 405), water, false)   # looks only: out to the horizon, so the sea has no edge
	if REAL:   # next round: ripples, depth, refraction and shore foam
		water_box.material = preload("res://scripts/art/water.gd").material("lagoon")
	var sea := StandardMaterial3D.new()
	sea.albedo_color = Color(0.1, 0.45, 0.7)
	box(self, Vector3(0, -6, -80), Vector3(300, 0.1, 80), sea, false)


func _palm(p: Vector3, lean: float, h := 7.0) -> void:
	var t := CSGCylinder3D.new()
	t.radius = 0.3
	t.height = h
	t.sides = 6
	t.material = wood
	t.use_collision = true
	t.position = p + Vector3(0, h / 2.0, 0)
	t.rotation.z = lean
	add_child(t)
	if REAL and Props.scene("rainforest", "palm") != null:   # the jungle's real palm, its trunk still solid
		t.visible = false
		var pm := Props.place(self, "rainforest", "palm", p, {"height": h + 2.0, "yaw": fmod(absf(p.x * 37.0 + p.z * 11.0), 360.0), "metal": false})
		_palms.append(pm)
		return
	var top := p + Vector3(-sin(lean) * h, cos(lean) * h, 0)
	for i in 6:
		var a := i * TAU / 6.0
		var leaf := box(self, top + Vector3(cos(a) * 1.4, -0.3, sin(a) * 1.4), Vector3(3.0, 0.12, 0.8), palm_leaf, false)
		leaf.rotation = Vector3(0, -a, -0.35)
	box(self, top + Vector3(0, -0.4, 0), Vector3(0.6, 0.6, 0.6), PT.material(PT.sand([Color("6a4a2a"), Color("7a5432")], 160), 0.5), false)


func _island() -> void:
	var h := holder("Island", Vector3(0, 0, -14))
	box(h, Vector3(0, (FLOOR + ISLE) / 2.0, 0), Vector3(14, ISLE - FLOOR, 12), sand)
	# ramp up from the sandbar
	wedge(self, Vector3(0, BAR, 0.9), Vector3(0, ISLE, -8.2), 4.0, wet_sand)
	# little hut, rocks and the treasure chest
	box(h, Vector3(3.5, ISLE + 1.2, -2.5), Vector3(3.0, 2.4, 3.0), hut_mats[0])
	box(h, Vector3(3.5, ISLE + 2.6, -2.5), Vector3(3.6, 0.3, 3.6), PT.material(PT.planks([Color("c8a860"), Color("d2b26a")], Color("8a6a3a"), 161), 0.8))
	var ir1 := box(h, Vector3(-3.5, ISLE + 0.6, 2.5), Vector3(2.2, 1.2, 1.8), rock)
	var ir2 := box(h, Vector3(-4.5, ISLE + 0.5, -3.5), Vector3(1.6, 1.0, 1.4), rock)
	var chest := box(h, Vector3(0, ISLE + 0.35, 0), Vector3(1.0, 0.7, 0.7), PT.material(PT.planks([Color("7a4a22"), Color("844e26")], Color("f0c040"), 162), 0.5))
	if REAL:
		dress(ir1, "beach", "rocks", {"metal": false, "grow": 1.15, "tint": Color(1.7, 1.55, 1.4)})
		dress(ir2, "beach", "rocks", {"metal": false, "grow": 1.15, "tint": Color(1.7, 1.55, 1.4)})
		dress(chest, "haunted_house", "chest", {"metal": false})
	_palm(Vector3(-1.5, ISLE, -4.0 - 14), 0.25, 8.0)
	_palm(Vector3(5.5, ISLE, 3.5 - 14), -0.2, 6.5)


func _pier() -> void:
	wedge(self, Vector3(PIER_X, 0, 9.0), Vector3(PIER_X, PIER, 5.6), 3.0, wood)
	slab(self, Vector3(PIER_X, PIER, 5.6), Vector3(PIER_X, PIER, -16.0), 3.0, wood)
	box(self, Vector3(PIER_X, PIER - 0.2, -18.5), Vector3(6, 0.4, 6), wood)
	for z in range(-20, 5, 4):
		for x in [PIER_X - 1.4, PIER_X + 1.4]:
			box(self, Vector3(x, (FLOOR + PIER) / 2.0, z), Vector3(0.3, PIER - FLOOR, 0.3), wood)
	# railings on the end platform, a moored boat, the rope bridge to the island
	box(self, Vector3(PIER_X - 2.95, PIER + 0.5, -18.5), Vector3(0.1, 1.0, 6), wood)
	box(self, Vector3(PIER_X, PIER + 0.5, -21.45), Vector3(6, 1.0, 0.1), wood)
	var boat := box(self, Vector3(PIER_X - 5.0, LOW + 0.3, -14), Vector3(2.0, 1.0, 4.5), hut_mats[1], false)
	boat.rotation.y = 0.2
	if REAL:
		dress(boat, "beach", "boat", {"metal": false})
	slab(self, Vector3(PIER_X + 3.0, PIER, -16.5), Vector3(-7.0, ISLE, -16.5), 1.8, wood)
	for t in [0.25, 0.5, 0.75]:
		var p := Vector3(PIER_X + 3.0, PIER, -16.5).lerp(Vector3(-7.0, ISLE, -16.5), t)
		for z in [-17.4, -15.6]:
			box(self, Vector3(p.x, p.y + 0.6, z), Vector3(0.1, 1.2, 0.1), wood, false)


func _lighthouse() -> void:
	var h := holder("Lighthouse", Vector3(38, 0, -16))
	box(h, Vector3(0, 3, 0), Vector3(8, 6, 8), rock)
	wedge(h, Vector3(-1.5, 0, 12.0), Vector3(-1.5, 6.0, 4.0), 2.4, rock)
	var tower := CSGCylinder3D.new()
	tower.radius = 2.0
	tower.height = 14.0
	tower.position = Vector3(1.2, 13.0, -1.2)
	tower.material = PT.material(PT.planks([Color("f0f0ec"), Color("e8584a"), Color("f0f0ec"), Color("e8584a")], Color("c8c8c4"), 163), 3.0)
	tower.use_collision = true
	h.add_child(tower)
	box(h, Vector3(1.2, 20.6, -1.2), Vector3(2.6, 1.4, 2.6), glow(Color(1.0, 0.95, 0.6), 2.0), false)
	box(h, Vector3(1.2, 21.6, -1.2), Vector3(3.0, 0.5, 3.0), PT.material(PT.metal([Color("3a3a3a"), Color("444444")], Color("222222"), 164), 1.0), false)
	# low wall round the top of the base (cover for snipers)
	box(h, Vector3(-3.85, 6.4, -1.5), Vector3(0.3, 0.8, 5.0), rock)
	# Layout pass 2: a second stair up the north face (round 3: the one south ramp
	# was the only way up, so whoever held the top saw everyone coming). The
	# north parapet is open where it arrives.
	wedge(h, Vector3(-2.0, 0, -12.5), Vector3(-2.0, 6.0, -4.3), 2.2, rock)
	box(h, Vector3(1.6, 6.4, -3.85), Vector3(4.8, 0.8, 0.3), rock)


func _hut(p: Vector3, mat: Material, door_side := 1.0) -> void:
	var h := holder("Hut", p)
	wall(h, Vector3(-1.6, 0, -1.6), Vector3(1.6, 0, -1.6), 2.8, 0.2, mat)
	wall(h, Vector3(-1.6, 0, 1.6), Vector3(1.6, 0, 1.6), 2.8, 0.2, mat, 1.2, 2.2, 0.5 + 0.2 * door_side)
	wall(h, Vector3(-1.6, 0, -1.6), Vector3(-1.6, 0, 1.6), 2.8, 0.2, mat)
	wall(h, Vector3(1.6, 0, -1.6), Vector3(1.6, 0, 1.6), 2.8, 0.2, mat, 1.2, 2.2, 0.5)
	box(h, Vector3(0, 3.0, 0), Vector3(3.8, 0.3, 3.8), thatch)


func _beach_stuff() -> void:
	# beach huts in a row
	var i := 0
	for x in [-12.0, -6.0, 6.0, 12.0]:
		_hut(Vector3(x, 0, 25), hut_mats[i % 4], 1.0 if i % 2 else -1.0)
		i += 1
	# snack shack with a roof you can climb onto
	var s := holder("Shack", Vector3(22, 0, 20))
	wall(s, Vector3(-3, 0, -2), Vector3(3, 0, -2), 1.1, 0.2, hut_mats[2])  # serving counter front
	wall(s, Vector3(-3, 0, 2), Vector3(3, 0, 2), 3.0, 0.2, hut_mats[2], 1.4, 2.4, 0.3)
	wall(s, Vector3(-3, 0, -2), Vector3(-3, 0, 2), 3.0, 0.2, hut_mats[2])
	wall(s, Vector3(3, 0, -2), Vector3(3, 0, 2), 3.0, 0.2, hut_mats[2])
	for x in [-2.9, 2.9]:
		box(s, Vector3(x, 2.05, -2), Vector3(0.2, 1.9, 0.2), wood)
	box(s, Vector3(0, 3.15, 0), Vector3(6.6, 0.3, 4.6), wood)
	wedge(s, Vector3(8.0, 0, 3.2), Vector3(3.2, 3.3, 3.2), 1.8, wood)
	box(s, Vector3(0, 2.8, -2.4), Vector3(6.4, 0.1, 1.0), hut_mats[0], false)  # awning
	# lifeguard tower
	var g := holder("Lifeguard", Vector3(-8, 0, 12))
	for px in [-1.3, 1.3]:
		for pz in [-1.3, 1.3]:
			box(g, Vector3(px, 1.5, pz), Vector3(0.2, 3.0, 0.2), wood)
	box(g, Vector3(0, 2.85, 0), Vector3(3.0, 0.3, 3.0), wood)
	box(g, Vector3(0, 3.5, -1.45), Vector3(3.0, 1.0, 0.1), hut_mats[0])
	wedge(g, Vector3(0, 0, 7.5), Vector3(0, 3.0, 1.6), 1.4, wood)
	box(g, Vector3(0, 5.2, 0), Vector3(3.4, 0.1, 3.4), hut_mats[0], false)
	for px in [-1.4, 1.4]:
		box(g, Vector3(px, 4.2, 1.4), Vector3(0.1, 2.4, 0.1), wood, false)
	# shipwreck on the west beach (tilted hull halves, cover)
	var w := holder("Wreck", Vector3(-30, 0, 20), 30.0)
	var hull := PT.material(PT.planks([Color("5a4028"), Color("644830"), Color("6e5036")], Color("2a1e12"), 165), 1.0)
	if REAL:
		hull = RM.surface("beach", "wood", 1.4, {"grime": 0.9, "tint": Color(0.55, 0.45, 0.38)})
	var a := box(w, Vector3(0, 1.4, 0), Vector3(3.5, 2.8, 9.0), hull)
	a.rotation.z = 0.25
	var mast := box(w, Vector3(0.6, 4.5, 1.0), Vector3(0.3, 5.0, 0.3), hull, false)  # broken mast
	var wc := box(w, Vector3(2.5, 0.5, -5.5), Vector3(2.0, 1.0, 2.0), hull)
	if REAL and Props.scene("beach", "wreck") != null:
		var wr := dress(a, "beach", "wreck", {"metal": false, "grow": 1.12})
		if wr:
			wr.rotation.z = 0.25
			mast.visible = false
		dress(wc, "beach", "crates", {"metal": false})
	# umbrellas, towels, sandcastles and a beach ball (low cover)
	var cols := [Color("e8584a"), Color("4a9ae8"), Color("f0c040"), Color("58c878")]
	var k := 0
	for p in [Vector3(-20, 0, 12), Vector3(-2, 0, 15), Vector3(9, 0, 11), Vector3(16, 0, 14), Vector3(28, 0, 9)]:
		var pole := box(self, p + Vector3(0, 1.2, 0), Vector3(0.1, 2.4, 0.1), wood, false)
		var u := CSGCylinder3D.new()
		u.radius = 1.6
		u.height = 0.2
		u.cone = true
		u.position = p + Vector3(0, 2.5, 0)
		u.material = glow(cols[k % 4], 0.1)
		add_child(u)
		if REAL and Props.scene("beach", "parasol") != null:   # straw parasols instead of candy umbrellas
			pole.visible = false
			u.visible = false
			Props.place(self, "beach", "parasol", p, {"height": 2.8, "yaw": k * 50.0, "metal": false})
		box(self, p + Vector3(0.8, 0.02, 1.0), Vector3(1.0, 0.03, 2.0), glow(cols[(k + 1) % 4], 0.1), false)
		k += 1
	for p in [Vector3(-14, 0, 8), Vector3(4, 0, 9.5), Vector3(14, 0, 7)]:
		box(self, p + Vector3(0, 0.45, 0), Vector3(1.6, 0.9, 1.6), sand)
		box(self, p + Vector3(0, 1.1, 0), Vector3(0.8, 0.4, 0.8), sand)
	var ball := CSGSphere3D.new()
	ball.radius = 0.4
	ball.position = Vector3(2, 0.4, 18)
	ball.material = glow(Color(1.0, 0.4, 0.4), 0.2)
	add_child(ball)
	# Layout pass 2: rock cover by each flag on the south beach, so a flag run
	# does not start in the open (round 3: carriers died within a few steps).
	for p in [Vector3(-34, 0, 23.5), Vector3(-41, 0, 25), Vector3(34, 0, 23.5), Vector3(41, 0, 25)]:
		var rk := box(self, p + Vector3(0, 0.65, 0), Vector3(2.4, 1.3, 1.4), rock)
		if REAL and Props.scene("beach", "rocks") != null:
			rk.visible = false
			Props.place(self, "beach", "rocks", p, {"fit": Vector3(2.6, 1.4, 1.6), "metal": false})
	# palms along the beach and on the headlands
	for p in [[Vector3(-24, 0, 28), 0.2], [Vector3(-16, 0, 31), -0.15], [Vector3(18, 0, 29), 0.18], [Vector3(30, 0, 25), -0.22],
			[Vector3(-36, 0, -6), 0.25], [Vector3(34, 0, 4), -0.2], [Vector3(-38, 0, 8), 0.1], [Vector3(0, 0, 32), 0.12]]:
		_palm(p[0], p[1])


# ---------------------------------------------------------------- tide twist

func _on_phase(state: String, frac: float, delta: float) -> void:
	var tide := 0.0
	match state:
		"low": tide = 0.0
		"rising": tide = frac
		"high": tide = 1.0
		"falling": tide = 1.0 - frac
	water_y = lerpf(LOW, HIGH, tide * tide * (3.0 - 2.0 * tide)) + sin(Time.get_ticks_msec() * 0.0015) * 0.05
	water_box.position.y = water_y
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_drown(delta)


## Host only: anyone whose head is under the water takes damage.
func _drown(delta: float) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if not (p is Node3D) or not p.get("alive"):
			continue
		var pos: Vector3 = p.global_position
		if absf(pos.x) < LX and pos.z < BEACH_Z and pos.y + 1.5 < water_y:
			# A breath first: a quick dip is free, a long swim still hurts.
			var under := float(_under.get(p.peer_id, 0.0)) + delta
			_under[p.peer_id] = under
			if under > BREATH:
				p.server_take_damage(DROWN_DPS * delta, p.peer_id, {"w": "drown"})
		else:
			_under.erase(p.peer_id)


## For bots: the lagoon below head height while the tide is up (or about to rise).
func bot_danger_zones() -> Array:
	if phase_danger(["rising", "high", "falling"]):
		return [AABB(Vector3(-LX, -5.0, -34), Vector3(LX * 2, 3.4, 34 + BEACH_Z))]
	return []

# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(31.0, 0.0, -32.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(43.0, 0.0, -8.0)],  # 6-player spot
		["TreasurePower", "power", "any", Vector3(0, ISLE, -12.5)],
		["LighthousePower", "power", "long", Vector3(36, 6.0, -18)],
		["PierEnd", "heavy", "long", Vector3(PIER_X, PIER, -19.5)],
		["Lifeguard", "standard", "long", Vector3(-8, 3.0, 12.5)],
		["ShackRoof", "standard", "long", Vector3(22, 3.3, 20)],
		["Wreck", "heavy", "close", Vector3(-24, 0, 22)],
		["Huts", "standard", "close", Vector3(0, 0, 25)],
		["Sandbar", "standard", "any", Vector3(0, BAR, -2)],
	], [
		["Overshield", "any", Vector3(-2, ISLE, -19)],
		["Camo", "camo", Vector3(-12, 0, 25)],
		["SpeedBoost", "any", Vector3(-37, 0, -28)],
		["DamageBoost", "any", Vector3(22, 0, 20)],
		["Grenades", "nade", Vector3(30, 0, 14)],
	])


func _spawns() -> void:
	for p in [Vector3(-38, 0.2, 28), Vector3(38, 0.2, 28), Vector3(-38, 0.2, -12), Vector3(36, 0.2, -2),
			Vector3(-10, 0.2, 30), Vector3(10, 0.2, 30), Vector3(-24, 0.2, 6), Vector3(26, 0.2, 6)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for extra in [Vector3(41.5, 0.2, -32.0), Vector3(-0.5, 0.2, 10.0), Vector3(-44.0, 0.2, 7.0), Vector3(31.0, 0.2, -18.5)]:
		spawn(extra)


# ---------------------------------------------------------------- batch 3 dressing (looks only)

func _set_pieces() -> void:
	# a second lifeguard watchtower up the beach, a canoe and nets by the huts, rocks on the reef
	Props.place(self, "beach", "tower", Vector3(40, 0, 30), {"height": 5.5, "yaw": 200.0, "metal": false})
	Props.place(self, "beach", "canoe", Vector3(-24, 0, 7.5), {"height": 0.7, "yaw": 75.0, "metal": false})
	Props.place(self, "beach", "nets", Vector3(-2, 0, 29), {"height": 2.4, "yaw": 0.0, "metal": false})
	Props.place(self, "beach", "chairs", Vector3(-4, 0, 13), {"height": 0.9, "yaw": 170.0, "metal": false})
	Props.place(self, "beach", "chairs", Vector3(18, 0, 12), {"height": 0.9, "yaw": 200.0, "metal": false})
	Props.place(self, "beach", "boat", Vector3(30, 0, 6.5), {"height": 0.9, "yaw": 110.0, "metal": false})
	var rng := RandomNumberGenerator.new()
	rng.seed = 171
	for i in 6:
		Props.place(self, "beach", "rocks", Vector3(rng.randf_range(-40, 40), -1.2, -36.5 + rng.randf_range(-1.0, 1.0)), {"height": rng.randf_range(2.0, 3.5), "yaw": rng.randf() * 360.0, "metal": false, "tint": Color(1.7, 1.55, 1.4)})


func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 151
	c.area = Rect2(-44, 6, 88, 28)
	c.levels = [0.0]
	c.props = [
		["beach", "crates", 4, {"height": 0.9, "metal": false}, "wall"],
		["beach", "barrels", 4, {"height": 1.0, "metal": false}, "corner"],
		["beach", "nets", 2, {"height": 2.2, "metal": false}, "wall"],
	]
	c.decals = [
		["pebbles", 22, 1.0, 2.4, {"alpha": 0.6}],
		["leaves", 14, 1.0, 2.2, {"alpha": 0.5}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	for pm in _palms:
		if pm != null:
			fx.sway(pm, 1.5, 0.5)
	fx.sound("wind", Vector3(0, 2, 20), -10.0, 40.0)
	fx.dust_gusts(Vector3(0, 0.3, 18), Vector3(40, 0.3, 12), Color(0.9, 0.82, 0.65, 0.1), Vector3(2.5, 0.0, 0.6))   # sand blowing off the dunes
