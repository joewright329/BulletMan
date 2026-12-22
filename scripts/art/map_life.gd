extends Node3D
## Living maps (Joe, 2026-12-19: "so maps don't feel frozen"). A layer on top of every map,
## added by Maps.build after the map's own dressing, all looks and sound only:
##   - birds: flocks perch on roofs and walls, peck about, then burst into the air when
##     shots or blasts go off near them, circle, and settle again later. Gulls circle the
##     beach, bats flit about the mine and the manor.
##   - drifting dust: specks hanging in the air around the lights (embers in the foundry,
##     fireflies in the jungle, bubbles in the sunken base, ice glints at the pole)
##   - steam and mist from vents along the walls
##   - a few of the map's own lights flicker, some with a spit of sparks
##   - grass, scrub and jungle leaves catch the light and sway in the wind; leaves fall in the jungle and at the manor
## Nothing here collides or changes the game. Skipped on a headless server and with --no-life.

const LifeFx := preload("res://scripts/art/life_fx.gd")
const GroundCover := preload("res://scripts/art/ground_cover.gd")
const Water := preload("res://scripts/art/water.gd")

# perch: bird kind that sits on roofs and scatters ("" = none). circle: a flock always in
# the air. bats: bats flitting about inside. motes: kind of floating specks. vents: how many
# steam vents along walls, and their look. flicker: how many of the map's lights stutter
# (sparks: they spit sparks). leaves: falling leaves. wind: grass sway strength.
const STYLE := {
	"desert": {"perch": "crow", "motes": "dust", "vents": 0, "flicker": 0, "wind": 1.0},
	"underwater": {"motes": "bubble", "vents": 5, "vent": "bubbles", "flicker": 2, "sparks": true},
	"space": {"motes": "cold", "vents": 5, "vent": "coolant", "flicker": 2, "sparks": true},
	"rainforest": {"perch": "parrot", "circle": "parrot", "motes": "firefly", "vents": 6, "vent": "mist", "flicker": 0, "leaves": "jungle", "wind": 0.8},
	"antarctica": {"perch": "skua", "motes": "ice", "vents": 2, "vent": "steam", "flicker": 1, "wind": 1.3},
	"steel_mill": {"perch": "pigeon", "motes": "ember", "vents": 4, "vent": "steam", "flicker": 2, "sparks": true},
	"data_centre": {"motes": "dust", "vents": 4, "vent": "coolant", "flicker": 2, "sparks": true},
	"mine": {"bats": 9, "motes": "dust", "vents": 3, "vent": "steam", "flicker": 2},
	"wet_market": {"perch": "pigeon", "motes": "dust", "vents": 3, "vent": "steam", "flicker": 1, "sparks": true, "wind": 0.8},
	"haunted_house": {"perch": "crow", "bats": 6, "motes": "dust", "vents": 0, "flicker": 2, "leaves": "autumn", "wind": 1.0},
	"office": {"motes": "dust", "vents": 2, "vent": "steam", "flicker": 3, "sparks": true},
	"beach": {"perch": "gull", "circle": "gull", "motes": "", "vents": 0, "flicker": 0, "wind": 1.2},
	"casino": {"motes": "haze", "vents": 2, "vent": "steam", "flicker": 1, "sparks": true},
}
const BIRDS := {
	# body colour, wing colour, size, call sound
	"crow": [Color(0.06, 0.06, 0.07), Color(0.04, 0.04, 0.05), 0.32, "bird_caw"],
	"pigeon": [Color(0.45, 0.47, 0.52), Color(0.35, 0.36, 0.42), 0.28, "birds_flap"],
	"gull": [Color(0.92, 0.92, 0.9), Color(0.55, 0.58, 0.62), 0.4, "bird_gull"],
	"parrot": [Color(0.85, 0.15, 0.1), Color(0.1, 0.45, 0.85), 0.3, "bird_chirp"],
	"skua": [Color(0.4, 0.33, 0.27), Color(0.28, 0.22, 0.18), 0.38, "bird_gull"],
	"bat": [Color(0.08, 0.06, 0.06), Color(0.12, 0.08, 0.08), 0.22, "bat_squeak"],
}
const MOTES := {
	# colour, size, count per light, rise speed, glow
	"dust": [Color(1.0, 0.92, 0.78, 0.5), 0.025, 26, 0.02, false],
	"cold": [Color(0.8, 0.9, 1.0, 0.45), 0.02, 22, 0.0, false],
	"bubble": [Color(0.75, 0.9, 1.0, 0.45), 0.03, 20, 0.25, false],
	"ember": [Color(1.0, 0.55, 0.15, 1.0), 0.03, 22, 0.45, true],
	"firefly": [Color(0.75, 1.0, 0.3, 1.0), 0.05, 16, 0.05, true],
	"ice": [Color(0.9, 0.97, 1.0, 0.8), 0.02, 18, -0.05, true],
	"haze": [Color(0.95, 0.85, 0.7, 0.35), 0.03, 24, 0.03, false],
}
const SCARE_SHOT := 22.0      # birds within this of a shot take off
const SCARE_BLAST := 40.0

