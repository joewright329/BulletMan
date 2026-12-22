extends "res://scripts/art/map_kit.gd"
## Casino: "High Roller". The loudest map in the game: a neon casino floor with
## rows of flashing slot machines, card tables, a raised roulette stage with a
## giant spinning wheel under a chandelier, a bar with a VIP balcony above it,
## a cashier's cage, a show stage with a giant slot machine on the wall, and a
## locked vault full of gold.
## Identity: chaos. Close fights between slot rows, a balcony that overlooks
## everything, and the floor changes every 25 seconds.
## Twist (movement never changes): the house runs three events in turn, each
## after 25 s of normal play.
##   JACKPOT (15 s): the giant slot machine hits, confetti everywhere and the
##     vault door rolls open, so you can grab the power weapon inside.
##   SECURITY (15 s): two red laser fences sweep across the middle of the floor.
##     Touching one hurts, so time your runs or go round.
##   BLACKOUT (12 s): the main lights cut out, leaving only neon and disco lights.

const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Atmos := preload("res://scripts/art/atmos.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const Nav := preload("res://scripts/bot_nav.gd")
## Photographic Meshy surfaces and props (map upgrade 2026-12-19); false = the old code-drawn look.
const REAL := true

const CX := 25.0     # building half size
const CZ := 20.0
const CH := 9.0
const VIP := 4.5     # balcony height
const STAGE_R := 6.0
const STAGE_H := 0.8
const LASER_X := 12.0
const LASER_DPS := 45.0

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(20, 0.2, 18), Vector3(-22.5, 0.2, -15)]
## Jump pads and teleporters (scripts/launchers.gd). Picked with tools/launch_finder.
const JUMP_PADS := [[Vector3(-12, 0, 12), Vector3(-20, 4.5, 18)], [Vector3(16.0, 0, 9.0), Vector3(23.0, 4.5, 9.0)]]   # 2nd: up to the east gallery
## Expansion (Joe, 2026-12-20: "more expansive"): a back-of-house ring behind the north
## and east walls (kitchen, backstage, counting room, staff corridor) and a second
## balcony, the east gallery, over the cashier and the vault.
const BZ := -28.0     # back-of-house reaches north to here
const BX := 32.0      # and east to here
const DOOR_W := 1.8
const TELEPORTERS := [[Vector3(-24, 0, 16), Vector3(24, 0, -6)]]

const BOT_ROUTES := {
	"main floor": [Vector3(-12, 0, 0), Vector3(12, 0, 0)],
	"roulette stage": [Vector3(0, 0, 10), Vector3(0, STAGE_H, 4), Vector3(0, STAGE_H, -4), Vector3(0, 0, -10)],
	"west slots": [Vector3(-12, 0, -14), Vector3(-12, 0, 14)],
	"east slots": [Vector3(12, 0, 14), Vector3(12, 0, -14)],
	"vip north stair": [Vector3(-16.6, 0, -13), Vector3(-16.6, VIP, -1.5), Vector3(-21, VIP, -8)],
	"vip south stair": [Vector3(-16.6, 0, 13), Vector3(-16.6, VIP, 1.5), Vector3(-21, VIP, 8)],
	"vault": [Vector3(20, 0, -9), Vector3(20, 0, -16)],
	"cashier": [Vector3(21.5, 0, 8), Vector3(21.5, 0, 0)],
	"show stage": [Vector3(-12, 0, -16), Vector3(-8, 1.2, -17.5), Vector3(8, 1.2, -17.5)],
	"back of house": [Vector3(-19.5, 0, -18), Vector3(-19.5, 0, -24), Vector3(0, 0, -25.5), Vector3(17, 0, -25), Vector3(28.5, 0, -20), Vector3(28.5, 0, 10), Vector3(23, 0, 8.5)],
	"stage doors": [Vector3(-4, 1.2, -18.5), Vector3(-4, 1.2, -21.5), Vector3(8, 0, -25)],
	"east gallery": [Vector3(28.5, 0, 8), Vector3(30.5, VIP, -4.5), Vector3(22, VIP, -5.5), Vector3(21, VIP, 8), Vector3(20, VIP, -16)],
	"vault door east": [Vector3(28.5, 0, -8.7), Vector3(21, 0, -8.7), Vector3(12, 0, -8)],
}

var look_views := [
	[Vector3(-4, 1.7, 17), Vector3(0, 2.5, -8)],             # from the entrance over the floor
	[Vector3(-19, VIP + 1.7, 6), Vector3(4, 1, -4)],         # from the VIP balcony
	[Vector3(-12, 1.7, -3), Vector3(-12, 1.5, -15)],         # down a row of slots
	[Vector3(17.2, 1.7, -6.5), Vector3(20, 1.2, -16)],           # the vault door
	[Vector3(6, STAGE_H + 1.7, 5), Vector3(-3, 3, -18)],     # roulette stage toward the show stage
	[Vector3(22.5, 2.2, 18.5), Vector3(-6, 1.5, -4)],              # whole floor from the south-east
	[Vector3(23.5, VIP + 1.7, 10.5), Vector3(-18, 3.5, -4)],      # expansion: from the east gallery
	[Vector3(-23, 1.7, -21.5), Vector3(-6, 1.2, -25)],            # expansion: kitchen into backstage
	[Vector3(28.5, 1.7, 18.5), Vector3(29, 2.5, -14)],            # expansion: the staff corridor
]

var look_phases := [["jackpot", 3], ["jackpot", 4], ["security", 0], ["blackout", 5]]

var carpet: Material
var gold: Material
var wall_m: Material
var dark: Material
var felt: Material
var vault_m: Material
var rail_m: Material
var bar_m: Material
var cage_m: Material
var neon: Array[StandardMaterial3D] = []
var neon_k := 0.4 if REAL else 1.0   # round 2: dimmer, dusty neon like the loading art
var amb_base := 0.35
var screens: Array[StandardMaterial3D] = []
const REEL_TEX := preload("res://assets/textures/casino/reel_strip.png")
var _reel_stop := [0.0, 0.0, 0.0]   # where each reel comes to rest (texture offset)
var _reel_pos := [0.0, 0.1, 0.2]
var reels: Array[StandardMaterial3D] = []
var main_lights: Array[Light3D] = []
var _main_base := {}
var disco: Array[OmniLight3D] = []
var alarm: Array[OmniLight3D] = []
var wheel: Node3D
var vault_door: CSGBox3D
var vault_closed_x := 0.0
var _vault_was_open := false
var lasers: Array = []   # [Node3D holder, direction +1/-1]
var confetti: CPUParticles3D
var env: Environment


