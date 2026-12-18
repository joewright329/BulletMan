extends Node3D
## Jump pads and teleporters. Added under the map on every peer by main.gd when
## the map declares them:
##   const JUMP_PADS := [[from: Vector3, to: Vector3], ...]   # lands you on `to`
##   const TELEPORTERS := [[a: Vector3, b: Vector3], ...]      # two-way pair
## Gravity and jump height never change: a pad just gives you the throw that
## lands you on its target under normal gravity.

const PAD_RADIUS := 1.0
const TELE_RADIUS := 0.9
const PAD_HEIGHT := 2.5      # extra height a pad's arc rises above the higher end
const TELE_COOLDOWN := 1.2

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


func _build_pad(at: Vector3, to: Vector3) -> void:
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PAD_RADIUS
	cyl.bottom_radius = PAD_RADIUS + 0.1
	cyl.height = 0.15
	disc.mesh = cyl
	disc.material_override = _mat(Color(0.2, 1.0, 0.5))
	disc.position = at + Vector3.UP * 0.075
	add_child(disc)
	# An arrow pointing where it throws you.
	var arrow := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.7, 0.6, 0.05)
	arrow.mesh = pm
	arrow.material_override = _mat(Color(1, 1, 1))
	arrow.position = at + Vector3.UP * 0.2
	arrow.rotation.x = -PI / 2.0
	var flat := Vector3(to.x - at.x, 0, to.z - at.z)
	if flat.length() > 0.1:
		arrow.rotation.y = atan2(-flat.x, -flat.z)
	add_child(arrow)
	var light := OmniLight3D.new()
	light.light_color = Color(0.2, 1.0, 0.5)
	light.omni_range = 3.0
	light.position = at + Vector3.UP * 0.8
	add_child(light)


func _build_tele(at: Vector3, c: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = TELE_RADIUS
	torus.outer_radius = TELE_RADIUS + 0.15
	ring.mesh = torus
	ring.material_override = _mat(c)
	ring.position = at + Vector3.UP * 0.1
	add_child(ring)
	var glow := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TELE_RADIUS
	cyl.bottom_radius = TELE_RADIUS
	cyl.height = 2.2
	glow.mesh = cyl
	var m := _mat(c)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c, 0.18)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = m
	glow.position = at + Vector3.UP * 1.1
	add_child(glow)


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
