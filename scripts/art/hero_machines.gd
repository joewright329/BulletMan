extends Node3D
## Hero machines (quality plan step 19, 2026-12-21, Joe approved ~120 credits).
## One signature working machine per spot on the two lowest-scoring maps, each
## with something that moves, glows or sounds so the place reads as working:
##   Foundry: an electric arc furnace over the old furnace block (arc flashes,
##     sparks, roar), a forging press in the yard where the shed was (the ram
##     slams a glowing billet every few seconds), and an overhead coil conveyor
##     on the south crane rail (hooks carrying steel coils along the hall).
##   Server Farm: the two cooling towers in the yard (fans turning, mist) and a
##     backup generator in place of the plain container (exhaust smoke, fan).
## Looks and sound only. Every machine sits over a block that was already
## solid, so collision, cover, spawns and routes don't change; the press adds
## an invisible block above the old shed roof so shots stop at the machine.
## Turn off with --no-heroes (before shots); the old blocks come back.
##
## Usage (from a map script):
##   var hm := HeroMachines.attach(self)   # null when off
##   if hm: hm.furnace(block, stack)

const Props := preload("res://scripts/art/props.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const RM := preload("res://scripts/art/real_mat.gd")
const EVENT := "res://assets/audio/events/%s_%d.ogg"

var _fx: Node3D
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _sound_on := true
var _arcs: Array = []        # [light, spark particles, timer]
var _presses: Array = []     # {ram, up, down, t, billet, sparks, glow light, player}
var _conveyors: Array = []   # {loads: [Node3D], x0, x1, speed}
var _spins: Array = []       # [node, radians per second]
var _breathe: Array = []     # [material or light, base, amount, speed, phase]


static func on() -> bool:
	return not ("--no-heroes" in OS.get_cmdline_user_args())


static func attach(map: Node3D) -> Node3D:
	if not on():
		return null
	var hm: Node3D = (load("res://scripts/art/hero_machines.gd") as GDScript).new()
	hm.name = "HeroMachines"
	map.add_child(hm)
	return hm


func _init() -> void:
	_rng.seed = 1919
	_sound_on = DisplayServer.get_name() != "headless" and not ("--no-sound" in OS.get_cmdline_user_args())


func _ready() -> void:
	_fx = LifeFx.new()
	add_child(_fx)


# ---------------------------------------------------------------- Foundry

## The furnace: block (5 x 9 x 5) and its stack stay solid but hidden; the arc furnace
## stands over them with its charging door facing the hall (+x).
func furnace(block: CSGBox3D, stack: CSGBox3D, door_glow: CSGBox3D) -> Node3D:
	if Props.scene("steel_mill", "hero_furnace") == null:
		return null
	var base := block.global_position - Vector3(0, block.size.y / 2.0, 0)
	var p := Props.place(self, "steel_mill", "hero_furnace", base, {"fit": Vector3(5.4, 11.8, 5.4), "yaw": 90.0})
	block.visible = false
	stack.visible = false
	# the old door glow shrinks to fit the furnace's own charging door
	door_glow.size = Vector3(0.12, 1.35, 1.8)
	door_glow.position = Vector3(2.72, 2.75, 0)
	# electric arcs at the electrode tips: a hard blue-white flicker with sparks raining off the roof
	for k in 2:
		var l := OmniLight3D.new()
		l.position = base + Vector3(0.4, 9.4, -0.9 + k * 1.8)
		l.light_color = Color(0.75, 0.85, 1.0)
		l.omni_range = 11.0
		l.light_energy = 0.0
		add_child(l)
		var sp := _sparks(base + Vector3(0.6, 9.2, -0.9 + k * 1.8), 0.6, Color(1.0, 0.85, 0.5))
		_arcs.append([l, sp, _rng.randf_range(0.2, 1.5)])
	# the door breathes: the hot light out of it rises and falls
	var door := OmniLight3D.new()
	door.position = base + Vector3(3.6, 1.6, 0)
	door.light_color = Color(1.0, 0.45, 0.12)
	door.omni_range = 10.0
	door.light_energy = 1.6
	add_child(door)
	_breathe.append([door, 1.6, 0.5, 1.3, 0.0])
	_fx.sound("furnace", base + Vector3(2.8, 2.0, 0), -2.0, 26.0)
	_fx.steam(base + Vector3(-1.4, 11.6, 1.8), 1.6, Color(0.24, 0.22, 0.2, 0.3), false)   # flue smoke
	return p


## The forging press stands over the yard shed (4 x 3.2 x 3.5), its working window facing
## the yard (-x). An invisible block fills its height above the shed roof.
func press(shed: CSGBox3D, steel: Material) -> Node3D:
	if Props.scene("steel_mill", "hero_press") == null:
		return null
	var base := shed.global_position - Vector3(0, shed.size.y / 2.0, 0)
	var h := 5.9
	var p := Props.place(self, "steel_mill", "hero_press", base, {"fit": Vector3(3.5, h, 4.0), "yaw": 90.0})
	shed.visible = false
	var lid := CSGBox3D.new()
	lid.size = Vector3(shed.size.x, h - shed.size.y, shed.size.z)
	lid.position = base + Vector3(0, shed.size.y + lid.size.y / 2.0, 0)
	lid.use_collision = true
	lid.visible = false
	add_child(lid)
	# the ram: a heavy steel block that rides up and down in the window
	var win := base + Vector3(-0.15, 0, 0.35)   # centre of the working window (fitted by eye)
	var ram := CSGBox3D.new()
	ram.size = Vector3(1.0, 0.9, 1.3)
	ram.material = steel
	add_child(ram)
	var down := win.y + 1.55 + ram.size.y / 2.0     # resting on the billet
	var up := win.y + 3.15 + ram.size.y / 2.0
	ram.position = Vector3(win.x, up, win.z)
	# a glowing billet on the anvil
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.35, 0.12, 0.04)
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.42, 0.1)
	bm.emission_energy_multiplier = 2.2
	var billet := CSGBox3D.new()
	billet.size = Vector3(0.7, 0.32, 0.9)
	billet.position = Vector3(win.x, down - ram.size.y / 2.0 - 0.16, win.z)
	billet.material = bm
	add_child(billet)
	var gl := OmniLight3D.new()
	gl.position = billet.position + Vector3(-1.0, 0.4, 0)
	gl.light_color = Color(1.0, 0.5, 0.15)
	gl.omni_range = 6.0
	gl.light_energy = 1.2
	add_child(gl)
	var sp := _sparks(billet.position + Vector3(0, 0.2, 0), 1.2, Color(1.0, 0.7, 0.3), false)
	var pl: AudioStreamPlayer3D = null
	if _sound_on:
		pl = AudioStreamPlayer3D.new()
		pl.position = billet.position
		pl.max_distance = 45.0
		pl.unit_size = 9.0
		pl.volume_db = -3.0
		pl.bus = "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master"
		add_child(pl)
	_fx.sound("winch", base + Vector3(0, 2.0, -1.2), -10.0, 14.0)   # the hydraulic pack
	_presses.append({"ram": ram, "up": up, "down": down, "t": 1.0, "mat": bm, "sparks": sp, "light": gl, "player": pl})
	return p


