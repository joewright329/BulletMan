extends "res://scripts/art/map_kit.gd"
## Antarctica: "Polar Outpost". A red research station on the ice: a two-floor
## lab in the middle, joined to two huts by enclosed corridors, a garage and a
## radar tower across a deep ice crevasse to the north, and an open frozen lake
## to the south.
## Identity: inside vs outside. Warm, tight corridors through the middle; wide
## open snow and lake around it for long shots; the crevasse is a sunken lane
## under two ice bridges.
## Twist (movement never changes): a blizzard every ~80 s. During the 22 s
## whiteout you can barely see, and anyone caught in the open slowly freezes
## (damage) unless they're indoors, down in the crevasse or next to a burning
## barrel. Everyone piles into the station, then spills out again.

const Atmos := preload("res://scripts/art/atmos.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
## Photographic Meshy surfaces (map upgrade 2026-12-18); false = the old code-drawn look.
const REAL := true

const CREV_Z := -20.0   # crevasse centre line (runs east-west)
const CREV_W := 4.0
const CREV_D := 2.5
const LAB_X := 7.0      # lab half sizes
const LAB_Z := 5.0
const LAB_H := 7.0
const UP := 3.5         # lab upper floor
const HUT_X := 22.0
const COLD_DPS := 0.0   # looks only (2026-12-20: Joe found the cold damage a surprise); was 6
const HEAT_R := 3.5
## Light on a clear evening (graphics swarm wave 2). The whiteout's own values are in _on_phase.
const SUN := 1.75
const AMBIENT := 0.52
const AMBIENT_COL := Color(0.64, 0.77, 1.0)
const HAZE := Color(0.62, 0.72, 0.88)
const CLEAR_FOG := 0.0028

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-34, 0.2, 30), Vector3(36, 0.2, -36)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const JUMP_PADS := [[Vector3(-28, -2.5, -20), Vector3(-30, 1.2, -10)], [Vector3(22, -2.5, -20), Vector3(30, 1, -14)],
		[Vector3(-3, 0, 29), Vector3(0, 3.5, 24.3)]]   # layout pass 3: third way up the south rig

const BOT_ROUTES := {
	"lab": [Vector3(0, 0, 9), Vector3(0, 0, 0), Vector3(0, 0, -9)],
	"west corridor": [Vector3(-4, 0, 0), Vector3(-22, 0, 0), Vector3(-22, 0, 7)],
	"east corridor": [Vector3(4, 0, 0), Vector3(22, 0, 0), Vector3(22, 0, -7)],
	"lab upstairs": [Vector3(4.5, 0, -3), Vector3(-1.5, UP, -3), Vector3(-5, UP, 2)],
	"crevasse": [Vector3(-26, 0, CREV_Z), Vector3(-20, -CREV_D, CREV_Z), Vector3(20, -CREV_D, CREV_Z), Vector3(26, 0, CREV_Z)],
	"north bridge": [Vector3(10, 0, -12), Vector3(10, 0, -28), Vector3(4, 0, -32)],
	"radar": [Vector3(24, 0, -26), Vector3(24, 0, -38), Vector3(24, 5, -34)],
	"lake": [Vector3(-20, 0, 26), Vector3(20, 0, 26)],
	"west roof": [Vector3(-12, 0, 11), Vector3(-12, 3.5, 0), Vector3(-5, UP, 0)],
	"west tower": [Vector3(-28, 0, -23), Vector3(-28, 5, -33)],
}

var look_views := [
	[Vector3(-16, 1.7, 22), Vector3(0, 3, 0)],              # station from the lake
	[Vector3(-12, 1.7, 0.2), Vector3(-30, 1.5, 0)],         # west corridor
	[Vector3(-26, -CREV_D + 1.7, CREV_Z), Vector3(20, -1, CREV_Z)],  # down the crevasse
	[Vector3(24, 6.7, -32), Vector3(0, 2, 0)],              # from the radar tower
	[Vector3(5, UP + 1.7, -3.5), Vector3(-6, 1, 3)],        # lab upstairs
	[Vector3(35, 40, 45), Vector3(0, 0, -5)],               # overview
]

var snow: Material
var ice: Material
var hut: Material
var hut_dark: Material
var floor_m: Material
var deck_m: Material       # outdoor ramps and platforms: steel walkway planks (the brown boards stay indoors)
var trim: Material
var sun: DirectionalLight3D
var env: Environment
var flakes: CPUParticles3D
var heaters: Array[Vector3] = []
var shelters: Array[AABB] = []
var _cold := 0.0


