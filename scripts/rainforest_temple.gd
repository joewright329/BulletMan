extends "res://scripts/art/map_kit.gd"
## Rainforest: "Jungle Temple". A stepped stone temple in a clearing, ringed by
## giant trees with treehouse platforms and rope bridges up to the temple top.
## Identity: medium-close range and cover that hides you but doesn't stop
## bullets (thick bushes and ferns), a tunnel through the temple base, and
## high treehouse perches joined to the shrine by bridges.
## Twist (movement never changes): a monsoon downpour rolls in every ~75 s.
## For 20 s heavy rain and mist cut sight down (to ~40 m, was a few metres), the light drops and
## lightning flashes, so the treehouse snipers lose their view and the fight
## closes in around the temple.

const Atmos := preload("res://scripts/art/atmos.gd")
const Props := preload("res://scripts/art/props.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
## Photographic Meshy surfaces (map upgrade 2026-12-18); false = the old code-drawn look.
const REAL := true

## The clear-weather look (graphics swarm, 2026-12-22): strong warm sun, thin mist.
const SUN := 2.1
const AMBIENT := 0.42
const MIST_CLEAR := 0.0045
const MIST := Color(0.44, 0.54, 0.52)

const T1 := 3.0      # temple first step height (tunnel runs underneath)
const T2 := 5.5      # temple top height
const TREE := 22.0   # giant trees sit at (±TREE, ±TREE)
const DECK := 6.0    # treehouse deck height

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-34, 0.2, -10), Vector3(36, 0.2, 14)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const JUMP_PADS := [[Vector3(-12, 0, 14), Vector3(-20, 6, 20)], [Vector3(32, 0, -20), Vector3(22, 6, -20)]]

## Undersides of the giant trees' crowns, read off the tree models: where vines can hang from.
const CROWN_VINES := [Vector3(30.3, 16.7, 20.6), Vector3(20.3, 16.5, 29.4), Vector3(24.0, 17.5, 26.7), Vector3(14.8, 19.5, 27.4),
	Vector3(25.6, 16.9, -27.7), Vector3(17.8, 17.4, -25.2), Vector3(17.5, 19.2, -15.3), Vector3(25.2, 18.0, -24.3),
	Vector3(-28.0, 16.9, 26.6), Vector3(-21.2, 15.1, 14.5), Vector3(-25.9, 18.1, 17.1), Vector3(-15.3, 17.5, 16.9),
	Vector3(-24.8, 18.7, -20.4), Vector3(-13.9, 18.8, -26.0), Vector3(-20.1, 17.5, -15.5), Vector3(-30.0, 17.6, -21.2)]

const BOT_ROUTES := {
	"north stairs": [Vector3(0, 0, -20), Vector3(0, T2, -3)],
	"south stairs": [Vector3(0, 0, 20), Vector3(0, T2, 3)],
	"tunnel": [Vector3(-12, 0, 0), Vector3(12, 0, 0)],
	"west step": [Vector3(-17, 0, 5), Vector3(-6, T1, 5)],
	"east step": [Vector3(17, 0, -5), Vector3(6, T1, -5)],
	"NW tree": [Vector3(-22, 0, -12), Vector3(-22, DECK, -18), Vector3(-6, T2, -4)],
	"SE tree": [Vector3(22, 0, 12), Vector3(22, DECK, 18), Vector3(6, T2, 4)],
	"river": [Vector3(31, 0, -25), Vector3(31, 0, 25)],
}

var look_views := [
	[Vector3(-14, 1.7, 18), Vector3(0, 3, 0)],          # temple from the south-west
	[Vector3(0, T2 + 1.7, -3), Vector3(-20, 6, -20)],    # from the shrine to a treehouse
	[Vector3(-22, DECK + 1.7, -19), Vector3(0, 5, 0)],   # treehouse view of the temple
	[Vector3(-11, 1.7, 0.2), Vector3(10, 1.5, 0)],       # through the tunnel
	[Vector3(26, 1.7, 26), Vector3(32, 2, -20)],         # along the river
	[Vector3(30, 45, 50), Vector3(0, 0, 0)],             # overview
]