func _ready() -> void:
	carpet = PT.material(PT.blocks([Color("6a1a2a"), Color("7a1e30"), Color("5a1624")], Color("c89a30"), 171), 1.0)
	gold = PT.material(PT.metal([Color("c8a040"), Color("d4ac4a"), Color("e0b856")], Color("8a6a20"), 172), 1.0)
	wall_m = PT.material(PT.plaster([Color("2a1a3a"), Color("321e44"), Color("2e1c40")], Color("1a1028"), 173), 2.0)
	dark = PT.material(PT.metal([Color("1e1a24"), Color("26222c"), Color("2e2a34")], Color("100c14"), 174), 1.5)
	felt = PT.material(PT.sand([Color("1a6a3a"), Color("1e7442"), Color("166034")], 175), 1.0)
	vault_m = dark
	rail_m = gold
	bar_m = gold
	cage_m = gold
	if REAL:
		# graphics swarm (2026-12-22): a clean, rich casino instead of a scorched one. Textures
		# from tools/gen_casino_tex.py: deco carpet, plum silk, polished brass, lacquer panels.
		carpet = _deco("floor_deco", 1.8, 0.95, 0.0, 0.040, {"grime": 0.1, "macro": 0.2, "under": "coffer", "under_tile": 3.5})
		gold = _deco("brass", 1.5, 0.36, 0.3, 0.27, {"grime": 0.2})
		wall_m = _deco("wall_silk", 2.5, 0.6, 0.0, 0.051, {"grime": 0.15})
		dark = _deco("lacquer_black", 1.2, 0.3, 0.0, 0.063, {"grime": 0.15})
		felt = RM.surface("casino", "felt", 1.5, {"grime": 0.0})
		vault_m = _deco("vault_steel", 2.0, 0.36, 0.3, 0.177, {"grime": 0.25})
		rail_m = _deco("lacquer_rail", 1.0, 0.3, 0.0, 0.081, {"grime": 0.0})
		bar_m = _deco("lacquer_red", 1.1, 0.3, 0.0, 0.081, {"grime": 0.1})
		cage_m = _deco("lacquer_red", 1.75, 0.3, 0.0, 0.081, {"grime": 0.1})
	_environment()
	_shell()
	_roulette()
	_slots()
	_tables()
	_bar_and_vip()
	_cashier_and_vault()
	_show_stage()
	_back_of_house()
	_east_gallery()
	_lasers()
	_confetti()
	_pickups()
	_spawns()
	if REAL:
		_clutter()
	train_stop(Vector3(-23, 0, 8), 0)  # Hitari-san's Line 9
	phases = [["floor1", 25.0], ["jackpot", 15.0], ["floor2", 25.0], ["security", 15.0], ["floor3", 25.0], ["blackout", 12.0]]
	start_phases()


func _deco(tex: String, metres: float, rough: float, metal: float, mean: float, opts := {}) -> ShaderMaterial:
	var o := {"macro": 0.12, "roughness": rough, "metal": metal, "rough_var": 0.15}
	o.merge(opts, true)
	var m := RM.surface("casino", tex, metres, o)
	m.set_shader_parameter("tex_mean", mean)
	m.set_shader_parameter("detail", 0.15)
	return m


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.01, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.85, 0.9)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.3
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_bloom = 0.15
	env.ssao_enabled = true
	if REAL:   # map upgrade: smoky, warmer, less candy-coloured; the neon still pops
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.0
		env.adjustment_saturation = 1.05
		env.ambient_light_color = Color(1.0, 0.82, 0.7)
		env.ambient_light_energy = 0.28
		env.fog_enabled = true
		env.fog_light_color = Color(0.24, 0.12, 0.17)
		env.fog_density = 0.004
		env.glow_intensity = 0.8
		# round 2 (loading art): dim, smoky, warm; light hangs in the air round the chandeliers
		env.tonemap_exposure = 1.05
		amb_base = 0.36   # round 4: less flat fill (colour fix: 0.18 left the far side black)
		env.ambient_light_energy = amb_base
		Atmos.air(env, {"density": 0.014, "albedo": Color(0.85, 0.66, 0.66), "anisotropy": 0.65, "length": 48.0, "ambient": 0.15})
		Atmos.grade(env, 0.98, 1.08)   # graphics swarm: colour back in; the air cleared
	var we := WorldEnvironment.new()
	we.environment = env
	Atmos.gi(env)   # round 4: bounce light
	Atmos.soften.call_deferred(self)   # round 4: soft shadows
	SoundZones.add(self, [
		{"at": Vector3(20, 2.1, -16), "size": Vector3(10, 4.2, 8), "echo": "room", "wet": 0.55, "music": -9.0, "muffle": 900.0},
		{"at": Vector3(0, 5, 0), "size": Vector3(50, 10, 40), "echo": "hall", "wet": 0.22},
	])   # round 4: echo and music by area
	add_child(we)


func _neon(col: Color, energy := 3.0) -> StandardMaterial3D:
	var m := glow(col, energy * neon_k)
	if REAL:   # round 2: tubes read as dusty glass, not solid paint
		m.albedo_color = col * 0.35
	neon.append(m)
	return m


func _main_light(pos: Vector3, col: Color, energy: float, range_: float, shadows := false) -> void:
	var l := lamp(self, pos, col, energy, range_, shadows)
	l.light_specular = 0.3   # no white-hot spots on the brass
	main_lights.append(l)
	_main_base[l] = energy


const NEON_COLS := [Color(1.0, 0.2, 0.6), Color(0.2, 0.9, 1.0), Color(1.0, 0.85, 0.2), Color(0.5, 1.0, 0.3), Color(0.7, 0.3, 1.0)]


