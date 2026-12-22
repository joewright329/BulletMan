extends "res://scripts/art/map_kit.gd"
## Chinese wet market: "Lantern Market", a fish market (Joe, 2026-12-18). A covered fish hall in the middle,
## open squares packed with stalls to the north and south, narrow stall alleys
## east and west, and four corner shops with rooftops you can climb onto.
## Strings of red lanterns overhead, wet tiles, fish tanks and crates.
## Identity: clutter and corners. Lots of half-height cover and short sight
## lines on the ground, with the shop rooftops as the only real vantage points.
## Twist (movement never changes): rolling shutters swap every 30 s. When the
## hall's north and south doors and two of the shops are shut, the east and
## west doors and the other two shops are open, then they swap. The fastest
## route through the market keeps changing.

const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Atmos := preload("res://scripts/art/atmos.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
## Photographic Meshy surfaces and props (map upgrade 2026-12-19); false = the old code-drawn look.
const REAL := true

const MX := 29.0     # market boundary
const MZ := 25.0
const HALL_X := 10.0
const HALL_Z := 8.0
const HALL_H := 6.0
const SHOP_H := 4.0
const SHUT_H := 3.6
## East wing (6-player update): the cold store behind the east alley. Two gates,
## [centre z, width]; each has a shutter in the swap, so one is always open.
const COLD_GATES := [[-11.8, 2.6], [0.0, 3.0]]
const CS_X := 40.0   # cold store back wall
const CS_Z0 := -15.0
const CS_Z1 := 7.0
const DOCK := 1.3    # loading platform height

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-25, 0.2, -10), Vector3(25, 0.2, 10)]

const BOT_ROUTES := {
	"north square": [Vector3(-12, 0, -18), Vector3(12, 0, -18)],
	"south square": [Vector3(12, 0, 18), Vector3(-12, 0, 18)],
	"hall n-s": [Vector3(0, 0, -12), Vector3(0, 0, 12)],
	"hall e-w": [Vector3(-13, 0, 0), Vector3(13, 0, 0)],
	"NW roof": [Vector3(-13.5, 0, -24), Vector3(-23, SHOP_H, -24), Vector3(-21, SHOP_H, -18)],
	"SE roof": [Vector3(13.5, 0, 24), Vector3(23, SHOP_H, 24), Vector3(21, SHOP_H, 18)],
	"west alley": [Vector3(-22, 0, -9), Vector3(-22, 0, 9)],
	"east alley": [Vector3(22, 0, 9), Vector3(22, 0, -9)],
	"cold store": [Vector3(24, 0, 0), Vector3(31, 0, 0), Vector3(32, 0, -2), Vector3(37.5, DOCK, -2), Vector3(37.5, DOCK, -12), Vector3(31.5, 0, -12), Vector3(24, 0, -11.8)],
}

var look_views := [
	[Vector3(-12, 1.7, -22), Vector3(4, 2, -10)],            # north square, stalls and the hall
	[Vector3(-9, 1.7, 0.5), Vector3(8, 1.2, -2)],              # inside the fish hall
	[Vector3(-21, SHOP_H + 1.7, -16), Vector3(0, 1, 0)],     # from the NW shop roof
	[Vector3(-22, 1.7, -11), Vector3(-22, 1.5, 11)],         # down the west alley
	[Vector3(14, 1.7, 23), Vector3(-6, 3, 12)],              # south square at the lanterns
	[Vector3(-12.5, 1.7, 0), Vector3(12, 1.5, 0)],           # hall east-west (doors swap)
	[Vector3(9.5, 1.9, -11.2), Vector3(9, 0.9, -13.5)],      # close-up: fish on ice
	[Vector3(-4.2, 1.5, -2.6), Vector3(-6, 1.25, -4.5)],     # close-up: live tank
	[Vector3(25, 1.7, 0.5), Vector3(38, 1.5, -6)],           # through the gate into the cold store
	[Vector3(38.5, DOCK + 1.7, 5.5), Vector3(30, 0.8, -12)],  # cold store from the loading dock
]

var tiles: Material
var plaster: Material
var plaster2: Material
var wood: Material
var tarp_r: Material
var tarp_b: Material
var steel: Material
var shutter_m: Material
var water: StandardMaterial3D
var ice: StandardMaterial3D
var groups := {"a": [], "b": []}   # shutters: [CSGBox3D, top_y, full height]
var lantern_mats: Array[StandardMaterial3D] = []
var lantern_nodes: Array[Node3D] = []   # round 3: they sway
var warn_lights: Array[OmniLight3D] = []
var env: Environment
## For scripts/art/detail/wet_market.gd, which draws these as cloth, water and glass (swarm, 2026-12-22):
var old_look: Array = []      # plain boxes it draws over: they stay solid, but are not drawn
var stall_spots: Array = []   # [floor point, long side along x?, blue?]
var awning_spots: Array = []  # [middle of the box, size, side it slopes to (+-1 on x), blue?]
var tank_spots: Array = []    # [middle of the tank's floor, size]
var neon_spots: Array = []    # [middle, colour]