var stone: Material
var moss: Material
var mud: Material
var bark: Material
var plank: Material
var leaf: Material
var leaf_dark: Material
var sun: DirectionalLight3D
var env: Environment
var rain: CPUParticles3D
var _flash := 0.0


func _ready() -> void:
	stone = PT.material(PT.blocks([Color("6a6e5c"), Color("767a66"), Color("828670")], Color("3a3e30"), 61), 2.0)
	moss = PT.material(PT.blocks([Color("3e5a30"), Color("4a6436"), Color("566a3e")], Color("22301a"), 62), 2.0)
	mud = PT.material(PT.sand([Color("3a2c1c"), Color("443422"), Color("3a4620"), Color("465226")], 63), 3.0)
	bark = PT.material(PT.planks([Color("4a3424"), Color("54402c"), Color("5e4832")], Color("2a1e14"), 64), 2.0)
	plank = PT.material(PT.planks([Color("7a5a38"), Color("8a6a44"), Color("94744c")], Color("3a2a1a"), 65), 1.5)
	leaf = PT.material(PT.sand([Color("1e4a1a"), Color("2a5a20"), Color("366a28"), Color("1a3a16")], 66), 1.5)
	leaf_dark = PT.material(PT.sand([Color("12281a"), Color("1a3420"), Color("224026")], 67), 2.0)
	if REAL:
		stone = RM.surface("rainforest", "stone", 2.5, {"grime": 0.6, "cover": 0.85, "cover_name": "moss_carpet", "cover_tile": 1.8, "tint": Color(1.0, 0.95, 0.86)})
		moss = RM.surface("rainforest", "moss", 2.5, {"grime": 0.4, "tint": Color(1.22, 1.2, 1.05)})
		mud = RM.surface("rainforest", "mud", 4.0, {"two_scale": 0.7, "grime": 0.0, "macro": 0.5})
		bark = RM.surface("rainforest", "bark", 2.0, {"grime": 0.4})
		plank = RM.surface("rainforest", "plank", 1.6, {"grime": 0.5})
		leaf = RM.surface("rainforest", "leaf", 2.0, {"grime": 0.0})
		leaf_dark = RM.surface("rainforest", "leaf", 2.6, {"grime": 0.0, "tint": Color(0.55, 0.6, 0.55)})
	_environment()
	_ground()
	_temple()
	for sx in [1.0, -1.0]:
		for sz in [1.0, -1.0]:
			_tree(Vector3(sx * TREE, 0, sz * TREE))
	_river()
	_cover()
	_flank_towers()
	_set_pieces()
	_rain()
	_pickups()
	_spawns()
	train_stop(Vector3(-30, 0, 24), 0)  # Hitari-san's Line 9
	phases = [["clear", 50.0], ["gathering", 5.0], ["downpour", 20.0], ["easing", 5.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("4a7a98")
	sm.sky_horizon_color = Color("8aa890")
	sm.ground_bottom_color = Color("2a3a22")
	sm.ground_horizon_color = Color("8a9a80")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# 2026-12-22: cool sky light in the shade against a warm sun. It was all one green.
	env.ambient_light_color = Color(0.62, 0.78, 0.86)
	env.ambient_light_energy = AMBIENT
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = MIST
	env.fog_density = MIST_CLEAR
	env.fog_sky_affect = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): green mist with sun shafts through the canopy
	# 2026-12-21 (Joe: the level "greys out" as you move): the mist was 0.035 thick with a
	# strong forward glow (0.75), so turning toward the sun or walking up to a tree washed the
	# whole view beige-grey. Thinner and less sun-facing; the canopy shafts stay.
	Atmos.air(env, {"density": 0.006, "albedo": Color(0.94, 0.95, 0.84), "anisotropy": 0.55, "length": 64.0, "sky": 0.3})
	Atmos.grade(env, 0.96, 1.08)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3(0, 1.5, 0), "size": Vector3(16, 3, 3.2), "echo": "tunnel", "wet": 0.6, "music": -6.0, "muffle": 1500.0},
	])   # echo and music by area
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_color = Color(1.0, 0.91, 0.72)
	sun.light_energy = SUN
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)


