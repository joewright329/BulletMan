extends "res://scripts/art/map_kit.gd"
## Underwater: a sunken research base. Close quarters, round-the-ring routes.
## Identity: tight metal rooms joined by glass tunnels with the sea outside.
## Twist: the central chamber's pit floods and drains on a timer. While flooded,
## the pit is off-limits (you drown) and fights move to the walkway around it;
## when drained, the pit is a shortcut under the bridge and holds the rocket.
## Movement never changes (Joe's rule): the water only blocks a route.
##
## Layout (top view, metres): central chamber 20x20 at the origin, four pods
## (N, E, S, W) 26 m out, joined to the centre by glass tunnels, and four corner
## rooms joined to the pods by glass tunnels, making an outer ring.

const Atmos := preload("res://scripts/art/atmos.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
## Photographic Meshy surfaces (map upgrade 2026-12-18); false = the old code-drawn look.
const REAL := true
const POD_DIST := 26.0
## Expansion (Joe, 2026-12-20): corner rooms grown outwards, an observation deck on the hub roof.
const CORNER_GROW := 3.0   # each corner room grows this much outwards on both axes
const DECK_Y := 9.5        # observation deck floor (the hub's roof)
const STAIR_X := 8.8       # deck stairs run along the side walls here
const CORNER := 23.5
const PIT := 6.0           # pit half-size
const PIT_FLOOR := -3.0
const WATER_LOW := -3.4    # drained: water hides under the pit floor
const WATER_HIGH := -0.45  # flooded: just under the walkway
const DROWN_DPS := 30.0

# Flood cycle (seconds): drained, warning (lights flash), filling, flooded, draining.
const CYCLE := [["drained", 40.0], ["warning", 6.0], ["filling", 6.0], ["flooded", 22.0], ["draining", 6.0]]

## Simple bot routes for this map (lists of points), for the playtest bots.
## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(23.5, 0.2, -23.5), Vector3(-23.5, 0.2, 23.5)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const JUMP_PADS := [[Vector3(0, -3, 4), Vector3(6, 0, -4)],
		# layout pass 2: one pad up to each hub catwalk (the other way up is a stair)
		[Vector3(8, 0, -3.5), Vector3(5, 3.6, -8.8)], [Vector3(-8, 0, 3.5), Vector3(-5, 3.6, 8.8)]]
const TELEPORTERS := [[Vector3(-20, 0, -24), Vector3(26, 0, 20)]]

const BOT_ROUTES := {
	"north pod": [Vector3(0, 0, -14), Vector3(0, 0, -23)],
	"south pod": [Vector3(0, 0, 14), Vector3(0, 0, 23)],
	"east pod": [Vector3(14, 0, 0), Vector3(23, 0, 0)],
	"west pod": [Vector3(-14, 0, 0), Vector3(-23, 0, 0)],
	"north mezzanine": [Vector3(0, 0, -14), Vector3(0, 0, -21.5), Vector3(0, 3.5, -28.5)],
	"north-east corner": [Vector3(0, 0, -14), Vector3(0, 0, -22), Vector3(4, 0, -23.5), Vector3(23.5, 0, -23.5)],
	"south-west corner": [Vector3(0, 0, 14), Vector3(0, 0, 22), Vector3(-4, 0, 23.5), Vector3(-23.5, 0, 23.5)],
	"pit (when drained)": [Vector3(-8, 0, -3.5), Vector3(-6, 0, -3.5), Vector3(0, -3, -3.5), Vector3(3, -3, -3.5)],
	"bridge": [Vector3(-12, 0, 0), Vector3(12, 0, 0)],
	"deck north": [Vector3(-8.9, 0, -2.4), Vector3(-8.9, 3.6, -7.9), Vector3(STAIR_X, 3.6, -8.8), Vector3(STAIR_X, DECK_Y, 3.8), Vector3(0, DECK_Y, 6)],
	"deck south": [Vector3(8.9, 0, 2.4), Vector3(8.9, 3.6, 7.9), Vector3(-STAIR_X, 3.6, 8.8), Vector3(-STAIR_X, DECK_Y, -3.8), Vector3(0, DECK_Y, -6)],
	"lab north-east": [Vector3(CORNER, 0, -CORNER), Vector3(CORNER + 1.0, 0, -CORNER + 3.0), Vector3(CORNER + 1.0, 3.5, -CORNER - 4.0), Vector3(CORNER + 6.0, 3.5, -CORNER - 6.0)],
}

## Camera spots for tools/look_test.gd: [eye, look-at].
var look_views := [
	[Vector3(-8.5, 1.7, -8.5), Vector3(6, -1, 4)],        # centre chamber across the pit
	[Vector3(0, 1.7, -13), Vector3(0, 1.5, -24)],         # spoke tunnel towards the north pod
	[Vector3(0, 1.7, -21.5), Vector3(0, 3.5, -30)],       # inside the north pod
	[Vector3(-12, 1.7, -23.5), Vector3(-22, 1.5, -23.5)], # ring tunnel to a corner room
	[Vector3(-0.5, 1.7, 0), Vector3(4, -3, -4)],          # from the bridge into the pit
	[Vector3(-6, DECK_Y + 1.7, 7), Vector3(5, DECK_Y, -6)],     # expansion: the observation deck
	[Vector3(CORNER - 1.5, 1.7, CORNER - 1.5), Vector3(CORNER + 7, 3.5, CORNER + 7)],   # expansion: a corner lab
	[Vector3(-60, 18, 55), Vector3(0, 0, 0)],             # the base from outside
]

## Every glass tunnel, for the looks-only trim on it (scripts/art/detail/underwater.gd):
## {a, b, w, panes: [[from, to, outward side]], ribs: [[floor middle, -side open, +side open]]}
var tunnel_log: Array = []