var map_id := "desert"
var _style: Dictionary = {}
var _fx: LifeFx               # a LifeFx of our own (steam, flicker, sounds)
var _rng := RandomNumberGenerator.new()
var _bounds := AABB()
var _flocks: Array = []       # each: {birds: [], centre, state, t, kind}
var _bats: Array = []         # [node, centre, radius, speed, phase, height]
var _sparkers: Array = []     # [light, base energy, was_on, cooldown]
var _t := 0.0
var _sfx_on := true
var ready_done := false


static func attach(map: Node3D, id: String) -> void:
	if not STYLE.has(id):
		return
	var l: Node3D = load("res://scripts/art/map_life.gd").new()
	l.name = "MapLife"
	l.map_id = id
	map.add_child(l)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if (DisplayServer.get_name() == "headless" and not args.has("--trim")) or args.has("--no-life"):
		return
	_sfx_on = DisplayServer.get_name() != "headless" and not args.has("--no-sound")
	_rng.seed = hash(map_id)
	_style = STYLE[map_id]
	_fx = LifeFx.new()
	_fx.name = "LifeFx2"
	add_child(_fx)
	await get_tree().physics_frame
	Water.dress_flat(get_parent(), map_id)   # the jungle river and the mine's sump
	for i in 9:   # let the map, its trim and ground cover finish building first
		await get_tree().physics_frame
	_bounds = _map_bounds()
	var lights := _lights()
	_motes(lights)
	_flicker(lights)
	_vents()
	if str(_style.get("perch", "")) != "":
		_perched(str(_style["perch"]))
	if str(_style.get("circle", "")) != "":
		_circling(str(_style["circle"]))
	if int(_style.get("bats", 0)) > 0:
		_make_bats(int(_style["bats"]))
	if str(_style.get("leaves", "")) != "":
		_leaves(str(_style["leaves"]))
	_wind(float(_style.get("wind", 1.0)))
	Net.weapon_fired.connect(_on_fire)
	Net.explosion.connect(func(at: Vector3) -> void: _scare(at, SCARE_BLAST))
	ready_done = true


# ---------------------------------------------------------------- map survey

func _map_bounds() -> AABB:
	var box := AABB()
	var first := true
	for n in get_parent().find_children("*", "CSGShape3D", true, false):
		var c := n as CSGShape3D
		if not c.use_collision or not c.is_visible_in_tree():
			continue
		var b := c.global_transform * c.get_aabb()
		if b.size.length() > 600.0:   # sky domes and kill floors
			continue
		box = b if first else box.merge(b)
		first = false
	return box


## The map's own lamps (not the sun, not pickups or players).
func _lights() -> Array:
	var out: Array = []
	for n in get_parent().find_children("*", "Light3D", true, false):
		if n is DirectionalLight3D or not (n as Light3D).visible:
			continue
		if (n as Light3D).light_energy < 0.2:
			continue
		var p := n.get_parent()
		var skip := false
		while p != null and p != get_parent():
			var s = p.get_script()
			if s and str(s.resource_path).get_file() in ["pickup.gd", "powerup.gd", "launchers.gd", "ctf.gd", "dropped_gun.gd", "weather.gd", "light_pass.gd"]:
				skip = true
				break
			p = p.get_parent()
		if not skip:
			out.append(n)
	return out


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


