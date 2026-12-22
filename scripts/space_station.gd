extends "res://scripts/art/map_kit.gd"
## Space: "Orbital Station". A long, bright station above a planet.
## Identity: long lanes. A tall glass atrium in the middle with a balcony ring,
## wings at each end with two floors, ground corridors plus glass sky-bridges
## above them, so the map is all about who controls the high lanes.
## Twist (movement never changes): every ~75 s the station passes into the
## planet's shadow. The sun goes out, main lights drop to a dim glow and only
## the red emergency strips stay bright, so long sniping lanes go dark for 20 s.

const Atmos := preload("res://scripts/art/atmos.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
## Photographic Meshy surfaces (map upgrade 2026-12-18); false = the old code-drawn look.
const REAL := true
const SkyShader := preload("res://shaders/space_sky.gdshader")

const A := 12.0          # atrium half-size
const AH := 12.0         # atrium height
const BAL := 5.0         # balcony / upper floor height
const WING_X := 32.0     # wing centre
## Expansion (Joe, 2026-12-20: "more expansive"): a hydroponics pod off each
## glass side of the atrium (north and south, the station is point-symmetric),
## two floors each, and a service corridor from each pod round to a wing.
const POD_Z := 26.0      # pods reach out to here
const POD_X := 10.0      # pod half width
const POD_H := 9.0
const DOOR_LO := -6.0    # pod ground door in the atrium wall (north side; south is mirrored)
const DOOR_HI := 6.0     # pod upper door, from the balcony

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(30, 0.2, -7), Vector3(-30, 0.2, 7)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const JUMP_PADS := [[Vector3(4, 0, -6), Vector3(12, 5, 0)], [Vector3(-6, 0, 8), Vector3(-12, 5, 0)]]
## Moved 2026-12-20 (Joe: "stuck in the ramp in orbital"): the east end at (38, 0, 4)
## sat against the side of the wing ramp, so arriving put you inside the ramp, and
## the west end at (-38, 0, -8) was on the foot of the other ramp. Now on the open
## hangar floor beside each escape pod.
const TELEPORTERS := [[Vector3(-33.5, 0, 2), Vector3(33.5, 0, -2)]]

const BOT_ROUTES := {
	"east wing": [Vector3(14, 0, 0), Vector3(30, 0, 0)],
	"west wing": [Vector3(-14, 0, 0), Vector3(-30, 0, 0)],
	"north balcony": [Vector3(-8, 0, -7.75), Vector3(4, 5, -7.75), Vector3(0, 5, -10.5)],
	"south balcony": [Vector3(8, 0, 7.75), Vector3(-4, 5, 7.75), Vector3(0, 5, 10.5)],
	"east upper floor": [Vector3(30, 0, 6), Vector3(36.75, 0, 8), Vector3(36.75, 5, -4), Vector3(28, 5, -2)],
	"west upper floor": [Vector3(-30, 0, -6), Vector3(-36.75, 0, -8), Vector3(-36.75, 5, 4), Vector3(-28, 5, 2)],
	"globe": [Vector3(0, 0, 4)],
	"north pod": [Vector3(-6, 0, -10), Vector3(-6, 0, -16), Vector3(-8.6, BAL, -24.5), Vector3(8.5, BAL, -20), Vector3(6, BAL, -11)],
	"south pod": [Vector3(6, 0, 10), Vector3(6, 0, 16), Vector3(8.6, BAL, 24.5), Vector3(-8.5, BAL, 20), Vector3(-6, BAL, 11)],
	"north service": [Vector3(6, 0, -20), Vector3(30, 0, -20), Vector3(30, 0, -8)],
	"south service": [Vector3(-6, 0, 20), Vector3(-30, 0, 20), Vector3(-30, 0, 8)],
}

var look_views := [
	[Vector3(-10, 1.7, 10), Vector3(4, 4, -6)],         # atrium from a corner
	[Vector3(-9, 6.7, -10.5), Vector3(10, 5, 4)],        # from the north balcony
	[Vector3(13, 6.7, 0), Vector3(30, 5.5, 0)],          # along the east sky-bridge
	[Vector3(26, 6.7, 8), Vector3(38, 2, -6)],           # east wing upper floor over the hangar
	[Vector3(-14, 1.7, 0.5), Vector3(-30, 1.5, 0)],      # west ground corridor
	[Vector3(-8, 1.7, -13.5), Vector3(5, 3, -25)],       # expansion: into the north pod
	[Vector3(8.5, BAL + 1.7, -14), Vector3(-6, 1, -20)],  # expansion: from the pod mezzanine
	[Vector3(12, 1.7, -20), Vector3(30, 1.5, -16)],      # expansion: pod service corridor
	[Vector3(30, 40, 60), Vector3(0, 0, 0)],             # the station from outside
]

var panel: Material
var floor_m: Material
var dark_m: Material
var stripe: Material
var glass: StandardMaterial3D
var sun: DirectionalLight3D
var env: Environment
var lights: Array[Light3D] = []
var _light_base := {}
var strips: Array[StandardMaterial3D] = []


func _ready() -> void:
	panel = PT.material(PT.metal([Color("b9bec4"), Color("c8cdd2"), Color("d4d8dc")], Color("8c9197"), 51), 2.0)
	floor_m = PT.material(PT.grate([Color("6f747a"), Color("7c8187"), Color("888d93")], Color("3a3e42"), 52), 1.0)
	dark_m = PT.material(PT.metal([Color("3c4046"), Color("464b51"), Color("50555b")], Color("2a2d31"), 53), 2.0)
	stripe = PT.material(PT.hazard(), 1.0)
	if REAL:
		panel = RM.surface("space", "panel", 2.5, {"grime": 0.6, "macro": 0.6, "tint": Color(0.9, 0.9, 0.92), "patch": "hull", "patch_amount": 0.3, "patch_tile": 3.0})   # levelling: breaks up the repeat
		floor_m = RM.surface("space", "floor", 2.0, {"grime": 0.3, "tint": Color(1.7, 1.7, 1.75)})   # batch 1: the sharper plate is darker
		dark_m = RM.surface("space", "dark", 2.0, {"grime": 0.4, "tint": Color(1.4, 1.4, 1.45)})
	glass = glass_mat(Color(0.7, 0.85, 1.0, 0.1))
	_environment()
	_exterior()
	_atrium()
	for side in [1.0, -1.0]:
		var yaw := 0.0 if side > 0 else 180.0
		_wing(holder("Wing", Vector3(side * WING_X, 0, 0), yaw))
		_links(holder("Links", Vector3.ZERO, yaw))
		_pod(holder("Pod", Vector3.ZERO, yaw))
	_pickups()
	_spawns()
	if REAL:
		_clutter()
	train_stop(Vector3(36, 0, -8), 180)  # Hitari-san's Line 9
	phases = [["day", 55.0], ["dusk", 4.0], ["eclipse", 20.0], ["dawn", 4.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SkyShader
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): cold, high contrast, no air in vacuum
	Atmos.grade(env, 0.9, 1.1)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3(0, 6, 0), "size": Vector3(24, 12, 24), "echo": "hall", "wet": 0.35},
		{"at": Vector3(0, 4, 0), "size": Vector3(84, 9, 30), "echo": "room", "wet": 0.25},
	])   # echo and music by area
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -60, 0)
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)