func _ready() -> void:
	snow = PT.material(PT.sand([Color("e8eef4"), Color("f2f6fa"), Color("dce4ec"), Color("cfd8e2")], 71), 3.0)
	ice = PT.material(PT.plaster([Color("9ac4dc"), Color("a8d0e4"), Color("b8dcec")], Color("6a9ab8"), 72), 3.0)
	hut = PT.material(PT.metal([Color("b8402a"), Color("c44a30"), Color("cc5636")], Color("6a2418"), 73), 2.0)
	hut_dark = PT.material(PT.metal([Color("4a4e54"), Color("54585e"), Color("5e6268")], Color("2a2c30"), 74), 2.0)
	floor_m = PT.material(PT.planks([Color("6a5a48"), Color("74624e"), Color("7e6c56")], Color("3a3026"), 75), 1.5)
	trim = PT.material(PT.hazard(), 1.0)
	if REAL:
		snow = RM.surface("antarctica", "snow", 5.0, {"two_scale": 0.7, "grime": 0.0, "macro": 0.25})
		ice = RM.surface("antarctica", "ice", 4.0, {"grime": 0.0, "roughness": 0.35})
		hut = RM.surface("antarctica", "hut", 2.4, {"tint": Color(0.88, 0.88, 0.90), "under": "liner", "grime": 0.45, "macro": 0.3, "cover": 0.8, "cover_name": "snow"})
		hut_dark = RM.surface("antarctica", "hutdark", 2.4, {"under": "liner", "grime": 0.45, "macro": 0.3, "cover": 0.8, "cover_name": "snow"})
		floor_m = RM.surface("antarctica", "floor", 1.6, {"grime": 0.5, "tint": Color(0.78, 0.76, 0.74)})
	deck_m = RM.surface("antarctica", "deck", 2.4, {"grime": 0.25, "macro": 0.15, "metal": 0.1, "tint": Color(1.18, 1.18, 1.18), "cover": 0.8, "cover_name": "snow"}) if REAL else floor_m
	_environment()
	_ground()
	_lab()
	for s in [1.0, -1.0]:
		_corridor(s)
		_hut(s)
	_north()
	_lake()
	_south_rig()
	_west_roof_ramp()
	_west_tower()
	_heaters()
	_snowfall()
	if REAL:
		_set_pieces()
		_audit_props()
		_clutter()
	_pickups()
	_spawns()
	train_stop(Vector3(-26, 0, 8), 0)  # Hitari-san's Line 9
	phases = [["clear", 50.0], ["wind", 6.0], ["whiteout", 14.0], ["easing", 5.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("4a78b0")
	sm.sky_horizon_color = Color("c8d8e8")
	sm.ground_bottom_color = Color("c8d4e0")
	sm.ground_horizon_color = Color("d8e4f0")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COL   # blue shadows against the warm sun
	env.ambient_light_energy = AMBIENT
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = HAZE
	env.fog_density = CLEAR_FOG
	env.fog_sky_affect = 0.5
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): blowing snow haze
	Atmos.air(env, {"density": 0.003 if REAL else 0.014, "albedo": Color(0.86, 0.92, 1.0), "anisotropy": 0.4, "length": 80.0, "sky": 0.2})
	Atmos.grade(env, 0.85, 1.04)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3(12, 1.6, 0), "size": Vector3(10, 3.2, 3.4), "echo": "tunnel", "wet": 0.5, "music": -5.0, "muffle": 2000.0},
		{"at": Vector3(-12, 1.6, 0), "size": Vector3(10, 3.2, 3.4), "echo": "tunnel", "wet": 0.5, "music": -5.0, "muffle": 2000.0},
		{"at": Vector3(0, 3.5, 0), "size": Vector3(14, 7, 10), "echo": "room", "wet": 0.3, "music": -3.0, "muffle": 3500.0},
		{"at": Vector3(22, 2, 0), "size": Vector3(10, 4, 8), "echo": "room", "wet": 0.3, "music": -4.0, "muffle": 3000.0},
		{"at": Vector3(-22, 2, 0), "size": Vector3(10, 4, 8), "echo": "room", "wet": 0.3, "music": -4.0, "muffle": 3000.0},
		{"at": Vector3(-6, 2.5, -33), "size": Vector3(14, 5, 8), "echo": "hall", "wet": 0.35},
		{"at": Vector3(0, -1.3, CREV_Z), "size": Vector3(60, 2.6, CREV_W), "echo": "stair", "wet": 0.3, "music": -3.0},
	])   # echo and music by area
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-20, 118, 0)  # low polar sun, long shadows; the sky picture has its sun here
	sun.light_color = Color(1.0, 0.85, 0.66)
	sun.light_energy = SUN
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 100.0
	add_child(sun)


## Snow ground with the crevasse cut through it, and ice cliffs around the edge.
func _ground() -> void:
	var z0 := CREV_Z - CREV_W / 2.0
	var z1 := CREV_Z + CREV_W / 2.0
	box(self, Vector3(0, -1.5, (z1 + 46) / 2.0), Vector3(92, 3, 46 - z1), snow)
	box(self, Vector3(0, -1.5, (z0 - 46) / 2.0), Vector3(92, 3, z0 + 46), snow)
	for s in [1.0, -1.0]:  # the crevasse ends 30 m out each side
		box(self, Vector3(s * 38, -1.5, CREV_Z), Vector3(16, 3, CREV_W), snow)
		# ramps out of each end of the crevasse
		wedge(self, Vector3(s * 22, -CREV_D, CREV_Z), Vector3(s * 29.9, 0, CREV_Z), CREV_W, ice)
	box(self, Vector3(0, -CREV_D - 0.5, CREV_Z), Vector3(60, 1, CREV_W), ice)
	shelters.append(AABB(Vector3(-30, -CREV_D - 1, z0), Vector3(60, CREV_D, CREV_W)))
	# (The three ice chunks down in the crevasse were taken out on 2026-12-20: Joe
	# asked for the ice in the underground run to go; they snagged players and bots.)
	# Edge: low snow banks and pressure ridges with an invisible wall behind,
	# then the ice sheet runs off to far mountains.
	box(self, Vector3(0, -1.52, 0), Vector3(320, 3, 320), snow, false)
	edge_line(41.0, 41.0, snow, 1.0, 2.2, 51, 3.0, 0.0, 0.0, true)   # lid: glitch fix 2026-12-21 (edge rocks were climbable)
	barrier_ring(41.0, 41.0)
	for s in [1.0, -1.0]:
		box(self, Vector3(s * 39, 1.2, s * 12), Vector3(4, 2.4, 14), snow)  # drifts
		barrier(Vector3(s * 39, (2.4 + 40.0) / 2.0, s * 12), Vector3(4.2, 40.0 - 2.4, 14.2))   # nobody stands on them (glitch fix 2026-12-21)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	for p in ring_points(41.0, 41.0, 4.0, 22.0, 18, 53):  # ice blocks out on the sheet
		var k := rng.randf_range(1.5, 4.0)
		var ib := box(self, p + Vector3(0, k * 0.4, 0), Vector3(k * 1.4, k, k), ice, false)
		ib.rotation.y = rng.randf() * TAU
		if REAL:
			dress(ib, "antarctica", "ice", {"metal": false, "grow": 1.2})
	var peak := PT.material(PT.plaster([Color("dfe8f2"), Color("c8d4e2"), Color("eef4fa")], Color("9aa8b8"), 54), 6.0)
	if REAL:
		peak = RM.surface("antarctica", "snow", 14.0, {"grime": 0.0, "macro": 0.5})
	if REAL:   # levelling pass: a jagged snow-and-rock range instead of cones
		_mountain_ring()
		return
	for i in 11:
		var ang := TAU * i / 11.0 + rng.randf_range(-0.15, 0.15)
		var dist := rng.randf_range(110, 160)
		var fs := far_shape(Vector3(cos(ang) * dist, 0, sin(ang) * dist), rng.randf_range(22, 40), rng.randf_range(30, 60), peak)
		fs.rotation.y = rng.randf()
		if REAL:
			fs.scale.y = 0.4   # low distant ridges, like the loading art
			fs.position.y = fs.height * 0.2 - 0.5