func _space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


# ---------------------------------------------------------------- dust motes

func _motes(lights: Array) -> void:
	var kind := str(_style.get("motes", ""))
	if kind == "" or not MOTES.has(kind):
		return
	var m: Array = MOTES[kind]
	var spots: Array = []
	for l in lights:
		spots.append((l as Node3D).global_position + Vector3.DOWN * 1.2)
	if spots.size() < 6:   # outdoor maps have few lamps: scatter clouds over the ground too
		for i in 10:
			var p := _ground_point()
			if p != Vector3.INF:
				spots.append(p + Vector3.UP * 1.6)
	_shuffle(spots)
	spots = spots.slice(0, 18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if m[4] else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _dot_tex()
	mat.albedo_color = m[0]
	if m[4]:
		mat.albedo_color = Color(m[0].r * 2.0, m[0].g * 2.0, m[0].b * 2.0, m[0].a)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * float(m[1])
	q.material = mat
	for s: Vector3 in spots:
		var p := CPUParticles3D.new()
		p.amount = int(m[2])
		p.lifetime = 9.0
		p.preprocess = 9.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(3.0, 1.6, 3.0)
		p.direction = Vector3.UP
		p.spread = 180.0
		p.gravity = Vector3(0, float(m[3]) * 0.3, 0)
		p.initial_velocity_min = 0.02
		p.initial_velocity_max = 0.12 + absf(float(m[3]))
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.6
		p.color_ramp = _blink_ramp() if kind == "firefly" else LifeFx._fade_ramp()
		p.mesh = q
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-5, -4, -5), Vector3(10, 10, 10))
		add_child(p)
		p.global_position = s


func _dot_tex() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.35, Color(1, 1, 1, 0.6))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 32
	gt.height = 32
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	return gt


func _blink_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	for k in 6:
		g.add_point(0.08 + k * 0.16, Color(1, 1, 1, 1))
		g.add_point(0.16 + k * 0.16, Color(1, 1, 1, 0.05))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	return g


## A random point on open floor (first surface hit from above, with room to stand).
func _ground_point() -> Vector3:
	for tries in 12:
		var x := _rng.randf_range(_bounds.position.x, _bounds.end.x)
		var z := _rng.randf_range(_bounds.position.z, _bounds.end.z)
		var top := _bounds.end.y + 2.0
		var h := _ray(Vector3(x, top, z), Vector3(x, _bounds.position.y - 1.0, z))
		if h.is_empty() or (h.normal as Vector3).y < 0.8:
			continue
		return h.position
	return Vector3.INF


# ---------------------------------------------------------------- flicker and sparks

func _flicker(lights: Array) -> void:
	var n := int(_style.get("flicker", 0))
	if n <= 0 or lights.is_empty():
		return
	# leave the ones the map already flickers alone
	var taken := []
	for f in get_parent().find_children("*", "Node3D", true, false):
		if f.get_script() == LifeFx and f != _fx and f.get("_flick") != null:
			for e in f.get("_flick"):
				taken.append(e[0])
	var pool := lights.filter(func(l): return not l in taken and (l as Light3D).omni_range < 30.0 if l is OmniLight3D else not l in taken)
	_shuffle(pool)
	for l in pool.slice(0, n):
		_fx.flicker(l, null, "flicker")
		if _style.get("sparks", false):
			_sparkers.append([l, (l as Light3D).light_energy, true, 0.0])
		if _sfx_on:
			_fx.sound("hum", (l as Node3D).global_position, -10.0, 8.0)


