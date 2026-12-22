extends "res://scripts/art/map_kit.gd"
## Underground mine: "Deep Shaft". A sunken cavern with a timber scaffold tower
## in the middle, a rail tunnel looping all the way round it under a rock
## gallery, and four side chambers off the tunnel (crystal cave, dynamite
## store, lift shaft, flooded sump).
## Identity: two stacked rings. Down low, tight tunnels and the pit; up top, a
## gallery that looks down into the cavern with bridges out to the tower.
## Twist (movement never changes): a runaway ore cart. Every ~35 s a bell
## rings and the cart thunders round the rail loop for 16 s. Anyone it hits
## takes a huge hit, so crossing the tunnel becomes a gamble.

const Atmos := preload("res://scripts/art/atmos.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const REAL := true   # batch 2: photo surfaces and Meshy props

const C := 13.0      # cavern half size (inner wall of the tunnel)
const R := 17.0      # tunnel outer wall
const E := 25.0      # chambers reach out to here
const GY := 4.5      # gallery floor (top of the tunnel roof)
const TOP := 10.0    # cave ceiling
const LOOP := 15.0   # rail loop runs on this square
const NEST_Y := 7.0  # layout pass 3: lookout deck on the tower
const CART_HIT := 150.0

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(23, 0.2, 2), Vector3(-22, 0.2, -2)]

const BOT_ROUTES := {
	"cavern": [Vector3(-8, 0, -8), Vector3(8, 0, 8)],
	"north ramp": [Vector3(11.5, 0, -11.8), Vector3(4, GY, -11.8), Vector3(0, GY, -15)],
	"south ramp": [Vector3(-11.5, 0, 11.8), Vector3(-4, GY, 11.8), Vector3(0, GY, 15)],
	"tower": [Vector3(15, GY, 0), Vector3(2, GY, 0), Vector3(-15, GY, 0)],
	"tunnel": [Vector3(-15, 0, -15), Vector3(15, 0, -15), Vector3(15, 0, 15), Vector3(-15, 0, 15)],
	"crystal cave": [Vector3(0, 0, -12), Vector3(0, 0, -22)],
	"dynamite store": [Vector3(0, 0, 12), Vector3(0, 0, 22)],
	"lift": [Vector3(12, 0, 0), Vector3(22, 0, 0)],
	"sump": [Vector3(-12, 0, 0), Vector3(-22, 0, 0)],
	"old workings": [Vector3(0, 0, -21), Vector3(11, 0, -21), Vector3(21, 0, -21), Vector3(21, 0, -10), Vector3(21, 0, 0)],
}

var look_views := [
	[Vector3(-10, 1.7, 10), Vector3(4, 4, -6)],           # cavern floor up at the tower
	[Vector3(-15, GY + 1.7, -15), Vector3(4, 2, 4)],       # from the gallery corner
	[Vector3(-15, 1.7, -14), Vector3(15, 1.2, -15)],       # down the rail tunnel
	[Vector3(0, 1.7, -14), Vector3(0, 1.5, -24)],          # into the crystal cave
	[Vector3(0, GY + 1.7, 0), Vector3(15, GY, 0)],         # from the tower along a bridge
	[Vector3(-11, 1.7, -14.2), Vector3(-15, 1, -15)],         # tunnel (the cart shows when it runs)
	[Vector3(6.5, 1.7, -20.5), Vector3(21, 1.0, -21.5)],      # old workings from the crystal cave
	[Vector3(21, 1.7, -7), Vector3(21.5, 1.0, -21)],          # old workings from the lift
]

var rock: Material
var rock_dark: Material
var timber: Material
var plank: Material
var iron: Material
var crystal: StandardMaterial3D
var cart: Node3D
var bells: Array[OmniLight3D] = []
var _hit := {}
var env: Environment
var _lamps: Array[Node3D] = []