func _ready() -> void:
	tiles = PT.material(PT.blocks([Color("5a5e5c"), Color("646866"), Color("6e7270")], Color("323634"), 111), 1.5)
	plaster = PT.material(PT.plaster([Color("c8b48a"), Color("d2be94"), Color("bca880")], Color("7a6a4a"), 112), 2.5)
	plaster2 = PT.material(PT.plaster([Color("8ab0a4"), Color("94baae"), Color("7ea498")], Color("4a6a60"), 113), 2.5)
	wood = PT.material(PT.planks([Color("6a4a2e"), Color("744f32"), Color("7e5838")], Color("3a2a18"), 114), 1.2)
	tarp_r = PT.material(PT.planks([Color("a8302a"), Color("b2362e"), Color("9c2c26")], Color("6a1a16"), 115), 2.0)
	tarp_b = PT.material(PT.planks([Color("2a5a9a"), Color("3064a4"), Color("265290")], Color("163a6a"), 116), 2.0)
	steel = PT.material(PT.metal([Color("6a6e72"), Color("74787c")], Color("3a3c3e"), 117), 1.5)
	shutter_m = PT.material(PT.planks([Color("8a8e90"), Color("94989a"), Color("7e8284")], Color("4a4e50"), 118), 0.6)
	if REAL:
		tiles = RM.surface("wet_market", "tiles", 2.4, {"grime": 0.4, "roughness": 0.35})
		tiles.set_shader_parameter("tile_shift", Vector2(0.25, 0.5))   # whole tiles, so the joints still line up
		plaster = RM.surface("wet_market", "plaster", 3.0, {"grime": 0.9, "tint": Color(0.72, 0.60, 0.44)})
		plaster2 = RM.surface("wet_market", "plaster2", 3.0, {"grime": 0.8, "tint": Color(0.8, 0.86, 0.8)})
		wood = RM.surface("wet_market", "wood", 1.6, {"grime": 0.5, "roughness": 0.6})
		tarp_r = RM.surface("wet_market", "tarp_r", 2.5, {"grime": 0.2})
		tarp_b = RM.surface("wet_market", "tarp_b", 2.5, {"grime": 0.2})
		steel = RM.surface("wet_market", "steel", 1.5, {"grime": 0.3, "roughness": 0.4})
		shutter_m = RM.surface("wet_market", "shutter", 1.2, {"grime": 0.5})
	water = StandardMaterial3D.new()
	water.albedo_color = Color(0.3, 0.6, 0.75, 0.45)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.emission_enabled = true
	water.emission = Color(0.1, 0.35, 0.5)
	ice = StandardMaterial3D.new()
	ice.albedo_color = Color(0.86, 0.94, 1.0)
	ice.roughness = 0.15
	ice.metallic_specular = 0.9
	seed(1212)
	_environment()
	_ground()
	_hall()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_shop(sx, sz)
	_stalls()
	_cold_store()
	_west_dock()
	_lanterns()
	_pickups()
	_spawns()
	if REAL:
		_clutter()
	train_stop(Vector3(-27.5, 0, -1), 0)  # Hitari-san's Line 9
	phases = [["a_shut", 28.0], ["swap_to_b", 1.5], ["b_shut", 28.0], ["swap_to_a", 1.5]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("1a1a3a")
	sm.sky_horizon_color = Color("6a3a4a")
	sm.ground_bottom_color = Color("1a1414")
	sm.ground_horizon_color = Color("4a2a2a")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.7, 0.75)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.3, 0.2, 0.25)
	env.fog_density = 0.01
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	Atmos.gi(env)   # round 4: bounce light
	Atmos.soften.call_deferred(self)   # round 4: soft shadows
	SoundZones.add(self, [
		{"at": Vector3(35, 3, -4), "size": Vector3(10, 6, 22), "echo": "room", "wet": 0.5, "music": -8.0, "muffle": 1100.0},
		{"at": Vector3(0, 3, 0), "size": Vector3(20, 6, 16), "echo": "hall", "wet": 0.35, "music": -2.0},
		{"at": Vector3(0, 6.3, 0), "size": Vector3(58, 12.6, 50), "echo": "hall", "wet": 0.2},
	])   # round 4: echo and music by area
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, 20, 0)
	moon.light_color = Color(0.6, 0.65, 0.9)
	moon.light_energy = 0.5
	moon.shadow_enabled = true
	add_child(moon)
	if REAL:   # map upgrade: a humid night market, sodium haze on the horizon
		sm.sky_top_color = Color("0c1020")
		sm.sky_horizon_color = Color("5a3a28")
		sm.ground_horizon_color = Color("3a2820")
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.1
		env.ambient_light_color = Color(0.6, 0.62, 0.72)
		env.ambient_light_energy = 0.3
		env.fog_light_color = Color(0.26, 0.18, 0.14)
		env.fog_density = 0.014
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.0
		moon.light_energy = 0.35
		env.fog_sky_affect = 0.25
		# round 2 (loading art): a covered market hall by day. Hazy daylight falls through
		# the skylights, steam and smoke hang under the roof, the lanterns glow red.
		sm.sky_top_color = Color("8c8a84")
		sm.sky_horizon_color = Color("c8b8a0")
		sm.ground_horizon_color = Color("6a5a4a")
		moon.rotation_degrees = Vector3(-62, 25, 0)
		moon.light_color = Color(1.0, 0.9, 0.76)
		moon.light_energy = 1.3
		env.tonemap_exposure = 0.95
		env.ambient_light_color = Color(0.82, 0.74, 0.66)
		env.ambient_light_energy = 0.3
		env.fog_light_color = Color(0.5, 0.42, 0.36)
		env.fog_density = 0.008
		Atmos.air(env, {"density": 0.03, "albedo": Color(0.9, 0.82, 0.74), "anisotropy": 0.7, "length": 56.0, "sky": 0.3, "ambient": 0.2})
		Atmos.grade(env, 0.84, 1.08)


func _ground() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(MX * 2 + 2, 1, MZ * 2 + 2), tiles)
	# shiny puddles
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.15, 0.15, 0.18, 0.6)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.02
	wet.metallic_specular = 1.0
	for p in [Vector3(-6, 0, -14), Vector3(8, 0, 17), Vector3(-20, 0, 4), Vector3(21, 0, -6), Vector3(3, 0, 11),
			Vector3(-3, 0, 3), Vector3(5, 0, -2), Vector3(-14, 0, -19), Vector3(15, 0, 21), Vector3(-23, 0, -9), Vector3(23, 0, 8), Vector3(0, 0, -11)]:
		old_look.append(box(self, p + Vector3(0, 0.01, 0), Vector3(3.0, 0.02, 2.0), wet, false))
	# tall building facades all round the edge, with neon signs
	var rng := RandomNumberGenerator.new()
	rng.seed = 1188
	for s in [-1.0, 1.0]:
		box(self, Vector3(0, 5, s * (MZ + 0.5)), Vector3(MX * 2 + 2, 10, 1), plaster if s < 0 else plaster2)
	box(self, Vector3(-(MX + 0.5), 5, 0), Vector3(1, 10, MZ * 2 + 2), plaster2)
	# east facade: two gates through to the cold store (6-player wing)
	var z_cuts := [-MZ - 1.0]
	for g in COLD_GATES:
		z_cuts.append(g[0] - g[1] / 2.0)
		z_cuts.append(g[0] + g[1] / 2.0)
	z_cuts.append(MZ + 1.0)
	for i in range(0, z_cuts.size(), 2):
		var za: float = z_cuts[i]
		var zb: float = z_cuts[i + 1]
		box(self, Vector3(MX + 0.5, 5, (za + zb) / 2.0), Vector3(1, 10, zb - za), plaster)
	for g in COLD_GATES:
		box(self, Vector3(MX + 0.5, (SHUT_H + 10.0) / 2.0, g[0]), Vector3(1, 10.0 - SHUT_H, g[1]), plaster)
	for i in 14:
		var col: Color = [Color(1.0, 0.2, 0.3), Color(0.2, 1.0, 0.6), Color(1.0, 0.8, 0.2), Color(0.3, 0.6, 1.0)][i % 4]
		var m := glow(col, 3.0)
		var along := rng.randf_range(-24, 24)
		var side := i % 4
		var y := rng.randf_range(6.7, 8.7)   # above the row of lit windows
		var w := rng.randf_range(1.2, 3.0)
		var h := rng.randf_range(0.5, 1.4)
		neon_spots.append([[Vector3(along, y, -MZ), Vector3(along, y, MZ), Vector3(-MX, y, along * 0.9), Vector3(MX, y, along * 0.9)][side], col])
		match side:
			0: box(self, Vector3(along, y, -MZ + 0.05), Vector3(w, h, 0.1), m, false)
			1: box(self, Vector3(along, y, MZ - 0.05), Vector3(w, h, 0.1), m, false)
			2: box(self, Vector3(-MX + 0.05, y, along * 0.9), Vector3(0.1, h, w), m, false)
			3: box(self, Vector3(MX - 0.05, y, along * 0.9), Vector3(0.1, h, w), m, false)


