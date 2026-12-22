extends Node3D
## Grey-box Desert map, built in code so it is easy to tweak.
## Layout: a raised central ruin (power weapon on top, another in the tunnel), two sniper towers in
## opposite corners, two ruined rooms holding shotguns, and scattered cover.

## Jump pads ([from, lands on]) and teleporters ([one end, other end]): launchers.gd.
const Loadout := preload("res://scripts/loadout.gd")
const JUMP_PADS := [[Vector3(-22, 0, -24), Vector3(-30, 7, -30)]]  # up to the sniper tower
## Moved 3.5 m in from (±20, 0, ±20) on 2026-12-20: layout pass 3's raised ruins had
## half-buried both ends, so the teleporter dropped you inside a wall (Joe got stuck).
const TELEPORTERS := [[Vector3(-16.5, 0, -20), Vector3(16.5, 0, 20)]]
const SIZE := 80.0

## Playtest bot routes (see scripts/bot.gd): name -> points to walk through in order.
## Team bases (Capture the Flag; team sides split around these).
const FLAG_BASES := [Vector3(-34, 0.2, -34), Vector3(34, 0.2, 34)]

const BOT_ROUTES := {
	"centre platform (north ramp)": [Vector3(0, 0, -18), Vector3(0, 3, -5), Vector3(2.5, 3, -2), Vector3(1.5, 3, 2.5)],
	"centre platform (south ramp)": [Vector3(0, 0, 18), Vector3(0, 3, 5), Vector3(0, 3, 3)],
	"west sniper tower": [Vector3(-30, 0, -10), Vector3(-30, 7, -28), Vector3(-30, 7, -31)],
	"east sniper tower": [Vector3(30, 0, 10), Vector3(30, 7, 28), Vector3(30, 7, 31)],
	"west room": [Vector3(-24, 0, 23), Vector3(-24, 0, 16)],
	"east room": [Vector3(24, 0, -10), Vector3(24, 0, -16)],
	"north-west dune": [Vector3(-20, 0, 25), Vector3(-20, 1, 32)],
	"south-east dune": [Vector3(20, 0, -25), Vector3(20, 1, -32)],
	"tunnel (west end)": [Vector3(-10, 0, 0), Vector3(0, 0, 0)],
	"tunnel (east end)": [Vector3(10, 0, 0), Vector3(0, 0, 0)],
	"west roof": [Vector3(-30, 0, 7), Vector3(-30, 4.4, 18), Vector3(-26, 4.4, 18), Vector3(-24, 4.4, 14)],
	"east roof": [Vector3(32, 0, -22), Vector3(22, 4.4, -22), Vector3(22, 4.4, -19), Vector3(24, 4.4, -18)],
	"west watch post": [Vector3(-28, 0, 37), Vector3(-28, 2.2, 29)],
	"east watch post": [Vector3(28, 0, -37), Vector3(28, 2.2, -29)],
	"west bridge": [Vector3(0, 0, 18), Vector3(0, 3, 5), Vector3(-5, 3, 5), Vector3(-21, 4.6, 11.5), Vector3(-24, 4.4, 14)],
	"east bridge": [Vector3(0, 0, -18), Vector3(0, 3, -5), Vector3(5, 3, -5), Vector3(19.5, 4.6, -15.8), Vector3(24, 4.4, -18)],
}
## Ruined rooms (centre): bots leave them through the front door first.
const BOT_ROOMS := [Vector3(-24, 0, 16), Vector3(24, 0, -16)]