func _shell() -> void:
	box(self, Vector3(0, -0.5, 0), Vector3(CX * 2 + 2, 1, CZ * 2 + 2), carpet)
	box(self, Vector3(0, CH + 0.25, 0), Vector3(CX * 2 + 2, 0.5, CZ * 2 + 2), wall_m)
	box(self, Vector3(0, CH / 2.0, CZ), Vector3(CX * 2 + 0.6, CH, 0.5), wall_m)
	box(self, Vector3(-CX, CH / 2.0, 0), Vector3(0.5, CH, CZ * 2 + 0.6), wall_m)
	_door_walls()
	# neon stripes round the walls at two heights, and on the ceiling
	var i := 0
	for y in [3.2, 7.6]:
		var m := _neon(NEON_COLS[i % 5], 2.5)
		for s in [-1.0, 1.0]:
			box(self, Vector3(0, y, s * (CZ - 0.28)), Vector3(CX * 2 - 1, 0.15, 0.05), m, false)
			box(self, Vector3(s * (CX - 0.28), y, 0), Vector3(0.05, 0.15, CZ * 2 - 1), m, false)
		i += 1
	for k in (0 if REAL else 5):   # no ceiling neon in the upgraded look
		var z := -16.0 + k * 8.0
		box(self, Vector3(0, CH - 0.05, z), Vector3(CX * 2 - 2, 0.06, 0.2), _neon(NEON_COLS[k % 5], 2.0), false)
	# main lights and disco lights
	for x in [-14.0, 0.0, 14.0]:
		for z in [-10.0, 10.0]:
			_main_light(Vector3(x, CH - 1.0, z), Color(1.0, 0.84, 0.62), 1.9 if REAL else 1.4, 14.0, x == 0.0)
	if REAL:   # colour fix (audit 2, 2026-12-20): the north half (show stage, back slots) sat in
		# murk past the reach of the main lights, so a row of warm wall washes lights it
		for x in [-15.0, 0.0, 15.0]:
			_main_light(Vector3(x, CH - 2.0, -CZ + 3.5), Color(1.0, 0.8, 0.6) if x == 0.0 else Color(1.0, 0.5, 0.72), 1.9, 12.0)
		for z in [-12.0, 12.0]:   # and the far east and west walls past the slot rows
			for xs in [-1.0, 1.0]:
				_main_light(Vector3(xs * (CX - 3.5), CH - 2.0, z), Color(0.8, 0.5, 1.0) if xs < 0.0 else Color(0.45, 0.8, 1.0), 2.0, 10.0)
	for k in 6:
		var d := lamp(self, Vector3(-15 + k * 6, CH - 2.0, (k % 2) * 10.0 - 5.0), NEON_COLS[k % 5], 0.0, 14.0)
		disco.append(d)
	for p in [Vector3(-CX + 1, 7, 0), Vector3(CX - 1, 7, 0), Vector3(0, 7, CZ - 1)]:
		alarm.append(lamp(self, p, Color(1.0, 0.1, 0.1), 0.0, 30.0))
	# entrance: revolving doors (looks only) and a fountain
	for x in [-6.0, 6.0]:
		box(self, Vector3(x, 1.6, CZ - 0.3), Vector3(3.0, 3.2, 0.1), glass_mat(Color(0.8, 0.9, 1.0, 0.25)), false)
		box(self, Vector3(x, 3.4, CZ - 0.35), Vector3(3.4, 0.3, 0.1), gold, false)
	var ring := CSGCylinder3D.new()
	ring.radius = 2.6
	ring.height = 0.7
	ring.position = Vector3(0, 0.35, 14.5)
	ring.material = gold
	ring.use_collision = true
	add_child(ring)
	var pool := CSGCylinder3D.new()
	pool.radius = 2.3
	pool.height = 0.1
	pool.position = Vector3(0, 0.72, 14.5)
	pool.material = glow(Color(0.2, 0.7, 1.0), 1.0)
	if REAL:   # round 2: dark still water, not a glowing slab
		var w := StandardMaterial3D.new()
		w.albedo_color = Color(0.03, 0.06, 0.07)
		w.roughness = 0.04
		w.metallic_specular = 1.0
		w.emission_enabled = true
		w.emission = Color(0.1, 0.35, 0.45)
		w.emission_energy_multiplier = 0.25
		pool.material = w
	add_child(pool)
	var pillar := box(self, Vector3(0, 1.6, 14.5), Vector3(0.5, 2.2, 0.5), gold)
	if REAL:   # round 3: a Meshy fountain over the same solid ring and pillar
		ring.visible = false
		pillar.visible = false
		pool.visible = false
		Props.place(self, "casino", "fountain", Vector3(0, 0, 14.5), {"fit": Vector3(5.4, 4.2, 5.4)})
		# landmark (next round): a gilded rearing horse towering out of the fountain, looks only
		if not "--no-landmarks" in OS.get_cmdline_user_args() and Props.scene("casino", "lm_casino_statue") != null:
			Props.place(self, "casino", "lm_casino_statue", Vector3(0, 0.3, 14.5), {"height": 6.8, "yaw": 180.0})
		return
	box(self, Vector3(0, 2.9, 14.5), Vector3(1.2, 0.3, 1.2), _neon(Color(1.0, 0.85, 0.2), 3.0), false)


func _roulette() -> void:
	var st := CSGCylinder3D.new()
	st.radius = STAGE_R
	st.height = STAGE_H
	st.sides = 24
	st.position = Vector3(0, STAGE_H / 2.0, 0)
	st.material = gold
	st.use_collision = true
	add_child(st)
	for s in [-1.0, 1.0]:
		if REAL:   # round 2: real steps up to the stage (same slope underneath)
			stairs(self, Vector3(0, 0, s * (STAGE_R + 2.0)), Vector3(0, STAGE_H, s * (STAGE_R - 0.6)), 3.0, gold)
			stairs(self, Vector3(s * (STAGE_R + 2.0), 0, 0), Vector3(s * (STAGE_R - 0.6), STAGE_H, 0), 3.0, gold)
			continue
		wedge(self, Vector3(0, 0, s * (STAGE_R + 2.0)), Vector3(0, STAGE_H, s * (STAGE_R - 0.6)), 3.0, gold)
		wedge(self, Vector3(s * (STAGE_R + 2.0), 0, 0), Vector3(s * (STAGE_R - 0.6), STAGE_H, 0), 3.0, gold)
	# the wheel: a slowly spinning disc of red and black pockets (looks only, you stand on the stage)
	wheel = Node3D.new()
	wheel.position = Vector3(0, STAGE_H + 0.02, 0)
	add_child(wheel)
	var red := glow(Color(0.9, 0.1, 0.15), 0.5)
	var black := glow(Color(0.05, 0.05, 0.06), 0.0)
	if REAL:   # round 3: a giant Meshy roulette wheel, turning
		Props.place(wheel, "casino", "roulette", Vector3.ZERO, {"fit": Vector3(9.0, 1.1, 9.0), "sink": 0.1})
	for k in (0 if REAL else 16):
		var a := k * TAU / 16.0
		var seg := box(wheel, Vector3(cos(a) * 3.2, 0, sin(a) * 3.2), Vector3(2.4, 0.04, 1.2), red if k % 2 else black, false)
		seg.rotation.y = -a
	var hub := CSGCylinder3D.new()
	hub.radius = 1.0
	hub.height = 0.9
	hub.position = Vector3(0, STAGE_H + 0.45, 0)
	hub.material = gold
	hub.use_collision = true
	add_child(hub)
	var spindle := box(self, Vector3(0, STAGE_H + 1.3, 0), Vector3(0.25, 0.8, 0.25), gold)
	if REAL:
		hub.visible = false
		spindle.visible = false
	# chandelier above
	if REAL:
		Props.place(self, "casino", "chandelier", Vector3(0, CH - 4.6, 0), {"height": 4.4, "shadow": false})
		for c in [Vector3(-14, 0, -10), Vector3(14, 0, -10), Vector3(-14, 0, 10), Vector3(14, 0, 10)]:
			Props.place(self, "casino", "chandelier", c + Vector3(0, CH - 2.8, 0), {"height": 2.6, "shadow": false})
	else:
		box(self, Vector3(0, CH - 1.6, 0), Vector3(3.6, 0.3, 3.6), gold, false)
		for k in 8:
			var a := k * TAU / 8.0
			box(self, Vector3(cos(a) * 2.2, CH - 2.3, sin(a) * 2.2), Vector3(0.25, 0.9, 0.25), _neon(Color(1.0, 0.95, 0.8), 3.0), false)
	_main_light(Vector3(0, CH - 2.6, 0), Color(1.0, 0.92, 0.75), 2.0, 16.0, true)


func _slot_machine(p: Vector3, facing: float) -> void:
	var h := holder("Slot", p, facing)
	var body := box(h, Vector3(0, 0.9, 0), Vector3(1.0, 1.8, 0.9), dark)
	var sc := glow(Color(1.0, 0.9, 0.5), 1.0)
	screens.append(sc)
	if REAL:   # a Meshy cabinet over the same solid block; the light above still flashes
		body.visible = false
		Props.place(h, "casino", "slot", Vector3.ZERO, {"fit": Vector3(1.0, 2.15, 0.9), "yaw": 180.0})
		_slot_paint(h)   # its lit glass is one mesh for all of them, in scripts/art/detail/casino.gd
		return
	box(h, Vector3(0, 2.0, 0.05), Vector3(1.0, 0.4, 0.8), _neon(NEON_COLS[int(absf(p.x + p.z)) % 5], 2.5), false)
	box(h, Vector3(0, 1.2, -0.46), Vector3(0.7, 0.5, 0.02), sc, false)
	box(h, Vector3(0.55, 1.1, -0.2), Vector3(0.08, 0.5, 0.08), gold, false)  # lever


## Cabinets in five colours, in blocks of three or so along a row (graphics swarm, 2026-12-22).
const SLOT_PAINT := ["red", "blue", "violet", "teal", "black"]
var _slot_mats := {}