func _ready() -> void:
	rock = PT.material(PT.plaster([Color("4a3e32"), Color("54463a"), Color("5e4e40")], Color("2a2218"), 101), 2.5)
	rock_dark = PT.material(PT.plaster([Color("2e2620"), Color("362c24"), Color("3e3228")], Color("1a1410"), 102), 3.0)
	timber = PT.material(PT.planks([Color("5a4028"), Color("64482e"), Color("6e5034")], Color("2a1e12"), 103), 1.5)
	plank = PT.material(PT.planks([Color("7a5a38"), Color("84623e"), Color("8e6a44")], Color("3a2a1a"), 104), 1.2)
	iron = PT.material(PT.metal([Color("3a3836"), Color("42403e"), Color("4a4846")], Color("6a3a1e"), 105), 1.0)
	crystal = glow(Color(0.3, 0.7, 1.0), 2.5)
	if REAL:
		rock = RM.surface("mine", "rock", 3.2, {"grime": 0.5, "macro": 0.7, "bump": 1.3})
		rock_dark = RM.surface("mine", "rockdark", 3.5, {"grime": 0.3, "macro": 0.6, "two_scale": 0.6, "bump": 1.4, "tint": Color(0.78, 0.76, 0.76)})
		timber = RM.surface("mine", "timber", 1.5, {"grime": 0.5})
		plank = RM.surface("mine", "plank", 1.5, {"grime": 0.5, "macro": 0.6, "tint": Color(0.74, 0.68, 0.62)})
		iron = RM.surface("mine", "iron", 1.5, {"grime": 0.5})
	_environment()
	_shell()
	_tower()
	_chambers()
	# Layout pass 3 (heavy): the old workings repeat in all four corners, turned a
	# quarter each time, so every chamber (and both flag bases) has three ways in:
	# the rail tunnel and a workings tunnel on each flank (round 3: one door each).
	for k in 4:
		_old_workings(holder("OldWorkings%d" % k, Vector3.ZERO, -90.0 * k))
	_rails()
	_cart()
	if REAL:
		_set_pieces()
		_clutter()
	_pickups()
	_spawns()
	train_stop(Vector3(-22, 0, 4), 0)  # Hitari-san's Line 9
	phases = [["quiet", 16.0], ["bell", 3.0], ["run", 16.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.015, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.75, 0.6)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.18, 0.13, 0.09)
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): rock dust hanging in the lamp light
	Atmos.air(env, {"density": 0.035, "albedo": Color(0.85, 0.72, 0.55), "anisotropy": 0.6, "length": 40.0, "ambient": 0.2})
	Atmos.grade(env, 0.85, 1.06)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	var ring := (R + C) / 2.0
	SoundZones.add(self, [
		{"at": Vector3(21, 2, -15), "size": Vector3(8, 4, 20), "echo": "tunnel", "wet": 0.55, "music": -7.0, "muffle": 1500.0},
		{"at": Vector3(11.25, 2, -21), "size": Vector3(12.5, 4, 4), "echo": "tunnel", "wet": 0.55, "music": -7.0, "muffle": 1500.0},
		{"at": Vector3(0, 2, -ring), "size": Vector3(R * 2, 4, R - C), "echo": "tunnel", "wet": 0.5, "music": -4.0, "muffle": 2200.0},
		{"at": Vector3(0, 2, ring), "size": Vector3(R * 2, 4, R - C), "echo": "tunnel", "wet": 0.5, "music": -4.0, "muffle": 2200.0},
		{"at": Vector3(ring, 2, 0), "size": Vector3(R - C, 4, C * 2), "echo": "tunnel", "wet": 0.5, "music": -4.0, "muffle": 2200.0},
		{"at": Vector3(-ring, 2, 0), "size": Vector3(R - C, 4, C * 2), "echo": "tunnel", "wet": 0.5, "music": -4.0, "muffle": 2200.0},
		{"at": Vector3(0, 2, -(R + E) / 2.0), "size": Vector3(10, 4, E - R), "echo": "room", "wet": 0.4, "music": -5.0, "muffle": 2500.0},
		{"at": Vector3(0, 2, (R + E) / 2.0), "size": Vector3(10, 4, E - R), "echo": "room", "wet": 0.4, "music": -5.0, "muffle": 2500.0},
		{"at": Vector3((R + E) / 2.0, 2, 0), "size": Vector3(E - R, 4, 10), "echo": "room", "wet": 0.4, "music": -5.0, "muffle": 2500.0},
		{"at": Vector3(-(R + E) / 2.0, 2, 0), "size": Vector3(E - R, 4, 10), "echo": "room", "wet": 0.4, "music": -5.0, "muffle": 2500.0},
		{"at": Vector3(0, TOP / 2.0, 0), "size": Vector3(R * 2, TOP, R * 2), "echo": "hall", "wet": 0.45},
	])   # echo and music by area
	add_child(we)


func _lantern(parent: Node3D, pos: Vector3, energy := 1.4, range_ := 9.0) -> void:
	energy *= 2.0   # graphics swarm wave 2: warm pools with darker rock between
	range_ *= 1.05
	var gb := box(parent, pos, Vector3(0.25, 0.35, 0.25), glow(Color(1.0, 0.7, 0.3), 3.0), false)
	if REAL and Props.scene("mine", "lamp") != null:   # a real hanging lantern, swaying a little
		gb.visible = false
		var lh := Props.place(parent, "mine", "lamp", pos - Vector3(0, 0.25, 0), {"height": 0.5, "shadow": false})
		Props.glow(lh, Color(1.0, 0.6, 0.25), 2.5)
		_lamps.append(lh)
	lamp(parent, pos + Vector3(0, -0.2, 0), Color(1.0, 0.75, 0.47), energy, range_)