func _ground() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(90, 1, 90), mud)
	# The jungle carries on past the edge: mossy boulders and roots you can't
	# climb out over (an invisible wall stops you), then thick forest beyond.
	seed(4141)
	box(self, Vector3(0, -0.52, 0), Vector3(260, 1, 260), mud, false)
	edge_line(39.5, 39.5, moss, 0.9, 2.4, 41, 2.0, 0.0, 0.0, true)   # lid: glitch fix 2026-12-21 (edge rocks were climbable)
	barrier_ring(39.5, 39.5)
	for p in ring_points(39.5, 39.5, 3.0, 30.0, 70, 42):
		var t := CSGCylinder3D.new()
		var th := randf_range(12.0, 22.0)
		t.radius = randf_range(0.6, 1.5)
		t.height = th
		t.sides = 7
		t.material = bark
		t.position = p + Vector3(0, th / 2.0, 0)
		var c := randf_range(7.0, 13.0)
		var yaw := randf() * 360.0
		# Free upgrade (2026-12-20): a clearing in the north treeline lines up with the
		# hero pyramid behind it (landmarks.gd, at x -6), so it shows from the ground.
		if p.z < -40.0 and p.x > -26.0 and p.x < 14.0:
			continue
		if REAL:   # batch 1: real jungle trees in place of cylinders and leaf blocks
			Props.place(self, "rainforest", ["tree1", "tree2", "tree1", "palm"][int(th) % 4], p, {"height": th + 6.0, "yaw": yaw, "metal": false})
			continue
		add_child(t)
		box(self, p + Vector3(0, th, 0), Vector3(c, c * 0.35, c), leaf if t.sides % 2 == int(th) % 2 else leaf_dark, false).rotation.y = randf() * TAU
	for p in ring_points(39.5, 39.5, 1.0, 8.0, 40, 43):  # undergrowth
		var k := randf_range(1.5, 3.0)
		if REAL:
			Props.place(self, "rainforest", "bush", p, {"height": k * 0.9, "yaw": randf() * 360.0, "metal": false, "shadow": false})
			continue
		box(self, p + Vector3(0, k * 0.4, 0), Vector3(k, k * 0.8, k), leaf_dark, false).rotation.y = randf() * TAU
	# rocky outcrop and waterfall into the river from the north
	box(self, Vector3(31, 6, -42), Vector3(10, 12, 5), moss, false)
	var fall := glow(Color(0.75, 0.9, 1.0), 0.3)
	fall.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fall.albedo_color.a = 0.7
	box(self, Vector3(31, 6, -38.8), Vector3(5, 12, 0.3), fall, false)