const PT := preload("res://scripts/art/pixel_tex.gd")
const DesertLife := preload("res://scripts/art/desert_life.gd")
const Moods := preload("res://scripts/art/desert_moods.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const Atmos := preload("res://scripts/art/atmos.gd")
const SoundZones := preload("res://scripts/art/sound_zones.gd")
const Props := preload("res://scripts/art/props.gd")
const Clutter := preload("res://scripts/art/clutter.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
## Photographic Meshy surfaces and props instead of the code-drawn ones.
const REAL := true

var mood: Dictionary
## Screenshot spots for tools/look_test (the general views, then story close-ups).
var look_views := [
	[Vector3(-34, 1.7, 0), Vector3(0, 3, 0)],
	[Vector3(-30, 8.7, -30), Vector3(10, 0, 10)],
	[Vector3(-10, 1.7, 32), Vector3(-24, 2, 16)],
	[Vector3(0, 4.7, 4), Vector3(30, 7, 30)],
	[Vector3(30.0, 1.7, -2.5), Vector3(33, 0.2, -6)],      # the old army post (sandbags, tent)
	[Vector3(-11.5, 1.6, -28.5), Vector3(-14, 0.4, -31)],  # the warm campfire
	[Vector3(-33.5, 1.8, -6.5), Vector3(-37.2, 1.8, -8)],  # Line 9 train platform
	[Vector3(-24, 1.8, 4.5), Vector3(-24, 1.8, 11.2)],       # west room back wall
	[Vector3(-22, 2.2, -27), Vector3(-27, 3.5, -29.5)],     # tower, banner and poster
]
var sand: Material
var stone: Material
var dark: Material
var block: Material   # big cut stones: pillars, obelisk (graphics swarm 2026-12-22)
var brick: Material   # coursed sandstone: towers, raised ruins, part of the outer wall
var accent: Material
var cloth: Material


func _ready() -> void:
	mood = Moods.get_mood()
	sand = PT.material(PT.sand(mood.sand, 11), 3.0)
	stone = PT.material(PT.blocks(mood.stone, mood.mortar, 12), 2.0)
	block = stone
	brick = stone
	dark = PT.material(PT.plaster(mood.dark, mood.mortar, 13), 2.5)
	var acc_ramp := [mood.accent.darkened(0.3), mood.accent.darkened(0.15), mood.accent, mood.accent.lightened(0.15)]
	accent = PT.material(PT.blocks(acc_ramp, mood.mortar, 14), 1.5)
	var cloth_ramp := [mood.cloth.darkened(0.3), mood.cloth, mood.cloth.lightened(0.1)]
	cloth = PT.material(PT.planks(cloth_ramp, mood.cloth.darkened(0.45), 15), 1.0)
	if REAL:   # photographic surfaces (map upgrade, 2026-12-18)
		sand = RM.surface("desert", "sand", 7.0, {"tint": Color(0.9, 0.76, 0.66), "two_scale": 0.8, "macro": 0.5, "grime": 0.0, "bump": 0.8,
			"patch": "gravel", "patch_amount": 0.45, "patch_tile": 4.5})
		# round 2: crumbling plastered adobe like the loading art's ruins, not clean brick
		stone = RM.surface("desert", "adobe", 3.2, {"tint": Color(0.92, 0.85, 0.78), "cover": 0.7, "grime": 0.8, "macro": 0.6,
			"patch": "sandstone", "patch_amount": 0.34, "patch_tile": 2.8})
		block = RM.surface("desert", "slabs", 2.7, {"tint": Color(0.93, 0.87, 0.88), "cover": 0.6, "grime": 0.7, "macro": 0.55, "bump": 1.2})
		brick = RM.surface("desert", "sandstone", 3.4, {"tint": Color(0.88, 0.86, 1.02), "cover": 0.6, "grime": 0.75, "macro": 0.7, "bump": 1.2,
			"patch": "adobe", "patch_amount": 0.4, "patch_tile": 3.2})
		dark = RM.surface("desert", "adobe", 3.0, {"cover": 0.6, "grime": 0.7})
		accent = RM.surface("desert", "slabs", 2.2, {"tint": Color(0.82, 0.8, 0.78), "cover": 0.5, "grime": 0.6})
		cloth = RM.surface("desert", "canvas", 1.4, {"tint": Color(0.62, 0.66, 0.5), "grime": 0.3})
	_environment()
	_layout()
	_dressing()
	_pickups()
	_spawns()
	if REAL:
		_clutter()


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = mood.sky_top
	sky_mat.sky_horizon_color = mood.sky_horizon
	sky_mat.ground_horizon_color = mood.ground_horizon
	sky_mat.ground_bottom_color = mood.ground_bottom
	sky_mat.sun_angle_max = 8.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = mood.ambient
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	if mood.get("aces", false):
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = mood.fog_color
	env.fog_density = mood.fog_density
	env.fog_sky_affect = mood.get("fog_sky", 0.35)
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.ssao_enabled = true
	env.ssao_intensity = 1.5
	env.adjustment_enabled = true
	env.adjustment_saturation = mood.get("saturation", 1.0)
	env.adjustment_contrast = mood.get("contrast", 1.08)
	env.tonemap_exposure = mood.get("exposure", 1.0)
	if mood.has("ambient_color"):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = mood.ambient_color
	if mood.has("sky_ambient"):   # shade lit by the sky above and the sand below, not one flat brown
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = mood.sky_ambient
	if mood.has("air"):
		Atmos.air(env, mood.air)
	var we := WorldEnvironment.new()
	we.environment = env
	Atmos.gi(env)   # round 4: bounce light
	Atmos.soften.call_deferred(self)   # round 4: soft shadows
	SoundZones.add(self, [
		{"at": Vector3(0, 1.2, 0), "size": Vector3(12, 2.4, 3.5), "echo": "tunnel", "wet": 0.6, "music": -7.0, "muffle": 1400.0},
		{"at": Vector3(-24, 2, 16), "size": Vector3(9, 4, 9), "echo": "room", "wet": 0.35, "music": -3.0, "muffle": 4000.0},
		{"at": Vector3(24, 2, -16), "size": Vector3(9, 4, 9), "echo": "room", "wet": 0.35, "music": -3.0, "muffle": 4000.0},
	])   # round 4: echo and music by area
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = mood.sun_rot
	sun.light_color = mood.sun_color
	sun.light_energy = mood.sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)


func _layout() -> void:
	var h := SIZE / 2.0
	# Ground runs on past the play area so the desert looks open.
	_box(Vector3(0, -1, 0), Vector3(SIZE, 2, SIZE), sand)
	_deco_box(Vector3(0, -1.02, 0), Vector3(1600, 2, 1600), sand)
	# The edge is an invisible wall (40 m, out of reach from the 7 m towers);
	# what players see there is a low, broken outer wall and dunes beyond.
	for z in [-h, h]:
		_barrier(Vector3(0, 20, z), Vector3(SIZE + 2, 40, 1))
		_barrier(Vector3(z, 20, 0), Vector3(1, 40, SIZE + 2))
	# Lids over the broken outer wall (layout pass 1): the glitch hunt found the
	# ruin tops along the edge were out-of-bounds perches over half the map.
	# Ground play under 2 m is untouched; the lids start above it.
	for z in [-h + 1.2, h - 1.2]:
		_barrier(Vector3(0, 12, z), Vector3(SIZE, 20, 2.4))
		_barrier(Vector3(z, 12, 0), Vector3(2.4, 20, SIZE))
	_edge_ruins(h)

	# Central ruin: platform 3 m up, ramps north and south, low parapets.
	# A tunnel runs east-west underneath (3.5 m wide, 2.4 m high).
	_box(Vector3(0, 1.5, -3.875), Vector3(12, 3, 4.25), stone)
	_box(Vector3(0, 1.5, 3.875), Vector3(12, 3, 4.25), stone)
	_box(Vector3(0, 2.7, 0), Vector3(12, 0.6, 3.5), dark)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.0, 0)
	lamp.light_color = Color(1.0, 0.7, 0.4)
	lamp.light_energy = 1.2
	lamp.omni_range = 7.0
	add_child(lamp)
	_deco_box(Vector3(0, 2.32, 0), Vector3(0.3, 0.15, 0.3), accent)  # lamp fitting
	_ramp(Vector3(0, -0.05, -15.3), Vector3(0, 3, -6), 3.5, stone)
	_ramp(Vector3(0, -0.05, 15.3), Vector3(0, 3, 6), 3.5, stone)
	_box(Vector3(-5.5, 3.6, 0), Vector3(1, 1.2, 6), dark)
	_box(Vector3(5.5, 3.6, 0), Vector3(1, 1.2, 6), dark)
	_box(Vector3(0, 5.5, 0), Vector3(1.5, 5, 1.5), block)   # broken obelisk, blocks the straight line

	# Sniper towers in opposite corners, reached by long ramps.
	_box(Vector3(-30, 3.5, -30), Vector3(6, 7, 6), brick)
	_ramp(Vector3(-30, -0.05, -12.7), Vector3(-30, 7, -27), 3, stone)
	_box(Vector3(-27.3, 7.6, -30.5), Vector3(0.6, 1.2, 5), dark)  # cover on the side facing the middle
	_box(Vector3(30, 3.5, 30), Vector3(6, 7, 6), brick)
	_ramp(Vector3(30, -0.05, 12.7), Vector3(30, 7, 27), 3, stone)
	_box(Vector3(27.3, 7.6, 30.5), Vector3(0.6, 1.2, 5), dark)

	# Two ruined rooms (shotguns inside), each with two doorways and a roof you can stand on.
	_room(Vector3(-24, 0, 16))
	_room(Vector3(24, 0, -16), true)

	# Rope-bridge style walkways from the central ruin up to each room's roof.
	_ramp(Vector3(-5.6, 3.0, 5.6), Vector3(-22.0, 4.6, 11.8), 2.2, dark)
	_ramp(Vector3(5.6, 3.0, -5.6), Vector3(19.8, 4.6, -16.0), 2.2, dark)
	# Support posts under the middle of each bridge.
	for m in [Vector3(-13.8, 0, 8.7), Vector3(12.7, 0, -10.8)]:
		_box(m + Vector3(0, 1.8, 0), Vector3(0.5, 3.6, 0.5), block)

	# Pillars and low walls for cover.
	for p in [Vector3(-12, 0, -8), Vector3(12, 0, 8), Vector3(-14, 0, 24), Vector3(14, 0, -24),
			Vector3(-26, 0, -6), Vector3(26, 0, 6), Vector3(4, 0, -28), Vector3(-4, 0, 28)]:
		_box(p + Vector3(0, 2.2, 0), Vector3(1.6, 4.4, 1.6), block)
	for w in [[Vector3(-8, 0, 18), 0.0], [Vector3(8, 0, -18), 0.0], [Vector3(-18, 0, -18), 90.0],
			[Vector3(18, 0, 18), 90.0], [Vector3(-34, 0, 4), 90.0], [Vector3(34, 0, -4), 90.0],
			[Vector3(16, 0, -6), 45.0], [Vector3(-16, 0, 6), 45.0]]:
		var b := _box(w[0] + Vector3(0, 0.6, 0), Vector3(5, 1.2, 0.7), dark)
		b.rotation_degrees.y = w[1]
		if REAL and w[1] == 90.0:   # the army's sandbag walls, same size and place (block hidden, still solid)
			b.visible = false
			Props.place(self, "desert", "sandbags", w[0], {"fit": Vector3(5.1, 1.25, 0.95), "yaw": w[1], "metal": false})

	# Layout pass 2: four more sandbag walls across the open middle ring, so no
	# line from the centre ruin to the edge runs clear (round 3 heatmap).
	for w in [[Vector3(-8, 0, -12), 90.0], [Vector3(8, 0, 12), 90.0], [Vector3(-20, 0, -2), 0.0], [Vector3(20, 0, 2), 0.0]]:
		var sb := _box(w[0] + Vector3(0, 0.6, 0), Vector3(5, 1.2, 0.7), dark)
		sb.rotation_degrees.y = w[1]
		if REAL:
			sb.visible = false
			Props.place(self, "desert", "sandbags", w[0], {"fit": Vector3(5.1, 1.25, 0.95), "yaw": w[1], "metal": false})

	# Layout pass 3 (heavy): a raised ruin in the north-west and south-east of the
	# middle ring, 2.6 m up with a ramp from each end and broken walls on top.
	# Height with a cost: you see over the sandbags, and both towers see you.
	for sd: float in [-1.0, 1.0]:
		var c := Vector3(23, 0, 21) * sd
		_box(c + Vector3(0, 1.3, 0), Vector3(6, 2.6, 5), brick)
		_ramp(Vector3(c.x, -0.05, c.z + sd * -10.0), Vector3(c.x, 2.6, c.z + sd * -2.5), 2.4, stone)
		_ramp(Vector3(c.x, -0.05, c.z + sd * 10.0), Vector3(c.x, 2.6, c.z + sd * 2.5), 2.4, stone)
		_box(c + Vector3(sd * 2.7, 3.2, 0), Vector3(0.6, 1.2, 3.0), dark)
		_box(c + Vector3(sd * -2.7, 3.2, -sd * 1.2), Vector3(0.6, 1.2, 1.6), dark)

	# Layout fix (2026-12-21, bot test round 4: 43% of the floor unused, the +z half
	# and the far -z edge almost empty): a broken watch post near each of those two
	# edges, 2.2 m up, a ramp from the outer side and a burst rifle or SMG on top.
	# It looks along the edge lane at the nearest tower and the ruined room.
	for sd: float in [-1.0, 1.0]:
		var c := Vector3(-28, 0, 29) * sd
		_box(c + Vector3(0, 1.1, 0), Vector3(6, 2.2, 4), brick)
		_ramp(Vector3(c.x, -0.05, c.z + sd * 8.0), Vector3(c.x, 2.2, c.z + sd * 2.0), 2.4, stone)
		_box(c + Vector3(sd * 2.7, 2.8, 0), Vector3(0.6, 1.2, 4.0), dark)          # wall facing the middle
		_box(c + Vector3(-sd * 1.5, 2.8, -sd * 1.7), Vector3(2.5, 1.2, 0.6), dark)  # broken wall on the inner side

	# Dunes: low, gentle mounds you can walk over.
	_dune(Vector3(-20, 0, 32))
	_dune(Vector3(20, 0, -32))


