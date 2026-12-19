extends Node3D
## Jump pads and teleporters. Added under the map on every peer by main.gd when
## the map declares them:
##   const JUMP_PADS := [[from: Vector3, to: Vector3], ...]   # lands you on `to`
##   const TELEPORTERS := [[a: Vector3, b: Vector3], ...]      # two-way pair
## Gravity and jump height never change: a pad just gives you the throw that
## lands you on its target under normal gravity.

const Props := preload("res://scripts/art/prop_models.gd")
const PAD_RADIUS := 1.0
const TELE_RADIUS := 0.9
const PAD_HEIGHT := 2.5      # extra height a pad's arc rises above the higher end
const TELE_COOLDOWN := 1.2
## Where the flat launch plate / floor sits on the models, as a fraction of their height.
const PAD_MODEL_TOP := 1.0
const TELE_MODEL_FLOOR := 0.3

var pads: Array = []         # [from, to, launch velocity]
var teles: Array = []        # [a, b]
var _cool: Dictionary = {}   # player node -> seconds until it can use pads/teleporters again
var _lock: Dictionary = {}   # player node -> the teleporter end they arrived on (not until they step off)


func setup(jump_pads: Array, teleporters: Array) -> void:
	for jp in jump_pads:
		var from: Vector3 = jp[0]
		var to: Vector3 = jp[1]
		pads.append([from, to, launch_velocity(from, to)])
		_build_pad(from, to)
		_nav_link(from, to, false)
	for t in teleporters:
		teles.append([t[0], t[1]])
		_build_tele(t[0], Color(0.55, 0.3, 1.0))
		_build_tele(t[1], Color(0.55, 0.3, 1.0))
		_nav_link(t[0], t[1], true)


## The throw that lands on `to`, peaking PAD_HEIGHT above the higher end.
static func launch_velocity(from: Vector3, to: Vector3) -> Vector3:
	var g: float = 16.0  # player.gd GRAVITY
	var peak := maxf(from.y, to.y) + PAD_HEIGHT
	var up := sqrt(2.0 * g * (peak - from.y))
	var t_up := up / g
	var t_down := sqrt(2.0 * (peak - to.y) / g)
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var v := flat / (t_up + t_down)
	return Vector3(v.x, up, v.z)


## Tell bot pathfinding about the shortcut (one way for pads, both ways for teleporters).
func _nav_link(a: Vector3, b: Vector3, both_ways: bool) -> void:
	var link := NavigationLink3D.new()
	link.bidirectional = both_ways
	link.start_position = a
	link.end_position = b
	link.enter_cost = 2.0
	add_child(link)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 2.0
	return m


func _metal() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.34, 0.38)
	m.metallic = 0.6
	m.roughness = 0.45
	return m


func _sparks(at: Vector3, c: Color, r: float, speed: float) -> void:
	var ps := CPUParticles3D.new()
	ps.amount = 18
	ps.lifetime = 1.0
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ps.emission_ring_axis = Vector3.UP
	ps.emission_ring_radius = r
	ps.emission_ring_inner_radius = r * 0.6
	ps.emission_ring_height = 0.0
	ps.direction = Vector3.UP
	ps.spread = 5.0
	ps.gravity = Vector3.ZERO
	ps.initial_velocity_min = speed * 0.7
	ps.initial_velocity_max = speed
	ps.scale_amount_min = 0.6
	ps.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	var m := _mat(c)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	ps.mesh = q
	ps.position = at + Vector3.UP * 0.2
	add_child(ps)


var _spin: Array = []    # nodes that turn slowly
var _pulse: Array = []   # [material, base energy]
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	for n in _spin:
		n.rotation.y += delta * 1.5
	for p in _pulse:
		(p[0] as StandardMaterial3D).emission_energy_multiplier = p[1] * (0.75 + 0.25 * sin(_t * 4.0))


