extends Node3D
## Desert pilot (Joe, 2026-12-18): life and story on top of the layout.
## Movement: vultures circling, tumbleweeds, drifting dust, flapping cloth.
## Story ("happy but unsettling"): a picnic laid for nine with nobody there,
## a still-warm campfire, a cheerful mural, wanted posters, and a bus stop
## for Hitari-san's route in the middle of nowhere. Looks only: nothing here
## blocks movement or bullets except the small solid props noted.

const PT := preload("res://scripts/art/pixel_tex.gd")

var _birds: Array = []      # [Node3D, radius, speed, phase, height]
var _weeds: Array = []      # [Node3D, start, dir, speed, phase]
var _sway: Array = []       # [Node3D, base rotation x, speed, phase]
var _fire_light: OmniLight3D


func _ready() -> void:
	_vultures()
	_tumbleweeds()
	_dust()
	_picnic(Vector3(33, 0, -6))
	_campfire(Vector3(-14, 0, -31))
	_bus_stop(Vector3(-37.2, 0, -8))
	_mural()
	_posters()


## Called by the desert with its awning and banner nodes so they flap.
func add_sway(n: Node3D, speed := 1.6) -> void:
	_sway.append([n, n.rotation.x, speed, randf() * TAU])


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for b in _birds:
		var a: float = b[3] + t * b[2]
		var n: Node3D = b[0]
		n.position = Vector3(cos(a) * b[1], b[4] + sin(a * 0.7) * 1.5, sin(a) * b[1])
		n.rotation.y = -a
		n.rotation.z = 0.25
		var flap := sin(t * 3.0 + b[3]) * 0.25
		n.get_child(1).rotation.x = flap
		n.get_child(2).rotation.x = -flap
	for w in _weeds:
		var n: Node3D = w[0]
		var d: float = fposmod(t * w[3] + w[4], 90.0) - 45.0
		n.position = w[1] + w[2] * d + Vector3(0, 0.45 + absf(sin(t * 2.2 + w[4])) * 0.35, 0)
		n.rotation.z = -d * 1.4
	for s in _sway:
		var n: Node3D = s[0]
		n.rotation.x = s[1] + sin(t * s[2] + s[3]) * 0.06 + sin(t * s[2] * 2.7) * 0.025
	if _fire_light:
		_fire_light.light_energy = 1.4 + sin(t * 13.0) * 0.25 + sin(t * 7.3) * 0.2


