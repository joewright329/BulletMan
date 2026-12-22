extends "res://scripts/art/map_kit.gd"
## Steel mill: "Foundry". A long, dark casting hall with a furnace at one end,
## catwalks around the walls, a control pulpit hanging in the middle, and a
## rail yard outside the big south doors.
## Identity: three floor lanes split by two casting channels, with high
## catwalks above. Medium range indoors, long range across the yard.
## Twist (movement never changes): every ~75 s the ladles pour. Alarms
## sound, then molten steel fills both channels for about 20 s. Anyone in a
## channel burns, so the hall splits into three and the only way across is
## up on the catwalks or out through the yard.

const Atmos := preload("res://scripts/art/atmos.gd")
const Loadout := preload("res://scripts/loadout.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const HeroMachines := preload("res://scripts/art/hero_machines.gd")
const REAL := true   # batch 2: photo surfaces and Meshy props

const HX := 25.0     # hall half length (x)
const HZ := 15.0     # hall half width (z)
const HH := 12.0     # hall height
const CW := 5.0      # catwalk height
const CH_X := 8.0    # channels at x = ±CH_X
const CH_W := 3.5
const CH_FLOOR := -0.8
const MOLTEN_LOW := -0.75
const MOLTEN_HIGH := -0.15
const BURN_DPS := 45.0
const YARD_Z := 33.0

## The two molten channels.
## Layout pass 3 (heavy): the channels are cut by the north-bay bridges at z = BRIDGE_Z.
const BRIDGE_Z := -6.0
const BRIDGE_W := 2.6
const BOT_AVOID := [AABB(Vector3(-9.75, -1.5, -15), Vector3(3.5, 1.2, 7.7)), AABB(Vector3(-9.75, -1.5, -4.7), Vector3(3.5, 1.2, 19.7)),
		AABB(Vector3(6.25, -1.5, -15), Vector3(3.5, 1.2, 7.7)), AABB(Vector3(6.25, -1.5, -4.7), Vector3(3.5, 1.2, 19.7))]

## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-20, 0.2, -12), Vector3(24, 0.2, 26)]

const BOT_ROUTES := {
	"hall west": [Vector3(-20, 0, 8), Vector3(-14, 0, -8)],
	"hall east": [Vector3(20, 0, -8), Vector3(14, 0, 8)],
	"hall middle": [Vector3(0, 0, -6), Vector3(0, 0, 6)],
	"north bridges": [Vector3(-16, 0, BRIDGE_Z), Vector3(0, 0, BRIDGE_Z), Vector3(16, 0, BRIDGE_Z)],
	"west stairs": [Vector3(-10.5, 0, 11.2), Vector3(-19.5, CW, 11.2), Vector3(-19.5, CW, 13.7)],
	"east stairs": [Vector3(10.5, 0, 11.2), Vector3(19.5, CW, 11.2), Vector3(19.5, CW, 13.7)],
	"pulpit": [Vector3(-5, 0, 11.2), Vector3(4, CW, 11.2), Vector3(4, CW, 13.7), Vector3(HX - 1.55, CW, 13.7), Vector3(HX - 1.55, CW, -13.7), Vector3(0, CW, -13.7), Vector3(0, CW, 6)],
	"yard": [Vector3(-15, 0, 20), Vector3(0, 0, 27), Vector3(15, 0, 20)],
}

var look_views := [
	[Vector3(-22, 1.7, 2), Vector3(10, 3, -2)],             # down the hall from the furnace end
	[Vector3(0, CW + 1.7, 7.5), Vector3(-15, 1, -5)],       # from the control pulpit
	[Vector3(18, CW + 1.7, 13.7), Vector3(-18, 4, 13.7)],   # along the south catwalk
	[Vector3(-8, 1.7, 13), Vector3(-8, -0.5, -12)],         # down a channel
	[Vector3(-20, 1.7, 30), Vector3(10, 3, 15)],            # the yard and the south doors
	[Vector3(35, 35, 45), Vector3(0, 0, 5)],                # overview
]

var steel: Material
var dark: Material
var brick: Material
var floor_m: Material
var concrete: Material
var rust: Material
var stripe: Material
var fence_m: Material
var yard_m: Material
var roof_m: Material
var scrap_m: Material
var molten: ShaderMaterial
var pools: Array[CSGBox3D] = []
var streams: Array[MeshInstance3D] = []
var alarms: Array[OmniLight3D] = []
var hall_glow: Array[OmniLight3D] = []
var level := MOLTEN_LOW
var env: Environment
var hm: Node3D   # hero machines (furnace, press, coil conveyor); null with --no-heroes


func _ready() -> void:
	steel = PT.material(PT.metal([Color("4a4e52"), Color("54585c"), Color("5e6266")], Color("2a2c2e"), 81), 2.0)
	dark = PT.material(PT.metal([Color("2a2a2c"), Color("323234"), Color("3a3a3c")], Color("1a1a1c"), 82), 2.0)
	brick = PT.material(PT.blocks([Color("6a3a2a"), Color("74402e"), Color("7e4832")], Color("2a1a14"), 83), 2.0)
	floor_m = PT.material(PT.grate([Color("4a4640"), Color("54504a"), Color("5e5a54")], Color("1e1c1a"), 84), 1.0)
	concrete = PT.material(PT.plaster([Color("6a665e"), Color("747068"), Color("7e7a72")], Color("3a3832"), 85), 3.0)
	fence_m = wire_mat(Color("8a8a84"))
	rust = PT.material(PT.hull([Color("6a4a32"), Color("7a5236"), Color("5a3e2a")], Color("8a4a1e"), 86), 2.0)
	stripe = PT.material(PT.hazard(), 1.0)
	if REAL:
		# Graphics swarm (2026-12-22): cool painted steel, sooty brick at its real size and an
		# oily concrete floor (tools/foundry_textures.py), so the hot metal is the only orange.
		steel = RM.surface("steel_mill", "plate", 3.0, {"grime": 0.4, "macro": 0.2, "tint": Color(1.0, 1.0, 1.0)})
		dark = RM.surface("steel_mill", "plate", 3.0, {"grime": 0.4, "tint": Color(0.6, 0.62, 0.66)})
		brick = RM.surface("steel_mill", "brick_soot", 1.5, {"grime": 0.6, "macro": 0.6, "bump": 0.7, "tint": Color(0.92, 0.84, 0.78)})
		floor_m = RM.surface("steel_mill", "deck", 2.0, {"grime": 0.3})
		concrete = RM.surface("steel_mill", "mill_floor", 6.0, {"grime": 1.0, "macro": 0.6, "tint": Color(0.86, 0.85, 0.83)})
		yard_m = RM.surface("steel_mill", "yard", 6.0, {"two_scale": 0.6, "grime": 0.9, "macro": 0.6, "tint": Color(0.74, 0.73, 0.71)})
		roof_m = RM.surface("steel_mill", "corrug", 2.4, {"grime": 0.4, "tint": Color(0.72, 0.73, 0.75)})
		rust = RM.surface("steel_mill", "plate", 2.6, {"grime": 0.5, "tint": Color(0.98, 0.62, 0.46)})   # red oxide paint
		scrap_m = RM.surface("steel_mill", "rust_dull", 3.0, {"grime": 0.5})
		stripe = RM.surface("steel_mill", "hazard", 1.2, {"grime": 0.3, "macro": 0.2, "detail": 0.0})
	if yard_m == null:
		yard_m = concrete
		roof_m = dark
		scrap_m = rust
	molten = ShaderMaterial.new()   # crusted slag that opens up and flows as "heat" rises
	molten.shader = preload("res://shaders/molten_steel.gdshader")
	hm = HeroMachines.attach(self) if REAL else null
	_environment()
	_ground()
	_hall()
	_catwalks()
	_furnace()
	_cover()
	_yard()
	if REAL:
		_set_pieces()
		_clutter()
	_pickups()
	_spawns()
	train_stop(Vector3(-23, 0, -13.5), 0)  # Hitari-san's Line 9
	phases = [["cold", 45.0], ["warning", 6.0], ["pour", 4.0], ["molten", 14.0], ["cooling", 6.0]]
	start_phases()


# ---------------------------------------------------------------- look

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("5c6b80")
	sm.sky_horizon_color = Color("a9b2bd")
	sm.ground_bottom_color = Color("2a2624")
	sm.ground_horizon_color = Color("8a7a70")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.77, 0.84)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.31, 0.34, 0.38)
	env.fog_density = 0.0035
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.1
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	# map upgrade round 2 (loading art): smoke and heat haze round the molten metal
	Atmos.air(env, {"density": 0.010, "albedo": Color(0.82, 0.84, 0.88), "anisotropy": 0.6, "length": 56.0, "ambient": 0.15})
	Atmos.grade(env, 0.84, 1.14, 1.0)
	we.environment = env
	Atmos.gi(env)   # round 4 standard: bounce light
	Atmos.soften.call_deferred(self)   # soft shadows
	SoundZones.add(self, [
		{"at": Vector3(0, CW + 1.6, 6), "size": Vector3(5, 3.2, 4), "echo": "room", "wet": 0.3, "music": -3.0, "muffle": 3000.0},
		{"at": Vector3(0, HH / 2.0, 0), "size": Vector3(HX * 2, HH, HZ * 2), "echo": "hall", "wet": 0.45},
	])   # echo and music by area
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56, -30, 0)   # steep enough to fall through the roof light onto the lanes
	sun.light_color = Color(0.88, 0.94, 1.0)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)