func _temple() -> void:
	var h := holder("Temple", Vector3.ZERO)
	# first step: two halves either side of the E-W tunnel, joined by a roof above it
	box(h, Vector3(0, T1 / 2.0, -4.8), Vector3(16, T1, 6.4), stone)
	box(h, Vector3(0, T1 / 2.0, 4.8), Vector3(16, T1, 6.4), stone)
	# second step (also the tunnel roof)
	box(h, Vector3(0, (T1 + T2) / 2.0, 0), Vector3(10, T2 - T1, 10), moss)
	# stairs north and south to the top, side steps east and west to the first step
	wedge(h, Vector3(0, 0, -18), Vector3(0, T2, -5.0), 3.2, stone)
	wedge(h, Vector3(0, 0, 18), Vector3(0, T2, 5.0), 3.2, stone)
	wedge(h, Vector3(-16, 0, 5), Vector3(-7.2, T1, 5), 2.6, stone)
	wedge(h, Vector3(16, 0, -5), Vector3(7.2, T1, -5), 2.6, stone)
	# shrine on top: four pillars and a roof
	for px in [-2.2, 2.2]:
		for pz in [-2.2, 2.2]:
			box(h, Vector3(px, T2 + 1.5, pz), Vector3(0.7, 3, 0.7), stone)
	box(h, Vector3(0, T2 + 3.25, 0), Vector3(6, 0.5, 6), moss)
	box(h, Vector3(0, T2 + 3.8, 0), Vector3(3.6, 0.6, 3.6), stone)
	# idol in the middle (looks only) and torches either side of the tunnel
	if REAL:
		Props.place(h, "rainforest", "idol", Vector3(0, T2, 0), {"height": 1.8, "metal": false})
	else:
		box(h, Vector3(0, T2 + 0.6, 0), Vector3(0.8, 1.2, 0.5), glow(Color(0.9, 0.7, 0.2), 0.6), false)
	for x in [-8.6, 8.6]:
		lamp(h, Vector3(x, 2.4, 2.0), Color(1.0, 0.6, 0.25), 1.2, 7.0)
		box(h, Vector3(x, 2.2, 2.0), Vector3(0.2, 0.3, 0.2), glow(Color(1.0, 0.55, 0.2), 3.0), false)
	lamp(h, Vector3(0, 2.3, 0), Color(1.0, 0.6, 0.3), 0.8, 6.0)
	# low parapet walls on the first step (crouch cover)
	box(h, Vector3(-7.6, T1 + 0.4, -4.8), Vector3(0.6, 0.8, 4.0), stone)
	box(h, Vector3(7.6, T1 + 0.4, 4.8), Vector3(0.6, 0.8, 4.0), stone)


## A giant tree with a treehouse deck, a ramp up to it, and a rope bridge to the temple top.
func _tree(at: Vector3) -> void:
	var h := holder("Tree", at)
	var trunk := CSGCylinder3D.new()
	trunk.radius = 1.6
	trunk.height = 18.0
	trunk.sides = 10
	trunk.position = Vector3(0, 9, 0)
	trunk.material = bark
	trunk.use_collision = true
	h.add_child(trunk)
	# buttress roots (cover)
	for a in 4:
		var ang := a * PI / 2.0 + PI / 4.0
		var r := box(h, Vector3(cos(ang) * 2.0, 0.6, sin(ang) * 2.0), Vector3(2.4, 1.2, 0.5), bark)
		r.rotation.y = -ang
	# deck around the trunk on the side facing the temple
	var sx := signf(at.x)
	var sz := signf(at.z)
	box(h, Vector3(-sx * 2.0, DECK - 0.2, -sz * 2.0), Vector3(7, 0.4, 7), plank)
	for i in 2:  # railings on the two outer sides
		var off := Vector3(-sx * 2.0, DECK + 0.5, -sz * 2.0)
		if i == 0:
			box(h, off + Vector3(sx * 3.4, 0, 0), Vector3(0.15, 1.0, 7), plank)
		else:
			box(h, off + Vector3(sx * 1.5, 0, sz * 3.4), Vector3(4, 1.0, 0.15), plank)
	# ramp up along the outer x side, from the river/edge side toward the deck
	# (2026-12-20: the top used to run on under the deck to z -0.4, so the deck's edge
	# made a lip across the ramp 0.6 m above it and you got stuck; it now meets the
	# deck's edge at z 1.5)
	wedge(h, Vector3(-sx * 4.5, 0, sz * 11.0), Vector3(-sx * 4.5, DECK, sz * 1.5), 2.4, plank)
	# rope bridge from the deck corner to the temple top
	var deck_c := Vector3(-sx * 5.3, DECK, -sz * 5.3)
	var top := -at + Vector3(sx * 4.2, T2, sz * 4.2)
	slab(h, deck_c, top, 1.8, plank)
	# canopy: layered leaf blocks above (looks only, dappled shade)
	if REAL:   # batch 1: a real giant tree around the trunk, roots at its foot
		Props.place(h, "rainforest", "tree1" if sx * sz > 0.0 else "tree2", Vector3.ZERO, {"height": 27.0, "yaw": 45.0 + 90.0 * (sx + sz), "metal": false})
		Props.place(h, "rainforest", "roots", Vector3(sx * 1.5, 0, sz * 1.5), {"fit": Vector3(7, 1.2, 7), "metal": false, "sink": 0.2})
	else:
		box(h, Vector3(0, 16, 0), Vector3(16, 2.5, 16), leaf, false)
		box(h, Vector3(1.5, 18.2, -1), Vector3(10, 2, 11), leaf_dark, false)
	lamp(h, Vector3(-sx * 2.0, DECK + 2.2, -sz * 2.0), Color(1.0, 0.75, 0.4), 0.7, 6.0)