func _shell() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(E * 2 + 2, 1, E * 2 + 2), rock_dark)
	box(self, Vector3(0, TOP + 0.5, 0), Vector3(E * 2 + 2, 1, E * 2 + 2), rock_dark)
	# tunnel inner walls = cavern walls (4 m tall, door in the middle of each side).
	# Layout fix (2026-12-21, bot test round 4: the most bunched map, 44% of the time in
	# the busiest tenth of the floor, round the middle doors): a second, narrower door
	# on each side, near the corner that has no ramp, so the pit has eight ways out.
	for s in [-1.0, 1.0]:
		_wall_doors(Vector3(-C, 0, s * C), Vector3(C, 0, s * C), [C, C + s * SIDE_DOOR])
		_wall_doors(Vector3(s * C, 0, -C), Vector3(s * C, 0, C), [C, C - s * SIDE_DOOR])
	# tunnel outer walls, full height (they're also the gallery's back wall)
	for s in [-1.0, 1.0]:
		wall(self, Vector3(-R, 0, s * R), Vector3(R, 0, s * R), TOP, 0.8, rock, 4.0, 3.5)
		wall(self, Vector3(s * R, 0, -R), Vector3(s * R, 0, R), TOP, 0.8, rock, 4.0, 3.5)
	# tunnel roof = gallery floor
	for s in [-1.0, 1.0]:
		box(self, Vector3(0, GY - 0.25, s * (R + C) / 2.0), Vector3(R * 2, 0.5, R - C), rock)
		box(self, Vector3(s * (R + C) / 2.0, GY - 0.25, 0), Vector3(R - C, 0.5, C * 2), rock)
	# cavern ramps up to the gallery, in opposite corners
	wedge(self, Vector3(C - 1.0, 0, -C + 1.2), Vector3(4.0, GY, -C + 1.2), 2.2, plank)
	wedge(self, Vector3(-C + 1.0, 0, C - 1.2), Vector3(-4.0, GY, C - 1.2), 2.2, plank)
	# timber props in the tunnel and lanterns
	for s in [-1.0, 1.0]:
		for t in [-9.0, 9.0]:
			for p in [Vector3(t, 0, s * LOOP), Vector3(s * LOOP, 0, t)]:
				for o: float in ([-1.54, 1.46] if p.x + p.z > 0.0 else [-1.46, 1.54]):   # against the rock on both sides
					var off := Vector3(0, 0, o) if absf(p.z) == LOOP else Vector3(o, 0, 0)
					box(self, p + off + Vector3(0, 2.0, 0), Vector3(0.3, 4.0, 0.3), timber, false)
				box(self, p + Vector3(0, 3.85, 0), Vector3(0.3 if absf(p.z) == LOOP else 4.0, 0.3, 4.0 if absf(p.z) == LOOP else 0.3), timber, false)
				_lantern(self, p + Vector3(0, 3.4, 0), 1.0, 8.0)
	# gallery: rock pillars and ore piles for cover, lanterns on the back wall
	for p in [Vector3(-8, GY, -15), Vector3(8, GY, 15), Vector3(15, GY, -8), Vector3(-15, GY, 8)]:
		var op := box(self, p + Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.4), rock)
		if REAL:
			dress(op, "mine", "ore", {"metal": false})
	for p in [Vector3(-15, GY, -15), Vector3(15, GY, 15)]:
		box(self, p + Vector3(0, 2.75, 0), Vector3(1.4, 5.5, 1.4), rock)
	for p in [Vector3(0, GY + 3, -R + 0.6), Vector3(0, GY + 3, R - 0.6), Vector3(R - 0.6, GY + 3, 0), Vector3(-R + 0.6, GY + 3, 0)]:
		_lantern(self, p, 1.6, 12.0)
	# low lip around the pit edge, broken where the ramps and bridges arrive
	for s in [-1.0, 1.0]:
		# (open at x = 0 where the lookout ramps arrive)
		box(self, Vector3(s * 7.0, GY + 0.2, s * C), Vector3(12.0, 0.4, 0.5), rock)
		box(self, Vector3(s * -2.5, GY + 0.2, s * C), Vector3(3.0, 0.4, 0.5), rock)
		box(self, Vector3(s * C, GY + 0.2, -7.5), Vector3(0.5, 0.4, 11.0), rock)
		box(self, Vector3(s * C, GY + 0.2, 7.5), Vector3(0.5, 0.4, 11.0), rock)


const SIDE_DOOR := 7.0   # the extra cavern doors sit this far from the middle of the wall


## A 4 m cavern wall with doors at the given distances along it: the first is the big
## middle door (4 m), the rest are side doors (2.6 m wide, 3 m tall).
func _wall_doors(a: Vector3, b: Vector3, at: Array) -> void:
	var dir := (b - a).normalized()
	var length := a.distance_to(b)
	var sorted := at.duplicate()
	sorted.sort()
	var start := 0.0
	for i in sorted.size():
		var d: float = sorted[i]
		var stop := length if i == sorted.size() - 1 else (d + float(sorted[i + 1])) / 2.0
		var big := is_equal_approx(d, length / 2.0)
		var seg_a := a + dir * start
		var seg_b := a + dir * stop
		wall(self, seg_a, seg_b, 4.0, 0.6, rock, 4.0 if big else 2.6, 3.5 if big else 3.0, (d - start) / (stop - start))
		start = stop