func _sparks(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 16
	p.lifetime = 0.9
	p.explosiveness = 0.9
	p.direction = Vector3.DOWN
	p.spread = 70.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.5
	p.particle_flag_align_y = true
	var bm := BoxMesh.new()
	bm.size = Vector3(0.01, 0.07, 0.01)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(2.5, 1.6, 0.6)
	bm.material = m
	p.mesh = bm
	p.local_coords = false
	add_child(p)
	p.global_position = at
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)
	if _sfx_on and has_node("/root/Audio"):
		get_node("/root/Audio").play_at("spark_zap", at, -6.0)


# ---------------------------------------------------------------- steam vents

func _vents() -> void:
	var n := int(_style.get("vents", 0))
	var look := str(_style.get("vent", "steam"))
	var made := 0
	for tries in n * 12:
		if made >= n:
			break
		var g := _ground_point()
		if g == Vector3.INF:
			continue
		# slide to the nearest wall: vents and pipes live along walls
		var best := {}
		for k in 8:
			var d := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
			var h := _ray(g + Vector3.UP * 0.4, g + Vector3.UP * 0.4 + d * 4.0)
			if not h.is_empty() and (best.is_empty() or g.distance_to(h.position) < g.distance_to(best.position)):
				best = h
		if best.is_empty():
			continue
		var at: Vector3 = best.position + (best.normal as Vector3) * 0.35
		at.y = g.y + 0.1
		match look:
			"bubbles":
				var b := _fx.steam(at, 0.5, Color(0.7, 0.9, 1.0, 0.35), false)
				b.gravity = Vector3(0, 1.2, 0)
				b.lifetime = 2.5
			"coolant":
				_fx.steam(at + Vector3.UP * 0.4, 0.8, Color(0.85, 0.92, 1.0, 0.25), true)
			"mist":
				var m := _fx.steam(at, 2.2, Color(0.85, 0.95, 0.85, 0.09), false)
				m.gravity = Vector3(0.2, 0.02, 0.1)
				m.initial_velocity_max = 0.25
				m.lifetime = 7.0
				m.preprocess = 7.0
			_:
				_fx.steam(at, 1.0)
		made += 1


# ---------------------------------------------------------------- birds

func _bird_mesh(kind: String) -> Node3D:
	var b: Array = BIRDS[kind]
	var s: float = b[2]
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = s * 0.32
	sm.height = s * 0.64
	sm.radial_segments = 8
	sm.rings = 4
	body.mesh = sm
	body.scale = Vector3(0.8, 0.8, 1.7)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = b[0]
	mat.roughness = 0.8
	body.material_override = mat
	root.add_child(body)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = s * 0.16
	hm.height = s * 0.32
	hm.radial_segments = 6
	hm.rings = 3
	head.mesh = hm
	head.position = Vector3(0, s * 0.1, -s * 0.5)
	head.material_override = mat
	root.add_child(head)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = b[1]
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	wm.roughness = 0.85
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * s * 0.18, s * 0.05, 0)
		var w := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(s * 1.1, s * 0.55)
		w.mesh = pm
		w.position = Vector3(side * s * 0.55, 0, 0)
		w.material_override = wm
		pivot.add_child(w)
		root.add_child(pivot)
	return root


func _flap(n: Node3D, amount: float, t: float) -> void:
	var l := n.get_child(2) as Node3D
	var r := n.get_child(3) as Node3D
	if amount <= 0.0:   # sitting: wings folded along the body
		l.scale = Vector3(0.45, 1, 0.9)
		r.scale = l.scale
		l.rotation.z = 0.5
		r.rotation.z = -0.5
		return
	l.scale = Vector3.ONE
	r.scale = Vector3.ONE
	var a := sin(t) * amount
	l.rotation.z = a
	r.rotation.z = -a