## Floor in strips so the two channels can be sunk into it.
func _ground() -> void:
	var a := CH_X - CH_W / 2.0
	var b := CH_X + CH_W / 2.0
	var strips := [[-HX - 3, -b], [-a, a], [b, HX + 3]]
	for s in strips:
		var w: float = s[1] - s[0]
		box(self, Vector3((s[0] + s[1]) / 2.0, -1.5, 0), Vector3(w, 3, HZ * 2), concrete)
	for x in [-CH_X, CH_X]:
		box(self, Vector3(x, CH_FLOOR - 1.0, 0), Vector3(CH_W, 2, HZ * 2), dark)
		var pool := box(self, Vector3(x, MOLTEN_LOW, 0), Vector3(CH_W, 0.1, HZ * 2 - 0.2), molten, false)
		pools.append(pool)
		# hazard stripes along the channel edges
		for e in [-1.0, 1.0]:
			box(self, Vector3(x + e * (CH_W / 2.0 + 0.2), 0.01, 0), Vector3(0.4, 0.02, HZ * 2), stripe, false)
		# Layout pass 3: a steel plate bridge over each channel in the north bays,
		# so the lanes join on the ground as well as on the catwalk and in the yard
		# (round 3: the south catwalk carried nearly every crossing).
		box(self, Vector3(x, -0.12, BRIDGE_Z), Vector3(CH_W + 0.8, 0.24, BRIDGE_W), steel)
		for e in [-1.0, 1.0]:
			box(self, Vector3(x, 0.03, BRIDGE_Z + e * (BRIDGE_W / 2.0 - 0.15)), Vector3(CH_W + 0.8, 0.06, 0.3), stripe, false)
	# outside: north strip behind the hall and the whole yard
	box(self, Vector3(0, -1.5, -HZ - 2.5), Vector3(HX * 2 + 6, 3, 5), yard_m)
	box(self, Vector3(0, -1.5, (HZ + YARD_Z + 3) / 2.0), Vector3(HX * 2 + 6, 3, YARD_Z + 3 - HZ), yard_m)
	# boundary: a low brick wall with a wire fence on top, an invisible wall
	# behind it, and the rest of the steelworks going on beyond
	for s in [1.0, -1.0]:
		box(self, Vector3(s * (HX + 2.5), 0.6, (HZ + YARD_Z) / 2.0), Vector3(1, 1.2, YARD_Z - HZ + 2), brick)
		box(self, Vector3(s * (HX + 2.5), 2.0, (HZ + YARD_Z) / 2.0), Vector3(0.08, 1.6, YARD_Z - HZ + 2), fence_m, false)
	box(self, Vector3(0, 0.6, YARD_Z + 0.5), Vector3(HX * 2 + 6, 1.2, 1), brick)
	box(self, Vector3(0, 2.0, YARD_Z + 0.5), Vector3(HX * 2 + 6, 1.6, 0.08), fence_m, false)
	barrier_ring(HX + 2.5, (YARD_Z + HZ + 5.5) / 2.0, 40.0, 0.0, (YARD_Z - HZ - 5.0) / 2.0)
	# The ground beyond the fence, in four pieces round the map: one big slab under it all
	# used to run through the channels just below floor level and hid the molten steel.
	for g in [[Vector3(-164, 0, 0), Vector3(272, 3, 600)], [Vector3(164, 0, 0), Vector3(272, 3, 600)],
			[Vector3(0, 0, -160), Vector3(56, 3, 280)], [Vector3(0, 0, 168), Vector3(56, 3, 264)]]:
		box(self, g[0] + Vector3(0, -1.52, 0), g[1], yard_m, false)
	# the steelworks beyond the fence: scripts/art/detail/steel_mill.gd