func _shutter(group: String, center_floor: Vector3, size: Vector3) -> void:
	# a roller shutter: when open it's rolled up into a 0.3 m drum under the lintel
	var b := box(self, center_floor + Vector3(0, size.y / 2.0, 0), size, shutter_m)
	groups[group].append([b, center_floor.y + size.y, size.y])


func _hall() -> void:
	var h := holder("Hall", Vector3.ZERO)
	for s in [-1.0, 1.0]:
		wall(h, Vector3(-HALL_X, 0, s * HALL_Z), Vector3(HALL_X, 0, s * HALL_Z), HALL_H, 0.4, plaster, 6.0, SHUT_H)
		wall(h, Vector3(s * HALL_X, 0, -HALL_Z), Vector3(s * HALL_X, 0, HALL_Z), HALL_H, 0.4, plaster, 6.0, SHUT_H)
	var tin := tarp_r
	if REAL:   # red painted tin outside, dark boards overhead inside
		tin = RM.surface("wet_market", "shutter", 1.6, {"grime": 0.7, "tint": Color(2.3, 0.62, 0.42), "under": "wood", "under_tile": 3.2})
	box(h, Vector3(0, HALL_H + 0.2, 0), Vector3(HALL_X * 2 + 1.5, 0.4, HALL_Z * 2 + 1.5), tin)
	box(h, Vector3(0, HALL_H + 0.9, 0), Vector3(HALL_X * 2 - 2, 1.0, HALL_Z * 2 - 6), tin)
	# shutters: group a = north and south doors, group b = east and west doors
	for s in [-1.0, 1.0]:
		_shutter("a", Vector3(0, 0, s * HALL_Z), Vector3(6.0, SHUT_H, 0.25))
		_shutter("b", Vector3(s * HALL_X, 0, 0), Vector3(0.25, SHUT_H, 6.0))
	# a neon sign over each of the hall's doors
	for s in [-1.0, 1.0]:
		var warm := glow(Color(1.0, 0.16, 0.22), 3.0)
		var cool := glow(Color(0.1, 0.9, 0.8), 3.0)
		box(h, Vector3(0, 4.85, s * (HALL_Z + 0.26)), Vector3(3.4, 1.1, 0.1), warm, false)
		box(h, Vector3(s * (HALL_X + 0.26), 4.85, 0), Vector3(0.1, 1.1, 3.4), cool, false)
		neon_spots.push_front([Vector3(0, 4.85, s * (HALL_Z + 0.3)), Color(1.0, 0.16, 0.22)])
		neon_spots.push_front([Vector3(s * (HALL_X + 0.3), 4.85, 0), Color(0.1, 0.9, 0.8)])
	# live fish tanks on steel counters (glass blocks bullets here) in two rows
	for x in [-6.0, 6.0]:
		for z in [-4.5, 4.5]:
			box(h, Vector3(x, 0.45, z), Vector3(4.0, 0.9, 1.4), steel)
			_tank(Vector3(x, 0.9, z), Vector3(3.8, 0.8, 1.2), 5)
	# the auction block: a giant tuna on a pallet, with a hook scale over it
	box(h, Vector3(0, 0.5, 0), Vector3(2.0, 1.0, 2.0), wood)
	_fish(Vector3(0, 1.2, 0), 1.9, Color("4a5a78"), 0.4)
	box(h, Vector3(0, HALL_H - 1.6, 0), Vector3(0.4, 0.5, 0.2), steel, false)
	box(h, Vector3(0, HALL_H - 1.1, 0), Vector3(0.03, 0.6, 0.03), steel, false)
	# blue plastic tubs and white fish boxes stacked with ice around the hall
	var tub := glow(Color(0.15, 0.4, 0.85), 0.05)
	var foam := glow(Color(0.92, 0.94, 0.95), 0.05)
	for p in [Vector3(-8.5, 0, -1.5), Vector3(8.5, 0, 1.5), Vector3(-2.5, 0, -6.5), Vector3(2.5, 0, 6.5)]:
		var tb := box(h, p + Vector3(0, 0.35, 0), Vector3(1.1, 0.7, 0.8), tub)
		if REAL:   # a crate of fish on ice over the same solid block
			tb.visible = false
			Props.place(h, "wet_market", "fishcrate", p, {"fit": Vector3(0.8, 0.74, 1.1), "yaw": 90.0, "metal": false, "shadow": false})
			continue
		box(h, p + Vector3(0, 0.72, 0), Vector3(1.0, 0.06, 0.7), ice, false)
	for p in [Vector3(-8.6, 0, 3.0), Vector3(8.6, 0, -3.0)]:
		for k in 3:
			var fm := box(h, p + Vector3(0, 0.25 + k * 0.5, 0), Vector3(1.0, 0.48, 0.7), foam)
			if REAL:
				fm.visible = false
		if REAL:
			Props.place(h, "wet_market", "foam", p, {"fit": Vector3(1.0, 1.5, 0.75), "metal": false, "shadow": false})
	for x in [-6.0, 0.0, 6.0]:
		lamp(h, Vector3(x, HALL_H - 0.8, 0), Color(1.0, 0.76, 0.48), 1.8, 11.0, x == 0.0)
		box(h, Vector3(x, HALL_H - 0.6, 0), Vector3(1.6, 0.1, 0.3), glow(Color(1.0, 0.8, 0.52), 2.0), false)
	# dried fish and squid hanging from the beams on hooks (looks only)
	var hung: Array = []
	for z in [-6.5, 6.5]:
		for x in range(-8, 9, 1):
			if REAL:
				hung.append([Vector3(x, HALL_H - 1.4, z), 0.62 if x % 2 else 0.5, Color(0.75, 0.42, 0.2) if x % 2 else Color(0.9, 0.62, 0.36), x * 0.7])
			box(h, Vector3(x, HALL_H - 0.9, z), Vector3(0.02, 0.5, 0.02), steel, false)
			if REAL:
				continue
			var dry := _fish(Vector3(x, HALL_H - 1.5, z), 0.5, Color("a86a3a") if x % 2 else Color("c89a6a"), 0.0, h, true)
			dry.rotation.z = PI / 2.0
	_hang_fish(h, hung)