## Overhead conveyor: hooks carrying steel coils along a crane rail, well above the
## catwalk (loads stay above y_min). Wraps from x1 back to x0 out of sight past the walls.
func conveyor(y_rail: float, z: float, x0: float, x1: float, count: int, y_min: float, rail_mat: Material) -> void:
	if Props.scene("steel_mill", "hook") == null:
		return
	# the rail: an I-beam just under the roof trusses, hung from them, running wall to wall
	var span := x1 - x0
	for part in [[Vector3(0, 0.18, 0), Vector3(span, 0.06, 0.36)], [Vector3(0, 0.0, 0), Vector3(span, 0.36, 0.08)], [Vector3(0, -0.18, 0), Vector3(span, 0.06, 0.36)]]:
		var beam := CSGBox3D.new()
		beam.size = part[1]
		beam.position = Vector3((x0 + x1) / 2.0, y_rail + 0.24, z) + part[0]
		beam.material = rail_mat
		add_child(beam)
	var hx := x0 + 4.0
	while hx < x1:
		var hang := CSGBox3D.new()
		hang.size = Vector3(0.08, 0.8, 0.08)
		hang.position = Vector3(hx, y_rail + 0.8, z)
		hang.material = rail_mat
		add_child(hang)
		hx += 8.0
	var loads: Array = []
	for i in count:
		var n := Node3D.new()
		add_child(n)
		var cable := CSGBox3D.new()
		cable.size = Vector3(0.06, 0.5, 0.06)
		cable.position = Vector3(0, -0.25, 0)
		cable.material = rail_mat
		n.add_child(cable)
		var trolley := CSGBox3D.new()
		trolley.size = Vector3(0.7, 0.3, 0.5)
		trolley.position = Vector3(0, 0.05, 0)
		trolley.material = rail_mat
		n.add_child(trolley)
		var hk := Props.place(n, "steel_mill", "hook", Vector3(0, -1.5, 0), {"height": 1.0})
		if hk != null:
			hk.position.y = -0.5 - 1.0
		var coil_h := (y_rail - 1.5) - y_min
		if Props.scene("steel_mill", "coils") != null and coil_h > 0.4:
			Props.place(n, "steel_mill", "coils", Vector3(0, y_rail - 1.5 - minf(coil_h, 1.2) - y_rail, 0), {"height": minf(coil_h, 1.2), "yaw": 90.0 * i})
		n.position = Vector3(lerpf(x0, x1, float(i) / count), y_rail, z)
		loads.append(n)
	_conveyors.append({"loads": loads, "x0": x0 - 2.0, "x1": x1 + 2.0, "speed": 1.1})
	_fx.sound("winch", Vector3((x0 + x1) / 2.0, y_rail - 1.0, z), -8.0, 30.0)