var hullm: Material
var rampm: Material
var deckm: Material
var port_mat: Material
var floorm: Material
var grate: Material
var trim: Material
var hazard: Material
var glass: StandardMaterial3D
var water: MeshInstance3D
var water_mat: StandardMaterial3D
var alarm_lights: Array[OmniLight3D] = []
var flood_state := "drained"
var _phase := 0
var _phase_t := 0.0
var water_y := WATER_LOW


func _ready() -> void:
	hullm = PT.material(PT.hull([Color("3e5560"), Color("4a6470"), Color("56717c"), Color("617d88")], Color("8a5a34"), 31), 2.0)
	floorm = PT.material(PT.metal([Color("3a3f44"), Color("464c52"), Color("50565c")], Color("6a7076"), 32), 2.0)
	grate = PT.material(PT.grate([Color("4e555b"), Color("5a6167"), Color("656c72")], Color("2a3034"), 33), 1.0)
	trim = PT.material(PT.metal([Color("6b5a3a"), Color("7d6a45"), Color("8e7a52")], Color("3a2f1c"), 34), 1.0)
	hazard = PT.material(PT.hazard(), 1.0)
	if REAL:
		# graphics swarm: painted plates and calm deck plating (tools/make_sunken_base_textures.py)
		# in place of the black-green hull and the striped grille
		hullm = RM.surface("underwater", "bulkhead", 3.5, {"grime": 0.85, "macro": 0.6, "tint": Color(0.7, 0.72, 0.7)})
		floorm = RM.surface("underwater", "floor", 1.5, {"grime": 0.45, "bump": 0.7, "tint": Color(0.82, 0.8, 0.78)})
		grate = RM.surface("underwater", "deck", 4.0, {"grime": 0.4, "macro": 0.5, "tint": Color(0.88, 0.86, 0.84)})
		trim = RM.surface("underwater", "trim", 1.5, {"grime": 0.45, "tint": Color(0.98, 0.93, 1.1)})
		deckm = RM.surface("underwater", "deck", 4.0, {"grime": 0.5, "macro": 0.55, "tint": Color(0.8, 0.77, 0.73)})
		rampm = RM.surface("underwater", "deck", 2.0, {"grime": 0.15, "tint": Color(1.05, 1.0, 0.92)})
		var pv := ShaderMaterial.new()
		pv.shader = preload("res://shaders/sea_window.gdshader")
		port_mat = pv
	else:
		deckm = floorm
		rampm = trim
		port_mat = _glow(Color(0.1, 0.4, 0.55))
	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.8, 0.9, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.3
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_environment()
	_ocean()
	_centre()
	for i in 4:
		var yaw: float = [0.0, -90.0, 180.0, 90.0][i]
		var dir: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][i]
		_pod(holder("Pod%d" % i, dir * POD_DIST, yaw))
		_spoke(holder("Spoke%d" % i, Vector3.ZERO, yaw))
	for c in [Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		_corner(c * CORNER)
	_ring_tunnels()
	_obs_deck()
	_pickups()
	_spawns()
	if REAL:
		_clutter()
	train_stop(Vector3(-22, 0, -27.3), -90)  # Hitari-san's Line 9
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_ask_state.rpc_id(1)


## Batch 1: a working base gone to seed. Pipework, lockers with diving gear, consoles
## and drums along the walls, rust, damp and mould on the floors. Looks only.
func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 51
	c.area = Rect2(-31, -31, 62, 62)
	c.levels = [0.0, 3.5]
	c.props = [
		["underwater", "pipes", 8, {"height": 2.2}, "wall"],
		["underwater", "locker", 6, {"height": 2.0}, "wall"],
		["underwater", "console", 5, {"height": 1.3}, "wall"],
		["underwater", "barrels", 5, {"height": 1.1}, "corner"],
	]
	c.decals = [
		["grime", 30, 1.2, 2.6, {"alpha": 0.55}],
		["water", 26, 1.0, 2.4, {"alpha": 0.5}],
		["mould", 16, 0.8, 1.8, {"alpha": 0.5}],
		["crack", 10, 0.8, 1.6, {"alpha": 0.6}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	for p in [Vector3(-26, 3.2, -26), Vector3(26, 3.2, 26), Vector3(0, 6.5, -26), Vector3(0, 6.5, 26), Vector3(4, 7.5, 3)]:
		fx.drips(p, p.y, true)


# ---------------------------------------------------------------- look

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.12, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.55, 0.65)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.25, 0.35)
	env.fog_density = 0.022
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.9
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): murky teal water with light shafts from above
	# graphics swarm: the murk belongs outside. Rooms are clear with near-neutral air, so warm
	# lamps read warm; haze only starts past a room's length and is the sea's own blue
	# (shaders/sea_common.gdshaderinc draws the water itself).
	env.background_color = Color(0.016, 0.125, 0.2)
	env.ambient_light_color = Color(0.62, 0.76, 0.82)
	env.ambient_light_energy = 0.27
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.03, 0.17, 0.25)
	env.fog_depth_begin = 14.0
	env.fog_depth_end = 80.0
	env.fog_depth_curve = 1.0
	env.fog_density = 0.9
	Atmos.air(env, {"density": 0.01, "albedo": Color(0.6, 0.8, 0.85), "emission": Color(0.0, 0.01, 0.015), "anisotropy": 0.7, "length": 48.0, "ambient": 0.3})
	Atmos.grade(env, 0.9, 1.1)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3(0, -1.5, 0), "size": Vector3(12, 3, 12), "echo": "tunnel", "wet": 0.5, "music": -4.0, "muffle": 2500.0},
		{"at": Vector3(0, 2, 0), "size": Vector3(20, 8, 20), "echo": "hall", "wet": 0.4},
		{"at": Vector3(0, 2, 0), "size": Vector3(60, 7, 60), "echo": "room", "wet": 0.4},
	])   # echo and music by area
	add_child(we)
	# Sunlight filtering down through the sea.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-75, 20, 0)
	sun.light_color = Color(0.72, 0.92, 0.96)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	add_child(sun)


