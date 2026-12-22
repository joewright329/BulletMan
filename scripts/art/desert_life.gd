extends Node3D
## Desert pilot (Joe, 2026-12-18): life and story on top of the layout.
## Movement: vultures circling, tumbleweeds, drifting dust, flapping cloth.
## Story: an abandoned army post in old ruins (Joe 2026-12-18: no mural, no picnic),
## a still-warm campfire, and a train platform
## for Hitari-san's Line 9 in the middle of nowhere, with no track. Looks only: nothing here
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
	_campfire(Vector3(-14, 0, -31))
	_train_stop(Vector3(-37.2, 0, -8))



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


# ---------------------------------------------------------------- movement

func _vultures() -> void:
	var feather := _mat(Color("2a2420"))
	feather.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := CapsuleMesh.new()
	body.radius = 0.13
	body.height = 0.95
	body.radial_segments = 8
	body.rings = 2
	var wings := {-1.0: _wing(-1.0), 1.0: _wing(1.0)}
	var head := _mat(Color("c87a6a"))
	for i in 3:
		var b := Node3D.new()
		add_child(b)
		_deco(b, body, Vector3.ZERO, feather, Vector3(PI / 2.0, 0, 0))
		for s in [-1.0, 1.0]:
			var wing := Node3D.new()
			wing.position = Vector3(s * 0.1, 0.05, 0)
			b.add_child(wing)
			_deco(wing, wings[s], Vector3.ZERO, feather)
		_deco(b, _bx(Vector3(0.12, 0.12, 0.2)), Vector3(0, 0.05, -0.5), head)
		_birds.append([b, 18.0 + i * 7.0, 0.12 + i * 0.03, i * 2.1, 26.0 + i * 4.0])


func _tumbleweeds() -> void:
	# A tangle of dry stems (graphics swarm, 2026-12-22): one mesh shared by all three.
	var dry := _mat(Color(0.44, 0.31, 0.17))
	dry.cull_mode = BaseMaterial3D.CULL_DISABLED
	dry.vertex_color_use_as_albedo = true
	var tangle := _tangle()
	for i in 3:
		var n := Node3D.new()
		add_child(n)
		_deco(n, tangle, Vector3.ZERO, dry, Vector3(i * 1.3, i * 0.7, 0)).scale = Vector3.ONE * (1.0 - i * 0.1)
		var start := Vector3(0, 0, [-26.0, 9.0, 29.0][i])
		_weeds.append([n, start, Vector3(1, 0, 0.15 * (i - 1)).normalized(), 2.2 + i * 0.6, i * 31.0])


## Bent stems wound round a ball, thicker in the middle of the plant.
func _tangle() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 64:
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		var r := rng.randf_range(0.22, 0.44)
		var arc := rng.randf_range(1.6, 3.4)
		var w := rng.randf_range(0.010, 0.020)
		var tone := rng.randf_range(0.55, 1.25)
		var off := Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06))
		for k in 7:
			for q in [[0, -1], [1, -1], [1, 1], [0, -1], [1, 1], [0, 1]]:
				var t: float = (k + q[0]) / 7.0
				var o := Vector3(cos(t * arc), 0, sin(t * arc))
				var rr := r * (1.0 + 0.10 * sin(t * 9.0 + i))
				st.set_normal((b * o).normalized())
				st.set_color(Color(tone, tone, tone))
				st.add_vertex(b * (o * rr + Vector3(0, q[1] * w * (1.0 - 0.6 * t), 0)) + off)
	return st.commit()


## A bird's wing seen from below: broad, swept, with spread finger feathers. Root at x = 0.
func _wing(s: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var lead := [Vector3(0, 0, -0.22), Vector3(0.55, 0.06, -0.36), Vector3(1.15, 0.10, -0.24)]
	var trail := [Vector3(0, 0, 0.30), Vector3(0.55, 0.05, 0.26), Vector3(1.15, 0.09, 0.18)]
	var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		for p in [a, b, c]:
			st.add_vertex(p * Vector3(s, 1, 1))
	for i in 2:
		tri.call(lead[i], lead[i + 1], trail[i + 1])
		tri.call(lead[i], trail[i + 1], trail[i])
	for i in 5:
		var z0 := lerpf(-0.24, 0.10, i / 4.0)
		var tip := Vector3(1.72 - i * 0.09, 0.20 - i * 0.02, -0.34 + i * 0.17)
		tri.call(Vector3(1.12, 0.10, z0), tip, Vector3(1.12, 0.09, z0 + 0.085))
	return st.commit()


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
	# Soft round puffs, not squares (map upgrade 2026-12-18).
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	m.albedo_texture = gt
	q.material = m
	p.mesh = q
	p.scale_amount_min = 0.6
	p.scale_amount_max = 2.2
	add_child(p)


# ---------------------------------------------------------------- story


## A campfire that is still smoking: someone was here a moment ago.
func _campfire(c: Vector3) -> void:
	add_child(preload("res://scripts/art/campfire.gd").make(c))
	_fire_light = OmniLight3D.new()
	_fire_light.position = c + Vector3(0, 0.6, 0)
	_fire_light.light_color = Color(1.0, 0.5, 0.2)
	_fire_light.omni_range = 6.0
	add_child(_fire_light)
	var smoke := CPUParticles3D.new()
	smoke.position = c + Vector3(0, 0.95, 0)   # off the top of the flame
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
	# Soft round puffs, not squares (map upgrade 2026-12-18).
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	m.albedo_texture = gt
	q.material = m
	smoke.mesh = q
	add_child(smoke)


## Hitari-san's Line 9 train platform (scripts/art/train_stop.gd). There are no
## tracks here, or roads, or anything.
func _train_stop(c: Vector3) -> void:
	add_child(preload("res://scripts/art/train_stop.gd").make(c, 0.0))