## Looks only: no collision, outside or along the play space.
func _dressing() -> void:
	var h := SIZE / 2.0
	# Distant mesas beyond the walls give the horizon a shape.
	var mesa_mat := PT.material(PT.plaster([mood.mesa.darkened(0.2), mood.mesa, mood.mesa.lightened(0.1)], mood.mesa.darkened(0.4), 21), 8.0)
	if REAL:
		mesa_mat = RM.surface("desert", "rock", 14.0, {"grime": 0.2, "macro": 0.5, "cover": 0.8})
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 9:
		var ang := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var dist := rng.randf_range(90, 135)
		var m := CSGCylinder3D.new()
		m.radius = rng.randf_range(14, 26)
		m.height = rng.randf_range(18, 34)
		m.sides = 7
		m.cone = false
		m.material = mesa_mat
		m.position = Vector3(cos(ang) * dist, m.height / 2.0 - 1.0, sin(ang) * dist)
		m.rotation_degrees.y = rng.randf_range(0, 60)
		if REAL:   # round 2: huge flat-topped cliffs far off in the haze, like the loading art
			var far := Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(170, 260)
			var r := m.radius * 2.6
			Props.place(self, "desert", "mesa", far + Vector3(0, -2.0, 0),
				{"fit": Vector3(r * 3.2, m.height * 2.2, r * 1.6), "yaw": rad_to_deg(-ang) + 90.0 + rng.randf_range(-25, 25), "shadow": false,
				"tint": Color(1.0, 0.86, 0.78)})
			continue
		add_child(m)
	# Faded cloth awnings on the ruined rooms and the central ruin.
	var life: Node3D = DesertLife.new()
	add_child(life)
	for o in [Vector3(-24, 0, 16), Vector3(24, 0, -16)]:
		var a := _deco_box(o + Vector3(2.2, 3.4, 4.9), Vector3(3.2, 0.12, 1.8), cloth)
		a.rotation_degrees.x = -14
		life.add_sway(a, 1.8)
	# Banners hanging off the sniper towers (they flap from the top edge).
	for b in [[Vector3(-27.0, 6.8, -30), 1.0], [Vector3(27.0, 6.8, 30), -1.0]]:
		var pivot := Node3D.new()
		pivot.position = b[0]
		pivot.rotation.y = PI / 2.0
		pivot.rotation.x = -0.055 * float(b[1])   # hangs a little off the wall, so it never swings into it
		add_child(pivot)
		var flag := MeshInstance3D.new()   # hanging cloth with folds, a hem and a torn foot
		flag.mesh = _banner_mesh(Vector2(1.6, 3.6))
		flag.position.z = 0.27 * float(b[1])   # clear of the wall
		var fm := StandardMaterial3D.new()
		fm.albedo_texture = RM.tex("desert", "canvas.jpg")
		fm.normal_enabled = true
		fm.normal_texture = RM.tex("desert", "canvas_n.png")
		fm.vertex_color_use_as_albedo = true
		fm.vertex_color_is_srgb = true
		fm.albedo_color = Color(1.7, 1.7, 1.7)
		fm.uv1_scale = Vector3(1.2, 2.7, 1.0)
		fm.roughness = 0.95
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		flag.material_override = fm
		pivot.add_child(flag)
		life.add_sway(pivot, 1.3)
	# Low-poly cacti and rocks in corners where they don't block lines of fire.
	var cactus := PT.material(PT.planks([Color("3d6b3a"), Color("4f8746"), Color("63a055")], Color("2b4d2a"), 22), 1.0)
	for p in [Vector3(-37, 0, -20), Vector3(37, 0, 20), Vector3(-20, 0, -37), Vector3(20, 0, 37), Vector3(-37, 0, 26), Vector3(37, 0, -26)]:
		if REAL:   # Meshy saguaro around the same solid trunk
			_cactus_trunk(p)
			Props.place(self, "desert", "cactus", p, {"height": rng.randf_range(3.6, 4.6), "yaw": rng.randf_range(0, 360)})
			continue
		_cactus(p, cactus)
	for p in [Vector3(-36, 0, 12), Vector3(36, 0, -12), Vector3(10, 0, 37), Vector3(-10, 0, -37), Vector3(-28, 0, 36), Vector3(28, 0, -36)]:
		var r := CSGSphere3D.new()
		r.radius = 1.0
		r.radial_segments = 6
		r.rings = 3
		r.scale = Vector3(rng.randf_range(1.2, 2.0), rng.randf_range(0.7, 1.2), rng.randf_range(1.0, 1.8))
		r.material = stone
		r.position = p
		r.use_collision = true
		r.collision_layer = 1
		r.collision_mask = 0
		add_child(r)
		if REAL:   # Meshy boulders over the same (hidden, still solid) rock
			r.visible = false
			Props.place(self, "desert", "boulders", p - Vector3(0, r.scale.y * 0.9, 0),
				{"fit": r.scale * Vector3(2.4, 2.0, 2.4), "yaw": rng.randf_range(0, 360), "tint": Color(0.8, 0.66, 0.52), "metal": false})

	if REAL:
		_real_props(rng)