## Seabed, rocks, kelp, light shafts and fish outside the glass (looks only).
func _ocean() -> void:
	var sand := PT.material(PT.sand([Color("3d4a44"), Color("4a5a50"), Color("56685c"), Color("617468")], 41), 3.0)
	if REAL:
		sand = RM.surface("underwater", "sand", 4.0, {"two_scale": 0.7, "grime": 0.0})
	box(self, Vector3(0, -9, 0), Vector3(260, 2, 260), sand, false).name = "SeaFloor"   # detail/underwater.gd draws a reef over it
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var rock := PT.material(PT.plaster([Color("2c3436"), Color("394346"), Color("465154")], Color("1c2224"), 42), 3.0)
	if REAL:
		rock = RM.surface("underwater", "rock", 5.0, {"grime": 0.2, "macro": 0.5})
	var kelp := StandardMaterial3D.new()
	kelp.albedo_color = Color("2f6a3c")
	kelp.roughness = 0.9
	for i in 40:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(36, 90)
		var p := Vector3(cos(ang) * dist, -8, sin(ang) * dist)
		if REAL:   # batch 1: real coral mounds and kelp forests on the seabed
			if i % 3 == 0:
				var rr := rng.randf_range(2, 6)
				Props.place(self, "underwater", "coral", p, {"fit": Vector3(rr * 2.0, rr * 1.1, rr * 2.0), "yaw": rng.randf() * 360.0, "metal": false})
			else:   # kelp: groves in detail/underwater.gd (one draw for all of it)
				rng.randf_range(6, 14)
				rng.randf()
			continue
		if i % 3 == 0:
			var r := CSGSphere3D.new()
			r.radius = rng.randf_range(2, 6)
			r.radial_segments = 6
			r.rings = 4
			r.scale = Vector3(1, rng.randf_range(0.5, 1.2), 1)
			r.material = rock
			r.position = p
			add_child(r)
		else:
			for k in rng.randi_range(2, 4):
				var h := rng.randf_range(5, 14)
				var strand := CSGBox3D.new()
				strand.size = Vector3(0.3, h, 0.08)
				strand.material = kelp
				strand.position = p + Vector3(rng.randf_range(-1, 1), h / 2.0, rng.randf_range(-1, 1))
				strand.rotation_degrees = Vector3(rng.randf_range(-8, 8), rng.randf_range(0, 180), rng.randf_range(-8, 8))
				add_child(strand)
	if REAL:   # set pieces on the seabed, seen through the glass tunnels
		Props.place(self, "underwater", "sub", Vector3(40, -8, -36), {"height": 5.0, "yaw": 120.0, "sink": 0.6})
		Props.place(self, "underwater", "anchor", Vector3(-36, -8, 33), {"height": 3.0, "yaw": 40.0, "sink": 0.3})
	# Stilts holding the base off the seabed.
	for x in [-24, -12, 0, 12, 24]:
		for z in [-24, -12, 0, 12, 24]:
			box(self, Vector3(x, -5, z), Vector3(0.8, 8, 0.8), trim, false)
	# Soft light shafts from the surface.
	var shaft := StandardMaterial3D.new()
	shaft.albedo_color = Color(0.6, 0.9, 1.0, 0.06)
	shaft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 14:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(32, 70)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(rng.randf_range(3, 7), 60)
		q.mesh = qm
		q.material_override = shaft
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = Vector3(cos(ang) * dist, 15, sin(ang) * dist)
		q.rotation_degrees = Vector3(0, rng.randf_range(0, 180), rng.randf_range(-12, 12))
		add_child(q)
	if REAL:   # fish: detail/underwater.gd (these circled straight through the corner labs)
		return
	# Schools of little fish circling the base.
	for s in 6:
		var school := Node3D.new()
		school.name = "Fish%d" % s
		school.position = Vector3(0, rng.randf_range(-4, 8), 0)
		school.set_meta("speed", rng.randf_range(0.05, 0.12) * (1 if s % 2 == 0 else -1))
		school.set_meta("radius", rng.randf_range(36, 55))
		school.rotation.y = rng.randf() * TAU
		add_child(school)
		var fishm := StandardMaterial3D.new()
		fishm.albedo_color = [Color("d8a040"), Color("c0c8d0"), Color("d05a3a")][s % 3]
		for f in 8:
			var fish := MeshInstance3D.new()
			var fm := PrismMesh.new()
			fm.size = Vector3(0.25, 0.5, 0.1)
			fish.mesh = fm
			fish.material_override = fishm
			fish.position = Vector3(school.get_meta("radius") + rng.randf_range(-2, 2), rng.randf_range(-1.5, 1.5), rng.randf_range(-2, 2))
			fish.rotation_degrees = Vector3(90, 0, 0)
			school.add_child(fish)


func _process(delta: float) -> void:
	for c in get_children():
		if c.has_meta("speed"):
			c.rotation.y += float(c.get_meta("speed")) * delta
	_flood_tick(delta)


# ---------------------------------------------------------------- modules