## Levelling pass (2026-12-19): a ring of jagged mountains built from ridged noise, dark rock
## on the steep faces and snow on everything flatter, fading into the haze. Looks only.
func _mountain_ring() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 61
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 5
	noise.frequency = 0.012
	var big := FastNoiseLite.new()
	big.seed = 9
	big.frequency = 0.004
	var seg_a := 320
	var seg_r := 28
	var r0 := 125.0
	var r1 := 260.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in seg_r + 1:
		var row := []
		var t := float(j) / seg_r
		var r := lerpf(r0, r1, t)
		var rise := smoothstep(0.0, 0.45, t)          # foothills to full height
		for i in seg_a + 1:
			var ang := TAU * float(i % seg_a) / seg_a
			var x := cos(ang) * r
			var z := sin(ang) * r
			var mass := 0.55 + 0.45 * (big.get_noise_2d(x, z) * 0.5 + 0.5)
			var hgt := (noise.get_noise_2d(x, z) * 0.5 + 0.5) * 70.0 * mass * rise - 1.5
			row.append(Vector3(x, hgt, z))
		pts.append(row)
	for j in seg_r:
		for i in seg_a:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][i + 1]
			st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
			st.add_vertex(b); st.add_vertex(c); st.add_vertex(d)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Mountains"
	mi.mesh = st.commit()
	mi.material_override = RM.surface("mine", "rockdark", 16.0, {"grime": 0.0, "macro": 0.6, "cover": 0.92,
		"cover_set": "antarctica", "cover_name": "snow", "tint": Color(0.75, 0.8, 0.9)})   # detail/antarctica.gd gives them deeper snow
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _lab() -> void:
	var h := holder("Lab", Vector3.ZERO)
	box(h, Vector3(0, 0.05, 0), Vector3(LAB_X * 2, 0.1, LAB_Z * 2), floor_m)
	wall(h, Vector3(-LAB_X, 0, -LAB_Z), Vector3(LAB_X, 0, -LAB_Z), LAB_H, 0.4, hut, 2.4, 3.0, 0.25)
	wall(h, Vector3(-LAB_X, 0, LAB_Z), Vector3(LAB_X, 0, LAB_Z), LAB_H, 0.4, hut, 2.4, 3.0, 0.75)
	# West wall: the ground door to the corridor, and (layout fix 2026-12-21) a second
	# doorway above it, from the corridor roof onto the upper floor (bots spent 4% of
	# their time upstairs: one ramp in was the only way up).
	for zs in [-1.0, 1.0]:
		box(h, Vector3(-LAB_X, LAB_H / 2.0, zs * (LAB_Z + 1.3) / 2.0), Vector3(0.4, LAB_H, LAB_Z - 1.3), hut)
	box(h, Vector3(-LAB_X, (3.0 + UP) / 2.0, 0), Vector3(0.4, UP - 3.0, 2.6), hut)
	box(h, Vector3(-LAB_X, (UP + 2.6 + LAB_H) / 2.0, 0), Vector3(0.4, LAB_H - UP - 2.6, 2.6), hut)
	wall(h, Vector3(LAB_X, 0, -LAB_Z), Vector3(LAB_X, 0, LAB_Z), LAB_H, 0.4, hut, 2.6, 3.0, 0.5)
	box(h, Vector3(0, LAB_H + 0.2, 0), Vector3(LAB_X * 2 + 0.8, 0.4, LAB_Z * 2 + 0.8), hut_dark)
	# Bot test 2026-12-20 (glitch hunter): a jump from the corridor roof reached the lab
	# roof, a 7 m perch over two spawns. Fill it with an invisible block.
	barrier(Vector3(0, LAB_H + 0.4 + 1.0, 0), Vector3(LAB_X * 2 + 0.8, 2.0, LAB_Z * 2 + 0.8))
	# upper floor over the west half, a ramp up along the north wall
	box(h, Vector3(-3.2, UP - 0.15, 0.6), Vector3(7.2, 0.3, 8.8), floor_m)
	# top meets the upper floor's edge (x 0.4); it used to run on under the floor to
	# x -0.4, leaving a lip that stopped you near the top (2026-12-20)
	wedge(h, Vector3(5.6, 0, -3.6), Vector3(0.4, UP, -3.6), 2.2, floor_m)
	box(h, Vector3(0.45, UP + 0.5, 1.6), Vector3(0.12, 1.0, 6.8), hut_dark)  # railing
	# benches, a big freezer and a computer desk (cover)
	var bench := box(h, Vector3(3.5, 0.55, 2.5), Vector3(3, 1.1, 1.2), hut_dark)
	if REAL:
		dress(bench, "antarctica", "crates", {"metal": false})
	box(h, Vector3(-5.6, 1.2, -3.6), Vector3(2, 2.4, 1.4), PT.material(PT.metal([Color("d8dcde"), Color("e0e4e6")], Color("8a8e90"), 76), 1.0))
	box(h, Vector3(-3.5, UP + 0.45, 3.8), Vector3(3, 0.9, 1), hut_dark)
	box(h, Vector3(-3.5, UP + 1.1, 4.1), Vector3(1.2, 0.7, 0.1), glow(Color(0.3, 0.9, 1.0), 1.5), false)
	lamp(h, Vector3(3, 3.0, 0), Color(1.0, 0.80, 0.55), 2.4, 10.0, true)
	lamp(h, Vector3(-3, UP + 2.8, 0), Color(1.0, 0.80, 0.55), 2.0, 8.0)
	# stripes over the doors
	for z in [-LAB_Z - 0.25, LAB_Z + 0.25]:
		box(h, Vector3(0, 3.3, z), Vector3(LAB_X * 2, 0.25, 0.1), trim, false)
	shelters.append(AABB(Vector3(-LAB_X, -1, -LAB_Z), Vector3(LAB_X * 2, LAB_H + 2, LAB_Z * 2)))