func _banner_mesh(size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 24
	var ny := 14
	var red := Color(0.4, 0.17, 0.13)
	var pale := Color(0.62, 0.53, 0.38)
	for j in ny + 1:
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / ny
			var tear := 0.0
			if j == ny:   # ragged foot
				tear = 0.32 * absf(sin(u * 23.0) * sin(u * 9.0 + 1.0)) + 0.12 * sin(u * 51.0)
			var fold := sin(u * 15.0 + v * 1.3) * 0.045 * (0.35 + v) + sin(u * 6.0 - v * 2.0) * 0.035 * v
			var edge := minf(u, 1.0 - u)
			var c := pale if (edge > 0.07 and edge < 0.13) or (v > 0.72 and v < 0.76) else red
			c = c.darkened(0.25 * v * v).lerp(Color(0.62, 0.42, 0.28), 0.35 * v * absf(sin(u * 5.0 + 2.0)))   # dust and fading
			st.set_color(c)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3((u - 0.5) * size.x, -v * size.y + tear, fold))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			for k: int in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## Meshy props (map upgrade 2026-12-18). Set pieces stand just outside the edge,
## seen over the low ruined wall; the few inside sit in dead corners with a
## simple solid box so you can't walk through them.
func _real_props(rng: RandomNumberGenerator) -> void:
	# Outside the edge: the abandoned army post (tents, wire), a dead giant's ribs, a wrecked truck, an old windpump, junk.
	Props.place(self, "desert", "bones", Vector3(-47, 0, 14), {"height": 6.5, "yaw": 70, "sink": 0.6, "metal": false, "tint": Color(0.7, 0.58, 0.44)})
	Props.place(self, "desert", "truck", Vector3(46, 0, 8), {"height": 2.4, "yaw": -110, "sink": 0.25})
	Props.place(self, "desert", "windpump", Vector3(14, 0, -48), {"height": 13.0, "yaw": 20})
	Props.place(self, "desert", "windpump", Vector3(-28, 0, 50), {"height": 11.0, "yaw": 200})
	for d in [[Vector3(44, 0, 12.5), 30.0], [Vector3(10, 0, -45), 80.0], [Vector3(-44, 0, -30), 0.0]]:
		Props.place(self, "desert", "drums", d[0], {"height": 1.3, "yaw": d[1]})
	for c in [[Vector3(-45, 0, 19), 10.0], [Vector3(-24, 0, 47), 60.0], [Vector3(30, 0, -46), 120.0]]:
		Props.place(self, "desert", "crates", c[0], {"height": 2.0, "yaw": c[1], "metal": false})
	Props.place(self, "desert", "deadtree", Vector3(-46, 0, -12), {"height": 6.0, "yaw": 40, "metal": false})
	Props.place(self, "desert", "deadtree", Vector3(43, 0, 33), {"height": 5.0, "yaw": 160, "metal": false})
	Props.place(self, "desert", "deadtree", Vector3(-12, 0, -46), {"height": 5.5, "yaw": 260, "metal": false})
	# Dry scrub you can push through, and fallen rubble at the foot of walls (looks only).
	for p in [Vector3(-6, 0, -35), Vector3(6, 0, 35), Vector3(-36, 0, -14), Vector3(36, 0, 14), Vector3(-15, 0, -14),
			Vector3(15, 0, 14), Vector3(-35, 0, 10), Vector3(35, 0, -10), Vector3(22, 0, 30), Vector3(-22, 0, -30),
			Vector3(-12, 0, 36), Vector3(12, 0, -36), Vector3(-44, 0, 4), Vector3(45, 0, -20), Vector3(5, 0, 45), Vector3(-30, 0, 45)]:
		Props.place(self, "desert", "scrub", p, {"height": rng.randf_range(0.6, 1.1), "yaw": rng.randf_range(0, 360), "metal": false})
	for r in [[Vector3(-38.3, 0, -2), 90.0], [Vector3(38.3, 0, 2), -90.0], [Vector3(-10, 0, -38.3), 0.0], [Vector3(10, 0, 38.3), 180.0],
			[Vector3(-26, 0, -33.6), 0.0], [Vector3(26, 0, 33.6), 180.0], [Vector3(-29, 0, 11), 0.0], [Vector3(29, 0, -11), 180.0]]:
		Props.place(self, "desert", "rubble", r[0], {"height": 0.55, "yaw": r[1], "metal": false})
	Props.place(self, "desert", "tent", Vector3(47, 0, -3), {"height": 3.0, "yaw": -80, "metal": false})
	Props.place(self, "desert", "tent", Vector3(-3, 0, -47), {"height": 3.0, "yaw": 15, "metal": false})
	Props.place(self, "desert", "ammocrates", Vector3(44.5, 0, -7), {"height": 1.2, "yaw": 20, "metal": false})
	Props.place(self, "desert", "sandbags", Vector3(43, 0, 1), {"height": 1.1, "yaw": 95, "metal": false})
	for f in [[Vector3(-42.5, 0, -18), 90.0], [Vector3(-42.5, 0, 24), 85.0], [Vector3(42.5, 0, -28), 92.0], [Vector3(42.5, 0, 20), 88.0],
			[Vector3(-20, 0, -42.5), 0.0], [Vector3(16, 0, -42.5), 4.0], [Vector3(-14, 0, 42.5), 178.0], [Vector3(22, 0, 42.5), 180.0]]:
		Props.place(self, "desert", "wirefence", f[0], {"height": 1.6, "yaw": f[1], "metal": false})
	# Inside, in dead corners: crates at the back of each ruined room, drums by the west tower.
	_solid_prop("ammocrates", Vector3(-27.25, 0, 12.75), Vector3(1.5, 1.6, 1.5), 0.0)
	_solid_prop("ammocrates", Vector3(27.25, 0, -12.75), Vector3(1.5, 1.6, 1.5), 180.0)
	_solid_prop("drums", Vector3(-34.2, 0, -25.6), Vector3(1.8, 1.25, 1.6), 90.0)
	_solid_prop("drums", Vector3(34.2, 0, 25.6), Vector3(1.8, 1.25, 1.6), -90.0)