## Central chamber: walkway ring at floor level around a pit, a bridge east-west.
func _centre() -> void:
	var h := 9.0
	var c := holder("Centre", Vector3.ZERO)
	# Walkway ring (solid down to the pit floor so the pit has walls).
	var ring_h := -PIT_FLOOR
	for spec in [[Vector3(0, 0, -8), Vector3(20, ring_h, 4)], [Vector3(0, 0, 8), Vector3(20, ring_h, 4)],
			[Vector3(-8, 0, 0), Vector3(4, ring_h, 12)], [Vector3(8, 0, 0), Vector3(4, ring_h, 12)]]:
		box(c, spec[0] + Vector3(0, -ring_h / 2.0, 0), spec[1], grate)
	box(c, Vector3(0, PIT_FLOOR - 0.25, 0), Vector3(PIT * 2, 0.5, PIT * 2), deckm)  # pit floor
	box(c, Vector3(0, -0.2, 0), Vector3(PIT * 2, 0.4, 2.0), grate)                   # bridge
	# Hazard stripes along the pit edge.
	for z in [-PIT, PIT]:
		box(c, Vector3(0, 0.01, z + (0.15 if z < 0 else -0.15) * -1), Vector3(PIT * 2, 0.02, 0.3), hazard, false)
	for x in [-PIT, PIT]:
		box(c, Vector3(x - (0.15 if x < 0 else -0.15), 0.01, 0), Vector3(0.3, 0.02, PIT * 2), hazard, false)
	# Railings on the bridge (low, so you can still jump off into the pit).
	for z in [-1.0, 1.0]:
		box(c, Vector3(0, 0.55, z), Vector3(PIT * 2, 0.08, 0.08), trim, false)
		for x in [-4.5, -1.5, 1.5, 4.5]:
			box(c, Vector3(x, 0.3, z), Vector3(0.08, 0.6, 0.08), trim, false)
	# Ramps down into each half of the pit.
	wedge(c, Vector3(0, PIT_FLOOR, -3.6), Vector3(-PIT, 0, -3.6), 2.6, rampm)
	wedge(c, Vector3(0, PIT_FLOOR, 3.6), Vector3(PIT, 0, 3.6), 2.6, rampm)
	# Layout pass 2: catwalks along the north and south hub walls, 3.6 m up, over
	# the doorways. Height with a cost: one stair and one jump pad each, and the
	# whole pit can see you up there (round 3: the hub was all ground fighting).
	for sd: float in [-1.0, 1.0]:
		var cz := sd * 8.8
		box(c, Vector3(0, 3.45, cz), Vector3(19.4, 0.3, 1.8), grate)
		box(c, Vector3(0, 4.1, cz - sd * 0.95), Vector3(15.8, 1.0, 0.1), trim)   # low lip on the pit side, open at both stairs (floor stair and deck stair)
		# stair along the side wall, clear of the side doorway (|z| < 2)
		wedge(c, Vector3(sd * 8.9, 0, sd * 2.4), Vector3(sd * 8.9, 3.6, sd * 7.9), 1.8, grate)
	# Walls: doorways to the four spokes, big windows high up.
	for spec in [[Vector3(-10, 0, -10), Vector3(10, 0, -10)], [Vector3(10, 0, -10), Vector3(10, 0, 10)],
			[Vector3(10, 0, 10), Vector3(-10, 0, 10)], [Vector3(-10, 0, 10), Vector3(-10, 0, -10)]]:
		wall(c, spec[0], spec[1], 5.0, 0.6, hullm, 4.0, 3.4)
		var mid: Vector3 = (spec[0] + spec[1]) / 2.0
		var along: Vector3 = (spec[1] - spec[0]).normalized()
		box(c, mid + Vector3.UP * 6.25, Vector3(absf(along.x) * 20 + absf(along.z) * 0.2, 2.5, absf(along.z) * 20 + absf(along.x) * 0.2), glass)
		box(c, mid + Vector3.UP * 8.25, Vector3(absf(along.x) * 20 + absf(along.z) * 0.6, 1.5, absf(along.z) * 20 + absf(along.x) * 0.6), hullm)
	# roof (expansion: two stair hatches up to the observation deck, at the catwalk stair tops)
	_roof_with_hatches(c, h)
	# Big glass dome over the pit.
	box(c, Vector3(0, h + 0.3, 0), Vector3(8, 0.4, 8), glass)
	lamp(c, Vector3(0, 7.5, 0), Color(0.72, 0.93, 1.0), 3.4, 19.0, true)   # daylight from the skylight
	for wp in [Vector3(0, 2.9, -8.2), Vector3(8.6, 3.6, 0), Vector3(0, 2.9, 8.2), Vector3(-8.6, 3.6, 0)]:
		lamp(c, wp, Color(1.0, 0.72, 0.42), 2.2, 8.5)   # warm pools at the four doors
	for p in [Vector3(-8, 4.2, -8), Vector3(8, 4.2, -8), Vector3(8, 4.2, 8), Vector3(-8, 4.2, 8)]:
		var al := lamp(c, p, Color(1.0, 0.15, 0.1), 0.0, 12.0)
		alarm_lights.append(al)
		box(c, p + Vector3(0, 0.3, 0), Vector3(0.3, 0.2, 0.3), _glow(Color(0.8, 0.1, 0.08)), false)
	# Water that rises and falls in the pit.
	water = MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(PIT * 2 - 0.02, 0.1, PIT * 2 - 0.02)
	water.mesh = wm
	water_mat = StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.1, 0.45, 0.55, 0.7)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.metallic = 0.2
	water_mat.roughness = 0.08
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.02, 0.12, 0.15)
	water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.material_override = water_mat
	if REAL:   # next round: ripples, murky depth, refraction and foam at the pit walls
		water.material_override = preload("res://scripts/art/water.gd").material("pit")
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(water)
	_set_water(WATER_LOW)