func _tower() -> void:
	var h := holder("Tower", Vector3.ZERO)
	for px in [-2.0, 2.0]:
		for pz in [-2.0, 2.0]:
			box(h, Vector3(px, (GY + 3.0) / 2.0, pz), Vector3(0.4, GY + 3.0, 0.4), timber)
	box(h, Vector3(0, GY - 0.15, 0), Vector3(4.8, 0.3, 4.8), plank)
	# Layout pass 3 (heavy): a lookout deck on top of the tower, 2.5 m above the
	# gallery, reached by two long plank ramps from the north and south gallery.
	# Height with a cost: it sees the whole cavern and the whole cavern sees it.
	box(h, Vector3(0, NEST_Y - 0.15, 0), Vector3(4.8, 0.3, 4.8), plank)
	for sd: float in [-1.0, 1.0]:
		box(h, Vector3(sd * 2.3, NEST_Y + 0.25, 0), Vector3(0.2, 0.5, 4.8), timber)
		for e: float in [-1.0, 1.0]:
			box(h, Vector3(e * 1.65, NEST_Y + 0.25, sd * 2.3), Vector3(1.5, 0.5, 0.2), timber)
		wedge(h, Vector3(0, GY, sd * C), Vector3(0, NEST_Y, sd * 2.4), 1.6, plank)
	box(h, Vector3(0, TOP - 0.45, 0), Vector3(4.8, 0.2, 4.8), timber)   # solid: a jump on the lookout went through it
	# cross braces (looks only)
	for z in [-2.0, 2.0]:
		var b := box(h, Vector3(0, GY / 2.0, z), Vector3(5.6, 0.2, 0.2), timber, false)
		b.rotation.z = 0.7
	# bridges out to the gallery, east and west
	for s in [-1.0, 1.0]:
		box(h, Vector3(s * (2.4 + C) / 2.0, GY - 0.15, 0), Vector3(C - 2.4, 0.3, 2.0), plank)
	# winch and a crate on the platform (cover)
	var tw := box(h, Vector3(1.2, GY + 0.5, -1.2), Vector3(1.2, 1.0, 1.0), iron)
	var tc := box(h, Vector3(-1.4, GY + 0.4, 1.4), Vector3(0.9, 0.8, 0.9), plank)
	if REAL:
		dress(tw, "mine", "winch")
		dress(tc, "mine", "barrel", {"metal": false})
	_lantern(h, Vector3(0, TOP - 1.0, 0), 1.8, 14.0)
	# ore piles and carts parked on the cavern floor
	for p in [Vector3(-7, 0, -6), Vector3(7, 0, 6), Vector3(-6, 0, 7), Vector3(6, 0, -7)]:
		var cp := box(h, p + Vector3(0, 0.55, 0), Vector3(1.8, 1.1, 1.4), rock)
		if REAL:
			dress(cp, "mine", "ore", {"metal": false})
	_lantern(h, Vector3(-9, 2.5, -9), 1.0, 8.0)
	_lantern(h, Vector3(9, 2.5, 9), 1.0, 8.0)