## Round 2 (loading art): pots, stones, jerrycans and tyres left behind, scrub, cracked
## ground and grit. Looks only, placed clear of walls, spawns and pickups.
func _clutter() -> void:
	# the old water tower, a landmark over the north wall like in the loading art
	Props.place(self, "desert", "watertower", Vector3(-22, 0, -51), {"height": 15.0, "yaw": 25})
	Props.place(self, "desert", "watertower", Vector3(50, 0, 40), {"height": 12.0, "yaw": 200})
	# round 3 set pieces, out past the edge where everyone can see them: a crashed army
	# helicopter, the old well by the tents, a giant carved head the sand is giving back
	Props.place(self, "desert", "heli", Vector3(30, 0, -47.5), {"height": 5.5, "yaw": 160, "sink": 0.3, "tint": Color(0.72, 0.68, 0.58)})
	Props.place(self, "desert", "well", Vector3(45, 0, -14), {"height": 2.6, "yaw": 70, "metal": false})
	Props.place(self, "desert", "head", Vector3(-6, 0, 48.5), {"height": 6.0, "yaw": 190, "sink": 0.9, "metal": false, "tint": Color(0.92, 0.82, 0.72)})
	var c := Clutter.new()
	c.seed_ = 31
	c.area = Rect2(-40, -40, 80, 80)
	c.props = [
		["desert", "pottery", 10, {"height": 0.7, "metal": false}, "wall"],
		["desert", "rocks", 14, {"height": 0.35, "metal": false}, "floor"],
		["desert", "jerrycans", 7, {"height": 0.6}, "wall"],
		["desert", "tyres", 5, {"height": 0.75, "metal": false}, "wall"],
		["desert", "scrub", 60, {"height": 0.65, "metal": false}, "floor"],
		["desert", "rubble", 10, {"height": 0.4, "metal": false}, "wall"],
	]
	c.decals = [
		["crack", 30, 3.5, 6.0, {"alpha": 0.85}],
		["pebbles", 30, 1.5, 3.0, {"alpha": 0.9}],
		["grime", 8, 1.5, 2.5, {"alpha": 0.4}],
	]
	c.wall_decals = [["soot", 6, 1.2, 2.0, {"alpha": 0.5, "height": 1.6}], ["water", 6, 1.0, 1.8, {"alpha": 0.35, "height": 1.0}]]
	add_child(c)
	# round 3: sand blowing low across the ruins in gusts, wind round the edges, the
	# army tents' torn canvas flapping, the old water tower and windpumps creaking
	var fx := LifeFx.new()
	add_child(fx)
	fx.dust_gusts(Vector3(-8, 0.6, 0), Vector3(36, 0.5, 36), Color(0.86, 0.7, 0.52, 0.14), Vector3(3.5, 0, 1.2))
	fx.dust_gusts(Vector3(0, 0.25, 0), Vector3(40, 0.2, 40), Color(0.84, 0.68, 0.5, 0.2), Vector3(4.5, 0, 1.5))
	for p in [Vector3(-40, 2, -30), Vector3(40, 2, 30), Vector3(-30, 2, 40), Vector3(30, 2, -40), Vector3(0, 3, 0)]:
		fx.sound("wind", p, -2.0, 30.0)
	for p in [Vector3(47, 1.5, -3), Vector3(-3, 1.5, -47), Vector3(-24, 3.4, 20.9), Vector3(24, 3.4, -11.1)]:
		fx.sound("flap", p, -4.0, 12.0)
	for p in [Vector3(-22, 10, -51), Vector3(14, 8, -48), Vector3(-28, 8, 50)]:
		fx.sound("creak", p, 2.0, 35.0)