func _slot_paint(h: Node3D) -> void:
	h.set_meta("slot", true)
	var at := h.position
	var nm: String = SLOT_PAINT[posmod(floori(at.z / 3.75) * 2 + roundi(at.x * 2.0), 5)]
	for n in h.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not _slot_mats.has(nm):
			var m := mi.get_active_material(0).duplicate() as BaseMaterial3D
			m.albedo_texture = load("res://assets/textures/casino/slot_%s.jpg" % nm)
			m.metallic = 0.0
			m.metallic_texture = null
			m.metallic_specular = 0.5
			m.roughness_texture = null
			m.roughness = 0.35
			_slot_mats[nm] = m
		mi.set_surface_override_material(0, _slot_mats[nm])


func _slots() -> void:
	# four rows of back-to-back slot machines, two on each side of the floor
	for sx in [-1.0, 1.0]:
		for x in [10.5, 14.5]:
			for zs in [[-15.0, -5.0], [5.0, 15.0]]:
				var z: float = zs[0]
				while z <= zs[1]:
					# layout fix (playtest 2026-12-19): the east outer row's north end sat in the
					# vault wall and boxed in the foot of the show-stage stair, so it starts later
					if not (sx > 0.0 and x > 14.0 and z < -11.0):
						_slot_machine(Vector3(sx * x - 0.5, 0, z), 90.0)
						_slot_machine(Vector3(sx * x + 0.5, 0, z), -90.0)
					z += 1.25
	# Layout pass 1: the east flag stood in the open (heatmap: carriers died on
	# the first step). A short back-to-back row gives the base cover.
	for z in [11.5, 12.75]:
		_slot_machine(Vector3(22.5, 0, z), 90.0)
		_slot_machine(Vector3(23.5, 0, z), -90.0)


func _tables() -> void:
	# blackjack and poker tables (low cover) around the roulette stage
	for p in [Vector3(-6, 0, 10), Vector3(6, 0, 10), Vector3(-6, 0, -10), Vector3(6, 0, -10), Vector3(-19, 0, 15), Vector3(19, 0, 15)]:
		var t := CSGCylinder3D.new()
		t.radius = 1.4
		t.height = 0.95
		t.position = p + Vector3(0, 0.475, 0)
		t.material = felt
		t.use_collision = true
		add_child(t)
		if REAL:   # Meshy card table over the same solid drum
			t.visible = false
			Props.place(self, "casino", "table", p, {"fit": Vector3(2.9, 1.0, 2.9), "yaw": p.x * 13.0, "metal": false})
			lamp(self, p + Vector3(0, 3.0, 0), Color(1.0, 0.85, 0.6), 2.2, 5.5)   # a pool of light on each table
			continue
		box(self, p + Vector3(0, 0.98, 0), Vector3(0.5, 0.08, 0.3), _neon(NEON_COLS[int(absf(p.x)) % 5], 1.5), false)  # chips
		lamp(self, p + Vector3(0, 3.0, 0), Color(1.0, 0.85, 0.6), 0.8, 5.0)


func _bar_and_vip() -> void:
	# bar under the balcony: counter, glowing bottle shelves
	box(self, Vector3(-20.5, 0.55, 0), Vector3(1.0, 1.1, 18.0), bar_m)
	for z in [-6.0, 0.0, 6.0]:
		if not REAL:
			box(self, Vector3(-CX + 0.6, 1.8, z), Vector3(0.6, 1.6, 4.0), _neon(NEON_COLS[int(absf(z)) % 5], 1.2), false)
	if REAL:   # round 3: a Meshy bar back of dusty bottles along the wall under the balcony
		for z in [-6.0, 0.0, 6.0]:
			Props.place(self, "casino", "barback", Vector3(-CX + 0.65, 0, z), {"fit": Vector3(5.8, 3.4, 0.9), "yaw": 90.0, "metal": false})
	# VIP balcony over the west side, with two stairs and railings
	box(self, Vector3(-(CX + 18.0) / 2.0, VIP - 0.15, 0), Vector3(CX - 18.0, 0.3, CZ * 2), carpet)
	for s in [-1.0, 1.0]:
		if REAL:
			stairs(self, Vector3(-16.6, 0, s * 12.0), Vector3(-16.6, VIP, s * 1.0), 2.2, carpet, gold)
		else:
			wedge(self, Vector3(-16.6, 0, s * 12.0), Vector3(-16.6, VIP, s * 1.0), 2.2, gold)
		box(self, Vector3(-18.0, VIP + 0.5, s * 11.5), Vector3(0.12, 1.0, 17.0), rail_m)
	box(self, Vector3(-18.05, VIP - 0.4, 0), Vector3(0.15, 0.5, CZ * 2), _neon(Color(1.0, 0.2, 0.6), 2.5), false)
	# VIP sofas and a private card table
	for sz in [-12.0, 12.0]:
		var so := box(self, Vector3(-23.5, VIP + 0.45, sz), Vector3(1.0, 0.9, 4.0), carpet)
		if REAL:
			so.visible = false
			Props.place(self, "casino", "sofa", Vector3(-23.5, VIP, sz), {"fit": Vector3(4.0, 0.95, 1.05), "yaw": 90.0, "metal": false})
	var t := CSGCylinder3D.new()
	t.radius = 1.2
	t.height = 0.95
	t.position = Vector3(-21.5, VIP + 0.475, 6.5)
	t.material = felt
	t.use_collision = true
	add_child(t)
	_main_light(Vector3(-21.5, CH - 1.0, 0), Color(1.0, 0.6, 0.8), 2.0, 12.0)


func _cashier_and_vault() -> void:
	# cashier's cage on the east wall (bars you can see and shoot through the gaps of)
	var bars := cage_m if REAL else PT.material(PT.grate([Color("c8a040"), Color("d4ac4a")], Color("1a1410"), 176), 0.5)
	box(self, Vector3(18.0, 0.55, 0), Vector3(0.8, 1.1, 10.0), bar_m)                   # counter
	for k in 17:
		box(self, Vector3(18.0, 2.2, -4.0 + k * 0.5), Vector3(0.08, 2.2, 0.08), gold)    # bars
	box(self, Vector3(18.0, 3.4, 0), Vector3(0.3, 0.3, 10.0), gold)
	wall(self, Vector3(18.0, 0, -5.2), Vector3(CX, 0, -5.2), 3.5, 0.3, bars)
	wall(self, Vector3(18.0, 0, 5.2), Vector3(CX, 0, 5.2), 3.5, 0.3, bars, 1.6, 2.6, 0.5)  # staff door
	box(self, Vector3(21.5, 3.65, 0), Vector3(7.0, 0.3, 10.7), dark)
	box(self, Vector3(18.0, 4.2, 0), Vector3(0.1, 0.8, 6.0), _neon(Color(1.0, 0.85, 0.2), 3.0), false)  # CASHIER sign
	# vault in the north-east corner, door on its south face
	var vx0 := 15.0
	var vz1 := -12.0
	wall(self, Vector3(vx0, 0, -CZ), Vector3(vx0, 0, vz1), 4.0, 0.8, vault_m)
	box(self, Vector3((vx0 + CX) / 2.0, 4.2, (vz1 - CZ) / 2.0), Vector3(CX - vx0 + 0.8, 0.4, CZ + vz1 + 0.8), vault_m)
	box(self, Vector3(16.5, 2.0, vz1), Vector3(3.8, 4.0, 0.8), vault_m)   # wall west of the door
	box(self, Vector3(23.5, 2.0, vz1), Vector3(3.8, 4.0, 0.8), vault_m)   # wall east of the door
	box(self, Vector3(20.0, 3.6, vz1), Vector3(3.2, 0.8, 0.8), vault_m)   # lintel
	vault_door = box(self, Vector3(20.0, 1.6, vz1), Vector3(3.2, 3.2, 0.7), gold)
	vault_closed_x = 20.0
	if not REAL:   # the door's wheel and bolts are in scripts/art/detail/casino.gd (they move with it)
		box(self, Vector3(20.0, 1.6, vz1 + 0.4), Vector3(1.4, 1.4, 0.1), PT.material(PT.metal([Color("8a8a8a"), Color("9a9a9a")], Color("4a4a4a"), 177), 0.5), false)
	# gold bars inside
	for p in [Vector3(17.5, 0, -18.5), Vector3(22.5, 0, -18.5), Vector3(23.5, 0, -14)]:
		var gb := box(self, p + Vector3(0, 0.4, 0), Vector3(1.6, 0.8, 1.0), _neon(Color(1.0, 0.8, 0.2), 1.2))
		if REAL:
			gb.visible = false
			Props.place(self, "casino", "goldbars", p, {"fit": Vector3(1.6, 0.85, 1.0)})
	lamp(self, Vector3(20, 3.2, -16), Color(1.0, 0.85, 0.4), 1.5, 8.0)


