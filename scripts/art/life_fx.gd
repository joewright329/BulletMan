extends Node3D
## Map upgrade round 3 (2026-12-19, Joe: "as good as possible"): small living details
## for the upgraded maps. Spot sounds, steam, drips, blowing dust, flickering lights,
## ceiling fans and swaying things. All looks and sound only: nothing collides.
## Add one to a map, then call its helpers:
##   var fx := LifeFx.new(); add_child(fx)
##   fx.sound("hum", pos); fx.steam(pos); fx.flicker(lamp, mat); fx.fan(pos)

const SPOT_DIR := "res://assets/audio/spots/%s.ogg"

var _flick: Array = []    # [light, material, base light energy, base emission, timer, state]
var _spin: Array = []     # [node, radians per second]
var _sway: Array = []     # [node, base rotation, amount, speed, phase]
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _sound_on := true


func _ready() -> void:
	_rng.seed = 919
	_sound_on = DisplayServer.get_name() != "headless" and not ("--no-sound" in OS.get_cmdline_user_args())


## A looping sound fixed in the world (hum by a light, drips, a fan, steam, wind).
func sound(name: String, pos: Vector3, db := 0.0, range_ := 14.0) -> AudioStreamPlayer3D:
	if not _sound_on or not ResourceLoader.exists(SPOT_DIR % name):
		return null
	var s: AudioStream = load(SPOT_DIR % name)
	if "loop" in s:
		s.loop = true
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.position = pos
	p.volume_db = db
	p.max_distance = range_
	p.unit_size = range_ / 4.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	p.bus = "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master"
	add_child(p)
	p.play(_rng.randf_range(0.0, 3.0))
	return p


static func _puff_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	m.albedo_texture = gt
	return m


static func _fade_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.2, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	return g


## Rising steam or smoke from a pot, a vent or a fire.
func steam(pos: Vector3, size := 1.0, col := Color(0.95, 0.95, 0.95, 0.22), hiss := true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 18
	p.lifetime = 3.5
	p.preprocess = 3.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2 * size
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0.15, 0.25, 0)
	p.initial_velocity_min = 0.5 * size
	p.initial_velocity_max = 0.9 * size
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.6 * size
	p.color_ramp = _fade_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.material = _puff_mat(col)
	p.mesh = q
	add_child(p)
	if hiss:
		sound("steam", pos, -6.0, 9.0)
	return p


## Water dripping from a ceiling or pipe at top, splashing below.
func drips(top: Vector3, fall := 3.0, with_sound := true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = top
	p.amount = 3
	p.lifetime = sqrt(2.0 * fall / 9.8)
	p.explosiveness = 0.0
	p.randomness = 0.6
	p.direction = Vector3.DOWN
	p.spread = 0.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.1
	var s := SphereMesh.new()
	s.radius = 0.025
	s.height = 0.08
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.8, 0.85, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	s.material = m
	p.mesh = s
	add_child(p)
	if with_sound:
		sound("drip", top - Vector3(0, fall, 0), -4.0, 8.0)
	return p


## Sand or dust blowing low across an area in gusts.
func dust_gusts(centre: Vector3, extents: Vector3, col := Color(0.86, 0.72, 0.55, 0.16), wind := Vector3(3.0, 0.0, 1.0)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = centre
	p.amount = 90
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = wind.normalized()
	p.spread = 10.0
	p.gravity = Vector3(0, 0.05, 0)
	p.initial_velocity_min = wind.length() * 0.6
	p.initial_velocity_max = wind.length() * 1.4
	p.scale_amount_min = 1.0
	p.scale_amount_max = 3.5
	p.color_ramp = _fade_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(1, 0.6)
	q.material = _puff_mat(col)
	p.mesh = q
	add_child(p)
	return p


## A light (and its glowing tube material) that stutters like a dying fluorescent.
## mode "flicker": mostly on, with bursts of stutter. "dying": mostly off, sputtering.
func flicker(light: Light3D, mat: StandardMaterial3D = null, mode := "flicker") -> void:
	var base_l := light.light_energy if light != null else 0.0
	var base_e := mat.emission_energy_multiplier if mat != null else 0.0
	_flick.append([light, mat, base_l, base_e, _rng.randf_range(0.5, 4.0), 1.0, mode])


## A code-built ceiling fan hanging from y_ceiling, turning slowly.
func fan(pos: Vector3, mat: Material, span := 1.4, speed := 3.0) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var rod := CSGBox3D.new()
	rod.size = Vector3(0.05, 0.5, 0.05)
	rod.position = Vector3(0, 0.25, 0)
	rod.material = mat
	root.add_child(rod)
	var hub := Node3D.new()
	root.add_child(hub)
	var motor := CSGCylinder3D.new()
	motor.radius = 0.16
	motor.height = 0.16
	motor.material = mat
	hub.add_child(motor)
	for k in 4:
		var b := CSGBox3D.new()
		b.size = Vector3(span / 2.0, 0.02, 0.16)
		b.position = Vector3(span / 4.0 + 0.1, 0, 0).rotated(Vector3.UP, k * PI / 2.0)
		b.rotation = Vector3(0.12, k * PI / 2.0, 0)
		b.material = mat
		hub.add_child(b)
	_spin.append([hub, speed])
	sound("fan", pos, -10.0, 7.0)
	return root


## Something hanging that swings a little (a lantern, a lamp on a wire, a sign).
func sway(n: Node3D, amount_deg := 4.0, speed := 1.2) -> void:
	_sway.append([n, n.rotation, deg_to_rad(amount_deg), speed, _rng.randf() * TAU])


func _process(delta: float) -> void:
	_t += delta
	for s in _spin:
		(s[0] as Node3D).rotate_y(float(s[1]) * delta)
	for s in _sway:
		var n: Node3D = s[0]
		var base: Vector3 = s[1]
		var a: float = s[2]
		var ph: float = _t * float(s[3]) + float(s[4])
		n.rotation = base + Vector3(sin(ph) * a, 0, sin(ph * 0.7 + 1.3) * a * 0.6)
	for f in _flick:
		f[4] = float(f[4]) - delta
		var level: float = f[5]
		if float(f[4]) <= 0.0:
			if f[6] == "dying":
				level = 1.0 if _rng.randf() < 0.25 else _rng.randf_range(0.0, 0.15)
				f[4] = _rng.randf_range(0.03, 0.12) if level > 0.5 else _rng.randf_range(0.2, 2.5)
			elif _rng.randf() < 0.18:   # a stutter burst: a few quick off/on blinks
				level = 0.0 if level > 0.5 else 1.0
				f[4] = _rng.randf_range(0.03, 0.09)
			else:
				level = 1.0
				f[4] = _rng.randf_range(0.6, 5.0)
			f[5] = level
		if f[0] != null:
			(f[0] as Light3D).light_energy = float(f[2]) * level
		if f[1] != null:
			(f[1] as StandardMaterial3D).emission_energy_multiplier = maxf(float(f[3]) * level, 0.02)