## Birds sitting along roof edges and wall tops, open to the sky.
func _perched(kind: String) -> void:
	var tops: Array = []
	var step := 3.0
	var x := _bounds.position.x
	while x < _bounds.end.x:
		var z := _bounds.position.z
		while z < _bounds.end.z:
			var top := _bounds.end.y + 2.0
			var h := _ray(Vector3(x, top, z), Vector3(x, _bounds.position.y - 1.0, z))
			if not h.is_empty() and (h.normal as Vector3).y > 0.9:
				var p: Vector3 = h.position
				# high enough to be a roof or wall top: well above the ground nearby
				var below := _ray(p + Vector3(1.5, -0.3, 0), p + Vector3(1.5, -40, 0))
				var drop: float = p.y - (below.position.y if not below.is_empty() else p.y)
				if drop > 2.2 and p.y < _bounds.end.y - 0.5:
					tops.append(p)
			z += step
		x += step
	if tops.is_empty():
		return
	_shuffle(tops)
	var groups := mini(4, maxi(1, tops.size() / 6))
	for g in groups:
		var c: Vector3 = tops[g]
		var flock := {"kind": kind, "birds": [], "home": c, "state": "perched", "t": 0.0, "wait": 0.0}
		var count := _rng.randi_range(3, 6)
		for i in count:
			var spot := c + Vector3(_rng.randf_range(-1.4, 1.4), 0, _rng.randf_range(-1.4, 1.4))
			var h := _ray(spot + Vector3.UP * 1.0, spot + Vector3.DOWN * 1.0)
			if h.is_empty():
				continue
			var n := _bird_mesh(kind)
			add_child(n)
			n.global_position = h.position
			n.rotation.y = _rng.randf() * TAU
			_flap(n, 0.0, 0.0)
			flock["birds"].append({"n": n, "perch": h.position, "vel": Vector3.ZERO, "ph": _rng.randf() * TAU, "peck": _rng.randf_range(1.0, 4.0)})
		if not flock["birds"].is_empty():
			_flocks.append(flock)


## A flock always in the air, wheeling over the map (gulls over the lagoon).
func _circling(kind: String) -> void:
	var c := _bounds.get_center()
	var flock := {"kind": kind, "birds": [], "home": Vector3(c.x, _bounds.end.y + 6.0, c.z), "state": "circle", "t": 0.0, "wait": 1e9}
	for i in 5:
		var n := _bird_mesh(kind)
		add_child(n)
		flock["birds"].append({"n": n, "perch": Vector3.ZERO, "vel": Vector3.ZERO, "ph": _rng.randf() * TAU,
			"r": _rng.randf_range(14.0, 26.0), "h": _rng.randf_range(0.0, 6.0), "sp": _rng.randf_range(0.18, 0.3)})
	_flocks.append(flock)


func _make_bats(n: int) -> void:
	var lights := _lights()
	for i in n:
		var c: Vector3 = (lights[i % lights.size()] as Node3D).global_position if not lights.is_empty() else _bounds.get_center()
		var b := _bird_mesh("bat")
		add_child(b)
		_bats.append([b, c, _rng.randf_range(2.0, 5.0), _rng.randf_range(1.2, 2.2), _rng.randf() * TAU, _rng.randf_range(-0.5, 1.0)])


func _on_fire(id: int, wid: String) -> void:
	if wid in ["machete", "pan"]:
		return
	var n := Net.player_node(id)
	if n is Node3D:
		_scare((n as Node3D).global_position, SCARE_SHOT)


func _scare(at: Vector3, reach: float) -> void:
	for f in _flocks:
		if f["state"] != "perched" or (f["home"] as Vector3).distance_to(at) > reach:
			continue
		f["state"] = "flee"
		f["t"] = 0.0
		f["wait"] = _rng.randf_range(14.0, 24.0)
		var away: Vector3 = (f["home"] - at) * Vector3(1, 0, 1)
		away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		for b in f["birds"]:
			b["vel"] = (away * _rng.randf_range(3.0, 6.0) + Vector3(_rng.randf_range(-2, 2), _rng.randf_range(4.0, 7.0), _rng.randf_range(-2, 2)))
		if _sfx_on and has_node("/root/Audio"):
			var audio := get_node("/root/Audio")
			audio.play_at("birds_flap", f["home"], -2.0)
			audio.play_at(str(BIRDS[f["kind"]][3]), f["home"] + Vector3.UP * 2.0, -4.0)
	for b in _bats:
		if (b[1] as Vector3).distance_to(at) < reach:
			b[3] = 5.0   # bats panic, then calm down