func _show_stage() -> void:
	box(self, Vector3(0, 0.6, -17.5), Vector3(20.0, 1.2, 4.0), dark)
	for s in [-1.0, 1.0]:
		if REAL:
			stairs(self, Vector3(s * 13.5, 0, -17.5), Vector3(s * 9.9, 1.2, -17.5), 2.4, dark)
		else:
			wedge(self, Vector3(s * 13.5, 0, -17.5), Vector3(s * 9.9, 1.2, -17.5), 2.4, dark)
	# giant slot machine on the north wall with three reels
	box(self, Vector3(0, 5.0, -CZ + 0.4), Vector3(9.0, 5.0, 0.4), gold, false)
	for k in 3:
		var m := glow(Color(1.0, 1.0, 1.0), 0.45)
		# Immersion round: the reels show symbols and spin now and then (they were blank white).
		m.albedo_texture = REEL_TEX
		m.emission_texture = REEL_TEX
		if REAL:   # graphics swarm: the white was ADDED to the picture, which blew it out
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_energy_multiplier = 1.5
			m.albedo_color = Color(0.25, 0.25, 0.25)
			m.roughness = 0.25
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.0 / 2.2, 0.15, 1.0)
		m.uv1_offset = Vector3(0.5, 0.1 * k, 0.0)
		reels.append(m)
		box(self, Vector3(-2.8 + k * 2.8, 5.0, -CZ + 0.65), Vector3(2.2, 3.0, 0.05), m, false)
	box(self, Vector3(0, 8.0, -CZ + 0.5), Vector3(7.0, 0.7, 0.1), _neon(Color(1.0, 0.2, 0.6), 3.5), false)
	box(self, Vector3(5.5, 5.5, -CZ + 0.7), Vector3(0.3, 3.0, 0.3), gold, false)  # its lever
	# speakers and lights on the stage (cover)
	for x in [-8.0, 8.0]:
		box(self, Vector3(x, 2.1, -18.6), Vector3(1.4, 1.8, 1.2), dark)


## North and east walls (expansion): doors through to the back of house.
## North: the kitchen door (NW corner) and two stage doors at stage height behind
## the speakers. East: two staff doors on the floor and the gallery's door upstairs.
func _door_walls() -> void:
	var n := -CZ
	# north wall: ground run with the kitchen door, then a 1.2 m sill under the stage doors
	wall(self, Vector3(-CX - 0.3, 0, n), Vector3(-10.0, 0, n), CH, 0.5, wall_m, DOOR_W, 2.7, (-19.5 + CX + 0.3) / (CX + 0.3 - 10.0))
	box(self, Vector3(0, 0.6, n), Vector3(20.0, 1.2, 0.5), wall_m)
	wall(self, Vector3(-10.0, 1.2, n), Vector3(0, 1.2, n), CH - 1.2, 0.5, wall_m, DOOR_W, 2.5, 0.4)
	wall(self, Vector3(0, 1.2, n), Vector3(10.0, 1.2, n), CH - 1.2, 0.5, wall_m, DOOR_W, 2.5, 0.6)
	box(self, Vector3((10.0 + CX + 0.3) / 2.0, CH / 2.0, n), Vector3(CX + 0.3 - 10.0, CH, 0.5), wall_m)
	# east wall: doors at z = -8.7 and 8.5 on the floor, and z = -5.5 onto the gallery
	var e := CX
	wall(self, Vector3(e, 0, -CZ - 0.3), Vector3(e, 0, 0), VIP - 0.3, 0.5, wall_m, DOOR_W, 2.7, (CZ + 0.3 - 8.7) / (CZ + 0.3))
	wall(self, Vector3(e, 0, 0), Vector3(e, 0, CZ + 0.3), VIP - 0.3, 0.5, wall_m, DOOR_W, 2.7, 8.5 / (CZ + 0.3))
	wall(self, Vector3(e, VIP - 0.3, -CZ - 0.3), Vector3(e, VIP - 0.3, CZ + 0.3), CH - VIP + 0.3, 0.5, wall_m, DOOR_W, 2.8, (CZ + 0.3 - 5.5) / (CZ * 2 + 0.6))