func _hall() -> void:
	var h := holder("Hall", Vector3.ZERO)
	wall(h, Vector3(-HX, 0, -HZ), Vector3(HX, 0, -HZ), HH, 0.6, brick)
	wall(h, Vector3(-HX, 0, -HZ), Vector3(-HX, 0, HZ), HH, 0.6, brick)
	wall(h, Vector3(HX, 0, -HZ), Vector3(HX, 0, HZ), HH, 0.6, brick)
	# south wall with three big doors (west, middle, east)
	var xs := [-HX, -19.0, -11.0, -2.5, 2.5, 11.0, 19.0, HX]
	for i in range(0, xs.size(), 2):
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		box(h, Vector3((x0 + x1) / 2.0, HH / 2.0, HZ), Vector3(x1 - x0, HH, 0.6), brick)
	for d in [[-19.0, -11.0], [-2.5, 2.5], [11.0, 19.0]]:
		box(h, Vector3((d[0] + d[1]) / 2.0, (4.4 + HH) / 2.0, HZ), Vector3(d[1] - d[0], HH - 4.4, 0.6), brick)
		box(h, Vector3((d[0] + d[1]) / 2.0, 4.3, HZ + 0.35), Vector3(d[1] - d[0], 0.2, 0.1), stripe, false)
	# roof with skylight strip
	box(h, Vector3(0, HH + 0.2, -9), Vector3(HX * 2 + 1, 0.4, 12.6), roof_m)
	box(h, Vector3(0, HH + 0.2, 9), Vector3(HX * 2 + 1, 0.4, 12.6), roof_m)
	box(h, Vector3(0, HH + 0.2, 0), Vector3(HX * 2 + 1, 0.1, 5.4), glass_mat(Color(0.75, 0.85, 0.95, 0.22)), false)
	# roof trusses and the crane rails
	for x in range(-20, 21, 8):
		box(h, Vector3(x, HH - 0.6, 0), Vector3(0.5, 0.8, HZ * 2), steel, false)
	for z in [-HZ + 1.0, HZ - 1.0]:
		box(h, Vector3(0, HH - 2.0, z), Vector3(HX * 2, 0.6, 0.6), steel, false)
	# lights: dim work lamps
	for x in [-16.0, 0.0, 16.0]:
		lamp(h, Vector3(x, HH - 2.5, 0), Color(1.0, 0.76, 0.48), 1.7, 18.0, x == 0.0)
	for x in [-CH_X, CH_X]:
		var g := lamp(h, Vector3(x, 1.5, 0), Color(1.0, 0.45, 0.1), 0.0, 16.0)
		hall_glow.append(g)
	for x in [-HX + 1.5, HX - 1.5]:
		var al := lamp(h, Vector3(x, 8, 0), Color(1.0, 0.2, 0.05), 0.0, 22.0)
		alarms.append(al)
		box(h, Vector3(x, 8, 0), Vector3(0.4, 0.4, 0.4), glow(Color(1.0, 0.2, 0.05), 2.0), false)