## A corner shop: a single room you can run through (two shuttered doors) with
## stairs along its outer side up to a flat roof.
func _shop(sx: float, sz: float) -> void:
	var x0 := sx * 15.0
	var x1 := sx * 27.0
	var z0 := sz * 13.0
	var z1 := sz * 23.0
	var cx := (x0 + x1) / 2.0
	var cz := (z0 + z1) / 2.0
	var mat := plaster if sx * sz > 0 else plaster2
	# walls: inner-x face (toward a square) and inner-z face (toward an alley) have doors
	wall(self, Vector3(x0, 0, minf(z0, z1)), Vector3(x0, 0, maxf(z0, z1)), SHOP_H, 0.4, mat, 2.6, 3.0)
	wall(self, Vector3(minf(x0, x1), 0, z0), Vector3(maxf(x0, x1), 0, z0), SHOP_H, 0.4, mat, 2.6, 3.0)
	wall(self, Vector3(x1, 0, minf(z0, z1)), Vector3(x1, 0, maxf(z0, z1)), SHOP_H, 0.4, mat)
	wall(self, Vector3(minf(x0, x1), 0, z1), Vector3(maxf(x0, x1), 0, z1), SHOP_H, 0.4, mat)
	box(self, Vector3(cx, SHOP_H + 0.15, cz), Vector3(12.4, 0.3, 10.4), wood)
	# roof parapet, open on the side where the stairs arrive
	box(self, Vector3(cx, SHOP_H + 0.55, z0), Vector3(12.4, 0.5, 0.3), mat)
	box(self, Vector3(x1, SHOP_H + 0.55, cz), Vector3(0.3, 0.5, 10.4), mat)
	box(self, Vector3(x0, SHOP_H + 0.55, cz), Vector3(0.3, 0.5, 10.4), mat)
	box(self, Vector3(sx * 18.95, SHOP_H + 0.55, z1), Vector3(7.9, 0.5, 0.3), mat)
	# stairs along the outer z side, low end near the square
	if REAL:
		stairs(self, Vector3(sx * 13.8, 0, sz * 24.0), Vector3(sx * 23.0, SHOP_H, sz * 24.0), 1.8, wood, steel)
	else:
		wedge(self, Vector3(sx * 13.8, 0, sz * 24.0), Vector3(sx * 23.0, SHOP_H, sz * 24.0), 1.8, wood)
	box(self, Vector3(sx * 25.0, SHOP_H - 0.15, sz * 24.0), Vector3(4.2, 0.3, 1.8), wood)
	# shutters: NW and SE shops in group a, NE and SW in group b (opposite of the hall)
	var g := "b" if sx * sz > 0 else "a"
	_shutter(g, Vector3(x0, 0, cz), Vector3(0.25, 3.0, 2.6))
	_shutter(g, Vector3(cx, 0, z0), Vector3(2.6, 3.0, 0.25))
	# inside: a counter, shelves and a crate stack
	box(self, Vector3(cx + sx * 2.0, 0.5, cz + sz * 2.0), Vector3(4.0, 1.0, 1.0), wood)
	box(self, Vector3(x1 - sx * 0.6, 1.2, cz), Vector3(0.6, 2.4, 6.0), steel)
	box(self, Vector3(cx - sx * 3.0, 0.6, cz + sz * 3.2), Vector3(1.2, 1.2, 1.2), wood)
	lamp(self, Vector3(cx, SHOP_H - 0.6, cz), Color(1.0, 0.85, 0.6), 1.0, 8.0)
	# awning over the square-side door and a neon shop sign
	old_look.append(box(self, Vector3(x0 + sx * -0.9, 3.4, cz), Vector3(1.8, 0.1, 4.0), tarp_b if sx > 0 else tarp_r, false))
	awning_spots.append([Vector3(x0 + sx * -0.9, 3.4, cz), Vector3(1.8, 0.1, 4.0), -sx, sx > 0])
	box(self, Vector3(x0 - sx * 0.25, 3.7, cz + sz * 3.0), Vector3(0.1, 0.6, 2.0), glow([Color(1.0, 0.25, 0.35), Color(0.3, 1.0, 0.6)][int(sx > 0)], 3.0), false)


## Layout pass 2: a stacked-crate loading dock in the west alley, 2.2 m up with
## a ramp from the east, so the quiet west half has height like the cold store
## dock in the east (round 3 heatmap: the west alley was a dead zone).
func _west_dock() -> void:
	var d := box(self, Vector3(-23, 1.1, 3), Vector3(4, 2.2, 4), wood)
	if REAL and Props.scene("wet_market", "pallets") != null:
		d.visible = false
		Props.place(self, "wet_market", "pallets", Vector3(-23, 0, 3), {"fit": Vector3(4, 2.2, 4), "metal": false, "tint": Color(1.6, 1.4, 1.2)})
	wedge(self, Vector3(-17.5, 0, 4), Vector3(-21, 2.2, 4), 1.8, wood)
	box(self, Vector3(-24.6, 2.6, 3), Vector3(0.8, 0.8, 1.6), wood)   # a crate on top for cover


## Cold store (added for 6 players): an ice warehouse behind the east alley.
## A loading dock runs along the back wall with ramps at both ends, so there's
## a raised lane inside. Its two gates join the shutter swap: when one is shut
## the other is open, so the way in moves like the rest of the market.
func _cold_store() -> void:
	var x0 := MX + 1.0
	var cx := (x0 + CS_X) / 2.0
	var lx := CS_X - x0
	var cz := (CS_Z0 + CS_Z1) / 2.0
	var lz := CS_Z1 - CS_Z0
	var h := 6.0
	box(self, Vector3(cx, -0.5, cz), Vector3(lx + 1, 1, lz + 1), tiles)
	box(self, Vector3(cx, h / 2.0, CS_Z0), Vector3(lx + 1, h, 0.5), plaster2)
	box(self, Vector3(cx, h / 2.0, CS_Z1), Vector3(lx + 1, h, 0.5), plaster2)
	box(self, Vector3(CS_X, h / 2.0, cz), Vector3(0.5, h, lz), plaster2)
	box(self, Vector3(cx, h + 0.2, cz), Vector3(lx + 1.5, 0.4, lz + 1.0), steel)
	for i in COLD_GATES.size():
		var g: Array = COLD_GATES[i]
		_shutter("a" if i == 0 else "b", Vector3(MX + 0.5, 0, g[0]), Vector3(0.25, SHUT_H, g[1]))
	# loading dock along the back wall, ramps up at both ends
	var dx0 := 36.0
	box(self, Vector3((dx0 + CS_X) / 2.0, DOCK / 2.0, cz), Vector3(CS_X - dx0, DOCK, lz), wood)
	box(self, Vector3(dx0 + 0.05, DOCK + 0.05, cz), Vector3(0.1, 0.1, lz), PT.material(PT.hazard(), 1.0), false)
	for z in [-2.0, -12.0]:
		wedge(self, Vector3(32.4, 0, z), Vector3(dx0, DOCK, z), 2.4, steel)
	# ice blocks and fish crates on the dock and floor (cover)
	for p in [Vector3(38.0, DOCK, -7.0), Vector3(38.5, DOCK, 1.5), Vector3(37.5, DOCK, -13.0)]:
		old_look.append(box(self, p + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.2), ice))
	for p in [Vector3(33.0, 0, -6.5), Vector3(32.5, 0, 4.0), Vector3(34.0, 0, -9.5)]:
		for k in 2:
			var fb := box(self, p + Vector3(0, 0.25 + k * 0.5, 0), Vector3(1.0, 0.48, 0.7), steel)
			if REAL:
				fb.visible = false
		if REAL:
			Props.place(self, "wet_market", "foam", p, {"fit": Vector3(1.0, 1.0, 0.75), "metal": false})
	# a row of whole tuna hanging from the roof rail, all looking the same way
	box(self, Vector3(34.0, h - 0.3, cz), Vector3(0.15, 0.15, lz - 1.0), steel, false)
	var hung: Array = []
	for z in range(int(CS_Z0) + 3, int(CS_Z1) - 1, 2):
		box(self, Vector3(34.0, h - 0.8, z), Vector3(0.03, 0.9, 0.03), steel, false)
		if REAL:
			hung.append([Vector3(34.0, h - 1.75, z), 1.15, Color(0.36, 0.45, 0.6), PI / 2.0 + z * 0.13])
			continue
		var f := _fish(Vector3(34.0, h - 1.8, z), 1.0, Color("4a5a78"), 0.0, null, true)
		f.rotation.z = PI / 2.0
	_hang_fish(self, hung)
	for z in [-9.0, 2.0]:
		lamp(self, Vector3(cx, h - 0.8, z), Color(0.75, 0.9, 1.0), 1.4, 12.0)
		box(self, Vector3(cx, h - 0.1, z), Vector3(2.0, 0.08, 0.3), glow(Color(0.8, 0.92, 1.0), 2.0), false)