func _river() -> void:
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.25, 0.4, 0.35, 0.75)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.1
	water.metallic_specular = 0.8
	box(self, Vector3(31, 0.03, 0), Vector3(6, 0.04, 78), water, false)
	# fallen-log bridge and stepping stones (cover across the river)
	var fallen := box(self, Vector3(31, 0.45, 8), Vector3(9, 0.9, 0.9), bark)
	fallen.rotation.y = 0.15
	for z in [-14.0, -12.0, 20.0]:
		box(self, Vector3(30 + fmod(absf(z), 3.0), 0.35, z), Vector3(1.4, 0.7, 1.2), stone)


## Layout pass 3 (heavy): a ruined watchtower on each outer flank, 4 m up with
## one ramp, so the temple is not the only strong spot (round 3 heatmap:
## everything happened around the temple). Height with a cost: one way up and
## open to the treehouse decks.
func _flank_towers() -> void:
	for sd: float in [-1.0, 1.0]:
		var c := Vector3(-35, 0, 10) * sd
		box(self, c + Vector3(0, 2.0, 0), Vector3(4, 4, 4), stone)
		wedge(self, c + Vector3(0, 0, sd * 9.0), c + Vector3(0, 4.0, sd * 2.0), 2.4, stone)
		# broken parapet: a full side facing the middle, stubs on the others
		box(self, c + Vector3(sd * 1.85, 4.6, 0), Vector3(0.3, 1.2, 4.0), stone)
		box(self, c + Vector3(-sd * 1.85, 4.4, -sd * 1.0), Vector3(0.3, 0.8, 2.0), stone)
		box(self, c + Vector3(-sd * 0.8, 4.5, -sd * 1.85), Vector3(2.0, 1.0, 0.3), stone)