## Back of house (expansion 2026-12-20): a ring of staff rooms round the north and
## east of the hall. Kitchen (NW), backstage behind the show stage, the counting
## room (NE) and the staff corridor down the east side, with the staff stair up
## to the east gallery. Plain, bright, scruffy: the side guests never see.
func _back_of_house() -> void:
	var tile := RM.surface("data_centre", "tile", 2.0, {"grime": 0.9, "macro": 0.6, "tint": Color(0.9, 0.86, 0.8)}) if REAL else carpet
	var plain := _deco("staff_plaster", 3.0, 0.75, 0.0, 0.416, {"grime": 0.45, "macro": 0.35}) if REAL else wall_m
	var steel := _deco("stainless", 1.5, 0.38, 0.35, 0.337, {"grime": 0.25}) if REAL else dark
	var n := -CZ
	# floor, roof, outer walls
	box(self, Vector3((-CX - 1 + BX) / 2.0, 0.02, (BZ + n) / 2.0), Vector3(BX + CX + 1, 0.04, n - BZ), tile, false)
	box(self, Vector3((CX + BX) / 2.0, 0.02, 0), Vector3(BX - CX, 0.04, CZ * 2), tile, false)
	box(self, Vector3((BX - CX) / 2.0, -0.5, (BZ + n) / 2.0), Vector3(BX + CX + 2, 1, n - BZ + 1), tile)
	box(self, Vector3((CX + BX) / 2.0 + 0.5, -0.5, 0), Vector3(BX - CX + 1, 1, CZ * 2 + 1), tile)
	box(self, Vector3((BX - CX) / 2.0, CH + 0.3, (BZ + n) / 2.0), Vector3(BX + CX + 1, 0.5, n - BZ + 0.5), plain)
	box(self, Vector3((CX + BX) / 2.0, CH + 0.3, 0.25), Vector3(BX - CX + 0.5, 0.5, CZ * 2 + 0.5), plain)
	box(self, Vector3((BX - CX) / 2.0, CH / 2.0, BZ), Vector3(BX + CX + 0.5, CH, 0.5), plain)
	box(self, Vector3(-CX - 0.25, CH / 2.0, (BZ + n) / 2.0), Vector3(0.5, CH, n - BZ), plain)
	box(self, Vector3(BX, CH / 2.0, (BZ + CZ) / 2.0), Vector3(0.5, CH, CZ - BZ + 0.5), plain)
	box(self, Vector3((CX + BX) / 2.0, CH / 2.0, CZ), Vector3(BX - CX, CH, 0.5), plain)
	# room walls: kitchen | backstage | counting room, each with a door; the east corridor
	wall(self, Vector3(-9.5, 0, BZ), Vector3(-9.5, 0, n), 4.0, 0.3, plain, 2.2, 2.7, 0.35)
	wall(self, Vector3(10.0, 0, BZ), Vector3(10.0, 0, n), 4.0, 0.3, plain, 2.2, 2.7, 0.3)
	wall(self, Vector3(CX, 0, BZ), Vector3(CX, 0, n - 0.25), 4.0, 0.3, plain, 2.4, 2.7, 0.5)
	for k in [Vector3(-9.5, 0, 0), Vector3(10.0, 0, 0), Vector3(CX, 0, 0)]:
		box(self, Vector3(k.x, (4.0 + CH) / 2.0, (BZ + n) / 2.0), Vector3(0.3, CH - 4.0, n - BZ), plain, false)
	# kitchen: steel counters in two islands and along the wall (cover), hanging lamps
	for c in [[Vector3(-19.0, 0.5, -24.5), Vector3(6.0, 1.0, 1.4)], [Vector3(-13.0, 0.5, -24.5), Vector3(1.4, 1.0, 4.0)], [Vector3(-21.0, 0.5, -27.2), Vector3(7.5, 1.0, 1.0)], [Vector3(-12.5, 1.0, -27.3), Vector3(2.5, 2.0, 0.9)]]:
		box(self, c[0], c[1], steel)
	for p in [Vector3(-19.0, 3.4, -24.5), Vector3(-13.0, 3.4, -24.5)]:
		box(self, p, Vector3(2.0, 0.1, 0.6), glow(Color(1.0, 0.95, 0.85), 1.2), false)
		lamp(self, p + Vector3(0, -0.4, 0), Color(1.0, 0.92, 0.8), 1.1, 9.0)
	# backstage: a raised dock behind the stage doors, steps down each end, road cases
	box(self, Vector3(0, 0.6, n - 1.5), Vector3(19.0, 1.2, 3.0), dark)
	for s in [-1.0, 1.0]:
		stairs(self, Vector3(s * 8.0, 0, n - 5.4), Vector3(s * 8.0, 1.2, n - 3.0), 2.0, dark)
	for c in [Vector3(-5.0, 0.7, -25.5), Vector3(-3.6, 0.7, -25.5), Vector3(3.5, 0.7, -26.5), Vector3(5.5, 0.55, -24.6), Vector3(0, 0.9, -27.0)]:
		box(self, c, Vector3(1.2, c.y * 2.0, 1.0), dark)
	box(self, Vector3(-7.0, 1.5, -27.6), Vector3(3.0, 3.0, 0.4), _neon(Color(0.6, 0.2, 1.0), 0.6), false)   # rolled backdrop
	for p in [Vector3(-4, 3.6, -24.0), Vector3(4, 3.6, -24.0)]:
		lamp(self, p, Color(0.85, 0.85, 1.0), 0.9, 9.0)
	# counting room: tables of cash (cover), a cash cage, a strong light
	for t in [Vector3(14.5, 0.45, -24.0), Vector3(19.5, 0.45, -24.0)]:
		box(self, t, Vector3(3.0, 0.9, 1.6), felt)
		box(self, t + Vector3(0, 0.5, 0), Vector3(2.2, 0.1, 1.0), _cash(0.5), false)
	wall(self, Vector3(22.0, 0, BZ), Vector3(22.0, 0, -25.5), 2.8, 0.1, vault_m if REAL else PT.material(PT.grate([Color("c8a040"), Color("d4ac4a")], Color("1a1410"), 178), 0.5))
	box(self, Vector3(23.6, 0.5, -27.0), Vector3(2.4, 1.0, 1.4), _cash(0.4))
	lamp(self, Vector3(17.0, 3.6, -24.0), Color(1.0, 0.95, 0.8), 1.2, 10.0)
	# staff corridor: lockers (cover), a security desk with screens
	for z in [12.0, -13.0, -18.5]:
		box(self, Vector3(BX - 0.6, 1.0, z), Vector3(0.9, 2.0, 3.0), steel)
	box(self, Vector3(27.5, 0.55, 15.5), Vector3(1.0, 1.1, 4.0), steel)
	for k in 3:
		box(self, Vector3(BX - 0.3, 2.4, 14.0 + k * 1.2), Vector3(0.05, 0.7, 1.0), glow(Color(0.5, 0.8, 1.0), 0.8), false)
	for z in [16.0, 6.0, -2.0, -12.0, -22.0]:
		lamp(self, Vector3(28.5, 3.8, z), Color(1.0, 0.95, 0.85), 0.9, 9.0)
		box(self, Vector3(28.5, 4.2, z), Vector3(0.6, 0.08, 1.6), glow(Color(1.0, 0.96, 0.9), 1.0), false)
	# staff stair up the outer wall to the gallery door (z = -5.5, upstairs)
	stairs(self, Vector3(30.5, 0, 6.0), Vector3(30.5, VIP, -3.8), 2.4, steel, steel)
	box(self, Vector3((CX + BX) / 2.0, VIP - 0.15, -5.6), Vector3(BX - CX, 0.3, 3.6), steel)
	box(self, Vector3(27.15, VIP + 0.5, -3.8), Vector3(4.3, 1.0, 0.1), steel)    # landing rail


func _cash(energy: float) -> Material:
	return _deco("cash", 1.0, 0.8, 0.0, 0.2, {"grime": 0.0}) if REAL else _neon(Color(0.4, 0.9, 0.4), energy)