## Enclosed corridor from the lab's side door to a hut (s = +1 east, -1 west).
func _corridor(s: float) -> void:
	var x0 := s * LAB_X
	var x1 := s * (HUT_X - 5.0)
	var mid := (x0 + x1) / 2.0
	var length := absf(x1 - x0)
	for z in [-1.7, 1.7]:
		box(self, Vector3(mid, 1.6, z), Vector3(length, 3.2, 0.3), hut_dark)
	box(self, Vector3(mid, 3.35, 0), Vector3(length, 0.3, 3.7), hut)
	box(self, Vector3(mid, 0.05, 0), Vector3(length, 0.1, 3.1), floor_m)
	lamp(self, Vector3(mid, 2.8, 0), Color(1.0, 0.80, 0.55), 1.8, 7.0)
	var cc := box(self, Vector3(mid + s * 2.0, 0.5, 0.9), Vector3(1.2, 1.0, 0.9), hut_dark)  # crate in the corridor
	if REAL:
		dress(cc, "antarctica", "crates", {"metal": false})
	shelters.append(AABB(Vector3(minf(x0, x1), -1, -1.7), Vector3(length, 4.5, 3.4)))


func _hut(s: float) -> void:
	var h := holder("Hut", Vector3(s * HUT_X, 0, 0))
	var hx := 5.0
	var hz := 4.0
	box(h, Vector3(0, 0.05, 0), Vector3(hx * 2, 0.1, hz * 2), floor_m)
	wall(h, Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), 4.0, 0.35, hut, 2.2, 2.8, 0.5)
	wall(h, Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 4.0, 0.35, hut, 2.2, 2.8, 0.5)
	wall(h, Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 4.0, 0.35, hut, 3.0 if s > 0 else 0.0, 3.0, 0.5)
	wall(h, Vector3(hx, 0, -hz), Vector3(hx, 0, hz), 4.0, 0.35, hut, 3.0 if s < 0 else 0.0, 3.0, 0.5)
	box(h, Vector3(0, 4.15, 0), Vector3(hx * 2 + 0.6, 0.3, hz * 2 + 0.6), hut_dark)
	var hc1 := box(h, Vector3(s * 2.5, 0.6, -2.6), Vector3(2.4, 1.2, 1.2), hut_dark)
	var hc2 := box(h, Vector3(-s * 1.0, 0.45, 2.4), Vector3(1.4, 0.9, 1.0), floor_m)
	if REAL:
		dress(hc1, "antarctica", "generator")
		dress(hc2, "antarctica", "drums")
	lamp(h, Vector3(0, 3.3, 0), Color(1.0, 0.80, 0.55), 2.2, 8.0)
	# fuel tank outside
	var t := CSGCylinder3D.new()
	t.radius = 1.0
	t.height = 4.0
	t.rotation_degrees.z = 90
	t.position = Vector3(s * (hx + 2.0), 1.0, 2.5)
	t.material = PT.material(PT.metal([Color("c8c8b8"), Color("d4d4c4")], Color("7a7a6a"), 77), 1.0)
	t.use_collision = true
	h.add_child(t)
	if REAL:
		dress(t, "antarctica", "tank", {"grow": 1.1, "tint": Color(0.8, 0.8, 0.76), "metal": false})
	shelters.append(AABB(Vector3(s * HUT_X - hx, -1, -hz), Vector3(hx * 2, 5, hz * 2)))