func _stall(p: Vector3, along_x: bool, tarp: Material) -> void:
	var size := Vector3(3.0, 0.9, 1.4) if along_x else Vector3(1.4, 0.9, 3.0)
	stall_spots.append([p, along_x, tarp == tarp_b])
	var counter := box(self, p + Vector3(0, 0.45, 0), size, wood)
	if REAL:   # a Meshy fish counter over the same solid block, under the same tarp
		counter.visible = false
		Props.place(self, "wet_market", "stall", p, {"fit": Vector3(3.0, 1.1, 1.4), "yaw": 0.0 if along_x else 90.0, "metal": false, "tint": Color(1.35, 1.3, 1.2)})
		old_look.append(box(self, p + Vector3(0, 2.6, 0), size + Vector3(0.6, -0.8, 0.6), tarp))
		for c in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1)]:
			box(self, p + Vector3(c.x * size.x / 2.0, 1.3, c.z * size.z / 2.0), Vector3(0.08, 2.6, 0.08), steel, false)
		return
	# a bed of crushed ice with fish laid out on it, and a price card (looks only)
	box(self, p + Vector3(0, 0.95, 0), size - Vector3(0.2, 0.8, 0.2), ice, false)
	var n := 6
	for i in n:
		var o := (float(i) / (n - 1) - 0.5) * (maxf(size.x, size.z) - 0.8)
		var at := p + (Vector3(o, 1.04, 0) if along_x else Vector3(0, 1.04, o))
		_fish(at, randf_range(0.6, 0.85), FISH_COLS[randi() % FISH_COLS.size()], (0.0 if along_x else PI / 2.0) + PI / 2.0 + randf_range(-0.3, 0.3))
	var card := p + (Vector3(0, 1.25, size.z / 2.0 - 0.05) if along_x else Vector3(size.x / 2.0 - 0.05, 1.25, 0))
	box(self, card, Vector3(0.22, 0.14, 0.02) if along_x else Vector3(0.02, 0.14, 0.22), glow(Color(1.0, 0.95, 0.7), 0.1), false)
	# tarp roof on poles: solid, so a jump off the counter bumps your head (Joe jumped
	# through them, 2026-12-21); too high to climb onto from the floor or the counter
	box(self, p + Vector3(0, 2.6, 0), size + Vector3(0.6, -0.8, 0.6), tarp)
	for c in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		box(self, p + Vector3(c.x * size.x / 2.0, 1.3, c.z * size.z / 2.0), Vector3(0.08, 2.6, 0.08), steel, false)


const FISH_COLS := [Color("c8d4dc"), Color("ff7a5a"), Color("8ab0d0"), Color("ffb040"), Color("e8e0c8"), Color("e04a4a"), Color("70c0a0")]
var swimmers: Array = []   # [Node3D, tank centre, radius, speed, phase]


## A fish (looks only): a squashed oval body with a tail fin, lying at `at`.
func _fish(at: Vector3, length: float, col: Color, yaw: float, parent: Node3D = null, upright := false) -> Node3D:
	var f := Node3D.new()
	f.position = at
	f.rotation.y = yaw
	if upright:
		f.rotation.z = 0.0
	(parent if parent else self).add_child(f)
	if REAL:
		var mi := MeshInstance3D.new()
		mi.mesh = _fish_mesh()
		mi.scale = Vector3(length, length, length) if upright else Vector3(length, length * 0.8, length)
		if not upright:
			mi.rotation.x = PI / 2.0   # lying on its side
		mi.material_override = _fish_mat(col)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(mi)
		return f
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.15
	m.roughness = 0.3
	var body := CSGSphere3D.new()
	body.radius = 0.5
	body.radial_segments = 10
	body.rings = 6
	body.scale = Vector3(length, length * 0.32, length * (0.12 if not upright else 0.12))
	if not upright:
		body.scale = Vector3(length, length * 0.18, length * 0.36)
	body.material = m
	f.add_child(body)
	var tail := CSGBox3D.new()
	tail.size = Vector3(length * 0.25, 0.02, length * 0.3) if not upright else Vector3(length * 0.25, length * 0.3, 0.02)
	tail.position = Vector3(-length * 0.6, 0, 0)
	tail.rotation.y = 0.0
	tail.material = m
	f.add_child(tail)
	var eye := CSGSphere3D.new()
	eye.radius = length * 0.04
	eye.position = Vector3(length * 0.38, length * 0.04 if not upright else length * 0.05, 0)
	eye.material = glow(Color(0.05, 0.05, 0.05), 0.0)
	f.add_child(eye)
	return f


static var _fish_shape: ArrayMesh
static var _fish_mats := {}


func _fish_mat(col: Color) -> StandardMaterial3D:
	if not _fish_mats.has(col):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = col
		m.metallic = 0.25
		m.roughness = 0.32
		m.cull_mode = BaseMaterial3D.CULL_DISABLED   # the fins are single sheets
		m.emission_enabled = true   # so the live ones read through the water
		m.emission = col
		m.emission_energy_multiplier = 0.4
		_fish_mats[col] = m
	return _fish_mats[col]


