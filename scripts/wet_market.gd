extends "res://scripts/art/map_kit.gd"
## Chinese wet market: "Lantern Market". A covered fish hall in the middle,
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

const MX := 29.0     # market boundary
const MZ := 25.0
const HALL_X := 10.0
const HALL_Z := 8.0
const HALL_H := 6.0
const SHOP_H := 4.0
const SHUT_H := 3.6

const BOT_ROUTES := {
	"north square": [Vector3(-12, 0, -18), Vector3(12, 0, -18)],
	"south square": [Vector3(12, 0, 18), Vector3(-12, 0, 18)],
	"hall n-s": [Vector3(0, 0, -12), Vector3(0, 0, 12)],
	"hall e-w": [Vector3(-13, 0, 0), Vector3(13, 0, 0)],
	"NW roof": [Vector3(-13.5, 0, -24), Vector3(-23, SHOP_H, -24), Vector3(-21, SHOP_H, -18)],
	"SE roof": [Vector3(13.5, 0, 24), Vector3(23, SHOP_H, 24), Vector3(21, SHOP_H, 18)],
	"west alley": [Vector3(-22, 0, -9), Vector3(-22, 0, 9)],
	"east alley": [Vector3(22, 0, 9), Vector3(22, 0, -9)],
}

var look_views := [
	[Vector3(-12, 1.7, -22), Vector3(4, 2, -10)],            # north square, stalls and the hall
	[Vector3(-9, 1.7, 0.5), Vector3(8, 1.2, -2)],              # inside the fish hall
	[Vector3(-21, SHOP_H + 1.7, -16), Vector3(0, 1, 0)],     # from the NW shop roof
	[Vector3(-22, 1.7, -11), Vector3(-22, 1.5, 11)],         # down the west alley
	[Vector3(14, 1.7, 23), Vector3(-6, 3, 12)],              # south square at the lanterns
	[Vector3(-12.5, 1.7, 0), Vector3(12, 1.5, 0)],           # hall east-west (doors swap)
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
var groups := {"a": [], "b": []}   # shutters: [CSGBox3D, top_y, full height]
var lantern_mats: Array[StandardMaterial3D] = []
var warn_lights: Array[OmniLight3D] = []
var env: Environment


func _ready() -> void:
	tiles = PT.material(PT.blocks([Color("5a5e5c"), Color("646866"), Color("6e7270")], Color("323634"), 111), 1.5)
	plaster = PT.material(PT.plaster([Color("c8b48a"), Color("d2be94"), Color("bca880")], Color("7a6a4a"), 112), 2.5)
	plaster2 = PT.material(PT.plaster([Color("8ab0a4"), Color("94baae"), Color("7ea498")], Color("4a6a60"), 113), 2.5)
	wood = PT.material(PT.planks([Color("6a4a2e"), Color("744f32"), Color("7e5838")], Color("3a2a18"), 114), 1.2)
	tarp_r = PT.material(PT.planks([Color("a8302a"), Color("b2362e"), Color("9c2c26")], Color("6a1a16"), 115), 2.0)
	tarp_b = PT.material(PT.planks([Color("2a5a9a"), Color("3064a4"), Color("265290")], Color("163a6a"), 116), 2.0)
	steel = PT.material(PT.metal([Color("6a6e72"), Color("74787c")], Color("3a3c3e"), 117), 1.5)
	shutter_m = PT.material(PT.planks([Color("8a8e90"), Color("94989a"), Color("7e8284")], Color("4a4e50"), 118), 0.6)
	water = StandardMaterial3D.new()
	water.albedo_color = Color(0.3, 0.6, 0.75, 0.45)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.emission_enabled = true
	water.emission = Color(0.1, 0.35, 0.5)
	_environment()
	_ground()
	_hall()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_shop(sx, sz)
	_stalls()
	_lanterns()
	_pickups()
	_spawns()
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
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, 20, 0)
	moon.light_color = Color(0.6, 0.65, 0.9)
	moon.light_energy = 0.5
	moon.shadow_enabled = true
	add_child(moon)