func _catwalks() -> void:
	var h := holder("Catwalks", Vector3.ZERO)
	var y := CW - 0.15
	# north and south runs along the walls, east and west runs joining them
	box(h, Vector3(0, y, -HZ + 1.35), Vector3(HX * 2 - 0.6, 0.3, 2.5), floor_m)
	box(h, Vector3(0, y, HZ - 1.35), Vector3(HX * 2 - 0.6, 0.3, 2.5), floor_m)
	box(h, Vector3(HX - 1.55, y, 0), Vector3(2.5, 0.3, HZ * 2 - 0.6), floor_m)
	box(h, Vector3(-HX + 1.55, y, 0), Vector3(2.5, 0.3, HZ * 2 - 0.6), floor_m)
	# railings on the hall side
	box(h, Vector3(-11.75, CW + 0.5, -HZ + 2.6), Vector3(21.1, 1.0, 0.1), steel)
	box(h, Vector3(11.75, CW + 0.5, -HZ + 2.6), Vector3(21.1, 1.0, 0.1), steel)
	box(h, Vector3(-11.5, CW + 0.5, HZ - 2.6), Vector3(13.0, 1.0, 0.1), steel)
	box(h, Vector3(11.5, CW + 0.5, HZ - 2.6), Vector3(13.0, 1.0, 0.1), steel)
	# middle bridge from the north catwalk to the hanging control pulpit
	box(h, Vector3(0, y, -4.0), Vector3(2.2, 0.3, 17.0), floor_m)
	box(h, Vector3(0, y, 6.0), Vector3(5, 0.3, 4), floor_m)
	box(h, Vector3(0, CW + 0.55, 7.9), Vector3(5, 1.1, 0.2), steel)  # pulpit front
	box(h, Vector3(0, CW + 3.2, 6.0), Vector3(5.2, 0.2, 4.2), dark)
	for x in [-2.4, 2.4]:  # hangers
		box(h, Vector3(x, (CW + HH) / 2.0 + 1.0, 6.0), Vector3(0.12, HH - CW - 2.0, 0.12), steel, false)
	# stairs: one per floor lane, so each third can reach the catwalks
	wedge(h, Vector3(-10.5, 0, 11.2), Vector3(-19.5, CW, 11.2), 2.2, floor_m)
	wedge(h, Vector3(10.5, 0, 11.2), Vector3(19.5, CW, 11.2), 2.2, floor_m)
	wedge(h, Vector3(-5.0, 0, 11.2), Vector3(4.0, CW, 11.2), 2.2, floor_m)
	# Layout pass 2: two staggered steel shields on the south catwalk break its
	# end-to-end sightline (round 3: most catwalk kills ran its full 50 m).
	for sh in [[-11.0, HZ - 0.85], [11.0, HZ - 2.15]]:
		box(h, Vector3(sh[0], CW + 1.1, sh[1]), Vector3(0.3, 2.2, 1.2), rust)