## A fish 1 m long, nose to +x, belly down: a lofted body with dark back and pale belly,
## fins, a forked tail and eyes. Tinted by its material.
static func _fish_mesh() -> ArrayMesh:
	if _fish_shape != null:
		return _fish_shape
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [x, half height, half width, middle height]
	var ribs := [[0.5, 0.012, 0.01, -0.01], [0.46, 0.05, 0.032, -0.005], [0.38, 0.095, 0.058, 0.0], [0.24, 0.14, 0.075, 0.0], [0.08, 0.15, 0.075, 0.0],
		[-0.1, 0.115, 0.058, 0.0], [-0.24, 0.065, 0.033, 0.005], [-0.34, 0.032, 0.015, 0.01], [-0.38, 0.035, 0.008, 0.01]]
	const N := 12
	for i in ribs.size() - 1:
		for k in N:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var r: Array = ribs[i + q[0]]
				var a := TAU * float(k + q[1]) / N
				var up := sin(a)
				st.set_smooth_group(0)
				var shade := lerpf(0.95, 1.3, clampf(-up, 0.0, 1.0)) if up < 0.25 else lerpf(0.95, 0.3, clampf((up - 0.25) * 2.0, 0.0, 1.0))
				if i == 1 and absf(up) < 0.8:
					shade *= 0.8   # gill
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(Vector3(r[0], r[3] + up * r[1], cos(a) * r[2]))
	st.set_smooth_group(-1)
	var fin := Color(0.6, 0.55, 0.55)
	for t in [[Vector3(-0.36, 0.03, 0), Vector3(-0.56, 0.17, 0), Vector3(-0.47, 0.01, 0)], [Vector3(-0.36, -0.01, 0), Vector3(-0.47, 0.01, 0), Vector3(-0.56, -0.15, 0)],
			[Vector3(0.2, 0.13, 0), Vector3(0.04, 0.24, 0), Vector3(-0.12, 0.1, 0)], [Vector3(0.0, -0.13, 0), Vector3(-0.1, -0.21, 0), Vector3(-0.16, -0.09, 0)],
			[Vector3(0.22, -0.03, 0.07), Vector3(0.08, -0.12, 0.13), Vector3(0.1, -0.03, 0.075)], [Vector3(0.22, -0.03, -0.07), Vector3(0.1, -0.03, -0.075), Vector3(0.08, -0.12, -0.13)]]:
		for v in t:
			st.set_color(fin)
			st.add_vertex(v)
	for s in [-1.0, 1.0]:   # eyes: a pale ring and a dark middle
		for e in [[0.026, 0.05, Color(1.5, 1.4, 1.1)], [0.016, 0.054, Color(0.02, 0.02, 0.02)]]:
			for k in 8:
				var a0 := TAU * k / 8.0
				var a1 := TAU * (k + 1) / 8.0
				for c in [Vector2.ZERO, Vector2(cos(a0), sin(a0)), Vector2(cos(a1), sin(a1))] if s < 0.0 else [Vector2.ZERO, Vector2(cos(a1), sin(a1)), Vector2(cos(a0), sin(a0))]:
					st.set_color(e[2])
					st.add_vertex(Vector3(0.39 + c.x * e[0], 0.03 + c.y * e[0], s * e[1]))
	st.generate_normals()
	_fish_shape = st.commit()
	return _fish_shape


## Rows of whole fish hung nose up, drawn together. rows: [middle, length, colour, turn].
func _hang_fish(parent: Node3D, rows: Array) -> void:
	if rows.is_empty() or DisplayServer.get_name() == "headless":
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _fish_mesh()
	mm.instance_count = rows.size()
	for i in rows.size():
		var r: Array = rows[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r[3]) * Basis(Vector3.BACK, PI / 2.0) * Basis.from_scale(Vector3.ONE * r[1]), r[0]))
		mm.set_instance_color(i, r[2])
	var mi := MultiMeshInstance3D.new()
	mi.name = "HungFish"
	mi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.2
	m.roughness = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## A glass tank of live fish that swim in slow loops.
func _tank(c: Vector3, size: Vector3, n := 4) -> void:
	old_look.append(box(self, c + Vector3(0, size.y / 2.0, 0), size, water))
	tank_spots.append([c, size])
	box(self, c + Vector3(0, -0.05, 0), Vector3(size.x + 0.1, 0.1, size.z + 0.1), steel, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c.x * 31.0 + c.z * 17.0)
	for i in n:
		var f := _fish(Vector3.ZERO, rng.randf_range(0.35, 0.55), FISH_COLS[rng.randi() % FISH_COLS.size()], 0.0, null, true)
		swimmers.append([f, c + Vector3(0, size.y * rng.randf_range(0.3, 0.7), 0), Vector2(size.x * 0.35, size.z * 0.3), rng.randf_range(0.4, 0.9) * (1.0 if i % 2 else -1.0), rng.randf() * TAU])


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for s in swimmers:
		var a: float = s[4] + t * s[3]
		var r: Vector2 = s[2]
		var f: Node3D = s[0]
		var c: Vector3 = s[1]
		f.position = c + Vector3(cos(a) * r.x, sin(a * 2.3) * 0.05, sin(a) * r.y)
		f.rotation.y = -a - (PI / 2.0 if s[3] > 0 else -PI / 2.0)


func _stalls() -> void:
	# north and south squares: two staggered rows of stalls
	for sz in [-1.0, 1.0]:
		for x in [-9.0, -2.0, 5.0]:
			_stall(Vector3(x * sz, 0, sz * 13.5), true, tarp_r)
		for x in [-5.5, 1.5, 8.5]:
			_stall(Vector3(x * sz, 0, sz * 19.5), true, tarp_b)
		for p in [Vector3(-12, 0, sz * 22.5), Vector3(11.5, 0, sz * 16.5)]:
			var wb := box(self, p + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0), wood)
			if REAL:
				wb.visible = false
				Props.place(self, "wet_market", "foam", p, {"fit": Vector3(1.0, 1.0, 1.0), "yaw": p.x * 20.0, "metal": false})
	# east and west alleys: stalls along both sides, a cart in the middle
	for sx in [-1.0, 1.0]:
		for z in [-7.0, 0.0, 7.0]:
			_stall(Vector3(sx * 17.0, 0, z), false, tarp_b if z == 0.0 else tarp_r)
		for z in [-4.0, 4.0]:
			_stall(Vector3(sx * 26.5, 0, z), false, tarp_r)
		var cart := box(self, Vector3(sx * 22.0, 0.55, sx * 3.0), Vector3(1.4, 1.1, 2.2), wood)  # hand cart
		if REAL:
			cart.visible = false
			if sx < 0.0:   # round 3: a noodle cart with its steaming pot, over the same solid cart
				Props.place(self, "wet_market", "noodlecart", Vector3(sx * 22.0, 0, sx * 3.0), {"fit": Vector3(2.2, 2.3, 1.4), "yaw": 90.0, "metal": false, "tint": Color(1.5, 1.35, 1.2)})
			else:
				Props.place(self, "wet_market", "cart", Vector3(sx * 22.0, 0, sx * 3.0), {"fit": Vector3(2.2, 1.15, 1.4), "yaw": 90.0 * sx})
		for p in [Vector3(sx * 24.0, 0, -10.0), Vector3(sx * 20.5, 0, 10.5)]:
			var fb := box(self, p + Vector3(0, 0.4, 0), Vector3(1.6, 0.8, 1.0), steel)  # polystyrene fish boxes
			if REAL:
				fb.visible = false
				Props.place(self, "wet_market", "foam", p, {"fit": Vector3(1.6, 0.85, 1.0), "metal": false})
		_tank(Vector3(sx * 27.6, 1.2, sx * -9.0), Vector3(0.9, 1.4, 2.4), 3)  # live tanks against the alley walls
		_tank(Vector3(sx * 27.6, 1.2, sx * 9.5), Vector3(0.9, 1.4, 2.4), 3)
		for z in [-12.0, 12.0]:  # crates of fish on ice
			var fc := box(self, Vector3(sx * 22.5, 0.3, z), Vector3(1.2, 0.6, 0.8), wood)
			if REAL:
				fc.visible = false
				# round 3: crabs and lobsters on ice on the east side
				Props.place(self, "wet_market", "crabcrates" if sx > 0.0 else "fishcrate", Vector3(sx * 22.5, 0, z), {"fit": Vector3(1.2, 0.65, 0.8), "metal": false})
				continue
			box(self, Vector3(sx * 22.5, 0.62, z), Vector3(1.1, 0.05, 0.7), ice, false)
			for k in 3:
				_fish(Vector3(sx * 22.5 + (k - 1) * 0.3, 0.68, z), 0.5, FISH_COLS[k + 2], PI / 2.0)