## North of the crevasse: two ice bridges, the garage with a snowcat, the radar tower.
func _north() -> void:
	for x in [-10.0, 10.0]:
		box(self, Vector3(x, -0.25, CREV_Z), Vector3(3.2, 0.5, CREV_W + 1.0), ice)
	var g := holder("Garage", Vector3(-6, 0, -33))
	box(g, Vector3(0, 0.05, 0), Vector3(14, 0.1, 8), RM.surface("antarctica", "deck", 2.4, {"grime": 0.5, "metal": 0.1, "tint": Color(0.85, 0.85, 0.85)}) if REAL else floor_m)
	wall(g, Vector3(-7, 0, -4), Vector3(7, 0, -4), 5.0, 0.4, hut_dark)
	wall(g, Vector3(-7, 0, -4), Vector3(-7, 0, 4), 5.0, 0.4, hut_dark)
	wall(g, Vector3(7, 0, -4), Vector3(7, 0, 4), 5.0, 0.4, hut_dark, 2.4, 3.0, 0.5)
	wall(g, Vector3(-7, 0, 4), Vector3(7, 0, 4), 5.0, 0.4, hut_dark, 7.0, 4.0, 0.45)  # big open door
	box(g, Vector3(0, 5.2, 0), Vector3(14.8, 0.4, 8.8), hut)
	# snowcat: body, cab and tracks (cover)
	var cat: Array[Node3D] = []
	cat.append(box(g, Vector3(-1, 1.0, -0.5), Vector3(5, 1.4, 2.6), hut))
	cat.append(box(g, Vector3(-2.2, 2.2, -0.5), Vector3(2.2, 1.0, 2.4), hut))
	cat.append(box(g, Vector3(-2.2, 2.2, -0.5), Vector3(2.3, 0.6, 2.2), glass_mat(Color(0.6, 0.8, 1.0, 0.4)), false))
	for z in [-1.9, 0.9]:
		cat.append(box(g, Vector3(-1, 0.4, z), Vector3(5.4, 0.8, 0.7), hut_dark))
	if REAL and Props.scene("antarctica", "snowcat") != null:   # one real snowcat over the same solid blocks
		for n in cat:
			n.visible = false
		var sb: AABB = Props.bounds("antarctica", "snowcat")
		var turn := sb.size.z > sb.size.x
		Props.place(g, "antarctica", "snowcat", Vector3(-1, 0, -0.5), {"fit": Vector3(2.9, 2.75, 5.5) if turn else Vector3(5.5, 2.75, 2.9), "yaw": 90.0 if turn else 0.0})
	lamp(g, Vector3(0, 4.4, 0), Color(1.0, 0.80, 0.55), 2.0, 9.0)
	shelters.append(AABB(Vector3(-13, -1, -37), Vector3(14, 6, 8)))
	# radar tower: platform on legs, a ramp up, the dome on top
	var r := holder("Radar", Vector3(24, 0, -34))
	for px in [-2.6, 2.6]:
		for pz in [-2.6, 2.6]:
			_leg(r, px, pz)
	box(r, Vector3(0, 4.85, 0), Vector3(6.4, 0.3, 6.4), deck_m)
	wedge(r, Vector3(0, 0, 9.5), Vector3(0, 5.0, 3.2), 2.2, deck_m)
	var dome := CSGSphere3D.new()
	dome.radius = 1.5
	dome.position = Vector3(1.6, 6.0, -1.6)
	dome.material = PT.material(PT.plaster([Color("e8ecee"), Color("f0f2f4")], Color("b8bcc0"), 78), 1.0)
	dome.use_collision = true
	r.add_child(dome)
	box(r, Vector3(-2.2, 5.5, 3.1), Vector3(1.8, 1.0, 0.15), hut_dark)  # low wall at the ramp top
	var beacon := glow(Color(1.0, 0.2, 0.1), 3.0)
	box(r, Vector3(1.6, 7.7, -1.6), Vector3(0.25, 0.25, 0.25), beacon, false)


func _lake() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.75, 0.88)
	m.roughness = 0.05
	m.metallic_specular = 1.0
	box(self, Vector3(0, 0.02, 28), Vector3(54, 0.04, 20), m, false)
	# ice blocks and a half-buried supply crate on the lake (sparse cover)
	for p in [Vector3(-14, 0, 24), Vector3(9, 0, 31), Vector3(22, 0, 22), Vector3(-4, 0, 35)]:
		var lb := box(self, p + Vector3(0, 0.6, 0), Vector3(2.2, 1.2, 1.6), ice)
		if REAL:
			dress(lb, "antarctica", "ice", {"metal": false})
	var lc := box(self, Vector3(-24, 0.5, 33), Vector3(2, 1.0, 2), hut_dark)
	if REAL:
		dress(lc, "antarctica", "sled", {"metal": false})
	# snow mounds around the station
	for p in [Vector3(-17, 0, 12), Vector3(12, 0, -10), Vector3(-30, 0, -9), Vector3(31, 0, 9), Vector3(-36, 0, -26), Vector3(10, 0, -40)]:   # 2 moved for the west ramp and tower (2026-12-21)
		var sm := box(self, p + Vector3(0, 0.6, 0), Vector3(3.2, 1.2, 2.2), snow)
		if REAL and int(p.x) % 2 == 0:
			dress(sm, "antarctica", "rocks", {"metal": false})


## Layout pass 3 (heavy): a supply rig on the empty south ice, 3.5 m up, with the
## power weapon on top. Height with a cost: ramps from the west and east and a
## jump pad from the lake, and the top is open to the whole station (round 3
## heatmap: nobody went south of the huts).
const RIG := Vector3(0, 0, 21)
const RIG_H := 3.5