func _process(delta: float) -> void:
	if not ready_done:
		return
	_t += delta
	for f in _flocks:
		_step_flock(f, delta)
	for b in _bats:
		var n: Node3D = b[0]
		b[3] = move_toward(float(b[3]), 1.6, delta * 0.8)
		b[4] = float(b[4]) + delta * float(b[3])
		var a: float = b[4]
		var r: float = b[2]
		var pos: Vector3 = b[1] + Vector3(cos(a) * r, float(b[5]) + sin(a * 2.3) * 0.6, sin(a * 1.3) * r)
		var d := pos - n.global_position
		n.global_position = pos
		if d.length() > 0.001:
			n.look_at(pos + d, Vector3.UP)
		_flap(n, 0.9, _t * 28.0 + a)
	for s in _sparkers:
		var l: Light3D = s[0]
		s[3] = maxf(float(s[3]) - delta, 0.0)
		var on := l.light_energy > float(s[1]) * 0.5
		if on and not s[2] and float(s[3]) <= 0.0 and _rng.randf() < 0.35:
			_sparks(l.global_position + Vector3.DOWN * 0.2)
			s[3] = 3.0
		s[2] = on


func _step_flock(f: Dictionary, delta: float) -> void:
	f["t"] = float(f["t"]) + delta
	match str(f["state"]):
		"perched":
			for b in f["birds"]:
				var n: Node3D = b["n"]
				b["peck"] = float(b["peck"]) - delta
				if float(b["peck"]) <= 0.0:   # peck, look about, or hop round
					b["peck"] = _rng.randf_range(0.8, 3.5)
					if _rng.randf() < 0.5:
						n.rotation.y += _rng.randf_range(-1.2, 1.2)
				var pk := float(b["peck"])
				n.rotation.x = -0.5 if pk < 0.25 else 0.0
				_flap(n, 0.0, 0.0)
		"flee", "circle":
			var circling := str(f["state"]) == "circle"
			var home: Vector3 = f["home"]
			var centre := home + Vector3(0, 9.0, 0) if not circling else home
			for b in f["birds"]:
				var n: Node3D = b["n"]
				var pos := n.global_position
				var want: Vector3
				if circling:
					var a := _t * float(b["sp"]) + float(b["ph"])
					want = centre + Vector3(cos(a) * float(b["r"]), float(b["h"]) + sin(a * 2.0) * 1.5, sin(a) * float(b["r"]))
					b["vel"] = (want - pos) * 2.0 if pos != Vector3.ZERO else Vector3.ZERO
					if pos == Vector3.ZERO:
						n.global_position = want
						continue
				else:
					var a2 := float(f["t"]) * 0.5 + float(b["ph"])
					want = centre + Vector3(cos(a2) * 10.0, sin(a2 * 1.7) * 2.0, sin(a2) * 10.0)
					b["vel"] = (b["vel"] as Vector3).lerp((want - pos).limit_length(8.0), 1.0 - exp(-1.2 * delta))
				var v: Vector3 = b["vel"]
				n.global_position = pos + v * delta
				if v.length() > 0.2:
					n.look_at(n.global_position + v, Vector3.UP)
				_flap(n, 0.8 if v.y > -0.5 else 0.25, _t * 16.0 + float(b["ph"]))
			if not circling and float(f["t"]) > float(f["wait"]):
				f["state"] = "land"
				f["t"] = 0.0
		"land":
			var all_down := true
			for b in f["birds"]:
				var n: Node3D = b["n"]
				var to: Vector3 = b["perch"] - n.global_position
				if to.length() > 0.05:
					all_down = false
					var step := minf(to.length(), delta * clampf(to.length() * 1.2, 2.0, 7.0))
					n.global_position += to.normalized() * step
					n.look_at(n.global_position + to * Vector3(1, 0, 1) + Vector3(0.001, 0, 0), Vector3.UP)
					_flap(n, 0.9 if to.length() > 1.0 else 1.2, _t * 18.0 + float(b["ph"]))
				else:
					n.rotation.x = 0.0
					_flap(n, 0.0, 0.0)
			if all_down:
				f["state"] = "perched"