func _cover() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	# ruined stone walls (block bullets)
	for w in [[Vector3(-14, 0, -8), Vector3(5, 2.2, 0.8)], [Vector3(14, 0, 9), Vector3(5, 2.2, 0.8)],
			[Vector3(-9, 0, 26), Vector3(0.8, 1.6, 6)], [Vector3(9, 0, -26), Vector3(0.8, 1.6, 6)],
			[Vector3(-30, 0, 2), Vector3(0.8, 2.4, 7)], [Vector3(20, 0, 30), Vector3(6, 1.2, 0.8)],
			# layout pass 2: cover on the outer jungle flanks so they work as routes
			[Vector3(-34, 0, -22), Vector3(0.8, 1.6, 5)], [Vector3(34, 0, 22), Vector3(0.8, 1.6, 5)],
			[Vector3(-1.5, 0, -30), Vector3(6, 1.4, 0.8)], [Vector3(1.5, 0, 30), Vector3(6, 1.4, 0.8)],
			[Vector3(-22.5, 0, -31), Vector3(6, 1.2, 0.8)]]:   # was x -20: it blocked the foot of a treehouse ramp
		box(self, w[0] + Vector3(0, w[1].y / 2.0, 0), w[1], stone)
	# boulders
	for i in 10:
		var p := Vector3(rng.randf_range(-36, 36), 0, rng.randf_range(-36, 36))
		if p.length() < 18.0 or absf(p.x - 31) < 4.0:
			continue
		var s := rng.randf_range(1.2, 2.2)
		var bl := box(self, p + Vector3(0, s * 0.35, 0), Vector3(s, s * 0.7, s * 0.9), moss)
		if REAL:   # mossy boulders over the same solid block
			bl.visible = false
			Props.place(self, "rainforest", "rocks", p, {"fit": Vector3(s * 1.1, s * 0.75, s), "metal": false})
	# Layout pass 1: two set boulders break the long open SW corner sightline
	# (heatmap: kills there all came from across the clearing).
	for b in [[Vector3(-31, 0, 29), 2.0], [Vector3(-29, 0, 23), 1.8]]:
		var bp: Vector3 = b[0]
		var bs: float = b[1]
		var sb := box(self, bp + Vector3(0, bs * 0.35, 0), Vector3(bs, bs * 0.7, bs * 0.9), moss)
		if REAL:
			sb.visible = false
			Props.place(self, "rainforest", "rocks", bp, {"fit": Vector3(bs * 1.1, bs * 0.75, bs), "metal": false})
	# bushes and ferns: hide you, but bullets go through (no collision)
	for i in 34:
		var p := Vector3(rng.randf_range(-37, 37), 0, rng.randf_range(-37, 37))
		if (absf(p.x) < 9.0 and absf(p.z) < 18.0) or (absf(p.z) < 9.0 and absf(p.x) < 17.0):
			continue  # keep the temple stairs and tunnel mouths clear
		var s := rng.randf_range(1.6, 3.0)
		if REAL:
			Props.place(self, "rainforest", "bush", p, {"fit": Vector3(s * 1.3, s, s * 1.3), "yaw": rng.randf() * 360.0, "metal": false})
			continue
		for j in 3:
			var o := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)) * s
			var k := s * rng.randf_range(0.6, 0.9)
			var b := box(self, p + o + Vector3(0, k * 0.5 + j * 0.15, 0), Vector3(k, k, k), leaf if (i + j) % 3 else leaf_dark, false)
			b.rotation = Vector3(rng.randf() * 0.3, rng.randf() * TAU, rng.randf() * 0.3)
	# smaller jungle trees (trunks block bullets, crowns are looks only)
	for i in 22:
		var p := Vector3(rng.randf_range(-37, 37), 0, rng.randf_range(-37, 37))
		if (absf(p.x) < 12.0 and absf(p.z) < 20.0) or (absf(p.z) < 10.0 and absf(p.x) < 19.0) or absf(p.x - 31) < 4.5:
			continue
		if absf(absf(p.x) - TREE) < 7.0 and absf(absf(p.z) - TREE) < 13.0:
			continue
		var th := rng.randf_range(7.0, 11.0)
		var t := CSGCylinder3D.new()
		t.radius = rng.randf_range(0.35, 0.55)
		t.height = th
		t.sides = 6
		t.position = p + Vector3(0, th / 2.0, 0)
		t.material = bark
		t.use_collision = true
		add_child(t)
		var c := rng.randf_range(4.0, 6.5)
		if REAL:   # the trunk keeps blocking bullets (hidden); a real tree shows
			t.visible = false
			Props.place(self, "rainforest", "palm" if i % 2 else "tree2", p, {"height": th + 3.0, "yaw": rng.randf() * 360.0, "metal": false})
			continue
		box(self, p + Vector3(0, th, 0), Vector3(c, c * 0.45, c), leaf if i % 2 else leaf_dark, false).rotation.y = rng.randf() * TAU
	# trunks lining the jungle walls (looks only)
	for i in 40:
		var side := i % 4
		var along := rng.randf_range(-38, 38)
		var p: Vector3 = [Vector3(38.5, 0, along), Vector3(-38.5, 0, along), Vector3(along, 0, 38.5), Vector3(along, 0, -38.5)][side]
		var t2 := CSGCylinder3D.new()
		t2.radius = rng.randf_range(0.4, 0.9)
		t2.height = 16.0
		t2.sides = 6
		t2.position = p + Vector3(0, 8, 0)
		t2.material = bark
		if REAL:
			Props.place(self, "rainforest", "tree2" if i % 3 else "tree1", p, {"height": rng.randf_range(18.0, 26.0), "yaw": rng.randf() * 360.0, "metal": false})
			continue
		add_child(t2)
	# hanging vines (looks only)
	if REAL:   # 2026-12-22: they used to hang from nothing; each now starts inside a giant tree's crown
		for i in CROWN_VINES.size():
			var top: Vector3 = CROWN_VINES[i]
			var l := rng.randf_range(5.0, 8.0)
			Props.place(self, "rainforest", "vines", top + Vector3(0, 0.6 - l, 0), {"height": l, "yaw": rng.randf() * 360.0, "metal": false, "shadow": false})
		_bridge_vines(rng)
		return
	for i in 20:
		var p := Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30))
		var l := rng.randf_range(4.0, 8.0)
		box(self, p + Vector3(0, 15 - l / 2.0, 0), Vector3(0.12, l, 0.12), leaf_dark, false)