# ---------------------------------------------------------------- Server Farm

## A cooling tower over a plain cylinder (and its lip), with the fan turning under the grille.
func tower(cyl: CSGCylinder3D, lip: CSGCylinder3D, fan_mat: Material, yaw := 0.0) -> Node3D:
	if Props.scene("data_centre", "hero_tower") == null:
		return null
	var base := cyl.global_position - Vector3(0, cyl.height / 2.0, 0)
	var b: AABB = Props.bounds("data_centre", "hero_tower")
	var s := cyl.radius * 2.0 * 1.04 / (b.size.x * 0.83)   # the shell is ~83% of the model's width (pipes stick out)
	var sink := b.size.y * s * 0.13   # its legs go into the ground: the solid cylinder starts at the floor
	var p := Props.place(self, "data_centre", "hero_tower", base, {"scale": s, "yaw": yaw, "sink": sink})
	cyl.visible = false
	lip.visible = false
	var top := b.size.y * s - sink
	var hub := Node3D.new()
	hub.position = base + Vector3(0, top - 0.8, 0)
	add_child(hub)
	for k in 6:
		var bl := CSGBox3D.new()
		bl.size = Vector3(cyl.radius * 0.5, 0.04, 0.4)
		bl.position = Vector3(cyl.radius * 0.33, 0, 0).rotated(Vector3.UP, k * TAU / 6.0)
		bl.rotation = Vector3(0.3, k * TAU / 6.0, 0)
		bl.material = fan_mat
		hub.add_child(bl)
	var c := CSGCylinder3D.new()
	c.radius = 0.35
	c.height = 0.3
	c.material = fan_mat
	hub.add_child(c)
	_spins.append([hub, 2.6 + _rng.randf() * 0.6])
	_fx.sound("fan", hub.position, -6.0, 22.0)
	return p


## The backup generator over the yard container: exhaust smoke from its stacks, a heat
## shimmer off its radiator end and a running engine (sound_life gives it the loop by name).
func generator(block: CSGBox3D, dress_fn: Callable) -> Node3D:
	if Props.scene("data_centre", "hero_generator") == null:
		return null
	var p: Node3D = dress_fn.call(block, "data_centre", "hero_generator", {"h": block.size.y * 1.24, "grow": 1.0})
	if p == null:
		return null
	var top := block.global_position.y + block.size.y / 2.0
	var along := Vector3(0, 0, 1) if block.size.z > block.size.x else Vector3(1, 0, 0)
	var long := maxf(block.size.x, block.size.z)
	for k in [-1.0, 1.0]:
		_fx.steam(block.global_position + along * (k * long * 0.16) + Vector3(0, top - block.global_position.y + 0.75, 0), 1.0, Color(0.2, 0.2, 0.21, 0.35), false)
	_fx.steam(block.global_position + along * (long * 0.56), 1.3, Color(0.8, 0.82, 0.85, 0.08), false)   # warm air off the radiator end
	if not _sound_on:
		return p
	_fx.sound("generator", block.global_position, -4.0, 22.0)
	return p