func _south_rig() -> void:
	var h := holder("SouthRig", RIG)
	box(h, Vector3(0, RIG_H / 2.0, 0), Vector3(10, RIG_H, 8), hut_dark)
	box(h, Vector3(0, RIG_H + 0.02, 0), Vector3(10, 0.04, 8), deck_m, false)
	wedge(h, Vector3(-13, 0, 0), Vector3(-5, RIG_H, 0), 2.4, deck_m)
	wedge(h, Vector3(13, 0, 0), Vector3(5, RIG_H, 0), 2.4, deck_m)
	# low cover on top: two crate stacks and a parapet facing the station
	for x in [-3.0, 3.0]:
		box(h, Vector3(x, RIG_H + 0.6, -3.8), Vector3(3.0, 1.2, 0.4), hut)
	var c1 := box(h, Vector3(-2.5, RIG_H + 0.55, 1.8), Vector3(1.4, 1.1, 1.4), hut_dark)
	var c2 := box(h, Vector3(2.8, RIG_H + 0.55, 2.4), Vector3(1.4, 1.1, 1.4), hut_dark)
	if REAL:
		dress(c1, "antarctica", "crates")
		dress(c2, "antarctica", "drums")
		Props.place(h, "antarctica", "mast", Vector3(4.2, RIG_H, -2.8), {"height": 6.0})
	lamp(h, Vector3(0, RIG_H + 3.0, 0), Color(1.0, 0.85, 0.6), 1.0, 10.0)


## Layout fix (2026-12-21, bot test round 4: the east side held the fights, the west and
## the lab's upper floor sat empty). A ramp from the snow south of the west corridor up
## onto its roof, which now leads in through a doorway to the lab's upper floor.
func _west_roof_ramp() -> void:
	var h := holder("WestRoofRamp", Vector3.ZERO)
	wedge(h, Vector3(-12, 0, 9.8), Vector3(-12, 3.5, 1.85), 2.4, deck_m)
	# a low rail along the roof's north edge, so the roof reads as a walkway
	box(h, Vector3(-12, 3.5 + 0.45, -1.75), Vector3(10, 0.9, 0.1), hut_dark)


## Layout fix (2026-12-21): a fuel-depot lookout on the west, the twin of the east radar
## tower, with a long gun on top. Gives the empty north-west a reason to go there and a
## high spot that looks over the crevasse and the garage.
## A tower leg. The solid block reaches the deck's top and its end showed there as a white tile,
## so what you see is a copy that stops under the deck.
func _leg(r: Node3D, px: float, pz: float) -> void:
	box(r, Vector3(px, 2.5, pz), Vector3(0.4, 5, 0.4), hut_dark).visible = false
	box(r, Vector3(px, 2.36, pz), Vector3(0.4, 4.72, 0.4), hut_dark, false)
	box(r, Vector3(px, 0.12, pz), Vector3(0.62, 0.24, 0.62), hut_dark, false)   # footing


const WEST_TOWER := Vector3(-28, 0, -33)


func _west_tower() -> void:
	var r := holder("WestTower", WEST_TOWER)
	for px in [-2.6, 2.6]:
		for pz in [-2.6, 2.6]:
			_leg(r, px, pz)
	box(r, Vector3(0, 4.85, 0), Vector3(6.4, 0.3, 6.4), deck_m)
	wedge(r, Vector3(0, 0, 9.0), Vector3(0, 5.0, 3.2), 2.2, deck_m)
	box(r, Vector3(2.2, 5.5, 3.1), Vector3(1.8, 1.0, 0.15), hut_dark)   # low wall at the ramp top
	box(r, Vector3(-3.1, 5.5, 0), Vector3(0.15, 1.0, 4.0), hut_dark)    # cover on the west side
	var tank := CSGCylinder3D.new()   # a fuel tank under the deck (cover on the ground)
	tank.radius = 1.0
	tank.height = 3.6
	tank.rotation_degrees.x = 90
	tank.position = Vector3(0, 1.0, -0.5)
	tank.material = PT.material(PT.metal([Color("c8c8b8"), Color("d4d4c4")], Color("7a7a6a"), 77), 1.0)
	tank.use_collision = true
	r.add_child(tank)
	if REAL:
		dress(tank, "antarctica", "tank", {"grow": 1.1, "tint": Color(0.8, 0.8, 0.76), "metal": false})
	box(r, Vector3(0, 7.2, 0), Vector3(0.25, 0.25, 0.25), glow(Color(1.0, 0.6, 0.1), 3.0), false)
	lamp(r, Vector3(0, 7.0, 0), Color(1.0, 0.8, 0.55), 1.0, 9.0)


## Burning barrels: safe from the cold within HEAT_R metres.
func _heaters() -> void:
	var drum := PT.material(PT.metal([Color("3a3c40"), Color("44464a")], Color("6a3a20"), 79), 1.0)
	var fire := glow(Color(1.0, 0.5, 0.15), 4.0)
	for p in [Vector3(0, 0, 14), Vector3(-30, 0, 18), Vector3(30, 0, -14), Vector3(-22, 0, -27), Vector3(16, 0, 34)]:
		var c := CSGCylinder3D.new()
		c.radius = 0.45
		c.height = 1.0
		c.position = p + Vector3(0, 0.5, 0)
		c.material = drum
		c.use_collision = true
		add_child(c)
		box(self, p + Vector3(0, 1.1, 0), Vector3(0.5, 0.35, 0.5), fire, false)
		lamp(self, p + Vector3(0, 1.6, 0), Color(1.0, 0.55, 0.2), 1.6, 7.0).light_specular = 0.1   # no white spot on the barrel
		heaters.append(p)