## Short vines trailing off the sides of the four rope bridges, well over head height.
func _bridge_vines(rng: RandomNumberGenerator) -> void:
	for sx: float in [1.0, -1.0]:
		for sz: float in [1.0, -1.0]:
			var a := Vector3(sx * (TREE - 5.3), DECK, sz * (TREE - 5.3))
			var b := Vector3(sx * 4.2, T2, sz * 4.2)
			var along := (b - a).normalized()
			var out := along.cross(Vector3.UP).normalized()
			for k in 5:
				var side := 1.0 if k % 2 else -1.0
				var l := rng.randf_range(1.2, 2.1)
				var at := a.lerp(b, 0.12 + 0.17 * k + rng.randf_range(-0.05, 0.05)) + out * side * 1.0
				Props.place(self, "rainforest", "vines", at + Vector3(0, -0.12 - l, 0), {"height": l, "yaw": rad_to_deg(atan2(-along.z, along.x)), "metal": false, "shadow": false})


## Batch 1 set pieces (looks only, at the edges): a crashed cargo plane in the jungle
## and expedition supply dumps by each team's base.
func _set_pieces() -> void:
	if not REAL:
		return
	Props.place(self, "rainforest", "plane", Vector3(-47, 0, -14), {"height": 7.0, "yaw": 35.0, "sink": 0.6})
	Props.place(self, "rainforest", "crates", Vector3(-38.8, 0, -16), {"fit": Vector3(1.4, 1.4, 2.4), "metal": false})
	Props.place(self, "rainforest", "crates", Vector3(38.8, 0, 20), {"fit": Vector3(1.4, 1.4, 2.4), "yaw": 180.0, "metal": false})


# ---------------------------------------------------------------- monsoon twist

func _rain() -> void:
	rain = CPUParticles3D.new()
	rain.amount = 2500
	rain.lifetime = 1.0
	rain.emitting = false
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(42, 0.5, 42)
	rain.position = Vector3(0, 22, 0)
	rain.direction = Vector3(0.1, -1, 0)
	rain.spread = 3.0
	rain.initial_velocity_min = 24.0
	rain.initial_velocity_max = 28.0
	rain.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.9)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.75, 0.85, 0.9, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	q.material = m
	rain.mesh = q
	rain.visibility_aabb = AABB(Vector3(-45, -25, -45), Vector3(90, 30, 90))
	add_child(rain)