# ---------------------------------------------------------------- shared bits

func _sparks(pos: Vector3, spread: float, col: Color, auto := true) -> CPUParticles3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	q.material = m
	var p := CPUParticles3D.new()
	p.mesh = q
	p.position = pos
	p.amount = 40
	p.lifetime = 1.1
	p.one_shot = not auto
	p.explosiveness = 0.9 if not auto else 0.0
	p.emitting = auto
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread * 0.3
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 0.8, 1.0))
	g.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
	p.color_ramp = g
	add_child(p)
	return p


func _play(pl: AudioStreamPlayer3D, name: String) -> void:
	if pl == null:
		return
	var k := _rng.randi_range(0, 2)
	if not ResourceLoader.exists(EVENT % [name, k]):
		return
	pl.stream = load(EVENT % [name, k])
	pl.pitch_scale = _rng.randf_range(0.7, 0.85)   # lower and heavier than the ambience hammer
	pl.play()


func _process(delta: float) -> void:
	_t += delta
	for s in _spins:
		(s[0] as Node3D).rotate_y(float(s[1]) * delta)
	for b in _breathe:
		var v: float = float(b[1]) + float(b[2]) * sin(_t * float(b[3]) + float(b[4])) + _rng.randf_range(-0.08, 0.08)
		(b[0] as Light3D).light_energy = v
	for a in _arcs:
		a[2] = float(a[2]) - delta
		var l: OmniLight3D = a[0]
		if float(a[2]) <= 0.0:
			if l.light_energy > 0.1:
				l.light_energy = 0.0
				(a[1] as CPUParticles3D).emitting = false
				a[2] = _rng.randf_range(0.4, 2.2)
			else:
				l.light_energy = _rng.randf_range(2.0, 4.0)
				(a[1] as CPUParticles3D).emitting = true
				a[2] = _rng.randf_range(0.25, 1.1)
		elif l.light_energy > 0.1:
			l.light_energy = _rng.randf_range(1.2, 4.0)   # arcs crackle while on
	for pr in _presses:
		_press_step(pr, delta)
	for c in _conveyors:
		var x0: float = c.x0
		var x1: float = c.x1
		for n in c.loads:
			var nd := n as Node3D
			nd.position.x += float(c.speed) * delta
			if nd.position.x > x1:
				nd.position.x -= x1 - x0


## Press cycle (5.2 s): wait at the top, slam down, hold on the billet, lift slowly.
func _press_step(pr: Dictionary, delta: float) -> void:
	var cyc := 5.2
	var old: float = pr.t
	pr.t = fmod(float(pr.t) + delta, cyc)
	var t: float = pr.t
	var ram: CSGBox3D = pr.ram
	var up: float = pr.up
	var down: float = pr.down
	var mat: StandardMaterial3D = pr.mat
	if t < 2.0:
		ram.position.y = up
	elif t < 2.2:
		var k := (t - 2.0) / 0.2
		ram.position.y = lerpf(up, down, k * k)
	elif t < 3.0:
		ram.position.y = down
	else:
		ram.position.y = lerpf(down, up, smoothstep(3.0, cyc, t))
	if old < 2.2 and t >= 2.2:   # impact
		(pr.sparks as CPUParticles3D).restart()
		_play(pr.player, "hammer")
		mat.emission_energy_multiplier = 4.0
		(pr.light as OmniLight3D).light_energy = 3.0
	mat.emission_energy_multiplier = move_toward(mat.emission_energy_multiplier, 2.2, delta * 2.0)
	(pr.light as OmniLight3D).light_energy = move_toward((pr.light as OmniLight3D).light_energy, 1.2, delta * 2.0)