func _glow(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.0
	return m


## A glass tunnel from the centre chamber to a pod (built facing -Z, then rotated).
func _spoke(h: Node3D) -> void:
	# layout pass 3: a side opening 4.7 m along, where the cross link leaves
	_tunnel(h, Vector3(0, 0, -10.3), Vector3(0, 0, -19.7), 4.0, [[1.0, 4.7, 3.2]])
	# Layout pass 3 (heavy): a cross link from each spoke to the outer ring, turning
	# the same way each time, so routes loop instead of dead-ending in a pod
	# (round 3: the centre won and the ring and corners sat empty).
	_tunnel(h, Vector3(2.2, 0, -15.0), Vector3(CORNER - 1.6, 0, -15.0), 3.0)


## Glass tunnel between two floor points (axis-aligned), width w, 3.4 m high.
## gaps: [[side (-1/1 along the tunnel's side axis), metres from a, width], ...]
## leave an opening in that side wall for a joining tunnel.
func _tunnel(parent: Node3D, a: Vector3, b: Vector3, w: float, gaps: Array = []) -> void:
	var d := b - a
	var length := d.length()
	var dir := d / length
	var mid := (a + b) / 2.0
	var side := Vector3(absf(dir.z), 0, absf(dir.x))
	var lenv := _len(dir, length)
	var panes: Array = []
	var ribs: Array = []
	var gt := parent.global_transform
	var gs := gt.basis * dir.cross(Vector3.UP)   # the side detail/underwater.gd calls +1
	box(parent, mid + Vector3(0, -0.25, 0), lenv + side * w + Vector3(0, 0.5, 0), floorm)
	sill(parent, mid + Vector3(0, -0.25, 0), lenv + side * w + Vector3(0, 0.5, 0), dir, floorm)
	for s in [-1.0, 1.0]:
		var cuts: Array = []
		for g in gaps:
			if float(g[0]) == s:
				cuts.append([float(g[1]) - float(g[2]) / 2.0, float(g[1]) + float(g[2]) / 2.0])
		var t0 := 0.0
		cuts.sort_custom(func(x, y): return x[0] < y[0])
		cuts.append([length, length])
		for cut in cuts:
			var seg: float = float(cut[0]) - t0
			if seg > 0.05:
				var sm := a + dir * (t0 + seg / 2.0)
				panes.append([gt * (a + dir * t0), gt * (a + dir * (t0 + seg)), gt.basis * (side * s)])
				box(parent, sm + side * s * (w / 2.0 + 0.1) + Vector3(0, 1.7, 0), _len(dir, seg) + side * 0.2 + Vector3(0, 3.4, 0), glass)
			t0 = maxf(t0, float(cut[1]))
	box(parent, mid + Vector3(0, 3.55, 0), lenv + side * (w + 0.4) + Vector3(0, 0.3, 0), glass)
	# Metal ribs every 2.5 m.
	var n := int(length / 2.5)
	for i in range(n + 1):
		var p := a + dir * (length * i / maxf(n, 1))
		var tt := length * i / maxf(n, 1)
		var opened := [false, false]
		for s in [-1.0, 1.0]:
			var open := false
			for g in gaps:
				if float(g[0]) == s and absf(tt - float(g[1])) < float(g[2]) / 2.0 + 0.2:
					open = true
			if open:
				opened[1 if (gt.basis * (side * s)).dot(gs) > 0.0 else 0] = true
			if not open:
				box(parent, p + side * s * (w / 2.0 + 0.15) + Vector3(0, 1.75, 0), side * 0.3 + _len(dir, 0.25) + Vector3(0, 3.5, 0), trim, false)
		ribs.append([gt * p, opened[0], opened[1]])
		box(parent, p + Vector3(0, 3.75, 0), side * (w + 0.6) + _len(dir, 0.25) + Vector3(0, 0.25, 0), trim, false)
	var x := parent.global_transform
	tunnel_log.append({"a": x * a, "b": x * b, "w": w, "panes": panes, "ribs": ribs})
	lamp(parent, mid + Vector3(0, 2.9, 0), Color(1.0, 0.8, 0.56), 1.15, 8.0)   # warm inside, blue outside


## A pod: 12x12 room, front (+Z local) faces the centre. Mezzanine along the back
## wall at 3.5 m, reached by a solid ramp in the middle. Side doors near the front.
func _pod(h: Node3D) -> void:
	var hh := 7.0
	box(h, Vector3(0, -0.25, 0), Vector3(12, 0.5, 12), deckm)
	box(h, Vector3(0, hh + 0.25, 0), Vector3(12.6, 0.5, 12.6), hullm)
	wall(h, Vector3(-6, 0, 6), Vector3(6, 0, 6), hh, 0.6, hullm, 4.0, 3.4)          # front, to the centre
	wall(h, Vector3(-6, 0, -6), Vector3(6, 0, -6), hh, 0.6, hullm)                  # back
	# Side doors 2.5 m towards the front, lining up with the corner rooms.
	var side_at := (POD_DIST - CORNER + 6.0) / 12.0
	wall(h, Vector3(6, 0, -6), Vector3(6, 0, 6), hh, 0.6, hullm, 3.0, 3.4, side_at)
	wall(h, Vector3(-6, 0, -6), Vector3(-6, 0, 6), hh, 0.6, hullm, 3.0, 3.4, side_at)
	# Mezzanine and its ramp.
	box(h, Vector3(0, 3.3, -4.0), Vector3(11.4, 0.4, 4.0), grate)
	box(h, Vector3(0, 4.05, -1.95), Vector3(11.4, 0.1, 0.1), trim, false)  # rail
	for x in [-5.0, -2.5, 2.5, 5.0]:
		box(h, Vector3(x, 3.75, -1.95), Vector3(0.1, 0.9, 0.1), trim, false)
	wedge(h, Vector3(5.0, 0, -0.8), Vector3(-1.0, 3.5, -0.8), 2.4, rampm)  # runs sideways, leaves the doors clear
	# Portholes on the back wall, looking out to sea.
	for x in [-3.5, 0.0, 3.5]:
		_porthole(h, Vector3(x, 5.2, -5.68))
	# Crates for cover on the ground floor.
	var c1 := box(h, Vector3(-3.8, 0.6, 1.5), Vector3(1.2, 1.2, 1.2), trim)
	var c2 := box(h, Vector3(3.8, 0.6, 2.9), Vector3(1.2, 1.2, 1.6), trim)
	if REAL:   # same solid blocks, dressed as cases and drums
		c1.visible = false
		c2.visible = false
		Props.place(h, "underwater", "crates", Vector3(-3.8, 0, 1.5), {"fit": Vector3(1.25, 1.25, 1.25)})
		Props.place(h, "underwater", "barrels", Vector3(3.8, 0, 2.9), {"fit": Vector3(1.25, 1.25, 1.65)})
	lamp(h, Vector3(-0.5, 5.7, 3.4), Color(1.0, 0.86, 0.66), 3.2, 13.0)   # in front of the ramp, so its side is lit
	lamp(h, Vector3(0, 2.6, -4.2), Color(1.0, 0.66, 0.36), 1.9, 7.5)


func _porthole(parent: Node3D, pos: Vector3) -> void:
	var ring := CSGTorus3D.new()
	ring.inner_radius = 0.45
	ring.outer_radius = 0.62
	ring.sides = 10
	ring.ring_sides = 4
	ring.material = trim
	ring.position = pos
	ring.rotation_degrees.x = 90
	parent.add_child(ring)
	var disc := CSGCylinder3D.new()
	disc.radius = 0.46
	disc.height = 0.05
	disc.sides = 10
	disc.material = port_mat
	disc.position = pos
	disc.rotation_degrees.x = 90
	parent.add_child(disc)


## Corner room. Expansion (Joe, 2026-12-20: "more expansive"): was a 10 x 10 room
## with a low ceiling; now a 16 x 16 two-storey lab grown outwards (the inner walls
## and their doors stay where the ring tunnels meet them), with an L-shaped
## mezzanine along the two outer walls and a ramp up the middle.
func _corner(center: Vector3) -> void:
	var cc := center + Vector3(signf(center.x), 0, signf(center.z)) * CORNER_GROW
	var h := holder("Corner", cc)
	var hh := 7.5
	var r := 5.0 + CORNER_GROW   # half size
	box(h, Vector3(0, -0.25, 0), Vector3(r * 2, 0.5, r * 2), deckm)
	box(h, Vector3(0, hh + 0.25, 0), Vector3(r * 2 + 0.6, 0.5, r * 2 + 0.6), hullm)
	var sx := -signf(center.x)  # side facing the north/south pod (towards x = 0)
	var sz := -signf(center.z)  # side facing the east/west pod (towards z = 0)
	# inner walls keep their doors on the old room's centre line (CORNER_GROW from ours)
	wall(h, Vector3(sx * r, 0, -r), Vector3(sx * r, 0, r), hh, 0.6, hullm, 3.0, 3.4, (sz * CORNER_GROW + r) / (r * 2))
	wall(h, Vector3(-sx * r, 0, -r), Vector3(-sx * r, 0, r), hh, 0.6, hullm)
	wall(h, Vector3(-r, 0, sz * r), Vector3(r, 0, sz * r), hh, 0.6, hullm, 3.0, 3.4, (sx * CORNER_GROW + r) / (r * 2))
	wall(h, Vector3(-r, 0, -sz * r), Vector3(r, 0, -sz * r), hh, 0.6, hullm)
	# L-shaped mezzanine along the outer walls, 3.5 m up, and a ramp to it
	var mz := 3.5
	var md := 4.0
	box(h, Vector3(-sx * (r - md / 2.0), mz - 0.2, 0), Vector3(md, 0.4, r * 2), grate)
	box(h, Vector3(0, mz - 0.2, -sz * (r - md / 2.0)), Vector3(r * 2, 0.4, md), grate)
	box(h, Vector3(-sx * (r - md), mz + 0.45, sz * 1.0), Vector3(0.1, 0.9, r * 2 - 2.0 - md), trim, false)   # rails (looks only)
	box(h, Vector3(sx * 1.0, mz + 0.45, -sz * (r - md)), Vector3(r * 2 - 2.0 - md, 0.9, 0.1), trim, false)
	wedge(h, Vector3(sx * 1.0, 0, sz * 3.0), Vector3(sx * 1.0, mz, -sz * (r - md)), 2.4, rampm)
	# cover: crates on the floor, lab benches on the mezzanine
	for cv in [[Vector3(sx * 4.5, 0, -sz * 0.5), Vector3(2.4, 1.1, 1.0)], [Vector3(-sx * 3.0, 0, sz * 4.0), Vector3(1.2, 1.2, 1.2)], [Vector3(sx * 4.0, 0, sz * 4.5), Vector3(1.2, 1.2, 1.6)]]:
		var cb := box(h, cv[0] + Vector3(0, cv[1].y / 2.0, 0), cv[1], trim)
		if REAL:
			cb.visible = false
			Props.place(h, "underwater", "crates", cv[0], {"fit": cv[1] + Vector3(0.05, 0.05, 0.05)})
	for bp in [Vector3(-sx * (r - 1.0), mz, -sz * 0.5), Vector3(-sx * 1.5, mz, -sz * (r - 1.0))]:
		var bench := box(h, bp + Vector3(0, 0.5, 0), Vector3(1.0 if absf(bp.x) > absf(bp.z) else 2.6, 1.0, 2.6 if absf(bp.x) > absf(bp.z) else 1.0), trim)
		if REAL:
			bench.visible = false
			Props.place(h, "underwater", "console", bp, {"fit": bench.size})
	_porthole(h, Vector3(-sx * 3.0, 2.0, -sz * (r - 0.32)))
	_porthole(h, Vector3(-sx * (r - 0.32), 5.6, sz * 2.0))
	_porthole(h, Vector3(sx * 2.0, 5.6, -sz * (r - 0.32)))
	lamp(h, Vector3(sx * 4.0, 6.2, sz * 2.0), Color(1.0, 0.84, 0.62), 3.0, 15.0)
	lamp(h, Vector3(-sx * 4.2, 2.9, sz * 1.0), Color(1.0, 0.68, 0.38), 1.7, 9.0)


## The hub roof with the two stair hatches to the observation deck cut out.
func _roof_with_hatches(c: Node3D, h: float) -> void:
	# each hatch ends exactly where its stair does, so there is no gap at the top step
	var holes := [[-STAIR_X - 1.1, -3.8, -STAIR_X + 1.1, 1.1], [STAIR_X - 1.1, -1.1, STAIR_X + 1.1, 3.8]]
	var xs: Array = [-10.5, 10.5]
	var zs: Array = [-10.5, 10.5]
	for hh in holes:
		xs.append_array([hh[0], hh[2]])
		zs.append_array([hh[1], hh[3]])
	xs.sort()
	zs.sort()
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var z0: float = zs[j]
			var z1: float = zs[j + 1]
			if x1 - x0 < 0.01 or z1 - z0 < 0.01:
				continue
			var inside := false
			for hh in holes:
				if (x0 + x1) / 2.0 > hh[0] and (x0 + x1) / 2.0 < hh[2] and (z0 + z1) / 2.0 > hh[1] and (z0 + z1) / 2.0 < hh[3]:
					inside = true
			if not inside:
				box(c, Vector3((x0 + x1) / 2.0, h + 0.25, (z0 + z1) / 2.0), Vector3(x1 - x0, 0.5, z1 - z0), hullm)


## Observation deck (expansion 2026-12-20): on top of the central chamber, under a
## glass dome with the sea all round. A stair climbs from the east end of the north
## catwalk (and the west end of the south one) through a hatch in the roof. The old
## skylight over the pit is solid glass you can stand on.
func _obs_deck() -> void:
	var c := holder("ObsDeck", Vector3.ZERO)
	var y := DECK_Y
	for sd: float in [-1.0, 1.0]:
		# stair from the catwalk (3.6 m) up the side wall to the deck
		stairs(c, Vector3(-sd * STAIR_X, 3.6, sd * 8.0), Vector3(-sd * STAIR_X, y, -sd * 3.8), 1.8, grate, trim)
	# deck floor (the roof, with the two stair hatches cut out)
	var gl := glass_mat(Color(0.6, 0.85, 0.95, 0.12))
	box(c, Vector3(0, y + 0.02, 0), Vector3(16.0, 0.04, 16.0), deckm, false)
	# glass dome: low glass walls with frames round the deck, and a glass roof
	var dh := 3.6
	for s: float in [-1.0, 1.0]:
		box(c, Vector3(0, y + dh / 2.0, s * 10.3), Vector3(21.0, dh, 0.2), gl)
		box(c, Vector3(s * 10.3, y + dh / 2.0, 0), Vector3(0.2, dh, 21.0), gl)
		for t in [-10.0, -5.0, 0.0, 5.0, 10.0]:
			box(c, Vector3(t, y + dh / 2.0, s * 10.35), Vector3(0.3, dh, 0.3), trim, false)
			box(c, Vector3(s * 10.35, y + dh / 2.0, t), Vector3(0.3, dh, 0.3), trim, false)
	box(c, Vector3(0, y + dh + 0.1, 0), Vector3(21.0, 0.2, 21.0), gl)
	for t in [-5.0, 0.0, 5.0]:
		box(c, Vector3(t, y + dh + 0.25, 0), Vector3(0.25, 0.25, 21.0), trim, false)
		box(c, Vector3(0, y + dh + 0.25, t), Vector3(21.0, 0.25, 0.25), trim, false)
	# cover: consoles, a periscope column, specimen tanks
	for cp in [[Vector3(-6.0, y, -6.0), Vector3(2.4, 1.1, 1.0)], [Vector3(6.0, y, 6.0), Vector3(2.4, 1.1, 1.0)], [Vector3(-6.5, y, 5.5), Vector3(1.0, 1.1, 2.4)], [Vector3(6.5, y, -5.5), Vector3(1.0, 1.1, 2.4)]]:
		var cb := box(c, cp[0] + Vector3(0, cp[1].y / 2.0, 0), cp[1], trim)
		if REAL:
			cb.visible = false
			Props.place(c, "underwater", "console", cp[0], {"fit": cp[1]})
	for tp in [Vector3(-7.5, y, 0.0), Vector3(7.5, y, 0.0)]:
		var tk := CSGCylinder3D.new()
		tk.radius = 0.9
		tk.height = 2.6
		tk.position = tp + Vector3(0, 1.3, 0)
		tk.material = glass_mat(Color(0.3, 0.7, 0.6, 0.4))
		tk.use_collision = true
		c.add_child(tk)
	lamp(c, Vector3(0, y + 2.6, 0), Color(0.6, 0.88, 1.0), 1.1, 13.0)
	lamp(c, Vector3(0, y + 1.6, -8.0), Color(1.0, 0.74, 0.45), 2.4, 9.0)
	lamp(c, Vector3(0, y + 1.6, 8.0), Color(1.0, 0.74, 0.45), 2.4, 9.0)


## Outer ring: glass tunnels from each pod's side doors to the corner rooms.
func _ring_tunnels() -> void:
	var off := CORNER  # the pods' side doors and the corner rooms' doors line up here
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# layout pass 3: half the ring tunnels open on the inner side where a
			# spoke's cross link joins them (8.7 m along, at x or z = ±15)
			var gx: Array = [[-sz, 8.7, 3.2]] if sx * sz > 0.0 else []
			var gz: Array = [[-sx, 8.7, 3.2]] if sx * sz < 0.0 else []
			# North/south pod to corner: runs along X.
			_tunnel(self, Vector3(sx * 6.3, 0, sz * off), Vector3(sx * (CORNER - 5.3), 0, sz * off), 3.0, gx)
			# East/west pod to corner: runs along Z.
			_tunnel(self, Vector3(sx * off, 0, sz * 6.3), Vector3(sx * off, 0, sz * (CORNER - 5.3)), 3.0, gz)


# ---------------------------------------------------------------- flooding

func _set_water(y: float) -> void:
	water_y = y
	var size_y := maxf(y - PIT_FLOOR + 0.4, 0.1)
	(water.mesh as BoxMesh).size.y = size_y
	water.position.y = y - size_y / 2.0
	water.visible = y > PIT_FLOOR + 0.05


func _flood_tick(delta: float) -> void:
	_phase_t += delta
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and _phase_t >= CYCLE[_phase][1]:
		_set_phase.rpc((_phase + 1) % CYCLE.size(), 0.0)
	elif not multiplayer.has_multiplayer_peer() and _phase_t >= CYCLE[_phase][1]:
		_set_phase((_phase + 1) % CYCLE.size(), 0.0)
	var state: String = CYCLE[_phase][0]
	var frac := clampf(_phase_t / CYCLE[_phase][1], 0.0, 1.0)
	match state:
		"drained", "warning":
			_set_water(WATER_LOW)
		"filling":
			_set_water(lerpf(WATER_LOW, WATER_HIGH, frac))
		"flooded":
			_set_water(WATER_HIGH + sin(Time.get_ticks_msec() * 0.002) * 0.05)
		"draining":
			_set_water(lerpf(WATER_HIGH, WATER_LOW, frac))
	var flash := state in ["warning", "filling", "draining"] and fmod(_phase_t, 0.8) < 0.4
	for l in alarm_lights:
		l.light_energy = 2.5 if flash else 0.0
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and water_y > PIT_FLOOR + 1.0:
		_drown(delta)


## Host only: anyone whose head is under the water takes damage.
func _drown(delta: float) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if not (p is Node3D) or not p.get("alive"):
			continue
		var pos: Vector3 = p.global_position
		if absf(pos.x) < PIT and absf(pos.z) < PIT and pos.y + 1.5 < water_y:
			p.server_take_damage(DROWN_DPS * delta, p.peer_id, {"w": "drown"})


## Dev helper for screenshots: jump straight to the flooded state.
func debug_flood() -> void:
	_set_phase(3, 0.0)
	_set_water(WATER_HIGH)
	for l in alarm_lights:
		l.light_energy = 2.5


@rpc("authority", "call_local", "reliable")
func _set_phase(phase: int, t: float) -> void:
	_phase = phase
	_phase_t = t
	flood_state = CYCLE[phase][0]


@rpc("any_peer", "reliable")
func _ask_state() -> void:
	if multiplayer.is_server():
		_set_phase.rpc_id(multiplayer.get_remote_sender_id(), _phase, _phase_t)


# ---------------------------------------------------------------- pickups and spawns

## Weapon spots by tier and role (scripts/loadout.gd picks the actual weapons).
## The power spot in the pit can only be reached while the water is out.
func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(1.0, 0.0, -17.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(1.0, 0.0, 16.0)],  # 6-player spot
		["PitPower", "power", "close", Vector3(3, PIT_FLOOR, -3.6)],
		["NorthLedge", "power", "long", Vector3(22, 0, 22)],  # layout pass 1: off the camped ledge, into the open SE corner
		["EastPod", "heavy", "close", Vector3(POD_DIST, 0, 0)],
		["WestPod", "heavy", "close", Vector3(-POD_DIST, 0, 0)],
		["NorthEastCorner", "standard", "close", Vector3(CORNER - 2.0, 0, -CORNER + 2.0)],
		["SouthWestCorner", "standard", "close", Vector3(-CORNER + 2.0, 0, CORNER - 2.0)],
		["SouthLedge", "standard", "long", Vector3(3.0, 3.5, POD_DIST + 4.0)],
		["ObsDeck", "heavy", "long", Vector3(0, DECK_Y, -8.0)],                       # expansion: observation deck
		["LabNE", "standard", "any", Vector3(CORNER + 8.5, 3.5, -CORNER + 1.0)],      # expansion: corner lab mezzanines
		["LabSW", "standard", "any", Vector3(-CORNER - 8.5, 3.5, CORNER - 1.0)],
		["LabSE", "standard", "any", Vector3(CORNER + 8.5, 3.5, CORNER - 1.0)],       # layout fix 2026-12-21: every corner lab has a gun
	], [
		["Overshield", "overshield", Vector3(0, 3.5, POD_DIST + 4.0)],
		["Camo", "camo", Vector3(0, 3.5, -POD_DIST - 4.0)],  # the north ledge keeps a power-up
		["SpeedBoost", "speed", Vector3(-CORNER, 0, -CORNER)],
		# Layout fix (2026-12-21, bot test round 4: the hub and pit held the fights, the
		# corner labs sat empty): the damage boost left the pit for the north-west lab's
		# mezzanine, the one corner with nothing up top.
		["DamageBoost", "damage", Vector3(-CORNER + 1.0, 3.5, -CORNER - 8.5)],
	])