func _ground() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(MX * 2 + 2, 1, MZ * 2 + 2), tiles)
	# shiny puddles
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.15, 0.15, 0.18, 0.6)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.02
	wet.metallic_specular = 1.0
	for p in [Vector3(-6, 0, -14), Vector3(8, 0, 17), Vector3(-20, 0, 4), Vector3(21, 0, -6), Vector3(3, 0, 11)]:
		box(self, p + Vector3(0, 0.01, 0), Vector3(3.0, 0.02, 2.0), wet, false)
	# tall building facades all round the edge, with neon signs
	var rng := RandomNumberGenerator.new()
	rng.seed = 1188
	for s in [-1.0, 1.0]:
		box(self, Vector3(0, 5, s * (MZ + 0.5)), Vector3(MX * 2 + 2, 10, 1), plaster if s < 0 else plaster2)
		box(self, Vector3(s * (MX + 0.5), 5, 0), Vector3(1, 10, MZ * 2 + 2), plaster2 if s < 0 else plaster)
	for i in 14:
		var col: Color = [Color(1.0, 0.2, 0.3), Color(0.2, 1.0, 0.6), Color(1.0, 0.8, 0.2), Color(0.3, 0.6, 1.0)][i % 4]
		var m := glow(col, 3.0)
		var along := rng.randf_range(-24, 24)
		var side := i % 4
		var y := rng.randf_range(5.0, 8.0)
		var w := rng.randf_range(1.2, 3.0)
		var h := rng.randf_range(0.5, 1.4)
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
	box(h, Vector3(0, HALL_H + 0.2, 0), Vector3(HALL_X * 2 + 1.5, 0.4, HALL_Z * 2 + 1.5), tarp_r)
	box(h, Vector3(0, HALL_H + 0.9, 0), Vector3(HALL_X * 2 - 2, 1.0, HALL_Z * 2 - 6), tarp_r)
	# shutters: group a = north and south doors, group b = east and west doors
	for s in [-1.0, 1.0]:
		_shutter("a", Vector3(0, 0, s * HALL_Z), Vector3(6.0, SHUT_H, 0.25))
		_shutter("b", Vector3(s * HALL_X, 0, 0), Vector3(0.25, SHUT_H, 6.0))
	# fish tanks (glass blocks bullets here) and counters in two rows
	for x in [-6.0, 6.0]:
		for z in [-4.5, 4.5]:
			box(h, Vector3(x, 0.45, z), Vector3(4.0, 0.9, 1.4), steel)
			box(h, Vector3(x, 1.3, z), Vector3(3.8, 0.8, 1.2), water)
	box(h, Vector3(0, 0.5, 0), Vector3(2.0, 1.0, 2.0), wood)  # chopping block island
	for x in [-6.0, 0.0, 6.0]:
		lamp(h, Vector3(x, HALL_H - 0.8, 0), Color(0.9, 1.0, 0.95), 1.3, 10.0, x == 0.0)
		box(h, Vector3(x, HALL_H - 0.6, 0), Vector3(1.6, 0.1, 0.3), glow(Color(0.9, 1.0, 0.95), 2.0), false)
	# hanging goods along the beams (looks only)
	for x in range(-8, 9, 2):
		box(h, Vector3(x, HALL_H - 1.4, -6.5), Vector3(0.3, 0.7, 0.2), PT.material(PT.sand([Color("a85a2a"), Color("b8682e")], 119), 0.5), false)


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
	box(self, Vector3(x0 + sx * -0.9, 3.4, cz), Vector3(1.8, 0.1, 4.0), tarp_b if sx > 0 else tarp_r, false)
	box(self, Vector3(x0 - sx * 0.25, 3.7, cz + sz * 3.0), Vector3(0.1, 0.6, 2.0), glow([Color(1.0, 0.25, 0.35), Color(0.3, 1.0, 0.6)][int(sx > 0)], 3.0), false)