func _mat(col: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.8
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m


func _deco(p: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	p.add_child(mi)
	return mi


func _bx(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cyl(r_top: float, r_bot: float, h: float, sides := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	return c


func _label(text: String, pos: Vector3, yaw: float, size := 0.02, col := Color.WHITE, outline := Color.BLACK) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.position = pos
	l.rotation.y = yaw
	l.modulate = col
	l.outline_modulate = outline
	l.outline_size = 6
	l.font_size = 48
	l.double_sided = false
	add_child(l)
	return l


# ---------------------------------------------------------------- movement

func _vultures() -> void:
	var feather := _mat(Color("2a2420"))
	var head := _mat(Color("c87a6a"))
	for i in 3:
		var b := Node3D.new()
		add_child(b)
		_deco(b, _bx(Vector3(0.25, 0.2, 0.9)), Vector3.ZERO, feather)
		for s in [-1.0, 1.0]:
			var wing := Node3D.new()
			wing.position = Vector3(s * 0.1, 0.05, 0)
			b.add_child(wing)
			_deco(wing, _bx(Vector3(1.6, 0.04, 0.5)), Vector3(s * 0.85, 0, 0), feather)
		_deco(b, _bx(Vector3(0.12, 0.12, 0.2)), Vector3(0, 0.05, -0.5), head)
		_birds.append([b, 18.0 + i * 7.0, 0.12 + i * 0.03, i * 2.1, 26.0 + i * 4.0])


func _tumbleweeds() -> void:
	var dry := _mat(Color("8a6a3a"))
	dry.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dry.albedo_color.a = 0.85
	for i in 3:
		var n := Node3D.new()
		add_child(n)
		for k in 3:
			var s := SphereMesh.new()
			s.radius = 0.45 - k * 0.06
			s.height = s.radius * 2.0
			s.radial_segments = 6
			s.rings = 4
			_deco(n, s, Vector3.ZERO, dry, Vector3(k * 0.7, k * 1.1, 0))
		var start := Vector3(0, 0, [-26.0, 9.0, 29.0][i])
		_weeds.append([n, start, Vector3(1, 0, 0.15 * (i - 1)).normalized(), 2.2 + i * 0.6, i * 31.0])


func _dust() -> void:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(40, 1.5, 40)
	p.position = Vector3(0, 1.5, 0)
	p.direction = Vector3(1, 0.1, 0.3)
	p.spread = 25.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.72, 0.52, 0.18)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.mesh = q
	p.scale_amount_min = 0.6
	p.scale_amount_max = 2.2
	add_child(p)


# ---------------------------------------------------------------- story

## A picnic laid for nine, perfectly neat, cake candles still lit. Nobody here.
func _picnic(c: Vector3) -> void:
	var h := Node3D.new()
	h.position = c
	h.rotation.y = 0.3
	add_child(h)
	var cloth := PT.material(PT.planks([Color("d84a4a"), Color("f2ece0")], Color("b03a3a"), 401), 0.5)
	_deco(h, _bx(Vector3(3.4, 0.02, 2.6)), Vector3(0, 0.01, 0), cloth)
	var plate := _mat(Color("f4f4f0"))
	for i in 9:
		var a := TAU * i / 9.0
		_deco(h, _cyl(0.16, 0.14, 0.02, 12), Vector3(cos(a) * 1.1, 0.03, sin(a) * 0.85), plate)
		_deco(h, _cyl(0.04, 0.035, 0.1, 8), Vector3(cos(a) * 1.35, 0.07, sin(a) * 1.05), _mat(Color("8ad0e8")))
	_deco(h, _cyl(0.28, 0.3, 0.22, 16), Vector3(0, 0.12, 0), _mat(Color("f0c8d8")))
	_deco(h, _cyl(0.29, 0.29, 0.03, 16), Vector3(0, 0.24, 0), _mat(Color("ff8ab0")))
	for i in 9:
		var a := TAU * i / 9.0
		_deco(h, _cyl(0.012, 0.012, 0.08, 4), Vector3(cos(a) * 0.18, 0.3, sin(a) * 0.18), _mat(Color("6ac0ff")))
		_deco(h, _bx(Vector3(0.02, 0.03, 0.02)), Vector3(cos(a) * 0.18, 0.355, sin(a) * 0.18), _mat(Color(1.0, 0.75, 0.3), 4.0))
	_label("HAPPY BIRTHDAY!", c + Vector3(0, 0.03, 1.15).rotated(Vector3.UP, 0.3), 0.3, 0.005, Color("ff6a9a"), Color(1, 1, 1)).rotation.x = -PI / 2.0
	var l := OmniLight3D.new()
	l.position = c + Vector3(0, 0.5, 0)
	l.light_color = Color(1.0, 0.75, 0.4)
	l.light_energy = 0.4
	l.omni_range = 2.0
	add_child(l)


## A campfire that is still smoking: someone was here a moment ago.
func _campfire(c: Vector3) -> void:
	var rock := _mat(Color("6a5a4a"))
	for i in 8:
		var a := TAU * i / 8.0
		var s := SphereMesh.new()
		s.radius = 0.22
		s.height = 0.3
		s.radial_segments = 6
		s.rings = 3
		_deco(self, s, c + Vector3(cos(a) * 0.7, 0.1, sin(a) * 0.7), rock)
	for i in 3:
		_deco(self, _cyl(0.07, 0.07, 1.0, 6), c + Vector3(0, 0.12, 0), _mat(Color("3a2a1a")), Vector3(PI / 2.0, i * PI / 3.0, 0))
	_deco(self, _cyl(0.35, 0.45, 0.06, 8), c + Vector3(0, 0.05, 0), _mat(Color(1.0, 0.35, 0.1), 3.0))
	_fire_light = OmniLight3D.new()
	_fire_light.position = c + Vector3(0, 0.6, 0)
	_fire_light.light_color = Color(1.0, 0.5, 0.2)
	_fire_light.omni_range = 6.0
	add_child(_fire_light)
	var smoke := CPUParticles3D.new()
	smoke.position = c + Vector3(0, 0.3, 0)
	smoke.amount = 16
	smoke.lifetime = 4.0
	smoke.preprocess = 4.0
	smoke.direction = Vector3(0.2, 1, 0)
	smoke.spread = 10.0
	smoke.gravity = Vector3(0.3, 0.4, 0)
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.0
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.8, 0.8)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.52, 0.5, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	smoke.mesh = q
	add_child(smoke)
	# a single camping chair facing away from the fire, toward you
	var chair := _mat(Color("2a6a9a"))
	_deco(self, _bx(Vector3(0.6, 0.05, 0.55)), c + Vector3(1.6, 0.45, 0.6), chair)
	_deco(self, _bx(Vector3(0.6, 0.6, 0.05)), c + Vector3(1.6, 0.75, 0.35), chair)


## Route 9 bus stop. There are no roads here.
func _bus_stop(c: Vector3) -> void:
	var pole := _mat(Color("c8ccd0"))
	_deco(self, _cyl(0.05, 0.05, 2.8, 8), c + Vector3(0, 1.4, 0), pole)
	var sign := _deco(self, _cyl(0.38, 0.38, 0.05, 20), c + Vector3(0, 2.6, 0), _mat(Color("2a6ad0")), Vector3(0, 0, PI / 2.0))
	_label("BUS\nROUTE 9", c + Vector3(0.04, 2.6, 0), PI / 2.0, 0.008, Color.WHITE, Color("1a3a80"))
	_deco(self, _bx(Vector3(0.04, 0.7, 0.5)), c + Vector3(0.05, 1.6, 0), _mat(Color("f0f0e8")))
	_label("NEXT BUS:\nVERY SOON\n\nPlease have\nyour ticket ready :)", c + Vector3(0.08, 1.6, 0), PI / 2.0, 0.0035, Color("202020"), Color(1, 1, 1, 0))
	var bench := _mat(Color("7a5a3a"))
	_deco(self, _bx(Vector3(0.45, 0.06, 1.6)), c + Vector3(0.6, 0.45, 1.3), bench)
	for z in [0.65, 1.95]:
		_deco(self, _bx(Vector3(0.4, 0.45, 0.06)), c + Vector3(0.6, 0.22, z), _mat(Color("4a4a4a")))


## A sunny "HAVE A NICE DAY" mural on the central ruin. The sun's smile is too wide.
func _mural() -> void:
	var z := 11.18   # the west room's back wall, facing north
	var ox := -24.0
	_deco(self, _cyl(0.9, 0.9, 0.02, 20), Vector3(ox - 2.5, 1.7, z), _mat(Color("ffd040"), 0.3), Vector3(PI / 2.0, 0, 0))
	for i in 10:
		var a := TAU * i / 10.0
		_deco(self, _bx(Vector3(0.12, 0.45, 0.02)), Vector3(ox - 2.5 + cos(a) * 1.25, 1.7 + sin(a) * 1.25, z), _mat(Color("ffb020"), 0.2), Vector3(0, 0, a - PI / 2.0))
	_label("•  •", Vector3(ox - 2.5, 1.95, z - 0.02), PI, 0.012, Color("201810"), Color(0, 0, 0, 0))
	var ink := _mat(Color("201810"))
	for i in 11:  # a grin that's a little too wide
		var a := deg_to_rad(195.0 + i * 15.0)
		_deco(self, _bx(Vector3(0.14, 0.07, 0.02)), Vector3(ox - 2.5 + cos(a) * 0.62, 1.68 + sin(a) * 0.45, z - 0.02), ink, Vector3(0, 0, a + PI / 2.0))
	_label("HAVE A NICE DAY", Vector3(ox + 1.6, 1.9, z - 0.02), PI, 0.012, Color("ff5a3a"), Color("fff0c0"))
	_label("(you will)", Vector3(ox + 1.6, 1.4, z - 0.02), PI, 0.006, Color("ff5a3a"), Color(0, 0, 0, 0))


## Wanted posters nailed up around the ruins.
func _posters() -> void:
	var paper := _mat(Color("e8dcb8"))
	var spots := [[Vector3(-26.96, 2.2, -28.6), PI / 2.0], [Vector3(26.96, 2.2, 28.6), -PI / 2.0], [Vector3(-19.16, 2.0, 12.6), PI / 2.0]]
	var lines := ["WANTED\nfor being\nTOO HAPPY", "LOST\nhave you seen\nmy smile?", "WANTED\nREWARD:\na hug"]
	for i in spots.size():
		var p: Vector3 = spots[i][0]
		var yaw: float = spots[i][1]
		var mi := _deco(self, _bx(Vector3(0.9, 1.2, 0.03)), p, paper, Vector3(0, yaw, randf_range(-0.08, 0.08)))
		mi.rotation_order = EULER_ORDER_YXZ
		_label(lines[i], p + Vector3(0, 0, 0.03).rotated(Vector3.UP, yaw), yaw, 0.007, Color("3a2010"), Color(0, 0, 0, 0)).rotation.z = mi.rotation.z