func _lanterns() -> void:
	# strings of red lanterns across the squares and alleys
	var lines := [[Vector3(-27, 6.5, -16), Vector3(27, 6.5, -16)], [Vector3(-27, 6.5, 16), Vector3(27, 6.5, 16)],
			[Vector3(-20, 6, -12), Vector3(-20, 6, 12)], [Vector3(20, 6, -12), Vector3(20, 6, 12)]]
	for l in lines:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var n := int(a.distance_to(b) / 3.0)
		for i in n + 1:
			var p := a.lerp(b, float(i) / n) + Vector3(0, -0.6 * sin(PI * float(i) / n), 0)
			if REAL:   # Meshy paper lanterns, still glowing and swaying in brightness
				var ln := Props.place(self, "wet_market", "lantern", p - Vector3(0, 0.3, 0), {"height": 0.75, "shadow": false})
				if ln != null:
					lantern_nodes.append(ln)
				for gm in Props.glow(ln, Color(0.45, 0.1, 0.04), 1.0):
					if gm is StandardMaterial3D:
						lantern_mats.append(gm)
				continue
			var m := glow(Color(1.0, 0.18, 0.1), 2.5)
			lantern_mats.append(m)
			box(self, p, Vector3(0.45, 0.55, 0.45), m, false)
		for t in [0.25, 0.75]:
			lamp(self, a.lerp(b, t) + Vector3(0, -1.0, 0), Color(1.0, 0.4, 0.25), 1.4, 14.0)
	for p in [Vector3(-HALL_X - 1, 4.6, -HALL_Z - 1), Vector3(HALL_X + 1, 4.6, HALL_Z + 1)]:
		var w := lamp(self, p, Color(1.0, 0.75, 0.1), 0.0, 18.0)
		warn_lights.append(w)


# ---------------------------------------------------------------- shutter swap twist

func _on_phase(state: String, frac: float, _delta: float) -> void:
	var a_shut := 1.0
	match state:
		"a_shut": a_shut = 1.0
		"swap_to_b": a_shut = 1.0 - frac
		"b_shut": a_shut = 0.0
		"swap_to_a": a_shut = frac
	for g in ["a", "b"]:
		var shut := a_shut if g == "a" else 1.0 - a_shut
		for s in groups[g]:
			var b: CSGBox3D = s[0]
			var h := lerpf(0.3, float(s[2]), shut)
			b.size.y = h
			b.position.y = float(s[1]) - h / 2.0
	# amber warning lights for the last 4 s before a swap
	var warn := (state == "a_shut" or state == "b_shut") and frac > 0.86
	var on := warn and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
	for w in warn_lights:
		w.light_energy = 3.0 if on or state.begins_with("swap") else 0.0
	var sway := 2.5 + 0.4 * sin(Time.get_ticks_msec() * 0.002)
	for m in lantern_mats:
		m.emission_energy_multiplier = sway


# ---------------------------------------------------------------- bot pathfinding

## Bots (bot_nav.gd) bake one navmesh per shutter set, so they never plan a
## route through a shut shutter. "a" = group a shut (b open), "b" = the reverse.
func bot_nav_variants() -> Array:
	return ["a", "b"]


func bot_nav_variant() -> String:
	if phases.is_empty():
		return "a"
	var frac := clampf(_ph_t / float(phases[_ph][1]), 0.0, 1.0)
	match str(phases[_ph][0]):
		"b_shut":
			return "b"
		"swap_to_b":
			return "a" if frac < 0.5 else "b"
		"swap_to_a":
			return "b" if frac < 0.5 else "a"
	return "a"


## For the bake only: shutters stop counting as solid, and invisible full-height
## blocks stand in for the shut set. Returns the blocks, for bot_nav_end.
func bot_nav_begin(v: String) -> Array:
	var tmp: Array = []
	for g in groups.keys():
		for s in groups[g]:
			(s[0] as CSGBox3D).use_collision = false
	for s in groups[v]:
		var b: CSGBox3D = s[0]
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(b.size.x, float(s[2]), b.size.z)
		shape.shape = bs
		body.add_child(shape)
		add_child(body)
		body.global_position = Vector3(b.global_position.x, to_global(Vector3(0, float(s[1]) - float(s[2]) / 2.0, 0)).y, b.global_position.z)
		tmp.append(body)
	return tmp


func bot_nav_end(tmp: Array) -> void:
	for n in tmp:
		(n as Node).free()
	for g in groups.keys():
		for s in groups[g]:
			(s[0] as CSGBox3D).use_collision = true


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(28.0, 0.0, 23.5)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(13.0, 0.0, 23.5)],  # 6-player spot
		["HallPower", "power", "close", Vector3(-16, 0, 2.0)],  # layout pass 1: pulls fights into the quiet west square
		["Hall", "standard", "close", Vector3(0, 0, 2.0)],
		["RoofPower", "power", "long", Vector3(21, SHOP_H, -18)],
		["NWRoof", "standard", "long", Vector3(-21, SHOP_H, -18)],
		["SERoof", "heavy", "long", Vector3(21, SHOP_H, 18)],
		["SWShop", "heavy", "close", Vector3(-21, 0, 17)],
		["NorthSquare", "standard", "any", Vector3(0, 0, -16.5)],
		["SouthSquare", "standard", "any", Vector3(0, 0, 16.5)],
		["WestAlley", "standard", "close", Vector3(-22, 0, -3.5)],
		["EastAlley", "heavy", "close", Vector3(22, 0, 3.5)],
		["ColdStore", "heavy", "long", Vector3(38.0, DOCK, -4.0)],   # cold store dock
		["Dock", "standard", "close", Vector3(31.5, 0, -6.0)],      # cold store floor
	], [
		["Overshield", "any", Vector3(-21, SHOP_H, 18)],
		["Camo", "camo", Vector3(21, 0, -17)],
		["SpeedBoost", "any", Vector3(-12, 0, 0)],
		["DamageBoost", "any", Vector3(12, 0, 0)],
		["Grenades", "nade", Vector3(-12, 0, -22)],
	])