# ---------------------------------------------------------------- leaves and wind

func _leaves(kind: String) -> void:
	var cols := [Color(0.25, 0.45, 0.12), Color(0.4, 0.55, 0.15), Color(0.55, 0.45, 0.12)] if kind == "jungle" \
		else [Color(0.55, 0.25, 0.08), Color(0.7, 0.45, 0.1), Color(0.35, 0.2, 0.1)]
	for i in 3:
		var p := CPUParticles3D.new()
		p.amount = 60
		p.lifetime = 12.0
		p.preprocess = 12.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		var c := _bounds.get_center()
		p.emission_box_extents = Vector3(_bounds.size.x * 0.5, 1.0, _bounds.size.z * 0.5)
		p.direction = Vector3(0.4, -1, 0.2)
		p.spread = 25.0
		p.gravity = Vector3(0.3, -0.6, 0.15)
		p.initial_velocity_min = 0.2
		p.initial_velocity_max = 0.6
		p.angular_velocity_min = -180.0
		p.angular_velocity_max = 180.0
		p.angle_min = 0.0
		p.angle_max = 360.0
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.3
		var q := QuadMesh.new()
		q.size = Vector2(0.09, 0.06)
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.roughness = 0.9
		q.material = m
		p.mesh = q
		p.local_coords = false
		p.visibility_aabb = AABB(-_bounds.size, _bounds.size * 2.0)
		add_child(p)
		p.global_position = Vector3(c.x, _bounds.end.y - 2.0, c.z)


# Rainforest-kit plants that get leaf light, shaded undersides and colour variety. foot_dark
# is the brightness on a leaf clump's underside; sway in metres at the top of the plant.
const LEAFY := {
	"tree1": {"leaves_only": true, "sway": 0.0, "up_mix": 0.15, "through": 0.75, "foot_dark": 0.3, "variety": 0.5},
	"tree2": {"leaves_only": true, "sway": 0.0, "up_mix": 0.15, "through": 0.75, "foot_dark": 0.3, "variety": 0.5},
	"palm": {"leaves_only": true, "sway": 0.12, "up_mix": 0.1, "through": 0.7, "foot_dark": 0.4, "variety": 0.35, "roughness": 0.5},
	"bush": {"sway": 0.05, "up_mix": 0.3, "through": 0.5, "foot_dark": 0.35, "variety": 0.25},
	"vines": {"leaves_only": true, "sway": 0.0, "up_mix": 0.0, "through": 0.4, "foot_dark": 0.6, "variety": 0.2},
}


## Jungle trees, palms, bushes and vines get the plant shader; loose MultiMesh plants sway.
func _wind(strength: float) -> void:
	var made := {}   # one material per plant kind (and tint), shared by all of them
	for h in get_parent().find_children("*", "Node3D", true, false):
		var kind := str(h.get_meta("prop", ""))
		if not LEAFY.has(kind):
			continue
		for m in h.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var src := mi.get_active_material(0)
			if mi.mesh == null or mi.mesh.get_surface_count() != 1 or not (src is BaseMaterial3D):
				continue
			var b := src as BaseMaterial3D
			if b.albedo_texture == null or b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var key := [kind, b.albedo_texture, b.albedo_color]
			if not made.has(key):
				made[key] = GroundCover.plant_material(b, mi.mesh.get_aabb(), LEAFY[kind])
			mi.set_surface_override_material(0, made[key])
	for n in get_parent().find_children("*", "MultiMeshInstance3D", false, false):
		var mmi := n as MultiMeshInstance3D
		if not (str(mmi.name).contains("GroundCover") or str(mmi.name).contains("MultiMeshInstance3D")) or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var src: Material = mmi.material_override
		if src == null:
			src = mmi.multimesh.mesh.surface_get_material(0)
		if not (src is BaseMaterial3D):
			continue
		if not made.has(src):
			made[src] = GroundCover.plant_material(src, mmi.multimesh.mesh.get_aabb(), {"sway": 0.1 * strength})
		mmi.material_override = made[src]