func _solid_prop(name: String, at: Vector3, size: Vector3, yaw: float) -> void:
	var b := _box(at + Vector3(0, size.y / 2.0, 0), size, stone)
	b.rotation_degrees.y = yaw
	b.visible = false
	Props.place(self, "desert", name, at, {"fit": size + Vector3(0.1, 0.0, 0.1), "yaw": yaw, "metal": name == "drums"})


func _cactus_trunk(p: Vector3) -> void:
	var trunk := CSGCylinder3D.new()
	trunk.radius = 0.35
	trunk.height = 3.2
	trunk.position = p + Vector3(0, 1.6, 0)
	trunk.use_collision = true
	trunk.collision_layer = 1
	trunk.collision_mask = 0
	trunk.visible = false
	add_child(trunk)


## Invisible solid wall: stops players, bullets and grenades at the map edge.
func _barrier(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


## A crumbling outer wall along the edge: waist to head height with gaps,
## so players see open desert past it instead of a tall fortress wall.
func _edge_ruins(h: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for side in 4:
		var along := -h + 2.0
		while along < h - 2.0:
			var seg := rng.randf_range(3.0, 7.0)
			var hgt := rng.randf_range(1.1, 2.6)
			if rng.randf() < 0.22:
				hgt = 0.5   # a collapsed stretch
			var mid := along + seg / 2.0
			var c: Vector3
			var size: Vector3
			if side < 2:
				c = Vector3(mid, hgt / 2.0, -h + 0.6 if side == 0 else h - 0.6)
				size = Vector3(seg, hgt, 1.2)
			else:
				c = Vector3(-h + 0.6 if side == 2 else h - 0.6, hgt / 2.0, mid)
				size = Vector3(1.2, hgt, seg)
			var pick := rng.randf()
			_box(c, size, brick if pick < 0.35 else (block if pick < 0.5 else stone))
			along += seg + (rng.randf_range(0.6, 2.0) if rng.randf() < 0.35 else 0.0)
	# Dunes and rocks outside the edge, then the mesas further out.
	for i in 22:
		var ang := TAU * i / 22.0 + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(50, 66)
		var p := Vector3(cos(ang) * dist, 0, sin(ang) * dist)
		var d := CSGSphere3D.new()
		d.radius = 1.0
		d.radial_segments = 12
		d.rings = 6
		d.scale = Vector3(rng.randf_range(8, 16), rng.randf_range(2.5, 6), rng.randf_range(7, 13))
		d.rotation_degrees.y = rng.randf_range(0, 180)
		d.material = sand
		d.position = p + Vector3(0, -1.5, 0)
		add_child(d)


func _cactus(p: Vector3, mat: Material) -> void:
	var trunk := CSGCylinder3D.new()
	trunk.radius = 0.35
	trunk.height = 3.2
	trunk.sides = 6
	trunk.material = mat
	trunk.position = p + Vector3(0, 1.6, 0)
	trunk.use_collision = true
	trunk.collision_layer = 1
	trunk.collision_mask = 0
	add_child(trunk)
	for side in [-1.0, 1.0]:
		var arm := CSGCylinder3D.new()
		arm.radius = 0.22
		arm.height = 1.2
		arm.sides = 6
		arm.material = mat
		arm.position = p + Vector3(side * 0.7, 1.9 + side * 0.3, 0)
		add_child(arm)
		var link := CSGCylinder3D.new()
		link.radius = 0.2
		link.height = 0.5
		link.sides = 6
		link.material = mat
		link.rotation_degrees.z = 90
		link.position = p + Vector3(side * 0.45, 1.4 + side * 0.3, 0)
		add_child(link)


func _deco_box(center: Vector3, size: Vector3, mat: Material) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.size = size
	b.position = center
	b.material = mat
	add_child(b)
	return b


func _room(origin: Vector3, ramp_on_back := false) -> void:
	var w := 9.0
	var hgt := 4.0
	var t := 0.6
	var half := w / 2.0
	_box(origin + Vector3(0, hgt / 2, -half), Vector3(w, hgt, t), stone)
	_box(origin + Vector3(-half, hgt / 2, 0), Vector3(t, hgt, w), stone)
	# Front and right walls have door gaps.
	_box(origin + Vector3(-2.75, hgt / 2, half), Vector3(3.5, hgt, t), stone)
	_box(origin + Vector3(2.75, hgt / 2, half), Vector3(3.5, hgt, t), stone)
	_box(origin + Vector3(half, hgt / 2, -2.75), Vector3(t, hgt, 3.5), stone)
	_box(origin + Vector3(half, hgt / 2, 2.75), Vector3(t, hgt, 3.5), stone)
	# Walkable roof with a collapsed corner over the doorways (drop in or jump out).
	var top := hgt + 0.2
	_box(origin + Vector3(0, top, -1.65), Vector3(w + 0.6, 0.4, 6.3 + 0.3), dark)
	_box(origin + Vector3(-1.65, top, 3.15), Vector3(6.3 + 0.3, 0.4, 3.3), dark)
	# Low parapets on the two sides facing the middle of the map.
	_box(origin + Vector3(-1.6, top + 0.6, half + 0.05), Vector3(6.4, 0.8, 0.4), stone)
	_box(origin + Vector3(half + 0.05, top + 0.6, -0.25), Vector3(0.4, 0.8, 3.5), stone)
	# Outside ramp up to the roof: along the left wall, or along the back wall.
	if ramp_on_back:
		# 1 m further out than before (2026-12-20): the roof's edge hung 1 m over the
		# ramp, so your head hit it near the top and you stopped. Now flush with it.
		_wedge(origin + Vector3(7.0, 0, -7.0), origin + Vector3(-2.0, top + 0.2, -7.0), 2.5, stone)
	else:
		_wedge(origin + Vector3(-6.0, 0, -7.0), origin + Vector3(-6.0, top + 0.2, 2.0), 2.5, stone)
		_box(origin + Vector3(-5.3, top, 3.4), Vector3(1.2, 0.4, 2.8), dark)  # landing joins ramp to roof


func _pickups() -> void:
	var holder := Node3D.new()
	holder.name = "Pickups"
	add_child(holder)
	# Weapon spots: [node name, weapon id or pool, spot, respawn seconds]. A spot with a
	# pool picks a different weapon from it each time it comes back. Power spots
	# respawn every 2 minutes with a countdown on everyone's HUD.
	var power_long := ["rocket", "sniper", "railgun", "sheriff", "minigun", "bouncer"]
	var power_close := ["pan", "flamer", "minigun", "bouncer"]
	var close := ["shotgun", "twinbarrel", "machete"]
	var precise := ["longhorn", "burst", "crossbow", "revolver"]
	var fast := ["smg", "hornet", "burst", "revolver", "harpoon"]
	# The tier and role after each pool: a weapon pack or weapon-lock modifier
	# (Loadout.override) swaps the pool like on every other map (bot test round 3:
	# Desert kept its own lists, so "Snipers Only" still had frying pans here).
	for spec in [["PowerCentre", power_long, Vector3(0, 3, 2.5), 120.0, "power", "any"],
			# Layout pass 1: the sniper left the NW tower (a camp nobody could
			# contest) for the open ground in front of it; the tower keeps a rifle.
			["PowerTower", ["sniper", "railgun", "sheriff"], Vector3(-16, 0, -8), 120.0, "power", "long"],
			["TowerTop", precise, Vector3(-30, 7, -31.5), 30.0, "standard", "long"],
			["PowerTunnel", power_close, Vector3(0, 0, 0), 120.0, "power", "close"],
			["RoomWest", close, Vector3(-24, 0, 16), 30.0, "heavy", "close"],
			["RoomEast", close, Vector3(24, 0, -16), 30.0, "heavy", "close"],
			["RoofWest", precise, Vector3(-24, 4.4, 14), 30.0, "standard", "long"],
			["RoofEast", precise, Vector3(24, 4.4, -18), 30.0, "standard", "long"],
			["FieldNorth", fast, Vector3(-20, 0, -24), 30.0, "standard", "close"],
			["FieldSouth", fast, Vector3(20, 0, 24), 30.0, "standard", "close"],
			["PostWest", fast, Vector3(-28, 2.2, 29), 30.0, "standard", "any"],   # layout fix 2026-12-21: on the watch posts
			["PostEast", fast, Vector3(28, 2.2, -29), 30.0, "standard", "any"]]:
		var p := preload("res://scripts/pickup.gd").new()
		var pool: Array = spec[1]
		var fixed: String = Loadout.fixed_gun(spec[0], spec[4], spec[5])
		if fixed != "":   # Halo style: this spot always holds the same gun (Loadout.MAP_GUNS)
			pool = [fixed]
		elif Loadout.override.has(spec[4]):
			pool = Loadout.pool_for(spec[4], spec[5])
		p.setup(spec[0], pool, spec[3])
		holder.add_child(p)
		p.position = spec[2]
	# Power-ups and grenades: [node name, kind, spot, respawn seconds]. Walk through to take.
	# Grenades: Frag + Sticky only on this map (Loadout.MAP_NADES, Joe 2026-12-20).
	for spec in [["Overshield", "overshield", Vector3(30, 7, 31.5), 120.0],
			["Camo", "camo", Vector3(0, 0, -25), 120.0],
			["SpeedBoost", "speed", Vector3(0, 0, 25), 90.0],
			["DamageBoost", "damage", Vector3(-14, 0, 30), 90.0],   # 2026-12-21: was (-9, 0, -11), pulls fights to the empty +z side
			["StickyWest", "nade_sticky", Vector3(-20, 0, 0), 30.0],
			["StickyEast", "nade_sticky", Vector3(20, 0, 0), 30.0],
			["FragNorthWest", "nade_frag", Vector3(-34, 0, -20), 30.0],
			["FragSouthEast", "nade_frag", Vector3(34, 0, 20), 30.0]]:
		var u := preload("res://scripts/powerup.gd").new()
		u.setup(spec[0], spec[1], spec[3])
		holder.add_child(u)
		u.position = spec[2]


func _spawns() -> void:
	for pos in [Vector3(-34, 0.2, -34), Vector3(34, 0.2, 34), Vector3(-34, 0.2, 34), Vector3(34, 0.2, -34),
			Vector3(0, 0.2, -34), Vector3(0, 0.2, 34), Vector3(-34, 0.2, 0), Vector3(34, 0.2, 0)]:
		var m := Marker3D.new()
		m.position = pos
		m.add_to_group("spawn_points")
		add_child(m)
	# extra spawns for 6 players (tools/spawn_finder)
	for pos in [Vector3(7.0, 0.2, 7.0), Vector3(-15.5, 0.2, -15.5), Vector3(16.0, 0.2, -15.5), Vector3(-15.5, 0.2, 16.0)]:
		var m2 := Marker3D.new()
		m2.position = pos
		m2.add_to_group("spawn_points")
		add_child(m2)


func _box(center: Vector3, size: Vector3, mat: Material) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.size = size
	b.position = center
	b.material = mat
	b.use_collision = true
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	return b


## A walkable slab whose top surface runs from point a to point b.
func _ramp(a: Vector3, b: Vector3, width: float, mat: Material) -> void:
	var d := b - a
	var thick := 0.4
	var r := CSGBox3D.new()
	r.size = Vector3(width, thick, d.length())
	r.material = mat
	r.use_collision = true
	r.collision_layer = 1
	r.collision_mask = 0
	var basis := Basis.looking_at(d.normalized(), Vector3.UP)
	r.transform = Transform3D(basis, (a + b) * 0.5 - basis.y * (thick / 2.0))
	add_child(r)


## A solid ramp (nothing to get stuck under): rises from `low` (on the ground) to `high`.
func _wedge(low: Vector3, high: Vector3, width: float, mat: Material) -> void:
	var flat := Vector3(high.x - low.x, 0, high.z - low.z)
	var length := flat.length()
	var x := flat / length
	var z := x.cross(Vector3.UP)
	var w := CSGPolygon3D.new()
	w.polygon = PackedVector2Array([Vector2(0, -0.05), Vector2(length, -0.05), Vector2(length, high.y - low.y)])
	w.depth = width
	w.material = mat
	w.use_collision = true
	w.collision_layer = 1
	w.collision_mask = 0
	w.transform = Transform3D(Basis(x, Vector3.UP, z), low + z * (width / 2.0))
	add_child(w)


## A squashed low-poly sphere sunk into the ground: about 1 m high, gentle edges.
func _dune(center: Vector3) -> void:
	var c := CSGCombiner3D.new()
	c.use_collision = true
	c.collision_layer = 1
	c.collision_mask = 0
	c.position = center + Vector3(0, -2, 0)
	var sphere := CSGSphere3D.new()
	sphere.radius = 1.0
	sphere.radial_segments = 14
	sphere.rings = 8
	sphere.scale = Vector3(10, 3, 8)
	sphere.material = sand
	c.add_child(sphere)
	add_child(c)