func _chambers() -> void:
	# yaw so each chamber's local -z points outward from the tunnel door
	var defs := [["Crystal", Vector3(0, 0, -R), 0.0], ["Dynamite", Vector3(0, 0, R), 180.0],
			["Lift", Vector3(R, 0, 0), -90.0], ["Sump", Vector3(-R, 0, 0), 90.0]]
	for d in defs:
		var h := holder(d[0], d[1], d[2])
		var depth := E - R
		wall(h, Vector3(-5, 0, -depth), Vector3(5, 0, -depth), 4.0, 0.6, rock)
		# the Crystal cave's east wall and the Lift's north wall open into the old workings
		var dw := 2.6   # layout pass 3: every chamber opens both side walls into the workings
		var de := 2.6
		wall(h, Vector3(-5, 0, 0), Vector3(-5, 0, -depth), 4.0, 0.6, rock, dw, 3.0)
		wall(h, Vector3(5, 0, 0), Vector3(5, 0, -depth), 4.0, 0.6, rock, de, 3.0)
		box(h, Vector3(0, 4.25, -depth / 2.0), Vector3(10.6, 0.5, depth), rock)
		match d[0]:
			"Crystal":
				for p in [Vector3(-3.5, 0, -6), Vector3(3.2, 0, -3), Vector3(-2.5, 0, -2), Vector3(2, 0, -7)]:
					var c := box(h, p + Vector3(0, 0.9, 0), Vector3(0.6, 1.8, 0.6), crystal)
					c.rotation = Vector3(0.3, 0.6, -0.2)
					if REAL and Props.scene("mine", "crystals") != null:
						c.visible = false
						var cr := Props.place(h, "mine", "crystals", p, {"fit": Vector3(1.3, 2.0, 1.3), "yaw": rad_to_deg(c.rotation.y)})
						Props.glow(cr, Color(0.3, 0.75, 1.0), 0.45)
				lamp(h, Vector3(0, 1.6, -4.6), Color(0.32, 0.62, 1.0), 3.2, 9.0)
			"Dynamite":
				var crate := PT.material(PT.planks([Color("8a3a22"), Color("943e24")], Color("3a1a10"), 106), 1.0)
				for p in [Vector3(-3, 0, -6.5), Vector3(-1.5, 0, -6.5), Vector3(3, 0, -3), Vector3(2.5, 0, -6)]:
					var dc := box(h, p + Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 1.0), crate)
					if REAL:
						dress(dc, "mine", "dynamite", {"metal": false})
				box(h, Vector3(0, 2.6, -7.6), Vector3(3, 0.4, 0.1), PT.material(PT.hazard(), 1.0), false)
				_lantern(h, Vector3(0, 3.4, -4), 1.2, 8.0)
			"Lift":
				# the lift cage and a shaft of daylight from far above
				for p in [Vector3(-1.6, 0, -5.4), Vector3(1.6, 0, -5.4), Vector3(-1.6, 0, -2.2), Vector3(1.6, 0, -2.2)]:
					box(h, p + Vector3(0, 1.8, 0), Vector3(0.15, 3.6, 0.15), iron)
				box(h, Vector3(0, 0.1, -3.8), Vector3(3.4, 0.2, 3.4), iron)
				var shaft := SpotLight3D.new()
				shaft.position = Vector3(0, 3.9, -3.8)
				shaft.rotation_degrees.x = -90
				shaft.light_color = Color(0.9, 0.95, 1.0)
				shaft.light_energy = 3.0
				shaft.spot_range = 6.0
				shaft.spot_angle = 30.0
				h.add_child(shaft)
				var ls := box(h, Vector3(3.6, 0.6, -6.6), Vector3(1.4, 1.2, 1.4), plank)
				if REAL:
					dress(ls, "mine", "spool", {"metal": false})
			"Sump":
				var water := StandardMaterial3D.new()
				water.albedo_color = Color(0.12, 0.2, 0.18, 0.8)
				water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				water.roughness = 0.05
				box(h, Vector3(0, 0.03, -4.5), Vector3(9.2, 0.04, 6.5), water, false)
				var pm := box(h, Vector3(-2.5, 0.5, -5), Vector3(1.6, 1.0, 1.2), iron)  # a sunken pump
				var sr := box(h, Vector3(3, 0.4, -2.5), Vector3(1.2, 0.8, 1.2), rock)
				if REAL:
					dress(pm, "mine", "winch")
					dress(sr, "mine", "rubble", {"metal": false})
				_lantern(h, Vector3(0, 3.4, -4), 1.0, 8.0)