func _furnace() -> void:
	var h := holder("Furnace", Vector3(-HX + 6, 0, -6))
	var fb := box(h, Vector3(0, 4.5, 0), Vector3(5, 9, 5), rust)
	var fs := box(h, Vector3(0, 10.5, 0), Vector3(2.4, 3, 2.4), dark)
	# Bot test 2026-12-20 (glitch hunter): a jump and mantle from the west catwalk
	# reached the furnace top, a 9 m perch. Fill it with an invisible block.
	barrier(h.position + Vector3(0, 10.0, 0), Vector3(5.2, 2.0, 5.2))
	var door := box(h, Vector3(2.55, 2.4, 0), Vector3(0.2, 2.0, 2.6), glow(Color(1.0, 0.5, 0.1), 3.0), false)
	lamp(h, Vector3(4, 2.4, 0), Color(1.0, 0.5, 0.15), 2.0, 12.0, true)
	if hm != null:   # hero machine: an electric arc furnace over the block
		hm.furnace(fb, fs, door)
	# ladles hanging over the top end of each channel, and their pour streams
	for x in [-CH_X, CH_X]:
		var l := holder("Ladle", Vector3(x, 0, -HZ + 4.0))
		var lb := box(l, Vector3(0, 9.5, 0), Vector3(2.6, 2.4, 2.6), rust, false)
		var lr := box(l, Vector3(0, 11.3, 0), Vector3(0.3, 1.4, 0.3), steel, false)
		if REAL and Props.scene("steel_mill", "ladle") != null:
			dress(lb, "steel_mill", "ladle", {"grow": 1.15})
			lr.visible = false
			Props.place(l, "steel_mill", "hook", Vector3(0, 10.6, 0), {"height": 1.6})
		var st := MeshInstance3D.new()   # the pour: a thinning rope of metal
		var rope := CylinderMesh.new()
		rope.top_radius = 0.3
		rope.bottom_radius = 0.17
		rope.height = 9.0
		rope.radial_segments = 12
		rope.rings = 24
		rope.material = ShaderMaterial.new()
		(rope.material as ShaderMaterial).shader = preload("res://shaders/molten_stream.gdshader")
		st.mesh = rope
		st.position = Vector3(0, 4.1, 0.9)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.add_child(st)
		st.visible = false
		streams.append(st)