## East gallery (expansion 2026-12-20): a second balcony over the cashier and the
## vault, facing the VIP balcony across the floor. Reached by the staff stair and a
## jump pad by the cashier. Hop the rail to drop back to the floor.
func _east_gallery() -> void:
	var gx := 18.5
	box(self, Vector3((gx + CX) / 2.0, VIP - 0.15, 0.0), Vector3(CX - gx, 0.3, 24.0), carpet)
	box(self, Vector3((15.0 + CX) / 2.0, VIP - 0.15, -16.0), Vector3(CX - 15.0, 0.3, 8.0), carpet)
	# rails: along the gallery edge (gap for the pad landing) and round the vault deck
	box(self, Vector3(gx, VIP + 0.5, -2.0), Vector3(0.12, 1.0, 20.0), rail_m)
	box(self, Vector3(gx, VIP + 0.5, 11.0), Vector3(0.12, 1.0, 2.0), rail_m)
	box(self, Vector3((gx + CX) / 2.0, VIP + 0.5, 12.0), Vector3(CX - gx, 1.0, 0.12), rail_m)
	box(self, Vector3(16.75, VIP + 0.5, -12.0), Vector3(3.5, 1.0, 0.12), rail_m)
	box(self, Vector3(15.0, VIP + 0.5, -16.0), Vector3(0.12, 1.0, 8.0), rail_m)
	box(self, Vector3(gx + 0.05, VIP - 0.4, 0.0), Vector3(0.15, 0.5, 24.0), _neon(Color(0.2, 0.8, 1.0), 2.5), false)
	# high-roller tables and sofas (cover)
	for sz in [-9.0, 3.0]:
		var so := box(self, Vector3(24.0, VIP + 0.45, sz), Vector3(1.0, 0.9, 4.0), carpet)
		if REAL:
			so.visible = false
			Props.place(self, "casino", "sofa", Vector3(24.0, VIP, sz), {"fit": Vector3(4.0, 0.95, 1.05), "yaw": -90.0, "metal": false})
	for tp in [Vector3(21.5, VIP, -3.0), Vector3(19.5, VIP, -17.0)]:
		var t := CSGCylinder3D.new()
		t.radius = 1.2
		t.height = 0.95
		t.position = tp + Vector3(0, 0.475, 0)
		t.material = felt
		t.use_collision = true
		add_child(t)
	box(self, Vector3(23.0, VIP + 0.6, -14.0), Vector3(2.4, 1.2, 1.0), vault_m)   # a safe on the vault deck
	_main_light(Vector3(21.5, CH - 1.0, 0), Color(0.65, 0.88, 1.0), 1.7, 11.0)
	_main_light(Vector3(20.0, CH - 1.0, -16.0), Color(1.0, 0.85, 0.6), 1.5, 10.0)


# ---------------------------------------------------------------- chaos events

func _lasers() -> void:
	for dirn in [1.0, -1.0]:
		var h := Node3D.new()
		h.name = "Laser"
		add_child(h)
		var m := glow(Color(1.0, 0.05, 0.05), 6.0)
		for y in [0.4, 1.1, 1.8]:
			box(h, Vector3(0, y, 0), Vector3(LASER_X * 2, 0.06, 0.06), m, false)
		for x in [-LASER_X, LASER_X]:
			box(h, Vector3(x, 1.1, 0), Vector3(0.2, 2.2, 0.2), dark, false)
		h.visible = false
		lasers.append([h, dirn])


func _confetti() -> void:
	confetti = CPUParticles3D.new()
	confetti.amount = 1200
	confetti.lifetime = 3.0
	confetti.emitting = false
	confetti.local_coords = false
	confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	confetti.emission_box_extents = Vector3(CX - 2, 0.5, CZ - 2)
	confetti.position = Vector3(0, CH - 0.8, 0)
	confetti.direction = Vector3(0, -1, 0)
	confetti.spread = 40.0
	confetti.initial_velocity_min = 1.0
	confetti.initial_velocity_max = 3.0
	confetti.gravity = Vector3(0, -2.5, 0)
	confetti.angular_velocity_min = -300.0
	confetti.angular_velocity_max = 300.0
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.08)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	confetti.mesh = q
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Color(1, 0.2, 0.6), Color(0.2, 0.9, 1), Color(1, 0.85, 0.2), Color(0.5, 1, 0.3), Color(0.7, 0.3, 1)])
	confetti.color_initial_ramp = g
	confetti.visibility_aabb = AABB(Vector3(-CX, -1, -CZ), Vector3(CX * 2, CH + 2, CZ * 2))
	add_child(confetti)


func _process(delta: float) -> void:
	if wheel:
		wheel.rotation.y += delta * 0.6
	_spin_reels(delta)


## The giant slot spins every 9 seconds: reels start together and stop one after
## another on a symbol (the jackpot makes them spin flat out).
func _spin_reels(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var cycle := fmod(t, 9.0)
	for k in reels.size():
		var m: StandardMaterial3D = reels[k]
		var spinning := cycle < 2.0 + 0.7 * k
		if spinning:
			_reel_pos[k] = fmod(float(_reel_pos[k]) + delta * 2.2, 1.0)
			_reel_stop[k] = ceilf(float(_reel_pos[k]) * 5.0) / 5.0 + 0.1   # next symbol, centred
		else:
			_reel_pos[k] = move_toward(float(_reel_pos[k]), float(_reel_stop[k]), delta * 0.8)
		m.uv1_offset.y = float(_reel_pos[k])


func _on_phase(state: String, frac: float, delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var jackpot := state == "jackpot"
	var security := state == "security"
	var blackout := state == "blackout"
	# vault door rolls open during the jackpot (and shut again in its last second)
	var open := 0.0
	if jackpot:
		open = clampf(minf(frac * 8.0, (1.0 - frac) * 15.0), 0.0, 1.0)
	vault_door.position.x = vault_closed_x + open * 3.4
	if open > 0.0:
		_vault_was_open = true
	elif _vault_was_open:
		_vault_was_open = false
		_out_of_vault()
	confetti.emitting = jackpot
	for k in reels.size():
		var spin := jackpot and frac < 0.25
		var col: Color = NEON_COLS[(int(t * 12.0) + k * 2) % 5] if spin else (Color(1.0, 0.85, 0.2) if jackpot else Color(1, 1, 1))
		reels[k].emission = col
	for s in screens:
		s.emission_energy_multiplier = (2.5 + 2.0 * sin(t * 20.0)) if jackpot else 1.0
	# lasers sweep across the middle of the floor and back
	for l in lasers:
		var h: Node3D = l[0]
		h.visible = security
		if security:
			var sweep := sin(frac * TAU * 1.5) * 15.0 * float(l[1])
			h.position = Vector3(0, 0, sweep)
	for a in alarm:
		a.light_energy = (2.0 if fmod(t, 0.6) < 0.3 else 0.0) if security else 0.0
	# lights: blackout leaves only neon and disco
	for l in main_lights:
		l.light_energy = float(_main_base[l]) * (0.05 if blackout else 1.0)
	env.ambient_light_energy = 0.06 if blackout else amb_base
	for k in disco.size():
		var d: OmniLight3D = disco[k]
		d.light_energy = 2.5 if blackout or jackpot else 0.0
		d.light_color = NEON_COLS[(k + int(t * 3.0)) % 5]
	var pulse := 2.5 + 1.0 * sin(t * (8.0 if blackout or jackpot else 2.0))
	for m in neon:
		m.emission_energy_multiplier = pulse * (1.6 if blackout else 1.0) * neon_k
	if security and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_zap(delta)


## Host only: anyone touching a laser fence gets hurt.
func _zap(delta: float) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if not (p is Node3D) or not p.get("alive"):
			continue
		var pos: Vector3 = p.global_position
		if absf(pos.x) > LASER_X or pos.y > 2.2:
			continue
		for l in lasers:
			if absf(pos.z - (l[0] as Node3D).position.z) < 0.45:
				p.server_take_damage(LASER_DPS * delta, p.peer_id, {"w": "laser"})
				break


## For bots: the middle of the floor while the lasers sweep (or are about to).
func bot_danger_zones() -> Array:
	if phase_danger(["security"]):
		return [AABB(Vector3(-LASER_X, -0.5, -16), Vector3(LASER_X * 2, 3.0, 32))]
	return []

# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(23.5, 0.0, 16.0)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(-20.0, 0.0, -18.5)],  # 6-player spot
		["VaultPower", "power", "close", Vector3(20, 0, -16)],
		["VIPPower", "power", "long", Vector3(-21.5, VIP, -6)],
		["Roulette", "heavy", "any", Vector3(0, STAGE_H, 3.0)],
		["ShowStage", "standard", "long", Vector3(-4, 1.2, -17.5)],
		["Cashier", "heavy", "close", Vector3(21.5, 0, 0)],
		["Bar", "standard", "close", Vector3(-22.5, 0, 5)],
		["WestSlots", "standard", "close", Vector3(-12.5, 0, -10)],
		["EastSlots", "standard", "close", Vector3(12.5, 0, 10)],
		["Kitchen", "standard", "close", Vector3(-16.0, 0, -22.0)],   # expansion: back of house
		["Counting", "standard", "any", Vector3(17.0, 0, -26.5)],    # expansion: back of house
		["Gallery", "heavy", "long", Vector3(22.0, VIP, -18.5)],     # expansion: east gallery, vault deck
	], [
		["Overshield", "any", Vector3(0, STAGE_H, -3.0)],
		["Camo", "camo", Vector3(-12.5, 0, 10)],
		["SpeedBoost", "any", Vector3(12.5, 0, -10)],
		["DamageBoost", "any", Vector3(-21.5, VIP, 15)],
		["Grenades", "nade", Vector3(4, 0, 16.5)],
	])