## Planet, moon, solar panels and hull details outside (looks only).
func _exterior() -> void:
	var planet := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 420
	pm.height = 840
	pm.radial_segments = 48
	pm.rings = 24
	planet.mesh = pm
	var pmat := StandardMaterial3D.new()
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.08
	for y in 32:
		for x in 64:
			var n := noise.get_noise_2d(x, y * 2)
			var c := Color("163558") if n < 0.05 else (Color("2f4a26") if n < 0.3 else Color("7a6c4e"))
			if absf(y - 16) > 13:
				c = Color("9aa6ae")  # ice caps
			if rng.randf() < 0.12:
				c = c.lerp(Color("b8c0c8"), 0.55)  # clouds
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	pmat.albedo_texture = ImageTexture.create_from_image(img)
	pmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	pmat.rim_enabled = true
	pmat.rim = 0.35
	pmat.rim_tint = 0.5
	pmat.roughness = 1.0
	pmat.metallic_specular = 0.0
	if REAL:   # levelling pass: a photographic planet (Meshy) in place of the pixel map
		pmat.albedo_texture = preload("res://assets/textures/backdrop/planet.jpg")
		pmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		pmat.rim = 0.3
		pmat.rim_tint = 0.2
		pmat.albedo_color = Color(0.78, 0.78, 0.8)
	planet.material_override = pmat
	planet.position = Vector3(150, -560, -420)
	planet.rotation_degrees = Vector3(20, 0, 10)
	add_child(planet)
	var moon := MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 18
	mm.height = 36
	moon.mesh = mm
	moon.material_override = PT.material(PT.plaster([Color("8a8a8a"), Color("a0a0a0"), Color("b4b4b4")], Color("606060"), 54), 6.0)
	if REAL:
		moon.material_override = RM.surface("space", "moon", 25.0, {"grime": 0.0, "macro": 0.6})
	moon.position = Vector3(-260, 90, 300)
	add_child(moon)
	# Solar panel arms off the atrium roof and the wing ends.
	var solar := PT.material(PT.grate([Color("1f2f6a"), Color("26387a"), Color("2c428a")], Color("10183a"), 55), 1.0)
	for z in [-1.0, 1.0]:
		box(self, Vector3(0, AH + 1.0, z * 20), Vector3(1.0, 1.0, 16), dark_m, false)
		box(self, Vector3(0, AH + 1.0, z * 30), Vector3(18, 0.2, 12), solar, false)
	for x in [-1.0, 1.0]:
		box(self, Vector3(x * 46, 6, 0), Vector3(12, 0.6, 0.6), dark_m, false)
		box(self, Vector3(x * 52, 6, 0), Vector3(0.2, 10, 14), solar, false)
	if REAL:   # batch 1 set pieces outside: dishes on the wing roofs, debris drifting by
		for x in [-1.0, 1.0]:
			Props.place(self, "space", "satdish", Vector3(x * WING_X, 10.5, x * 6.0), {"height": 5.0, "yaw": 90.0 - x * 60.0})
		var wr := Props.place(self, "space", "wreck", Vector3(22, 2, -36), {"height": 4.0, "yaw": 30.0})   # moved out past the pod corridor
		if wr:
			wr.rotation_degrees.x = 25.0
	# Underside hull so the station reads as one solid object from the windows.
	box(self, Vector3(0, -1.0, 0), Vector3(82, 1.5, 26), dark_m, false)
	for x in [-30, -15, 0, 15, 30]:
		box(self, Vector3(x, -3.0, 0), Vector3(3, 3, 3), dark_m, false)