func _stall(p: Vector3, along_x: bool, tarp: Material) -> void:
	var size := Vector3(3.0, 0.9, 1.4) if along_x else Vector3(1.4, 0.9, 3.0)
	box(self, p + Vector3(0, 0.45, 0), size, wood)
	# produce on top (looks only)
	var cols := [Color(0.9, 0.3, 0.2), Color(0.95, 0.75, 0.2), Color(0.4, 0.75, 0.3), Color(0.9, 0.55, 0.2)]
	for i in 3:
		var o := (i - 1) * 0.9
		var off := Vector3(o, 0.98, 0) if along_x else Vector3(0, 0.98, o)
		box(self, p + off, Vector3(0.7, 0.16, 0.7), glow(cols[(int(p.x + p.z) + i) % 4], 0.15), false)
	# tarp roof on poles (looks only, it's above head height)
	box(self, p + Vector3(0, 2.6, 0), size + Vector3(0.6, -0.8, 0.6), tarp, false)
	for c in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		box(self, p + Vector3(c.x * size.x / 2.0, 1.3, c.z * size.z / 2.0), Vector3(0.08, 2.6, 0.08), steel, false)


func _stalls() -> void:
	# north and south squares: two staggered rows of stalls
	for sz in [-1.0, 1.0]:
		for x in [-9.0, -2.0, 5.0]:
			_stall(Vector3(x * sz, 0, sz * 13.5), true, tarp_r)
		for x in [-5.5, 1.5, 8.5]:
			_stall(Vector3(x * sz, 0, sz * 19.5), true, tarp_b)
		for p in [Vector3(-12, 0, sz * 22.5), Vector3(11.5, 0, sz * 16.5)]:
			box(self, p + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0), wood)
	# east and west alleys: stalls along both sides, a cart in the middle
	for sx in [-1.0, 1.0]:
		for z in [-7.0, 0.0, 7.0]:
			_stall(Vector3(sx * 17.0, 0, z), false, tarp_b if z == 0.0 else tarp_r)
		for z in [-4.0, 4.0]:
			_stall(Vector3(sx * 26.5, 0, z), false, tarp_r)
		box(self, Vector3(sx * 22.0, 0.55, sx * 3.0), Vector3(1.4, 1.1, 2.2), wood)  # hand cart
		for p in [Vector3(sx * 24.0, 0, -10.0), Vector3(sx * 20.5, 0, 10.5)]:
			box(self, p + Vector3(0, 0.4, 0), Vector3(1.6, 0.8, 1.0), steel)  # polystyrene fish boxes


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


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["HallPower", "power", "close", Vector3(0, 0, 2.0)],
		["RoofPower", "power", "long", Vector3(21, SHOP_H, -18)],
		["NWRoof", "standard", "long", Vector3(-21, SHOP_H, -18)],
		["SERoof", "heavy", "long", Vector3(21, SHOP_H, 18)],
		["SWShop", "heavy", "close", Vector3(-21, 0, 17)],
		["NorthSquare", "standard", "any", Vector3(0, 0, -16.5)],
		["SouthSquare", "standard", "any", Vector3(0, 0, 16.5)],
		["WestAlley", "standard", "close", Vector3(-22, 0, -3.5)],
		["EastAlley", "heavy", "close", Vector3(22, 0, 3.5)],
	], [
		["Overshield", "any", Vector3(-21, SHOP_H, 18)],
		["Camo", "camo", Vector3(21, 0, -17)],
		["SpeedBoost", "any", Vector3(-12, 0, 0)],
		["DamageBoost", "any", Vector3(12, 0, 0)],
		["Grenades", "nade", Vector3(-12, 0, -22)],
	])


func _spawns() -> void:
	for p in [Vector3(-25, 0.2, -10), Vector3(25, 0.2, 10), Vector3(-25, 0.2, 10), Vector3(25, 0.2, -10),
			Vector3(-6, 0.2, -23), Vector3(6, 0.2, 23), Vector3(-13, 0.2, 6), Vector3(13, 0.2, -6)]:
		spawn(p)
