extends Node3D
## Moving set pieces (quality plan step 26, 2026-12-21, 0 credits): something big going
## about its business beyond the walls, so the map feels like part of a world.
##   Orbital Station  a supply ship flies in, docks off a pod window for a while with
##                    its lights blinking, then pulls away; north and south take turns
##   Sunken Base      a submarine cruises round the base with its searchlight on
##   Sunny Lagoon     a flock of gulls sweeps low over the beach every so often
## Built from code (boxes, cylinders, the base's own sub model, the map's gull model),
## looks only, no collision, no shadows from lamps. Every computer runs its own copy on
## the match clock, so they agree closely enough. Skipped headless; --no-set-pieces.

const Props := preload("res://scripts/art/props.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const MapLife := preload("res://scripts/art/map_life.gd")

const SHIP_CYCLE := 110.0     # seconds for one ship visit (fly in, dock, leave, gone)
const SUB_LAP := 150.0        # seconds for the submarine to circle the base
const GULL_EVERY := 38.0      # seconds between gull sweeps

var map_id := ""
var _t := 0.0
var _ships: Array = []        # {node, dock, from, to, offset, blink: [materials], lights: [OmniLight3D]}
var _sub: Node3D
var _gulls: Array = []        # [Node3D, lateral offset, height offset, phase]
var _gull_maker: Node3D
var _sweep_from := Vector3.ZERO
var _sweep_to := Vector3.ZERO


static func attach(map: Node3D, id: String) -> void:
	if not id in ["space", "underwater", "beach"] or DisplayServer.get_name() == "headless" or "--no-set-pieces" in OS.get_cmdline_user_args():
		return
	var n: Node3D = load("res://scripts/art/set_pieces.gd").new()
	n.name = "SetPieces"
	n.map_id = id
	map.add_child(n)


func _ready() -> void:
	match map_id:
		"space":
			# docks off the north and south pod windows (pods reach z = ±26), clear of the
			# wreck at (22, 2, -36) and the big dish at (4, -9, -36)
			_ships.append(_ship(Vector3(-9, 6.5, -44), Vector3(-170, 34, -120), Vector3(170, 46, -95), 0.0, 1.0))
			_ships.append(_ship(Vector3(9, 6.5, 44), Vector3(170, 34, 120), Vector3(-170, 46, 95), SHIP_CYCLE * 0.5, -1.0))
		"underwater":
			_sub = _submarine()
		"beach":
			_gull_flock()
	# start part-way through, so the first look round already shows something
	_t = 18.0


func _process(delta: float) -> void:
	_t += delta
	for s in _ships:
		_fly_ship(s)
	if _sub:
		_sail_sub()
	if not _gulls.is_empty():
		_sweep_gulls()


# ---------------------------------------------------------------- supply ship

func _ship(dock: Vector3, from: Vector3, to: Vector3, offset: float, facing: float) -> Dictionary:
	var root := Node3D.new()
	root.name = "SupplyShip"
	add_child(root)
	var hull := _plated("hull", Color(0.75, 0.76, 0.78))
	var dark := _plated("dark", Color(0.5, 0.52, 0.55))
	var stripe := _mat(null, Color(0.85, 0.55, 0.12))
	var shape := Node3D.new()
	root.add_child(shape)
	# body: a long blocky freighter, nose towards -Z
	_box(shape, Vector3(0, 0, 0), Vector3(5.0, 3.2, 16.0), hull)
	_box(shape, Vector3(0, 0.6, -9.0), Vector3(3.6, 2.0, 3.0), hull)             # cockpit block
	_box(shape, Vector3(0, 1.05, -10.3), Vector3(2.6, 0.7, 0.4), _glow(Color(0.55, 0.8, 1.0), 2.0))   # cockpit glass
	_box(shape, Vector3(0, 1.9, 1.0), Vector3(2.2, 0.8, 9.0), dark)               # spine
	for sx: float in [-1.0, 1.0]:
		for k in 3:   # cargo pods along both flanks
			_box(shape, Vector3(sx * 3.4, -0.3, -4.0 + k * 4.2), Vector3(1.8, 2.2, 3.6), hull if k != 1 else dark)
			_box(shape, Vector3(sx * 4.32, -0.3, -4.0 + k * 4.2), Vector3(0.05, 0.4, 3.0), stripe)
		_box(shape, Vector3(sx * 4.5, 0.2, 6.5), Vector3(4.0, 0.3, 2.4), dark)      # stub wings
		_cyl(shape, Vector3(sx * 1.6, -0.2, 8.6), 0.9, 2.2, dark)                    # engines
		_cyl(shape, Vector3(sx * 1.6, -0.2, 9.75), 0.7, 0.1, _glow(Color(0.45, 0.7, 1.0), 4.0))
	var blink: Array = []
	var lights: Array = []
	for spec in [[Vector3(-6.4, 0.2, 6.5), Color(1, 0.1, 0.08)], [Vector3(6.4, 0.2, 6.5), Color(0.1, 1, 0.25)], [Vector3(0, 2.4, 5.0), Color(1, 1, 1)]]:
		var m := _glow(spec[1], 6.0)
		_box(shape, spec[0], Vector3(0.25, 0.25, 0.25), m)
		blink.append(m)
	# docking floodlights under the nose, only on while it holds station
	for sx: float in [-1.0, 1.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.92, 0.75)
		l.omni_range = 14.0
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 0.0
		shape.add_child(l)
		l.position = Vector3(sx * 2.0, -2.2, -7.0)
		lights.append(l)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.visible = false
	return {"node": root, "dock": dock, "from": from, "to": to, "offset": offset, "blink": blink, "lights": lights, "facing": facing}


func _fly_ship(s: Dictionary) -> void:
	var root := s.node as Node3D
	var c := fmod(_t + float(s.offset), SHIP_CYCLE)
	# 0-26 s fly in, 26-58 s docked, 58-82 s leave, then gone until the next visit
	var dock: Vector3 = s.dock
	var pos: Vector3
	var ahead: Vector3
	var docked := false
	if c < 26.0:
		var k := _ease_out(c / 26.0)
		var mid: Vector3 = s.from.lerp(dock, 0.6) + Vector3(0, 8, 0)
		pos = _bez(s.from, mid, dock, k)
		ahead = _bez(s.from, mid, dock, minf(k + 0.02, 1.0)) - pos
	elif c < 58.0:
		docked = true
		pos = dock + Vector3(0, sin(c * 0.6) * 0.15, 0)
		ahead = Vector3(float(s.facing), 0, 0)
	elif c < 82.0:
		var k := _ease_in((c - 58.0) / 24.0)
		var mid: Vector3 = dock.lerp(s.to, 0.4) + Vector3(0, 10, 0)
		pos = _bez(dock, mid, s.to, k)
		ahead = _bez(dock, mid, s.to, minf(k + 0.02, 1.0)) - pos
	else:
		root.visible = false
		return
	root.visible = true
	root.position = pos
	if ahead.length() > 0.01:
		var flat := Vector3(ahead.x, ahead.y * 0.3, ahead.z).normalized()
		root.basis = Basis.looking_at(flat, Vector3.UP)
	var on := fmod(_t * 1.1 + float(s.offset), 1.0) < 0.12
	for i in s.blink.size():
		var m := s.blink[i] as StandardMaterial3D
		m.emission_energy_multiplier = 8.0 if (on or i < 2 and fmod(_t * 0.9, 1.0) < 0.5) else 0.6
	for l in s.lights:
		(l as OmniLight3D).light_energy = lerpf((l as OmniLight3D).light_energy, 2.2 if docked else 0.0, 0.05)


# ---------------------------------------------------------------- submarine

func _submarine() -> Node3D:
	var root := Node3D.new()
	root.name = "Submarine"
	add_child(root)
	var body := Props.place(root, "underwater", "sub", Vector3.ZERO, {"height": 4.2, "yaw": 0.0})
	if body == null:   # no model: a plain hull
		var hull := _mat(null, Color(0.22, 0.26, 0.26))
		_cyl(root, Vector3.ZERO, 1.6, 14.0, hull, true)
		_box(root, Vector3(0, 2.0, -1.0), Vector3(1.2, 2.2, 3.0), hull)
	else:
		# the model's long side becomes its heading (-Z)
		var b := Props.bounds("underwater", "sub")
		body.rotation_degrees.y = 90.0 if b.size.x > b.size.z else 0.0
		body.position.y = -2.0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam := SpotLight3D.new()
	beam.light_color = Color(0.85, 0.95, 1.0)
	beam.light_energy = 6.0
	beam.spot_range = 34.0
	beam.spot_angle = 18.0
	beam.spot_attenuation = 0.6
	beam.shadow_enabled = false
	beam.light_volumetric_fog_energy = 2.0   # a visible beam through the murk
	root.add_child(beam)
	beam.position = Vector3(0, 0.2, -7.5)
	beam.rotation_degrees = Vector3(-14, 0, 0)
	return root


func _sail_sub() -> void:
	var a := _t / SUB_LAP * TAU
	# a circle over the pods and labs (they top out at 7.5 m), close enough to the
	# observation deck to see through the murk, dipping and rising a little
	var p := Vector3(cos(a) * 27.0, 14.0 + sin(a * 2.0) * 1.5, sin(a) * 27.0)
	var a2 := a + 0.02
	var nxt := Vector3(cos(a2) * 27.0, 14.0 + sin(a2 * 2.0) * 1.5, sin(a2) * 27.0)
	_sub.position = p
	_sub.basis = Basis.looking_at((nxt - p).normalized(), Vector3.UP)


# ---------------------------------------------------------------- gulls

func _gull_flock() -> void:
	_gull_maker = MapLife.new()   # only for its gull model and wing flap
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 9:
		var n: Node3D = _gull_maker._bird_mesh("gull")
		n.scale = Vector3.ONE * 1.4
		n.visible = false
		add_child(n)
		_gulls.append([n, rng.randf_range(-5.0, 5.0), rng.randf_range(-1.5, 2.5), rng.randf() * TAU, rng.randf_range(-1.5, 1.5)])


func _exit_tree() -> void:
	if _gull_maker:
		_gull_maker.free()
		_gull_maker = null


## Every so often the flock comes in off the sea, sweeps low over the beach and the
## pier, and climbs away over the lighthouse point.
func _sweep_gulls() -> void:
	var c := fmod(_t, GULL_EVERY)
	var run := 9.0
	if c > run:
		for g in _gulls:
			(g[0] as Node3D).visible = false
		return
	if c < 0.05 or _sweep_from == Vector3.ZERO:
		var side := 1.0 if int(_t / GULL_EVERY) % 2 == 0 else -1.0
		_sweep_from = Vector3(side * 70.0, 18.0, -40.0)
		_sweep_to = Vector3(-side * 70.0, 20.0, 28.0)
	var k := c / run
	var dip := sin(k * PI) * 13.0   # down to about 5 m over the beach
	var dir := (_sweep_to - _sweep_from).normalized()
	var side_v := dir.cross(Vector3.UP).normalized()
	for g in _gulls:
		var n := g[0] as Node3D
		var lag: float = g[4] * 0.02
		var kk := clampf(k - lag, 0.0, 1.0)
		var p := _sweep_from.lerp(_sweep_to, kk) - Vector3(0, dip, 0) + side_v * float(g[1]) + Vector3(0, float(g[2]), 0)
		n.visible = true
		n.position = p
		n.basis = Basis.looking_at(dir, Vector3.UP).scaled(Vector3.ONE * 1.4)
		_gull_maker._flap(n, 0.9 if fmod(_t + float(g[3]), 2.4) < 1.2 else 0.25, _t * 11.0 + float(g[3]))


# ---------------------------------------------------------------- bits

## Hull plating from the station's own textures, mapped on the ship itself (the map
## shader works in world space, which would slide as the ship moves).
func _plated(name: String, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = RM.tex("space", name + ".jpg")
	if ResourceLoader.exists("res://assets/textures/space/%s_n.png" % name):
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/space/%s_n.png" % name)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.25
	m.metallic = 0.4
	m.roughness = 0.6
	return m


func _mat(src: Material, col: Color) -> Material:
	if src != null:
		return src
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.5
	m.roughness = 0.55
	return m


func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.3
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _box(parent: Node3D, at: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	return mi


## A cylinder along Z (engines, hull), or along X when side is set (portholes).
func _cyl(parent: Node3D, at: Vector3, r: float, length: float, m: Material, _cap := true, side := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	mi.rotation_degrees = Vector3(0, 0, 90) if side else Vector3(90, 0, 0)
	parent.add_child(mi)
	return mi


func _bez(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.4)


func _ease_in(t: float) -> float:
	return pow(clampf(t, 0.0, 1.0), 2.0)