func _cover() -> void:
	var coil := PT.material(PT.metal([Color("6a6e72"), Color("767a7e")], Color("3a3c3e"), 87), 1.0)
	# steel coils lying on their sides
	for p in [Vector3(-16, 0, 4), Vector3(-14, 0, -9), Vector3(15, 0, -4), Vector3(17, 0, 7), Vector3(-3, 0, 2), Vector3(4, 0, -4)]:
		var c := CSGCylinder3D.new()
		c.radius = 0.9
		c.height = 1.4
		c.rotation_degrees.x = 90
		c.position = p + Vector3(0, 0.9, 0)
		c.material = coil
		c.use_collision = true
		add_child(c)
		if REAL:
			dress(c, "steel_mill", "coils", {"grow": 1.08})
	# ingot stacks and machine presses
	for b in [[Vector3(-20, 0, 8), Vector3(2.4, 1.2, 1.4)], [Vector3(21, 0, -9), Vector3(2.4, 1.2, 1.4)],
			[Vector3(-12, 0, 0), Vector3(1.6, 2.6, 3)], [Vector3(12, 0, 1), Vector3(1.6, 2.6, 3)],
			[Vector3(0, 0, -8), Vector3(3, 1.1, 1.2)], [Vector3(22, 0, 3), Vector3(2, 3, 2)]]:
		var cb := box(self, b[0] + Vector3(0, b[1].y / 2.0, 0), b[1], steel if b[1].y > 2 else dark)
		if REAL:
			var sz: Vector3 = b[1]
			if sz.y < 1.15:
				dress(cb, "steel_mill", "mould" if sz.x > 2.6 else "ingots")
			elif sz.y < 1.3:
				dress(cb, "steel_mill", "ingots")
			elif sz.x < 1.8:
				dress(cb, "steel_mill", "valves", {"tint": Color(0.62, 0.72, 0.76)})
			else:
				dress(cb, "steel_mill", "cylinders")


func _yard() -> void:
	var h := holder("Yard", Vector3.ZERO)
	# rail track and two wagons
	for z in [24.3, 25.7]:
		box(h, Vector3(0, 0.08, z), Vector3(HX * 2 + 4, 0.16, 0.15), steel, false)
	for x in range(-26, 27, 2):
		box(h, Vector3(x, 0.04, 25), Vector3(0.4, 0.08, 2.4), dark, false)
	for x in [-9.0, 12.0]:
		box(h, Vector3(x, 1.5, 25), Vector3(7, 2.2, 2.8), rust)
		box(h, Vector3(x, 0.3, 25), Vector3(6, 0.6, 2.2), dark)
	# scrap piles (ramps of junk you can climb) and a slag heap
	wedge(h, Vector3(-22, 0, 20), Vector3(-17, 2.2, 20), 3, scrap_m)
	wedge(h, Vector3(22, 0, 30), Vector3(17, 2.2, 30), 3, scrap_m)
	var sp1 := box(h, Vector3(-17, 1.1, 20), Vector3(1.2, 2.2, 3), rust)
	var sp2 := box(h, Vector3(17, 1.1, 30), Vector3(1.2, 2.2, 3), rust)
	if REAL:
		dress(sp1, "steel_mill", "scrap", {"grow": 1.15})
		dress(sp2, "steel_mill", "scrap", {"grow": 1.15})
	# chimney stack and a small shed
	var ch := CSGCylinder3D.new()
	ch.radius = 1.6
	ch.height = 26.0
	ch.position = Vector3(-24, 13, 31)
	ch.material = brick
	ch.use_collision = true
	h.add_child(ch)
	var shed := box(h, Vector3(22, 1.6, 19), Vector3(4, 3.2, 3.5), dark)
	if hm != null:   # hero machine: a working forging press where the shed was
		hm.press(shed, steel)
	var y1 := box(h, Vector3(3, 0.5, 19), Vector3(2.4, 1.0, 1.2), dark)
	var y2 := box(h, Vector3(-3, 0.6, 30), Vector3(1.2, 1.2, 2.4), rust)
	if REAL:
		dress(y1, "antarctica", "drums", {"tint": Color(0.55, 0.45, 0.4)})
		dress(y2, "steel_mill", "ingots")
	lamp(h, Vector3(0, 6, 20), Color(1.0, 0.8, 0.55), 1.0, 14.0)