func _spawns() -> void:
	# Spawn fix (2026-12-21, bot test round 5): (25.5, -10.5) and (13, -6) sat in the east fights,
	# and (28, -24.5) below was spawn-camped (half the fighters there died within 10 s).
	for p in [Vector3(-25.5, 0.2, -10.5), Vector3(-25, 0.2, 10),   # (25.5, 10.5) dropped too: 12 deaths beside it in the re-test
			Vector3(-6, 0.2, -23), Vector3(6, 0.2, 23), Vector3(-13, 0.2, 6),
			Vector3(-20, 0.2, -20), Vector3(-18, 0.2, 20), Vector3(-22, 0.2, 0)]:   # last three: the quieter west
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for wing in [Vector3(32.5, 0.2, -13.0), Vector3(38.5, DOCK + 0.2, 4.5)]:   # cold store
		spawn(wing)
	for extra in [Vector3(13.0, 0.2, -24.5), Vector3(-12.5, 0.2, 23.5)]:   # (-11, -8) dropped 2026-12-21: by the hall's west door fights
		spawn(extra)


## Round 2 (loading art): stacked fish crates, buckets, pallets and stools, wet floors,
## litter and grime. Looks only; players pass through.
func _clutter() -> void:
	_roof()
	var c := Clutter.new()
	c.seed_ = 23
	c.area = Rect2(-MX + 1, -MZ + 1, MX * 2 + 10, MZ * 2 - 2)
	c.props = [
		["wet_market", "crates", 14, {"height": 1.5}, "wall"],
		["wet_market", "buckets", 10, {"height": 0.5}, "wall"],
		["wet_market", "pallets", 6, {"height": 1.1, "metal": false, "tint": Color(1.6, 1.4, 1.2)}, "wall"],
		["wet_market", "stools", 8, {"height": 0.55}, "floor"],
		["wet_market", "fishcrate", 8, {"height": 0.45}, "wall"],
		["wet_market", "fishrack", 4, {"height": 2.0, "metal": false, "tint": Color(1.35, 1.4, 1.5)}, "wall"],
	]
	c.decals = [
		["puddle", 26, 1.5, 3.0, {"alpha": 0.55}],
		["grime", 26, 1.2, 2.6, {"alpha": 0.55}],
		["leaves", 14, 1.2, 2.2, {"alpha": 0.8}],
		["papers", 6, 0.8, 1.4, {"alpha": 0.7}],
	]
	c.wall_decals = [["mould", 14, 1.2, 2.4, {"alpha": 0.55, "height": 0.7}], ["water", 10, 1.4, 2.6, {"alpha": 0.4, "height": 2.4}],
		["soot", 6, 1.4, 2.4, {"alpha": 0.4, "height": 3.0}]]
	add_child(c)
	# round 3: steam off the cooking stalls and fish boilers, drips from the skylights,
	# lanterns swinging in the draught, a wok sizzling, the roof creaking
	var fx := LifeFx.new()
	add_child(fx)
	for ln in lantern_nodes:
		fx.sway(ln, 5.0, 1.0)
	for p in [Vector3(-6, 1.0, -4.5), Vector3(6, 1.0, 4.5), Vector3(-22, 1.5, 3.0), Vector3(22, 1.2, 6)]:
		fx.steam(p, 0.9)
	fx.sound("sizzle", Vector3(-22, 1.2, 3.0), -4.0, 10.0)
	for p in [Vector3(-9, 12.5, -14), Vector3(13, 12.5, 0), Vector3(-17, 12.5, 14), Vector3(5, 12.5, -14), Vector3(-3, 12.5, 14)]:
		fx.drips(p, 12.5, true)
	for p in [Vector3(-21, 8.0, -8), Vector3(21, 8.0, 8), Vector3(-9, 8.0, 8), Vector3(9, 8.0, -8)]:
		fx.sound("hum", p, -6.0, 9.0)
	fx.sound("creak", Vector3(0, 11.0, 0), 0.0, 30.0)


## Round 2 (loading art): the market is a covered hall. A steel truss roof high over
## the whole square with skylight strips; the sun comes through them in shafts.
## Looks only: it sits above anything you can reach, and nothing collides with it.
func _roof() -> void:
	const Y := 12.6
	var roof := RM.surface("wet_market", "steel", 3.0, {"grime": 0.9, "tint": Color(0.5, 0.48, 0.46)})
	var sky_glass := glass_mat(Color(0.85, 0.85, 0.8, 0.35))
	sky_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	# clerestory band from the facade tops up to the roof
	for s in [-1.0, 1.0]:
		box(self, Vector3(0, (10.0 + Y) / 2.0, s * (MZ + 0.5)), Vector3(MX * 2 + 2, Y - 10.0, 1), plaster2, false)
		box(self, Vector3(s * (MX + 0.5), (10.0 + Y) / 2.0, 0), Vector3(1, Y - 10.0, MZ * 2 + 2), plaster, false)
	# roof deck, broken by three skylight strips running east-west
	var cuts := [[-MZ - 1.0, -16.0], [-12.0, -2.0], [2.0, 12.0], [16.0, MZ + 1.0]]
	for c in cuts:
		box(self, Vector3(0, Y + 0.15, (c[0] + c[1]) / 2.0), Vector3(MX * 2 + 2, 0.3, c[1] - c[0]), roof, false)
	for z in [-14.0, 0.0, 14.0]:
		box(self, Vector3(0, Y + 0.6, z), Vector3(MX * 2 + 2, 0.04, 4.0), sky_glass, false)
		for x in range(-28, 29, 2):   # glazing bars
			box(self, Vector3(x, Y + 0.6, z), Vector3(0.06, 0.08, 4.0), roof, false)
		for s in [-1.0, 1.0]:   # skylight upstands
			box(self, Vector3(0, Y + 0.35, z + s * 2.0), Vector3(MX * 2 + 2, 0.5, 0.1), roof, false)
	# steel trusses spanning north-south every 6 m
	for x in range(-27, 28, 6):
		box(self, Vector3(x, Y - 1.6, 0), Vector3(0.22, 0.28, MZ * 2), roof, false)   # bottom chord
		box(self, Vector3(x, Y - 0.1, 0), Vector3(0.22, 0.24, MZ * 2), roof, false)   # top chord
		var z := -MZ + 0.5
		var up := true
		while z < MZ - 0.5:
			box(self, Vector3(x, Y - 0.85, z), Vector3(0.12, 1.5, 0.12), roof, false)
			var d := box(self, Vector3(x, Y - 0.85, z + 1.25), Vector3(0.1, 2.0, 0.1), roof, false)
			d.rotation.x = (0.86 if up else -0.86)
			up = not up
			z += 2.5
	# purlins along the roof between trusses
	for z in range(-24, 25, 4):
		box(self, Vector3(0, Y - 0.05, z), Vector3(MX * 2, 0.14, 0.14), roof, false)
	# hanging industrial lamps under the trusses, dim and warm
	for x in [-21.0, -9.0, 9.0, 21.0]:
		for z in [-8.0, 8.0]:
			box(self, Vector3(x, Y - 3.0, z), Vector3(0.03, 3.0, 0.03), roof, false)
			box(self, Vector3(x, Y - 4.55, z), Vector3(0.6, 0.12, 0.6), roof, false)
			lamp(self, Vector3(x, Y - 4.8, z), Color(1.0, 0.8, 0.55), 0.9, 12.0)