func _spawns() -> void:
	# Spawn fix (2026-12-21): nothing spawns out on the main floor any more, where most
	# fights are (bot heatmaps: were 8,0,2 / -8,0,-4 / 6,0,-13 / -18.5,0,-9.5). The VIP
	# balcony, the east gallery, the cashier corridor and the west wall instead.
	for p in [Vector3(-20, 0.2, 18), Vector3(20, 0.2, 18), Vector3(-22.5, 0.2, -15), Vector3(-8, 0.2, 16),
			Vector3(-22, VIP + 0.2, -2), Vector3(-22, VIP + 0.2, 9), Vector3(20, VIP + 0.2, -14), Vector3(28.5, 0.2, 0.0),
			Vector3(-23, 0.2, 6)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder)
	for extra in [Vector3(23.5, 0.2, 7.0), Vector3(10.0, 0.2, 19.0)]:   # (-14, -18.5) dropped 2026-12-21: on the show stage route
		spawn(extra)
	# expansion: back of house and the east gallery
	for ex in [Vector3(-22.5, 0.2, -22.5), Vector3(0.0, 0.2, -24.5), Vector3(14.0, 0.2, -26.8), Vector3(28.0, 0.2, 18.0), Vector3(28.5, 0.2, -18.0)]:   # (22, VIP, 6) dropped 2026-12-21: the east jump pad lands there
		spawn(ex)


## Round 2 (loading art): chairs round the card tables, stools at the bar, marble columns
## on the walls, spilled chips and stained carpet. Looks only; players pass through.
func _clutter() -> void:
	for p in [Vector3(-6, 0, 10), Vector3(6, 0, 10), Vector3(-6, 0, -10), Vector3(6, 0, -10), Vector3(-19, 0, 15), Vector3(19, 0, 15)]:
		for k in 5:
			var a: float = TAU * (k + 0.5) / 6.0 + p.x
			var at: Vector3 = p + Vector3(cos(a), 0, sin(a)) * 1.85
			Props.place(self, "casino", "chair", at, {"height": 1.0, "yaw": rad_to_deg(atan2(-cos(a), -sin(a))) + 180.0 + randf_range(-15, 15), "metal": false})
	var z := -8.0
	while z <= 8.0:
		Props.place(self, "casino", "stool", Vector3(-19.6, 0, z), {"height": 1.1, "yaw": randf_range(0, 360)})
		z += 1.6
	for x in [-12.0, -4.0, 4.0, 12.0]:
		for s in [-1.0, 1.0]:
			Props.place(self, "casino", "column", Vector3(x, 0, s * (CZ - 0.75)), {"fit": Vector3(1.1, CH, 1.1)})
	var c := Clutter.new()
	c.seed_ = 13
	c.area = Rect2(-CX + 1, -CZ + 1, CX * 2 - 2, CZ * 2 - 2)
	c.levels = [0.0, VIP]
	c.props = [["casino", "chair", 7, {"height": 1.0, "metal": false}, "floor"]]
	c.decals = [   # graphics swarm: a kept carpet, not a derelict one
		["grime", 8, 1.2, 2.6, {"alpha": 0.25}],
		["chips", 14, 0.7, 1.1, {"modulate": Color(0.75, 0.42, 0.26, 0.95)}],
		["papers", 3, 0.8, 1.4, {"modulate": Color(0.7, 0.66, 0.6, 0.6)}],
	]
	add_child(c)
	# round 3: slot jingles along the rows, cigarette smoke over the card tables, ceiling fans
	# turning in the smoke, a leak over the fountain, two dying neon tubes
	var fx := LifeFx.new()
	add_child(fx)
	for p in [Vector3(-12.5, 1.5, -10), Vector3(12.5, 1.5, 10), Vector3(-12.5, 1.5, 10), Vector3(12.5, 1.5, -10)]:
		fx.sound("slots", p, -4.0, 12.0)
	for p in [Vector3(-6, 1.0, 10), Vector3(6, 1.0, -10), Vector3(19, 1.0, 15)]:
		fx.steam(p, 0.45, Color(0.8, 0.7, 0.72, 0.035), false)   # graphics swarm: a wisp, it was a white blob
	var fan_m := gold
	for p in [Vector3(-8, CH - 0.5, -3), Vector3(8, CH - 0.5, 3), Vector3(-8, CH - 0.5, 14), Vector3(8, CH - 0.5, -14)]:
		fx.fan(p - Vector3(0, 0.5, 0), fan_m, 1.8, 2.2)
	fx.drips(Vector3(1.4, CH - 0.05, 14.0), CH - 0.75)
	var nk := 0
	for m in neon:
		if nk == 3 or nk == 9:
			fx.flicker(null, m, "flicker")
		nk += 1


## The vault door just shut: anyone still inside steps out through it, rather than
## being locked in until the next jackpot. Each computer moves its own players.
func _out_of_vault() -> void:
	var k := 0
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_multiplayer_authority() or not p.alive:
			continue
		var at := to_local(p.global_position)
		if at.x > 15.4 and at.z < -12.4 and at.y < 4.0:
			p.global_position = to_global(Vector3(18.5 + 1.5 * (k % 3), 0.2, -10.2 + 1.2 * float(k / 3)))
			p.velocity = Vector3.ZERO
			k += 1


## Bots (bot_nav.gd): one navmesh with the vault shut, one with it open.
func bot_nav_variants() -> Array:
	return ["shut", "open"]


func bot_nav_variant() -> String:
	var st := phase_name()
	var frac := clampf(_ph_t / float(phases[_ph][1]), 0.0, 1.0) if not phases.is_empty() else 0.0
	# Only send bots in while there is time to get out again.
	return "open" if st == "jackpot" and frac > 0.1 and frac < 0.75 else "shut"


func bot_nav_begin(v: String) -> Array:
	var blocks: Array = []
	if v == "shut":
		blocks.append([vault_door, Vector3(vault_closed_x, vault_door.position.y, vault_door.position.z)])
	return [[vault_door], Nav.stand_in(self, [vault_door], blocks)]


func bot_nav_end(tmp: Array) -> void:
	Nav.stand_in_end(tmp[0], tmp[1])