func _build_pad(at: Vector3, to: Vector3) -> void:
	# A squat metal housing with a glowing launch plate and chevrons pointing the way.
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PAD_RADIUS + 0.15
	cyl.bottom_radius = PAD_RADIUS + 0.3
	cyl.height = 0.18
	cyl.radial_segments = 16
	base.mesh = cyl
	base.material_override = _metal()
	base.position = at + Vector3.UP * 0.09
	var lift := 0.0   # how far the model raises the glowing plate
	var model := Props.fitted("pad_jump", (PAD_RADIUS + 0.3) * 2.0, false, true, 0.3)
	if model:
		model.position = at
		add_child(model)
		base.free()
		lift = PAD_MODEL_TOP * Props.height(model) - 0.17
	else:
		add_child(base)
	var plate := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = PAD_RADIUS - 0.05
	pc.bottom_radius = PAD_RADIUS - 0.05
	pc.height = 0.04
	pc.radial_segments = 16
	plate.mesh = pc
	var pm_plate := _mat(Color(0.2, 1.0, 0.5))
	plate.material_override = pm_plate
	_pulse.append([pm_plate, 2.0])
	plate.position = at + Vector3.UP * (0.19 + lift)
	add_child(plate)
	var flat := Vector3(to.x - at.x, 0, to.z - at.z)
	var yaw := atan2(-flat.x, -flat.z) if flat.length() > 0.1 else 0.0
	for i in 3:
		var arrow := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.6, 0.3, 0.04)
		arrow.mesh = pm
		arrow.material_override = _mat(Color(1, 1, 0.85))
		arrow.rotation = Vector3(-PI / 2.0, yaw, 0)
		arrow.position = at + Vector3.UP * (0.23 + lift) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.35 - i * 0.35)
		add_child(arrow)
	_sparks(at, Color(0.5, 1.0, 0.7), PAD_RADIUS * 0.8, 2.5)
	var light := OmniLight3D.new()
	light.light_color = Color(0.2, 1.0, 0.5)
	light.omni_range = 3.0
	light.position = at + Vector3.UP * 0.8
	add_child(light)


func _build_tele(at: Vector3, c: Color) -> void:
	# A metal plinth, a glowing ring that slowly turns, a soft light column and drifting motes.
	var base := MeshInstance3D.new()
	var cyl0 := CylinderMesh.new()
	cyl0.top_radius = TELE_RADIUS + 0.25
	cyl0.bottom_radius = TELE_RADIUS + 0.4
	cyl0.height = 0.15
	cyl0.radial_segments = 20
	base.mesh = cyl0
	base.material_override = _metal()
	base.position = at + Vector3.UP * 0.075
	var lift := 0.0
	var model := Props.fitted("pad_tele", (TELE_RADIUS + 0.4) * 2.0, false, true, 1.0)
	if model:
		model.position = at
		add_child(model)
		base.free()
		lift = TELE_MODEL_FLOOR * Props.height(model) - 0.15
	else:
		add_child(base)
	var spinner := Node3D.new()
	spinner.position = at + Vector3.UP * (0.18 + lift)
	add_child(spinner)
	_spin.append(spinner)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = TELE_RADIUS
	torus.outer_radius = TELE_RADIUS + 0.12
	ring.mesh = torus
	var rm := _mat(c)
	ring.material_override = rm
	_pulse.append([rm, 2.0])
	spinner.add_child(ring)
	for i in 4:   # little studs on the ring so you can see it turn
		var stud := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.12, 0.1, 0.25)
		stud.mesh = bx
		stud.material_override = _mat(Color(1, 0.9, 1))
		var ang := i * PI / 2.0
		stud.position = Vector3(sin(ang), 0.05, cos(ang)) * (TELE_RADIUS + 0.06)
		stud.rotation.y = ang
		spinner.add_child(stud)
	var glow := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TELE_RADIUS * 0.8
	cyl.bottom_radius = TELE_RADIUS
	cyl.height = 2.2
	glow.mesh = cyl
	var m := _mat(c)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c, 0.14)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.material_override = m
	glow.position = at + Vector3.UP * 1.25
	add_child(glow)
	_sparks(at, c.lightened(0.4), TELE_RADIUS * 0.9, 1.2)
	var light := OmniLight3D.new()
	light.light_color = c
	light.omni_range = 3.5
	light.position = at + Vector3.UP * 1.0
	add_child(light)


## Each computer moves its own players (and the host its bots), so each checks its own.
func _physics_process(delta: float) -> void:
	for p in _cool.keys():
		if not is_instance_valid(p):
			_cool.erase(p)
		else:
			_cool[p] = float(_cool[p]) - delta
			if _cool[p] <= 0.0:
				_cool.erase(p)
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_multiplayer_authority() or not p.alive or _cool.has(p):
			continue
		var at: Vector3 = p.global_position
		if _lock.has(p) and not _near(at, _lock[p], TELE_RADIUS + 0.3, 1.2):
			_lock.erase(p)
		for pad in pads:
			if _near(at, pad[0], PAD_RADIUS, 0.6):
				p.velocity = pad[2]
				p.global_position.y += 0.1  # off the floor so the throw isn't eaten
				_cool[p] = 0.5
				p.used_launcher("pad")
				break
		if _cool.has(p):
			continue
		for t in teles:
			for end in [0, 1]:
				if _near(at, t[end], TELE_RADIUS, 1.0) and not (_lock.has(p) and _lock[p] == t[end]):
					var dest: Vector3 = t[1 - end]
					_lock[p] = dest
					p.global_position = dest + Vector3.UP * 0.1
					p.velocity = Vector3.ZERO
					_cool[p] = TELE_COOLDOWN
					p.used_launcher("teleport")
					break
			if _cool.has(p):
				break


func _near(a: Vector3, b: Vector3, r: float, up: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < r and a.y - b.y > -0.3 and a.y - b.y < up