# ---------------------------------------------------------------- pour twist

func _on_phase(state: String, frac: float, delta: float) -> void:
	var heat := 0.0
	match state:
		"cold", "warning": heat = 0.0
		"pour": heat = frac
		"molten": heat = 1.0
		"cooling": heat = 1.0 - frac
	level = lerpf(MOLTEN_LOW, MOLTEN_HIGH, heat)
	for p in pools:
		p.position.y = level
	molten.set_shader_parameter("heat", heat)
	for s in streams:
		s.visible = state == "pour" or state == "molten"
	for g in hall_glow:
		g.light_energy = heat * 3.0
	var flash := state in ["warning", "pour"] and fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4
	for a in alarms:
		a.light_energy = 3.0 if flash else 0.0
	if heat > 0.5 and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_burn(delta)


## Host only: anyone standing in a channel full of steel burns.
func _burn(delta: float) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if not (p is Node3D) or not p.get("alive"):
			continue
		var pos: Vector3 = p.global_position
		var on_bridge := absf(pos.z - BRIDGE_Z) < BRIDGE_W / 2.0 + 0.3 and pos.y > -0.3
		if absf(absf(pos.x) - CH_X) < CH_W / 2.0 and absf(pos.z) < HZ and pos.y < level + 0.4 and not on_bridge:
			p.server_take_damage(BURN_DPS * delta, p.peer_id, {"w": "molten"})


# ---------------------------------------------------------------- pickups and spawns

func _pickups() -> void:
	Loadout.place(self, [
		["Extra1", "standard", "any", Vector3(-26.0, 0.0, 17.5)],  # 6-player spot
		["Extra2", "standard", "any", Vector3(23.5, 0.0, -14.0)],  # 6-player spot
		["PulpitPower", "power", "long", Vector3(0, CW, 6.5)],
		# Map pass (bot test round 3 heatmaps): the power weapon moved from the west wall,
		# where nobody fought over it, into the open middle bay.
		["BayPower", "power", "close", Vector3(-3.5, 0, -6)],
		["Furnace", "standard", "close", Vector3(-HX + 4, 0, 0)],
		["NorthCatwalk", "standard", "long", Vector3(-10, CW, -HZ + 1.35)],
		["EastCatwalk", "heavy", "long", Vector3(HX - 1.55, CW, 0)],
		["WestLane", "standard", "close", Vector3(-17, 0, -2)],
		["EastLane", "standard", "close", Vector3(17, 0, 0)],
		["MiddleLane", "heavy", "close", Vector3(0, 0, 4)],
		["Yard", "standard", "any", Vector3(0, 0, 29)],
		["Wagon", "heavy", "any", Vector3(12, 0, 21.5)],
	], [
		["Overshield", "any", Vector3(-HX + 1.55, CW, 8)],
		["Camo", "camo", Vector3(22, 0, 22)],
		["SpeedBoost", "any", Vector3(-12, 0, 29)],
		["DamageBoost", "any", Vector3(0, 0, -12.5)],
		["Grenades", "nade", Vector3(19, CW, 13.7)],
	])