## Old workings (added for 6 players): a long-abandoned L-shaped tunnel behind
## the north-east corner, from the crystal cave round to the lift, with a pump
## room at the bend. A second way between two chambers that skips the rail
## loop, so it's safe from the cart but easy to get trapped in.
func _old_workings(w: Node3D) -> void:
	var h := 4.0
	var t := 0.6
	# west leg (z -23..-19), pump room (x 17.5..25, z -25..-17.5), south leg (x 19..23)
	wall(w, Vector3(5, 0, -23), Vector3(17.5, 0, -23), h, t, rock)
	wall(w, Vector3(5, 0, -19), Vector3(17.5, 0, -19), h, t, rock)
	wall(w, Vector3(17.5, 0, -25), Vector3(25, 0, -25), h, t, rock)
	wall(w, Vector3(25, 0, -25), Vector3(25, 0, -5), h, t, rock)
	wall(w, Vector3(17.5, 0, -25), Vector3(17.5, 0, -23), h, t, rock)
	wall(w, Vector3(17.5, 0, -19), Vector3(17.5, 0, -17.5), h, t, rock)
	wall(w, Vector3(17.5, 0, -17.5), Vector3(19, 0, -17.5), h, t, rock)
	wall(w, Vector3(19, 0, -17.5), Vector3(19, 0, -5), h, t, rock)
	wall(w, Vector3(23, 0, -17.5), Vector3(23, 0, -5), h, t, rock)
	box(w, Vector3(11.25, h + 0.25, -21), Vector3(12.5, 0.5, 4.6), rock)
	box(w, Vector3(21.25, h + 0.25, -21.25), Vector3(8.1, 0.5, 8.1), rock)
	box(w, Vector3(21, h + 0.25, -11.25), Vector3(4.6, 0.5, 12.5), rock)
	# the outer wall top beside the south leg is out of the map: block it up to the cave roof
	var lid := barrier(Vector3(24.1, h + (TOP - h) / 2.0, -11.25), Vector3(2.4, TOP - h, 12.5))
	lid.reparent(w, false)   # turns with the other three copies of the workings
	# sagging timber props and old rails (looks only)
	for x in [8.0, 12.0, 16.0]:
		for z in [-22.6, -19.4]:
			box(w, Vector3(x, h / 2.0, z), Vector3(0.3, h, 0.3), timber, false)
		var beam := box(w, Vector3(x, h - 0.2, -21), Vector3(0.3, 0.3, 4.0), timber, false)
		beam.rotation.x = 0.08
	for z in [-14.0, -9.0]:
		for x in [19.4, 22.6]:
			box(w, Vector3(x, h / 2.0, z), Vector3(0.3, h, 0.3), timber, false)
		box(w, Vector3(21, h - 0.2, z), Vector3(4.0, 0.3, 0.3), timber, false)
	for o in [-0.6, 0.6]:
		box(w, Vector3(11.25, 0.05, -21 + o), Vector3(12.0, 0.1, 0.08), iron, false)
		box(w, Vector3(21 + o, 0.05, -11.5), Vector3(0.08, 0.1, 11.5), iron, false)
	# rubble and a tipped-over cart (low cover, leaves a clear lane)
	var r1 := box(w, Vector3(10.0, 0.45, -22.2), Vector3(2.0, 0.9, 1.2), rock)
	var r2 := box(w, Vector3(14.5, 0.4, -19.8), Vector3(1.6, 0.8, 1.0), rock)
	var tipped := box(w, Vector3(22.0, 0.6, -13.0), Vector3(1.4, 1.1, 2.2), iron)
	tipped.rotation.z = 0.5
	var ob := box(w, Vector3(20.0, 0.35, -8.5), Vector3(1.2, 0.7, 1.2), plank)
	if REAL:
		dress(r1, "mine", "rubble", {"metal": false})
		dress(r2, "mine", "rubble", {"metal": false})
		dress(ob, "mine", "barrel", {"metal": false})
		if Props.scene("mine", "cart") != null:
			tipped.visible = false
			var tc := Props.place(w, "mine", "cart", Vector3(22.0, 0.05, -13.0), {"fit": Vector3(1.4, 1.2, 2.2), "yaw": 90.0 if Props.bounds("mine", "cart").size.x > Props.bounds("mine", "cart").size.z else 0.0})
			tc.rotation.z = 0.45
	# the pump room: a big rusting pump and its pipes, and a puddle that never dries
	var pump := box(w, Vector3(23.4, 1.1, -23.4), Vector3(2.4, 2.2, 2.4), iron)
	if REAL:
		dress(pump, "mine", "winch")
	var pipe := CSGCylinder3D.new()
	pipe.radius = 0.25
	pipe.height = 6.0
	pipe.position = Vector3(23.4, 2.5, -20.0)
	pipe.rotation.x = PI / 2.0
	pipe.material = iron
	w.add_child(pipe)
	var pc := box(w, Vector3(19.2, 0.5, -23.6), Vector3(1.2, 1.0, 1.0), plank)
	if REAL:
		dress(pc, "mine", "dynamite", {"metal": false})
	var puddle := StandardMaterial3D.new()
	puddle.albedo_color = Color(0.12, 0.2, 0.18, 0.8)
	puddle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puddle.roughness = 0.05
	box(w, Vector3(21.0, 0.02, -20.5), Vector3(3.0, 0.03, 2.4), puddle, false)
	for p in [Vector3(11.25, 3.3, -21), Vector3(21.25, 3.3, -21.25), Vector3(21, 3.3, -11)]:
		_lantern(w, p, 0.9, 8.0)


# ---------------------------------------------------------------- runaway cart twist

func _loop_point(t: float) -> Vector3:
	# t in 0..1 runs once round the square loop, clockwise from the north-west corner
	var side := LOOP * 2.0
	var d := fposmod(t, 1.0) * side * 4.0
	if d < side:
		return Vector3(-LOOP + d, 0, -LOOP)
	d -= side
	if d < side:
		return Vector3(LOOP, 0, -LOOP + d)
	d -= side
	if d < side:
		return Vector3(LOOP - d, 0, LOOP)
	d -= side
	return Vector3(-LOOP, 0, LOOP - d)


func _rails() -> void:
	for i in 4:
		var a := _loop_point(i / 4.0)
		var b := _loop_point((i + 1) / 4.0 - 0.0001)
		var mid := (a + b) / 2.0
		var along_x := absf(b.x - a.x) > absf(b.z - a.z)
		var length := LOOP * 2.0 + 1.0
		for o in [-0.6, 0.6]:
			var size := Vector3(length, 0.12, 0.1) if along_x else Vector3(0.1, 0.12, length)
			var off := Vector3(0, 0.06, o) if along_x else Vector3(o, 0.06, 0)
			box(self, mid + off, size, iron, false)
		for k in 15:
			var p := a.lerp(b, (k + 0.5) / 15.0)
			box(self, p + Vector3(0, 0.03, 0), Vector3(0.35, 0.06, 1.8) if along_x else Vector3(1.8, 0.06, 0.35), timber, false)