func _on_phase(state: String, frac: float, delta: float) -> void:
	var wet := 0.0
	match state:
		"clear": wet = 0.0
		"gathering": wet = frac
		"downpour": wet = 1.0
		"easing": wet = 1.0 - frac
	rain.emitting = wet > 0.3
	env.fog_density = lerpf(MIST_CLEAR, 0.04, wet * wet)   # was 0.11: a grey wall a few metres away
	env.fog_light_color = MIST.lerp(Color(0.34, 0.4, 0.42), wet)
	env.ambient_light_energy = lerpf(AMBIENT, 0.2, wet)
	env.fog_sky_affect = lerpf(0.3, 0.92, wet)   # the storm closes over the blue sky
	var sun_e := lerpf(SUN, 0.15, wet)
	# lightning: two flashes during the downpour, same moment for everyone
	if state == "downpour" and (absf(frac - 0.3) < 0.004 or absf(frac - 0.72) < 0.004):
		_flash = 1.0
	_flash = maxf(0.0, _flash - delta * 4.0)
	sun.light_energy = sun_e + _flash * 3.0
	env.ambient_light_energy += _flash * 1.5


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(-33.5, 0.0, -38.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(4.0, 0.0, -38.0)],  # 6-player spot
		["ShrinePower", "power", "any", Vector3(0, T2, 1.2)],
		["TunnelPower", "power", "close", Vector3(0, 0, 0)],
		["NWDeck", "standard", "long", Vector3(-TREE + 3.5, DECK, -TREE + 3.5)],
		["SEDeck", "standard", "long", Vector3(TREE - 3.5, DECK, TREE - 3.5)],
		["NEDeck", "heavy", "long", Vector3(TREE - 3.5, DECK, -TREE + 3.5)],
		["SWDeck", "heavy", "long", Vector3(-TREE + 3.5, DECK, TREE - 3.5)],
		["WestRuin", "heavy", "close", Vector3(-14, 0, -6.5)],
		["EastRuin", "standard", "close", Vector3(14, 0, 10.5)],
		["River", "standard", "any", Vector3(31, 0, -3)],
		["NorthFlank", "standard", "long", Vector3(0, 0, -32.5)],   # layout pass 2: a reason to run the flanks
		["SouthFlank", "heavy", "close", Vector3(0, 0, 32.5)],
	], [
		["Overshield", "any", Vector3(-6, T1, -4.8)],
		["Camo", "camo", Vector3(-30, 0, 30)],
		["SpeedBoost", "any", Vector3(31, 0, 16)],
		["DamageBoost", "any", Vector3(6, T1, 4.8)],
		["Grenades", "nade", Vector3(-28, 0, -2)],
	])


func _spawns() -> void:
	# (36, 0.2, -12) became (39, 0.2, -10) on 2026-12-20: layout pass 3's east flank
	# tower was built over it, so you spawned inside the tower and couldn't move (Joe).
	# (-34, 0.2, 12) became (-30, 0.2, 14) and (39, 0.2, -10) became (36, 0.2, -6) on
	# 2026-12-20 (map expansion pass): both still touched the flank towers' footings and
	# bots spawning at the west one could not find a path out.
	for p in [Vector3(-34, 0.2, -10), Vector3(-30, 0.2, 14), Vector3(36, 0.2, -6), Vector3(36, 0.2, 14),
			Vector3(-10, 0.2, -34), Vector3(12, 0.2, -34), Vector3(-12, 0.2, 34), Vector3(10, 0.2, 34)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for extra in [Vector3(10.0, 0.2, 1.0), Vector3(-38.0, 0.2, -38.0), Vector3(-38.0, 0.2, 38.5), Vector3(38.5, 0.2, -38.0)]:
		spawn(extra)