# ---------------------------------------------------------------- blizzard twist

func _snowfall() -> void:
	flakes = CPUParticles3D.new()
	flakes.amount = 2500
	flakes.lifetime = 2.0
	flakes.emitting = false
	flakes.local_coords = false
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(44, 8, 44)
	flakes.position = Vector3(0, 10, 0)
	flakes.direction = Vector3(1, -0.35, 0.3)
	flakes.spread = 15.0
	flakes.initial_velocity_min = 14.0
	flakes.initial_velocity_max = 20.0
	flakes.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	flakes.mesh = q
	flakes.visibility_aabb = AABB(Vector3(-50, -10, -50), Vector3(100, 30, 100))
	add_child(flakes)


func _on_phase(state: String, frac: float, delta: float) -> void:
	var storm := 0.0
	match state:
		"clear": storm = 0.0
		"wind": storm = frac * 0.6
		"whiteout": storm = 1.0
		"easing": storm = 1.0 - frac
	flakes.emitting = storm > 0.15
	env.fog_density = lerpf(CLEAR_FOG, 0.09, storm * storm)
	env.fog_aerial_perspective = lerpf(0.55, 0.0, storm)   # far things take the sky's own colour
	env.fog_sun_scatter = lerpf(0.12, 0.0, storm)
	env.fog_light_color = HAZE.lerp(Color(0.9, 0.93, 0.97), storm)
	sun.light_energy = lerpf(SUN, 0.25, storm)
	env.ambient_light_color = AMBIENT_COL.lerp(Color(0.75, 0.82, 0.95), storm)
	env.ambient_light_energy = lerpf(AMBIENT, 0.7, storm)
	if COLD_DPS > 0.0 and state == "whiteout" and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_freeze(delta)


func is_sheltered(pos: Vector3) -> bool:
	for a in shelters:
		if a.has_point(pos + Vector3(0, 0.5, 0)):
			return true
	for hp in heaters:
		if Vector2(pos.x - hp.x, pos.z - hp.z).length() < HEAT_R:
			return true
	return false


## Host only: anyone out in the open during the whiteout slowly freezes.
func _freeze(delta: float) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if not (p is Node3D) or not p.get("alive"):
			continue
		if not is_sheltered(p.global_position):
			p.server_take_damage(COLD_DPS * delta, p.peer_id, {"w": "cold"})


## For bots: outdoor ground during a whiteout, as 6 m squares that miss every
## shelter and heater, so bots head indoors (or to a heater) and stay there.
var _outdoor_cells: Array = []

func bot_danger_zones() -> Array:
	if COLD_DPS <= 0.0 or not phase_danger(["wind", "whiteout"]):
		return []
	if _outdoor_cells.is_empty():
		var cell := 6.0
		var x := -42.0
		while x < 42.0:
			var z := -42.0
			while z < 42.0:
				var a := AABB(Vector3(x, -CREV_D - 1.0, z), Vector3(cell, CREV_D + 4.0, cell))
				var safe := false
				for s in shelters:
					if s.intersects(a):
						safe = true
				for hp in heaters:
					if Vector2(clampf(hp.x, x, x + cell) - hp.x, clampf(hp.z, z, z + cell) - hp.z).length() < HEAT_R:
						safe = true
				if not safe:
					_outdoor_cells.append(a)
				z += cell
			x += cell
	return _outdoor_cells

# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(-15.0, 0.0, 29.0)],   # moved south (2026-12-20)  # 6-player spot
		["Extra2", "standard", "any", Vector3(34.0, 0.0, 16.0)],  # 6-player spot; moved from the busy north-east (40, -23) to the quiet south-east, 2026-12-21
		["WestTower", "standard", "long", WEST_TOWER + Vector3(-1.5, 5.0, -1.0)],   # layout fix 2026-12-21
		# Map pass (round 3 heatmaps): the power weapon left the far radar corner for the
		# open ground between the trench and the huts, where it gets fought over.
		["FieldPower", "power", "long", RIG + Vector3(0, RIG_H, 0)],   # layout pass 3: on top of the south rig
		["Field", "standard", "any", Vector3(9, 0, -8)],
		["Radar", "standard", "long", Vector3(22.5, 5.0, -33)],
		["CrevassePower", "power", "close", Vector3(0, -CREV_D, CREV_Z)],
		["LabUpstairs", "standard", "long", Vector3(-5, UP, -1)],
		["LabFloor", "heavy", "close", Vector3(3.5, 0, -2)],
		["WestHut", "standard", "close", Vector3(-HUT_X, 0, -1)],
		["EastHut", "standard", "close", Vector3(HUT_X, 0, 1)],
		["Garage", "heavy", "any", Vector3(-1, 0, -30)],
		["Lake", "heavy", "long", Vector3(0, 0, 30)],
	], [
		["Overshield", "any", Vector3(-24, 0, 33)],
		["Camo", "camo", Vector3(-20, -CREV_D, CREV_Z)],
		["SpeedBoost", "any", Vector3(30, 0, 30)],
		["DamageBoost", "any", Vector3(15, 0, 28)],   # moved south (2026-12-20)
		["Grenades", "nade", Vector3(-HUT_X + 3, 0, 2.5)],
	])