func _strip(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var m := glow(Color(1.0, 0.25, 0.15), 1.5)
	strips.append(m)
	box(parent, center, size, m, false)


func _light(parent: Node3D, pos: Vector3, col: Color, energy: float, range_: float, shadows := false) -> void:
	var l := lamp(parent, pos, col, energy, range_, shadows)
	lights.append(l)
	_light_base[l] = energy


# ---------------------------------------------------------------- atrium

func _atrium() -> void:
	var c := holder("Atrium", Vector3.ZERO)
	box(c, Vector3(0, -0.25, 0), Vector3(A * 2, 0.5, A * 2), floor_m)
	# North and south: big windows onto space above a low hull band.
	for z in [-A, A]:
		# expansion: a ground door and a balcony door through to each pod
		var sg := signf(-z)   # +1 north (z = -A), -1 south: doors mirror
		_window_wall(c, z, [[sg * DOOR_LO, 0.0, 3.4], [sg * DOOR_HI, BAL, BAL + 3.0]])
		box(c, Vector3(0, AH - 0.5, z), Vector3(A * 2, 1.0, 0.8), panel)
		for x in [-8.0, -4.0, 0.0, 4.0, 8.0]:  # window frames
			box(c, Vector3(x, AH / 2.0, z), Vector3(0.4, AH, 0.7), dark_m)
	# East and west: ground door, balcony door, solid above.
	for x in [-A, A]:
		# layout pass 3: a second, smaller door to the maintenance tube (z = -8 east, +8 west)
		if x > 0.0:
			wall(c, Vector3(x, 0, -A), Vector3(x, 0, -4), BAL, 0.6, panel, 2.4, 2.8, 0.5)
			wall(c, Vector3(x, 0, -4), Vector3(x, 0, A), BAL, 0.6, panel, 4.0, 3.4, 0.25)
		else:
			wall(c, Vector3(x, 0, -A), Vector3(x, 0, 4), BAL, 0.6, panel, 4.0, 3.4, 0.75)
			wall(c, Vector3(x, 0, 4), Vector3(x, 0, A), BAL, 0.6, panel, 2.4, 2.8, 0.5)
		wall(c, Vector3(x, BAL, -A), Vector3(x, BAL, A), 3.0, 0.6, panel, 3.0, 3.0)
		wall(c, Vector3(x, BAL + 3.0, -A), Vector3(x, BAL + 3.0, A), AH - BAL - 3.0, 0.6, panel)
	# Glass roof in a frame.
	box(c, Vector3(0, AH + 0.1, 0), Vector3(A * 2, 0.2, A * 2), glass)
	for i in range(-2, 3):
		box(c, Vector3(i * 5.0, AH + 0.2, 0), Vector3(0.4, 0.4, A * 2), dark_m, false)
	# Balcony ring and railings.
	for spec in [[Vector3(0, 0, -A + 1.5), Vector3(A * 2, 0.4, 3)], [Vector3(0, 0, A - 1.5), Vector3(A * 2, 0.4, 3)],
			[Vector3(-A + 1.5, 0, 0), Vector3(3, 0.4, A * 2 - 6)], [Vector3(A - 1.5, 0, 0), Vector3(3, 0.4, A * 2 - 6)]]:
		box(c, spec[0] + Vector3(0, BAL - 0.2, 0), spec[1], floor_m)
	for z in [-A + 3.0, A - 3.0]:
		box(c, Vector3(0, BAL + 0.95, z), Vector3(A * 2 - 6, 0.08, 0.08), dark_m, false)
	for x in [-A + 3.0, A - 3.0]:
		box(c, Vector3(x, BAL + 0.95, 0), Vector3(0.08, 0.08, A * 2 - 6), dark_m, false)
	# Ramps up to the balcony (solid underneath), clear of the doors.
	wedge(c, Vector3(-8, 0, -A + 4.25), Vector3(4, BAL, -A + 4.25), 2.5, panel)
	wedge(c, Vector3(8, 0, A - 4.25), Vector3(-4, BAL, A - 4.25), 2.5, panel)
	# Centrepiece: the hologram globe on its plinth (solid, good cover).
	var plinth := CSGCylinder3D.new()
	plinth.radius = 2.0
	plinth.height = 1.2
	plinth.sides = 10
	plinth.material = dark_m
	plinth.position = Vector3(0, 0.6, 0)
	plinth.use_collision = true
	c.add_child(plinth)
	var holo := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 1.4
	hm.height = 2.8
	hm.radial_segments = 12
	hm.rings = 6
	holo.mesh = hm
	var hmat := glow(Color(0.3, 0.8, 1.0), 1.2)
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color.a = 0.45
	holo.material_override = hmat
	holo.position = Vector3(0, 2.8, 0)
	holo.name = "Holo"
	c.add_child(holo)
	# Low consoles for cover.
	for p in [Vector3(-6, 0.55, 4), Vector3(6, 0.55, -4), Vector3(-5, 0.55, -2), Vector3(5, 0.55, 2)]:
		box(c, p, Vector3(2.2, 1.1, 0.9), dark_m)
		box(c, p + Vector3(0, 0.56, 0), Vector3(1.8, 0.04, 0.6), glow(Color(0.2, 0.9, 0.6), 1.0), false)
	_strip(c, Vector3(0, 0.03, -A + 3.2), Vector3(A * 2 - 6, 0.05, 0.12))
	_strip(c, Vector3(0, 0.03, A - 3.2), Vector3(A * 2 - 6, 0.05, 0.12))
	_strip(c, Vector3(0, BAL + 0.03, -A + 0.4), Vector3(A * 2, 0.05, 0.12))
	_strip(c, Vector3(0, BAL + 0.03, A - 0.4), Vector3(A * 2, 0.05, 0.12))
	_light(c, Vector3(0, AH - 1.5, 0), Color(0.95, 0.97, 1.0), 2.0, 20.0, true)
	_light(c, Vector3(-8, 3.5, 0), Color(0.9, 0.95, 1.0), 0.8, 9.0)
	_light(c, Vector3(8, 3.5, 0), Color(0.9, 0.95, 1.0), 0.8, 9.0)


## A glass atrium wall at z with doors: each door is [x centre, bottom, top], 3 m wide.
## Glass and the hull band fill round them (expansion 2026-12-20).
func _window_wall(c: Node3D, z: float, doors: Array) -> void:
	var edges: Array = [-A, A]
	for d in doors:
		edges.append(float(d[0]) - 1.5)
		edges.append(float(d[0]) + 1.5)
	edges.sort()
	for i in edges.size() - 1:
		var x0: float = edges[i]
		var x1: float = edges[i + 1]
		if x1 - x0 < 0.01:
			continue
		var xm := (x0 + x1) / 2.0
		var door = null
		for d in doors:
			if absf(float(d[0]) - xm) < 1.5:
				door = d
		if door == null:
			box(c, Vector3(xm, 0.6, z), Vector3(x1 - x0, 1.2, 0.6), panel)
			box(c, Vector3(xm, 1.2 + (AH - 2.2) / 2.0, z), Vector3(x1 - x0, AH - 2.2, 0.3), glass)
			continue
		var lo := float(door[1])
		var hi := float(door[2])
		if lo > 0.0:   # upper door: band and glass below it
			box(c, Vector3(xm, 0.6, z), Vector3(x1 - x0, 1.2, 0.6), panel)
			box(c, Vector3(xm, (1.2 + lo) / 2.0, z), Vector3(x1 - x0, lo - 1.2, 0.3), glass)
		box(c, Vector3(xm, (hi + AH - 1.0) / 2.0, z), Vector3(x1 - x0, AH - 1.0 - hi, 0.3), glass)
		box(c, Vector3(xm, hi + 0.15, z), Vector3(x1 - x0, 0.3, 0.7), dark_m)   # door head
		_strip(c, Vector3(xm, lo + 0.03, z), Vector3(x1 - x0, 0.05, 0.7))


## Hydroponics pod (expansion 2026-12-20), built for the north side; the south
## copy is rotated 180 degrees. Planter beds on the ground floor (cover), a
## mezzanine round two sides at balcony height with a ramp up, a big window onto
## space, and a service corridor out of the east wall round to the wing.
func _pod(h: Node3D) -> void:
	var z0 := -A - 0.3
	var zc := (z0 - POD_Z) / 2.0
	var depth := POD_Z - (A + 0.3)
	box(h, Vector3(0, -0.25, zc), Vector3(POD_X * 2, 0.5, depth), floor_m)
	sill(h, Vector3(0, -0.25, zc), Vector3(POD_X * 2, 0.5, depth), Vector3.BACK, floor_m)
	box(h, Vector3(0, -1.0, zc), Vector3(POD_X * 2 + 1, 1.5, depth), dark_m, false)   # underside hull
	box(h, Vector3(0, POD_H + 0.1, zc), Vector3(POD_X * 2, 0.2, depth), glass)        # glass roof
	for x in [-6.0, -2.0, 2.0, 6.0]:
		box(h, Vector3(x, POD_H + 0.2, zc), Vector3(0.3, 0.3, depth), dark_m, false)
	# side walls: the east one has the corridor door at z = -20
	wall(h, Vector3(-POD_X, 0, z0), Vector3(-POD_X, 0, -POD_Z), POD_H, 0.6, panel)
	wall(h, Vector3(POD_X, 0, z0), Vector3(POD_X, 0, -POD_Z), POD_H, 0.6, panel, 3.0, 3.2, (20.0 + z0) / (z0 + POD_Z))
	# far wall: a big window onto space
	box(h, Vector3(0, 0.6, -POD_Z), Vector3(POD_X * 2 + 0.6, 1.2, 0.6), panel)
	box(h, Vector3(0, (1.2 + POD_H) / 2.0, -POD_Z), Vector3(POD_X * 2, POD_H - 1.2, 0.3), glass)
	for x in [-5.0, 0.0, 5.0]:
		box(h, Vector3(x, POD_H / 2.0, -POD_Z), Vector3(0.4, POD_H, 0.7), dark_m)
	# mezzanine: along the far wall and the east wall, with a landing at the upper door
	box(h, Vector3(0, BAL - 0.2, -POD_Z + 1.5), Vector3(POD_X * 2, 0.4, 3.0), floor_m)
	box(h, Vector3(POD_X - 1.5, BAL - 0.2, (z0 - POD_Z) / 2.0), Vector3(3.0, 0.4, depth), floor_m)
	box(h, Vector3((DOOR_HI - 1.6 + POD_X) / 2.0, BAL - 0.2, z0 - 1.4), Vector3(POD_X - DOOR_HI + 1.6, 0.4, 2.8), floor_m)
	box(h, Vector3(-1.5, BAL + 0.95, -POD_Z + 3.0), Vector3(POD_X * 2 - 3.0 - 2.6, 0.08, 0.08), dark_m, false)   # rails (looks only)
	box(h, Vector3(POD_X - 3.0, BAL + 0.95, -19.5), Vector3(0.08, 0.08, 9.0), dark_m, false)
	# ramp up the west side to the far mezzanine
	wedge(h, Vector3(-POD_X + 1.4, 0, -14.0), Vector3(-POD_X + 1.4, BAL, -POD_Z + 3.0), 2.4, panel)
	# planter beds (crouch cover) and a water column (tall cover)
	var soil := RM.surface("rainforest", "mud", 1.5, {"grime": 0.2}) if REAL else floor_m
	for b in [Vector3(-3.0, 0, -15.8), Vector3(3.0, 0, -15.8), Vector3(-3.0, 0, -20.0), Vector3(3.0, 0, -20.0)]:
		box(h, b + Vector3(0, 0.45, 0), Vector3(3.6, 0.9, 1.3), dark_m)
		box(h, b + Vector3(0, 0.92, 0), Vector3(3.4, 0.04, 1.1), soil, false)
		if REAL:
			for k in [-1.0, 0.0, 1.0]:
				Props.place(h, "space", "plants", b + Vector3(k * 1.1, 0.9, 0), {"height": 0.9})
	var col := CSGCylinder3D.new()
	col.radius = 1.1
	col.height = POD_H
	col.sides = 12
	col.position = Vector3(0, POD_H / 2.0, -23.0)
	col.material = glass_mat(Color(0.3, 0.7, 0.6, 0.35))
	col.use_collision = true
	h.add_child(col)
	if REAL:
		Props.place(h, "space", "tank", Vector3(-7.5, 0, -24.5), {"height": 2.4})
		Props.place(h, "space", "lockers", Vector3(POD_X - 0.6, 0, -15.0), {"height": 2.1, "yaw": -90.0})
	_strip(h, Vector3(0, 0.03, -18.0), Vector3(0.12, 0.05, 6.0))
	_light(h, Vector3(0, POD_H - 1.2, -17.5), Color(0.8, 1.0, 0.85), 1.4, 14.0, true)   # grow lights
	_light(h, Vector3(-5, 3.6, -21.0), Color(0.85, 1.0, 0.9), 0.7, 8.0)
	# service corridor: east out of the pod along z = -20, then south to the wing's door
	var cz := -20.0
	var cx1 := WING_X - 2.0          # the turn, in line with the wing door
	var run := cx1 + 2.0 - POD_X     # east-west leg length
	var leg := -10.3 - cz            # north-south leg length (to the wing wall)
	box(h, Vector3(POD_X + run / 2.0, -0.25, cz), Vector3(run, 0.5, 4.0), floor_m)
	sill(h, Vector3(POD_X + run / 2.0, -0.25, cz), Vector3(run, 0.5, 4.0), Vector3.RIGHT, floor_m)
	box(h, Vector3(cx1, -0.25, cz + 2.0 + (leg - 2.0) / 2.0), Vector3(4.0, 0.5, leg - 2.0), floor_m)
	sill(h, Vector3(cx1, -0.25, cz + 2.0 + (leg - 2.0) / 2.0), Vector3(4.0, 0.5, leg - 2.0), Vector3.BACK, floor_m)
	box(h, Vector3(POD_X + run / 2.0, 1.7, cz - 2.3), Vector3(run + 0.6, 3.4, 0.6), panel)            # north wall
	box(h, Vector3(POD_X + (run - 4.0) / 2.0, 1.7, cz + 2.3), Vector3(run - 4.0, 3.4, 0.6), panel)     # south wall
	box(h, Vector3(cx1 + 2.3, 1.7, cz + leg / 2.0), Vector3(0.6, 3.4, leg + 4.6), panel)             # east wall
	box(h, Vector3(cx1 - 2.3, 1.7, cz + 2.3 + (leg - 2.3) / 2.0), Vector3(0.6, 3.4, leg - 2.3), panel) # west wall
	box(h, Vector3(POD_X + run / 2.0, 3.6, cz), Vector3(run + 0.6, 0.4, 5.2), panel)
	box(h, Vector3(cx1, 3.6, cz + 2.0 + (leg - 2.0) / 2.0), Vector3(5.2, 0.4, leg - 2.0), panel)
	for k in range(int(POD_X) + 3, int(cx1) - 2, 5):   # little portholes
		box(h, Vector3(k, 2.0, cz - 1.98), Vector3(1.2, 0.8, 0.05), glow(Color(0.6, 0.75, 1.0), 0.5), false)
	for cc in [Vector3(15.0, 0, -21.0), Vector3(22.0, 0, -19.0), Vector3(cx1 + 1.0, 0, -14.0)]:
		var cb := box(h, cc + Vector3(0, 0.55, 0), Vector3(1.3, 1.1, 1.5), dark_m)
		if REAL and Props.scene("space", "crates2") != null:
			cb.visible = false
			Props.place(h, "space", "crates2", cc, {"fit": Vector3(1.3, 1.1, 1.5)})
	_strip(h, Vector3(POD_X + run / 2.0, 0.03, cz), Vector3(run, 0.05, 0.1))
	_light(h, Vector3(20.0, 3.1, cz), Color(0.9, 0.95, 1.0), 0.7, 8.0)
	_light(h, Vector3(cx1, 3.1, -14.0), Color(0.9, 0.95, 1.0), 0.7, 8.0)


func _process(delta: float) -> void:
	var holo := get_node_or_null("Atrium/Holo")
	if holo:
		holo.rotation.y += delta * 0.4


# ---------------------------------------------------------------- wings and links

## Ground corridor and a glass sky-bridge above it, from the atrium to a wing
## (built for the east side; the west copy is rotated 180 degrees).
func _links(h: Node3D) -> void:
	var a := Vector3(A + 0.3, 0, 0)
	var b := Vector3(WING_X - 8.3, 0, 0)
	var mid := (a + b) / 2.0
	var length := b.x - a.x
	# Ground corridor: solid walls with small windows, low ceiling.
	box(h, mid + Vector3(0, -0.25, 0), Vector3(length, 0.5, 4), floor_m)
	sill(h, mid + Vector3(0, -0.25, 0), Vector3(length, 0.5, 4), Vector3.RIGHT, floor_m)
	for z in [-2.3, 2.3]:
		box(h, mid + Vector3(0, 1.7, z), Vector3(length, 3.4, 0.6), panel)
	box(h, mid + Vector3(0, 3.6, 0), Vector3(length, 0.4, 5.2), panel)
	_strip(h, mid + Vector3(0, 0.03, -1.9), Vector3(length, 0.05, 0.1))
	_strip(h, mid + Vector3(0, 0.03, 1.9), Vector3(length, 0.05, 0.1))
	_light(h, mid + Vector3(0, 3.1, 0), Color(0.9, 0.95, 1.0), 0.7, 7.0)
	# Layout pass 2: two cargo crates stagger the ground corridor into two lanes,
	# so it is no longer one straight shooting gallery (round 3 heatmap).
	for c in [Vector3(mid.x - 2.5, 0, -1.25), Vector3(mid.x + 2.5, 0, 1.25)]:
		var cb := box(h, c + Vector3(0, 0.55, 0), Vector3(1.3, 1.1, 1.5), dark_m)
		if REAL and Props.scene("space", "crates2") != null:
			cb.visible = false
			Props.place(h, "space", "crates2", c, {"fit": Vector3(1.3, 1.1, 1.5)})
	# Layout pass 3 (heavy): a glass maintenance tube at z = -8, a second ground
	# link between the atrium and the wing, so each corridor is one of two ways
	# (round 3: every fight between rooms funnelled through the one corridor).
	var tz := -8.0
	box(h, Vector3(mid.x, -0.25, tz), Vector3(length, 0.5, 3.0), floor_m)
	sill(h, Vector3(mid.x, -0.25, tz), Vector3(length, 0.5, 3.0), Vector3.RIGHT, floor_m)
	for z in [tz - 1.5, tz + 1.5]:
		box(h, Vector3(mid.x, 0.3, z), Vector3(length, 0.6, 0.3), panel)
		box(h, Vector3(mid.x, 1.75, z), Vector3(length, 2.3, 0.15), glass)
	box(h, Vector3(mid.x, 3.0, tz), Vector3(length, 0.2, 3.2), glass)
	for x in range(int(a.x) + 2, int(b.x), 3):
		for z in [tz - 1.55, tz + 1.55]:
			box(h, Vector3(x, 1.5, z), Vector3(0.2, 3.0, 0.2), dark_m, false)
	_strip(h, Vector3(mid.x, 0.03, tz), Vector3(length, 0.05, 0.1))
	_light(h, Vector3(mid.x, 2.6, tz), Color(0.7, 0.9, 1.0), 0.6, 6.0)
	# Sky-bridge on top: glass sides and roof, narrow (3 m).
	box(h, mid + Vector3(0, BAL - 0.25, 0), Vector3(length, 0.5, 3), floor_m)
	sill(h, mid + Vector3(0, BAL - 0.25, 0), Vector3(length, 0.5, 3), Vector3.RIGHT, floor_m)
	for z in [-1.6, 1.6]:
		box(h, mid + Vector3(0, BAL + 1.5, z), Vector3(length, 3.0, 0.2), glass)
	box(h, mid + Vector3(0, BAL + 3.1, 0), Vector3(length, 0.2, 3.4), glass)
	for x in range(int(a.x) + 1, int(b.x), 3):
		for z in [-1.7, 1.7]:
			box(h, Vector3(x, BAL + 1.6, z), Vector3(0.25, 3.2, 0.25), dark_m, false)
		box(h, Vector3(x, BAL + 3.25, 0), Vector3(0.25, 0.25, 3.6), dark_m, false)


## A wing: 16 x 20, 10 m tall. Upper floor over the half nearest the atrium, a
## landing and ramp in the far half, which is a double-height hangar with a shuttle.
func _wing(h: Node3D) -> void:
	var wh := 10.0
	box(h, Vector3(0, -0.25, 0), Vector3(16, 0.5, 20), floor_m)
	box(h, Vector3(0, wh + 0.25, 0), Vector3(16.6, 0.5, 20.6), panel)
	# layout pass 3: the near wall also opens onto the maintenance tube at z = -8
	wall(h, Vector3(-8, 0, -10), Vector3(-8, 0, -4), BAL, 0.6, panel, 2.4, 2.8, 2.0 / 6.0)
	wall(h, Vector3(-8, 0, -4), Vector3(-8, 0, 10), BAL, 0.6, panel, 4.0, 3.4, 4.0 / 14.0)
	wall(h, Vector3(-8, BAL, -10), Vector3(-8, BAL, 10), 3.0, 0.6, panel, 3.0, 3.0)
	wall(h, Vector3(-8, BAL + 3.0, -10), Vector3(-8, BAL + 3.0, 10), wh - BAL - 3.0, 0.6, panel)
	wall(h, Vector3(-8, 0, -10), Vector3(8, 0, -10), wh, 0.6, panel, 3.0, 3.2, 6.0 / 16.0)   # expansion: door to the pod corridor
	wall(h, Vector3(-8, 0, 10), Vector3(8, 0, 10), wh, 0.6, panel)
	# Far wall: a big hangar window onto space.
	box(h, Vector3(8, 1.0, 0), Vector3(0.6, 2.0, 20), panel)
	box(h, Vector3(8, 2.0 + (wh - 3.0) / 2.0, 0), Vector3(0.3, wh - 3.0, 20), glass)
	box(h, Vector3(8, wh - 0.5, 0), Vector3(0.8, 1.0, 20), panel)
	for z in [-5.0, 0.0, 5.0]:
		box(h, Vector3(8, wh / 2.0, z), Vector3(0.7, wh, 0.4), dark_m)
	# Upper floor (near half) plus the landing in the far half, with railings.
	box(h, Vector3(-4, BAL - 0.2, 0), Vector3(8, 0.4, 20), floor_m)
	box(h, Vector3(3, BAL - 0.2, -7), Vector3(6, 0.4, 6), floor_m)
	box(h, Vector3(0.05, BAL + 0.95, 2.0), Vector3(0.08, 0.08, 16), dark_m, false)
	box(h, Vector3(3, BAL + 0.95, -3.95), Vector3(6, 0.08, 0.08), dark_m, false)
	wedge(h, Vector3(4.75, 0, 8), Vector3(4.75, BAL, -4), 2.5, panel)
	# Shuttle in the hangar (solid cover).
	var hull := PT.material(PT.metal([Color("d8d8d0"), Color("e4e4dc"), Color("eeeee6")], Color("9a9a92"), 56), 1.5)
	if REAL:
		hull = RM.surface("space", "hull", 3.0, {"grime": 0.3})
	var sh := box(h, Vector3(1.4, 1.2, 4.5), Vector3(3.0, 2.0, 5.0), hull)
	_shuttle_nose(h, Vector3(1.4, 1.2, 2.0))
	var sw := box(h, Vector3(1.4, 1.0, 4.5), Vector3(3.8, 0.25, 2.5), dark_m)  # wings
	var fin := box(h, Vector3(1.4, 2.6, 6.5), Vector3(0.25, 1.2, 1.2), stripe, false)  # tail fin
	if REAL:   # batch 1: an escape pod in its cradle over the same solid shape
		sh.visible = false
		sw.visible = false
		fin.visible = false
		h.get_child(h.get_child_count() - 3).visible = false   # the glass nose
		Props.place(h, "space", "pod", Vector3(1.4, 0, 4.0), {"fit": Vector3(3.6, 2.4, 6.2)})
	# Crates on the ground floor of the near half.
	for p in [Vector3(-5, 0.6, -6), Vector3(-5, 0.6, 6), Vector3(-2, 0.6, -2.5)]:
		var cr := box(h, p, Vector3(1.2, 1.2, 1.2), PT.material(PT.planks([Color("6a5a3a"), Color("7a6a48"), Color("8a7a56")], Color("3a3020"), 57), 1.0))
		if REAL:
			cr.visible = false
			Props.place(h, "space", "crates2", p - Vector3(0, 0.6, 0), {"fit": Vector3(1.25, 1.25, 1.25)})
	_strip(h, Vector3(-7.4, 0.03, 0), Vector3(0.1, 0.05, 20))
	_strip(h, Vector3(-0.1, BAL + 0.03, 0), Vector3(0.1, 0.05, 20))
	_light(h, Vector3(-4, 3.8, 0), Color(0.95, 0.97, 1.0), 1.0, 10.0)
	_light(h, Vector3(-4, BAL + 3.5, 0), Color(0.95, 0.97, 1.0), 1.0, 10.0)
	_light(h, Vector3(3, wh - 1.5, 3), Color(1.0, 0.9, 0.75), 1.4, 14.0, true)


func _shuttle_nose(h: Node3D, pos: Vector3) -> void:
	var nose := CSGPolygon3D.new()
	nose.polygon = PackedVector2Array([Vector2(-1.5, -1.0), Vector2(1.5, -1.0), Vector2(0.6, 0.6), Vector2(-0.6, 0.6)])
	nose.depth = 2.0
	nose.material = glass_mat(Color(0.2, 0.3, 0.4, 0.8))
	nose.position = pos + Vector3(0, 0, 0)
	nose.use_collision = true
	h.add_child(nose)


## Batch 1: a lived-in station. Lockers, cargo, cable runs, hydroponics, consoles, a
## robot arm and drones along the walls; scuffs and grime underfoot. Looks only.
func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 61
	c.area = Rect2(-40, -12.5, 80, 25)
	c.levels = [0.0, BAL]
	c.props = [
		["space", "lockers", 5, {"height": 2.1}, "wall"],
		["space", "console2", 4, {"height": 1.4}, "wall"],
		["space", "plants", 3, {"height": 1.9}, "wall"],
		["space", "cables", 7, {"height": 0.5}, "floor"],
		["space", "chairs", 6, {"height": 1.1}, "floor"],
		["space", "cart", 3, {"height": 1.0}, "floor"],
		["space", "tank", 3, {"height": 2.4}, "corner"],
		["space", "drone", 3, {"height": 1.0}, "corner"],
		["space", "robot", 2, {"height": 2.6}, "corner"],
	]
	c.decals = [
		["grime", 26, 1.0, 2.4, {"alpha": 0.4}],
		["dustprints", 18, 0.8, 1.6, {"alpha": 0.5}],
		["chips", 12, 0.6, 1.2, {"alpha": 0.6}],
		["soot", 8, 1.0, 2.0, {"alpha": 0.45}],
	]
	add_child(c)


# ---------------------------------------------------------------- eclipse twist

func _on_phase(state: String, frac: float, _delta: float) -> void:
	var dark := 0.0
	match state:
		"day": dark = 0.0
		"dusk": dark = frac
		"eclipse": dark = 1.0
		"dawn": dark = 1.0 - frac
	sun.light_energy = lerpf(1.6, 0.0, dark)
	env.ambient_light_energy = lerpf(0.35, 0.06, dark)
	for l in lights:
		l.light_energy = lerpf(float(_light_base[l]), float(_light_base[l]) * 0.12, dark)
	for m in strips:
		m.emission_energy_multiplier = lerpf(1.5, 4.0, dark)


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(-10.0, 0.0, -10.5)],  # 6-player spot (moved off the pod door)
		["Extra2", "standard", "any", Vector3(34.0, 0.0, 8.5)],  # 6-player spot
		["BalconyPower", "power", "long", Vector3(0, BAL, -A + 1.5)],
		["HangarPower", "power", "close", Vector3(-WING_X - 5.5, 0, 6)],  # layout pass 1: west room was empty
		["EastCorridor", "heavy", "close", Vector3(18, 0, 0)],
		["WestCorridor", "heavy", "close", Vector3(-18, 0, 0)],
		["EastUpper", "standard", "long", Vector3(WING_X - 5, BAL, 6)],
		["WestUpper", "standard", "long", Vector3(-WING_X + 5, BAL, -6)],
		["AtriumNE", "standard", "any", Vector3(9, 0, -9)],
		["AtriumSW", "standard", "any", Vector3(-9, 0, 9)],
		["PodNorth", "standard", "any", Vector3(0, 0, -18.0)],     # expansion: hydroponics pods
		["PodSouth", "standard", "any", Vector3(0, 0, 18.0)],
		["PodDeckN", "heavy", "long", Vector3(-6.0, BAL, -24.5)],
		["PodDeckS", "heavy", "long", Vector3(6.0, BAL, 24.5)],
	], [
		["Overshield", "overshield", Vector3(0, BAL, A - 1.5)],
		["Camo", "camo", Vector3(WING_X + 5.5, 0, -6)],
		["SpeedBoost", "speed", Vector3(0, 0, 4)],
		["DamageBoost", "damage", Vector3(WING_X + 3, BAL, -7)],
	])


func _spawns() -> void:
	for p in [Vector3(30, 0.2, -7), Vector3(30, 0.2, 7), Vector3(-30, 0.2, -7), Vector3(-30, 0.2, 7),
			Vector3(26, BAL + 0.2, 0), Vector3(-26, BAL + 0.2, 0)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder). Spawn fix (2026-12-21, bot test round 5):
	# (-9, -6), (9, 6) and (-11, 2.5) sat in the central corridor fights (60 deaths beside them in 3 matches).
	for extra in [Vector3(38.5, 0.2, 1.0), Vector3(-35.0, 5.2, 8.5), Vector3(-24.5, 0.2, -0.5)]:
		spawn(extra)
	# expansion: pods and their corridors (point-symmetric)
	for ex in [Vector3(-6.0, 0.2, -24.0), Vector3(8.5, BAL + 0.2, -20.0), Vector3(20.0, 0.2, -20.0)]:
		spawn(ex)
		spawn(Vector3(-ex.x, ex.y, -ex.z))