func _spawns() -> void:
	for c in [Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		spawn(c * CORNER + Vector3(0, 0.2, 0))
	for d in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]:
		spawn(d * (POD_DIST - 2.0) + Vector3(0, 0.2, 0))
	# extra spawns for 6 players (tools/spawn_finder)
	# (1, -9.5) and (1, 10) left the hub spokes 2026-12-21: 31 deaths beside them in 3 matches (bot test round 5).
	for extra in [Vector3(11.5, 0.2, -23.0), Vector3(-12.5, 0.2, 23.6)]:   # levelling: was hard against a wall
		spawn(extra)
	# expansion: the bigger corner labs (mezzanine) and the observation deck
	for c in [Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		spawn(Vector3(c.x * (CORNER + 8.5), 3.7, c.z * (CORNER - 1.0)))
	for dp in [Vector3(-4.0, DECK_Y + 0.2, 7.5), Vector3(4.0, DECK_Y + 0.2, -7.5)]:
		spawn(dp)


## For bots: the pit while it floods, is flooded or drains (and 3 s before).
func bot_danger_zones() -> Array:
	var state: String = CYCLE[_phase][0]
	var soon: bool = state == "warning" or (state == "drained" and CYCLE[_phase][1] - _phase_t <= 3.0)
	if soon or state in ["filling", "flooded", "draining"]:
		return [AABB(Vector3(-PIT, PIT_FLOOR - 1.0, -PIT), Vector3(PIT * 2, 2.6, PIT * 2))]
	return []
