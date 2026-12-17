extends Node3D
## Grey-box Desert map, built in code so it is easy to tweak.
## Layout: a raised central ruin (rocket launcher on top), two sniper towers in
## opposite corners, two ruined rooms holding shotguns, and scattered cover.

const SIZE := 80.0

var sand: StandardMaterial3D
var stone: StandardMaterial3D
var dark: StandardMaterial3D
var accent: StandardMaterial3D


func _ready() -> void:
	sand = _mat(Color(0.86, 0.72, 0.5))
	stone = _mat(Color(0.74, 0.6, 0.44))
	dark = _mat(Color(0.55, 0.43, 0.32))
	accent = _mat(Color(0.75, 0.35, 0.2))
	_environment()
	_layout()
	_pickups()
	_spawns()


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.52, 0.82)
	sky_mat.sky_horizon_color = Color(0.95, 0.8, 0.6)
	sky_mat.ground_horizon_color = Color(0.9, 0.75, 0.55)
	sky_mat.ground_bottom_color = Color(0.6, 0.48, 0.35)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.93, 0.8, 0.62)
	env.fog_density = 0.004
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.tonemap_white = 1.6
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)


func _layout() -> void:
	var h := SIZE / 2.0
	# Ground and boundary walls.
	_box(Vector3(0, -1, 0), Vector3(SIZE, 2, SIZE), sand)
	# 14 m tall so nobody can jump out from the 7 m sniper towers.
	_box(Vector3(0, 7, -h), Vector3(SIZE, 14, 1), dark)
	_box(Vector3(0, 7, h), Vector3(SIZE, 14, 1), dark)
	_box(Vector3(-h, 7, 0), Vector3(1, 14, SIZE), dark)
	_box(Vector3(h, 7, 0), Vector3(1, 14, SIZE), dark)

	# Central ruin: platform 3 m up, ramps north and south, low parapets.
	_box(Vector3(0, 1.5, 0), Vector3(12, 3, 12), stone)
	_ramp(Vector3(0, -0.05, -15.3), Vector3(0, 3, -6), 3.5, stone)
	_ramp(Vector3(0, -0.05, 15.3), Vector3(0, 3, 6), 3.5, stone)
	_box(Vector3(-5.5, 3.6, 0), Vector3(1, 1.2, 6), dark)
	_box(Vector3(5.5, 3.6, 0), Vector3(1, 1.2, 6), dark)
	_box(Vector3(0, 5.5, 0), Vector3(1.5, 5, 1.5), accent)   # broken obelisk, blocks the straight line

	# Sniper towers in opposite corners, reached by long ramps.
	_box(Vector3(-30, 3.5, -30), Vector3(6, 7, 6), stone)
	_ramp(Vector3(-30, -0.05, -12.7), Vector3(-30, 7, -27), 3, stone)
	_box(Vector3(-27.3, 7.6, -30.5), Vector3(0.6, 1.2, 5), dark)  # cover on the side facing the middle
	_box(Vector3(30, 3.5, 30), Vector3(6, 7, 6), stone)
	_ramp(Vector3(30, -0.05, 12.7), Vector3(30, 7, 27), 3, stone)
	_box(Vector3(27.3, 7.6, 30.5), Vector3(0.6, 1.2, 5), dark)

	# Two ruined rooms (shotguns inside), each with two doorways.
	_room(Vector3(-24, 0, 16))
	_room(Vector3(24, 0, -16))

	# Pillars and low walls for cover.
	for p in [Vector3(-12, 0, -8), Vector3(12, 0, 8), Vector3(-14, 0, 24), Vector3(14, 0, -24),
			Vector3(-26, 0, -6), Vector3(26, 0, 6), Vector3(4, 0, -28), Vector3(-4, 0, 28)]:
		_box(p + Vector3(0, 2.2, 0), Vector3(1.6, 4.4, 1.6), stone)
	for w in [[Vector3(-8, 0, 18), 0.0], [Vector3(8, 0, -18), 0.0], [Vector3(-18, 0, -18), 90.0],
			[Vector3(18, 0, 18), 90.0], [Vector3(-34, 0, 4), 90.0], [Vector3(34, 0, -4), 90.0],
			[Vector3(16, 0, -6), 45.0], [Vector3(-16, 0, 6), 45.0]]:
		var b := _box(w[0] + Vector3(0, 0.6, 0), Vector3(5, 1.2, 0.7), dark)
		b.rotation_degrees.y = w[1]

	# Dunes: low, gentle mounds you can walk over.
	_dune(Vector3(-20, 0, 32))
	_dune(Vector3(20, 0, -32))


func _room(origin: Vector3) -> void:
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
	# Half-collapsed roof.
	_box(origin + Vector3(-1.5, hgt + 0.2, -1.5), Vector3(6, 0.4, 6), dark)


func _pickups() -> void:
	var holder := Node3D.new()
	holder.name = "Pickups"
	add_child(holder)
	# Weapons: [node name, weapon id, spot, respawn seconds]. Power weapons (rocket,
	# sniper) respawn every 2 minutes with a countdown on everyone's HUD.
	for spec in [["Rocket", "rocket", Vector3(0, 3, 2.5), 120.0],
			["Sniper", "sniper", Vector3(-30, 7, -31.5), 120.0],
			["ShotgunWest", "shotgun", Vector3(-24, 0, 16), 25.0],
			["ShotgunEast", "shotgun", Vector3(24, 0, -16), 25.0]]:
		var p := preload("res://scripts/pickup.gd").new()
		p.setup(spec[0], spec[1], spec[3])
		holder.add_child(p)
		p.position = spec[2]
	# Power-ups: [node name, kind, spot, respawn seconds]. Walk through to take.
	for spec in [["Overshield", "overshield", Vector3(30, 7, 31.5), 120.0],
			["Camo", "camo", Vector3(0, 0, -25), 120.0],
			["SpeedBoost", "speed", Vector3(0, 0, 25), 90.0],
			["DamageBoost", "damage", Vector3(-9, 0, -11), 90.0]]:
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


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m