func _spawns() -> void:
	for p in [Vector3(-HUT_X, 0.2, 3.5), Vector3(HUT_X, 0.2, -2), Vector3(-34, 0.2, 30), Vector3(34, 0.2, 30),
			Vector3(-36, 0.2, -36), Vector3(36, 0.2, -36), Vector3(0, 0.2, 38), Vector3(-6, 0.2, -31)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	# free upgrade (2026-12-20): two of these moved from the busy north to the quiet south ice
	for extra in [Vector3(1.0, 0.2, 13.0), Vector3(14.0, 0.2, 24.0), Vector3(-14.0, 0.2, 16.0), Vector3(40.0, 0.2, -14.0)]:
		spawn(extra)


# ---------------------------------------------------------------- batch 2 dressing (looks only)

func _set_pieces() -> void:
	# radio mast and weather station beside the radar, a fuel dump and generator out on the ice
	Props.place(self, "antarctica", "mast", Vector3(31, 0, -45), {"height": 22.0, "yaw": 20.0})
	Props.place(self, "antarctica", "weather", Vector3(LAB_X + 1.4, 0, -LAB_Z - 1.2), {"height": 4.5, "yaw": 30.0})
	Props.place(self, "antarctica", "weather", Vector3(-38, 0, 38), {"height": 4.5, "yaw": -40.0})
	Props.place(self, "antarctica", "drums", Vector3(-45, 0, 6), {"height": 1.2, "yaw": 15.0})
	Props.place(self, "antarctica", "snowcat", Vector3(47, 0, 20), {"height": 3.0, "yaw": 200.0})
	Props.place(self, "antarctica", "generator", Vector3(-47, 0, -18), {"height": 1.8, "yaw": 80.0})
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for p in ring_points(41.0, 41.0, 3.0, 14.0, 12, 78):   # ice and rock out past the edge
		Props.place(self, "antarctica", "ice" if rng.randf() < 0.55 else "rocks", p, {"height": rng.randf_range(1.5, 4.0), "yaw": rng.randf() * 360.0, "metal": false})


## Audit 2 (2026-12-19): set dressing so the outpost stops reading as bare boxes on snow.
## Looks only: heating pipes on the outside walls, antennas on the roofs, and station
## modules, fuel tanks, supply stacks and ice slabs out past the edge of play.
func _audit_props() -> void:
	if Props.scene("antarctica", "ap_pipes") == null:
		return
	for z in [-LAB_Z - 0.45, LAB_Z + 0.45]:   # pipe runs along the lab's long walls
		Props.place(self, "antarctica", "ap_pipes", Vector3(-2.5, 0.5, z), {"fit": Vector3(5.0, 1.7, 0.4), "yaw": 0.0 if z > 0 else 180.0, "metal": false})
	for s in [1.0, -1.0]:
		Props.place(self, "antarctica", "ap_pipes", Vector3(s * HUT_X, 0.5, -4.4), {"fit": Vector3(4.0, 1.5, 0.35), "yaw": 180.0, "metal": false})
		barrier(Vector3(s * HUT_X, 1.25, -4.4), Vector3(4.0, 1.5, 0.35))   # solid: bots and players walked through them
		Props.place(self, "antarctica", "ap_antenna", Vector3(s * (HUT_X - 2.5), 4.3, -2.0), {"height": 4.5, "yaw": s * 30.0})
	Props.place(self, "antarctica", "ap_antenna", Vector3(-4.0, LAB_H, -2.5), {"height": 6.5, "yaw": 10.0})
	for spot in [[Vector3(-47, 0, -6), 80.0], [Vector3(46, 0, -28), -100.0], [Vector3(-30, 0, 47), 10.0], [Vector3(14, 0, 47), 170.0]]:
		Props.place(self, "antarctica", "ap_shed", spot[0], {"height": 3.4, "yaw": spot[1]})
	for spot in [[Vector3(46, 0, 34), 20.0], [Vector3(-45, 0, 24), 100.0], [Vector3(-12, 0, -47), 0.0]]:
		Props.place(self, "antarctica", "ap_tank", spot[0], {"height": 3.0, "yaw": spot[1], "metal": false})
	for spot in [[Vector3(44, 0, 8), 60.0], [Vector3(-44, 0, -32), -20.0], [Vector3(30, 0, 46), 0.0], [Vector3(-46, 0, 40), 45.0]]:
		Props.place(self, "antarctica", "ap_crates", spot[0], {"height": 1.8, "yaw": spot[1], "metal": false})
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	for p in ring_points(41.0, 41.0, 8.0, 24.0, 10, 92):   # tall broken ice slabs out on the sheet
		Props.place(self, "antarctica", "ap_iceblock", p, {"height": rng.randf_range(3.0, 7.0), "yaw": rng.randf() * 360.0, "metal": false, "tint": Color(0.62, 0.66, 0.7), "sink": 0.6})


func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 71
	c.area = Rect2(-40, -40, 80, 80)
	c.levels = [0.0, UP]
	c.props = [
		["antarctica", "drums", 4, {"height": 1.0}, "corner"],
		["antarctica", "crates", 5, {"height": 0.9, "metal": false}, "wall"],
	]
	c.decals = [
		["grime", 18, 1.0, 2.2, {"alpha": 0.35}],
		["water", 14, 1.0, 2.2, {"alpha": 0.4}],
		["crack", 10, 0.8, 1.6, {"alpha": 0.4}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	fx.dust_gusts(Vector3(0, 0.4, 10), Vector3(40, 0.4, 30), Color(1, 1, 1, 0.16), Vector3(4.0, 0.0, 1.2))   # spindrift
	for s in [1.0, -1.0]:
		fx.steam(Vector3(s * (HUT_X + 3.0), 4.6, -2.5), 0.8)   # heater vents on the hut roofs
	fx.steam(Vector3(-5.0, LAB_H + 0.6, 3.0), 1.0)