func _cart() -> void:
	cart = Node3D.new()
	cart.name = "Cart"
	add_child(cart)
	var parts: Array[Node3D] = []
	parts.append(box(cart, Vector3(0, 0.9, 0), Vector3(1.5, 1.1, 2.4), iron, false))
	parts.append(box(cart, Vector3(0, 1.5, 0), Vector3(1.3, 0.3, 2.1), rock, false))  # ore heap
	for x in [-0.6, 0.6]:
		for z in [-0.8, 0.8]:
			parts.append(box(cart, Vector3(x, 0.3, z), Vector3(0.2, 0.5, 0.5), rock_dark, false))
	if REAL and Props.scene("mine", "cart") != null:   # the real ore cart, same size
		for n in parts:
			n.visible = false
		var turn := Props.bounds("mine", "cart").size.x > Props.bounds("mine", "cart").size.z
		Props.place(cart, "mine", "cart", Vector3.ZERO, {"fit": Vector3(2.4, 1.7, 1.5) if turn else Vector3(1.5, 1.7, 2.4), "yaw": 90.0 if turn else 0.0})
	box(cart, Vector3(0, 1.0, -1.25), Vector3(0.18, 0.18, 0.1), glow(Color(1.0, 0.8, 0.45), 2.2), false)
	var head := SpotLight3D.new()
	head.position = Vector3(0, 1.0, -1.3)
	head.light_color = Color(1.0, 0.85, 0.5)
	head.light_energy = 3.0
	head.spot_range = 14.0
	head.spot_angle = 35.0
	cart.add_child(head)
	cart.position = _loop_point(0.0)
	cart.rotation.y = -PI / 2.0
	for p in [Vector3(-C, 3.2, -C), Vector3(C, 3.2, C)]:
		var b := lamp(self, p, Color(1.0, 0.3, 0.1), 0.0, 20.0)
		bells.append(b)


func _on_phase(state: String, frac: float, _delta: float) -> void:
	var flash := state in ["bell", "run"] and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.3
	for b in bells:
		b.light_energy = 2.5 if flash else 0.0
	if state != "run":
		cart.position = _loop_point(0.0)
		cart.rotation.y = -PI / 2.0
		_hit.clear()
		return
	# ease in and out a little, one full lap
	var t := frac * frac * (3.0 - 2.0 * frac)
	var p := _loop_point(t)
	var ahead := _loop_point(t + 0.002)
	cart.position = p
	if ahead.distance_to(p) > 0.001:
		cart.look_at(ahead + Vector3(0, 0, 0), Vector3.UP)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_run_over(p)


## Host only: the cart hits anyone in its way once per run.
func _run_over(at: Vector3) -> void:
	for pl in get_tree().get_nodes_in_group("players"):
		if not (pl is Node3D) or not pl.get("alive"):
			continue
		var pos: Vector3 = pl.global_position
		if pos.y < 2.0 and Vector2(pos.x - at.x, pos.z - at.z).length() < 1.6 and not _hit.has(pl):
			_hit[pl] = true
			pl.server_take_damage(CART_HIT, pl.peer_id, {"w": "cart"})


## For bots: the rail loop (tunnel floor) when the cart is about to run or running.
func bot_danger_zones() -> Array:
	if not phase_danger(["bell", "run"]):
		return []
	var w := 1.6
	return [AABB(Vector3(-LOOP - w, -0.5, -LOOP - w), Vector3(LOOP * 2 + w * 2, 2.5, w * 2)),
		AABB(Vector3(-LOOP - w, -0.5, LOOP - w), Vector3(LOOP * 2 + w * 2, 2.5, w * 2)),
		AABB(Vector3(-LOOP - w, -0.5, -LOOP - w), Vector3(w * 2, 2.5, LOOP * 2 + w * 2)),
		AABB(Vector3(LOOP - w, -0.5, -LOOP - w), Vector3(w * 2, 2.5, LOOP * 2 + w * 2))]

# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(-3.5, 0.0, -11.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(5.5, 0.0, 11.5)],  # 6-player spot
		["TowerPower", "power", "any", Vector3(0, GY, 0)],
		["Lookout", "standard", "long", Vector3(0, NEST_Y, 0)],
		["CrystalPower", "power", "close", Vector3(0, 0, -R - 6)],
		["GalleryN", "standard", "long", Vector3(8, GY, -15)],
		["GallerySouth", "standard", "long", Vector3(-8, GY, 15)],
		["Dynamite", "heavy", "close", Vector3(0, 0, R + 5)],
		["Lift", "heavy", "close", Vector3(R + 4, 0, 0)],
		["Sump", "standard", "close", Vector3(-R - 5, 0, 2)],
		["Cavern", "standard", "any", Vector3(21.0, 0, 21.0)],   # was in the pit (-9, 0, 0); now the south-east pump room (2026-12-21)
		["OldWorkings", "heavy", "close", Vector3(21.0, 0, -21.0)],   # pump room
	], [
		["Overshield", "any", Vector3(15, GY, 12)],
		["Camo", "camo", Vector3(-R - 6, 0, -3)],
		["SpeedBoost", "any", Vector3(15, 0, 0)],
		["DamageBoost", "any", Vector3(-21.0, 0, -21.0)],   # was on the gallery by the pit (-15, GY, -12); now the north-west pump room (2026-12-21)
		["Grenades", "nade", Vector3(-21.0, 0, 21.0)],   # was in the pit (9, 0, 0); now the south-west pump room (2026-12-21)
	])


func _spawns() -> void:
	for p in [Vector3(0, 0.2, -R - 5), Vector3(0, 0.2, R + 6), Vector3(R + 6, 0.2, 2), Vector3(-R - 5, 0.2, -2),
			Vector3(-9, 0.2, -9), Vector3(9, 0.2, 9), Vector3(-15, GY + 0.2, 0), Vector3(15, GY + 0.2, 0)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for wing in [Vector3(11.0, 0.2, -21.0), Vector3(21.0, 0.2, -11.0)]:   # old workings
		spawn(wing)
	# Map pass (round 3 heatmaps: 44% of deaths within 4 m of a spawn): these four left
	# the middle pit for the gallery corners and the side workings (layout pass 3).
	for extra in [Vector3(15.0, GY + 0.2, -14.5), Vector3(-15.0, GY + 0.2, 14.5), Vector3(11.0, 0.2, 21.0), Vector3(-11.0, 0.2, -21.0)]:   # were (20.5, 20.5) and (-20.5, -20.5): pump rooms now hold a gun and the damage boost
		spawn(extra)


# ---------------------------------------------------------------- batch 2 dressing (looks only)

func _set_pieces() -> void:
	# timber frames round the four cavern doors, crystals glinting up on the gallery
	for d in [[Vector3(0, 0, -C), 0.0], [Vector3(0, 0, C), 0.0], [Vector3(C, 0, 0), 90.0], [Vector3(-C, 0, 0), 90.0]]:
		var b: AABB = Props.bounds("mine", "support") if Props.scene("mine", "support") != null else AABB()
		var turn := b.size.z > b.size.x
		Props.place(self, "mine", "support", d[0], {"fit": Vector3(0.7, 3.9, 4.8) if turn else Vector3(4.8, 3.9, 0.7), "yaw": float(d[1]) + (90.0 if turn else 0.0), "metal": false})
	for p in [Vector3(-R + 1.2, GY, -4), Vector3(R - 1.2, GY, 5), Vector3(3, GY, R - 1.2), Vector3(-6, GY, -R + 1.2)]:
		var cr := Props.place(self, "mine", "crystals", p, {"height": 1.1, "yaw": p.x * 20.0})
		Props.glow(cr, Color(0.35, 0.7, 1.0), 0.4)
		lamp(self, p + (Vector3(-p.x, 0, 0) if absf(p.x) > 10.0 else Vector3(0, 0, -p.z)).normalized() * 0.7 + Vector3(0, 1.1, 0), Color(0.32, 0.62, 1.0), 0.9, 4.5)
	Props.place(self, "mine", "tools", Vector3(-4.5, 0, -C + 0.7), {"height": 1.6, "metal": false})


func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 91
	c.area = Rect2(-E, -E, E * 2, E * 2)
	c.levels = [0.0, GY]
	c.props = [
		["mine", "tools", 4, {"height": 1.5, "metal": false}, "wall"],
		["mine", "barrel", 4, {"height": 0.9, "metal": false}, "corner"],
		["mine", "spool", 3, {"height": 0.9, "metal": false}, "corner"],
		["mine", "rubble", 6, {"height": 0.5, "metal": false}, "wall"],
	]
	c.decals = [
		["pebbles", 30, 1.0, 2.4, {"alpha": 0.7}],
		["grime", 24, 1.2, 2.6, {"alpha": 0.55}],
		["water", 12, 1.0, 2.0, {"alpha": 0.5}],
		["crack", 10, 0.8, 1.6, {"alpha": 0.6}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	for l in _lamps:
		if l != null:
			fx.sway(l, 3.0, 0.9)
	for p in [Vector3(-(R + E) / 2.0, 3.8, -3), Vector3(21.25, 3.8, -21.25), Vector3(-3, 3.8, -(R + E) / 2.0)]:
		fx.drips(p, p.y, true)
	fx.dust_gusts(Vector3(0, 4, 0), Vector3(C - 1, 3, C - 1), Color(0.75, 0.62, 0.48, 0.06), Vector3(0.4, 0.2, 0.3))   # dust in the lamp light