func _spawns() -> void:
	for p in [Vector3(-20, 0.2, -12), Vector3(20, 0.2, -12), Vector3(-20, 0.2, 2), Vector3(21, 0.2, 10),
			Vector3(-24, 0.2, 22), Vector3(24, 0.2, 26), Vector3(0, 0.2, 31)]:
		spawn(p)
	# extra spawns for 6 players (tools/spawn_finder). Spawn fix (2026-12-21, bot test round 5):
	# (-2, -2), (1, 14.5) and (-12.5, 14.5) sat in the busiest lanes (66 deaths beside them in 3 matches).
	for extra in [Vector3(13.0, 0.2, 32.5), Vector3(-17.0, 0.2, 32.5), Vector3(-8.0, 0.2, -12.0), Vector3(8.0, 0.2, -12.0)]:   # last two: the quiet north bay
		spawn(extra)


# ---------------------------------------------------------------- batch 2 dressing (looks only)

func _set_pieces() -> void:
	# crane hooks hanging off the rails, a crane cab parked high on the north rail
	for p in [Vector3(-14, HH - 6.0, -HZ + 1.0), Vector3(16, HH - 5.0, HZ - 1.0)]:
		Props.place(self, "steel_mill", "hook", p, {"height": 3.0})
	if hm != null:   # hero machines: coils riding an overhead rail along the south side, clear of catwalk heads
		hm.conveyor(HH - 1.7, HZ - 3.2, -HX, HX, 6, 7.6, steel)
	Props.place(self, "steel_mill", "pulpit", Vector3(14, CW + 3.0, -HZ + 0.9), {"height": 2.8})
	# out in the yard and past the fence
	Props.place(self, "steel_mill", "coils", Vector3(-HX - 6, 0, 8), {"height": 2.0, "yaw": 20.0})
	Props.place(self, "steel_mill", "scrap", Vector3(HX + 7, 0, 22), {"height": 3.0, "yaw": 60.0})
	Props.place(self, "steel_mill", "scrap", Vector3(-12, 0, YARD_Z + 5), {"height": 2.6, "yaw": 200.0})
	Props.place(self, "steel_mill", "cylinders", Vector3(HX - 1.4, 0, HZ + 2.0), {"height": 1.9, "yaw": 180.0})


func _clutter() -> void:
	var c := Clutter.new()
	c.seed_ = 81
	c.area = Rect2(-HX - 2, -HZ - 4, HX * 2 + 4, HZ + YARD_Z + 4)
	c.levels = [0.0, CW]
	c.props = [
		["steel_mill", "valves", 5, {"height": 1.8}, "wall"],
		["steel_mill", "bench", 4, {"height": 1.2}, "wall"],
		["antarctica", "drums", 4, {"height": 1.1, "tint": Color(0.55, 0.45, 0.4)}, "corner"],
		["steel_mill", "cylinders", 3, {"height": 1.7}, "corner"],
	]
	c.decals = [
		["soot", 9, 1.4, 3.0, {"alpha": 0.4}],
		["oil_stain", 16, 1.0, 2.4, {"alpha": 0.6}],
		["grime", 12, 1.2, 2.6, {"alpha": 0.4}],
		["crack", 8, 0.8, 1.8, {"alpha": 0.5}],
		["drag_marks", 8, 1.6, 3.0, {"alpha": 0.5}],
	]
	add_child(c)
	var fx: Node3D = LifeFx.new()
	add_child(fx)
	fx.steam(Vector3(-HX + 6, 12.2, -6), 2.2, Color(0.22, 0.2, 0.19, 0.35), false)   # furnace stack smoke
	fx.steam(Vector3(-24, 26.5, 31), 3.0, Color(0.3, 0.28, 0.27, 0.3), false)       # yard chimney
	for x in [-CH_X, CH_X]:
		fx.steam(Vector3(x, 0.2, -6), 1.4, Color(0.4, 0.33, 0.28, 0.16), false)     # heat shimmer off the channels
	fx.dust_gusts(Vector3(0, 6, 0), Vector3(HX - 2, 4, HZ - 2), Color(0.3, 0.27, 0.25, 0.1), Vector3(0.6, 0.15, 0.3))   # hanging smoke
