extends Node3D
## Jump pads and teleporters. Added under the map on every peer by main.gd when
## the map declares them:
##   const JUMP_PADS := [[from: Vector3, to: Vector3], ...]   # lands you on `to`
##   const TELEPORTERS := [[a: Vector3, b: Vector3], ...]      # two-way pair
## Gravity and jump height never change: a pad just gives you the throw that
## lands you on its target under normal gravity.

const Props := preload("res://scripts/art/prop_models.gd")
const FxTex := preload("res://scripts/art/fx_tex.gd")
const PadKit := preload("res://scripts/art/pad_kit.gd")
const DiscShader := preload("res://shaders/launch_disc.gdshader")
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
	var g: float = 12.5  # player.gd GRAVITY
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


func _metal() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.34, 0.38)
	m.metallic = 0.6
	m.roughness = 0.45
	return m


## Soft streaks of light rising off a pad.
func _sparks(at: Vector3, c: Color, r: float, speed: float, height := 0.2) -> void:
	var ps := CPUParticles3D.new()
	ps.amount = 14
	ps.lifetime = 1.0
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ps.emission_ring_axis = Vector3.UP
	ps.emission_ring_radius = r
	ps.emission_ring_inner_radius = r * 0.5
	ps.emission_ring_height = 0.0
	ps.direction = Vector3.UP
	ps.spread = 3.0
	ps.gravity = Vector3.ZERO
	ps.initial_velocity_min = speed * 0.6
	ps.initial_velocity_max = speed
	ps.scale_amount_min = 0.5
	ps.scale_amount_max = 1.0
	ps.color_ramp = FxTex.ramp([[0.0, Color(c, 0.0)], [0.15, Color(c, 0.9)], [1.0, Color(c, 0.0)]])
	var q := QuadMesh.new()
	q.size = Vector2(0.035, height)
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		_spark_mat.billboard_keep_scale = true
		_spark_mat.disable_fog = true
		_spark_mat.vertex_color_use_as_albedo = true
		var gt := GradientTexture2D.new()
		gt.gradient = FxTex.ramp([[0.0, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]])
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 32
		gt.height = 32
		_spark_mat.albedo_texture = gt
	q.material = _spark_mat
	ps.mesh = q
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.position = at + Vector3.UP * 0.25
	add_child(ps)


var _spark_mat: StandardMaterial3D


## The lit plate: a flat disc, UV -1..1, -V the way it throws you (launch_disc.gdshader).
func _disc(at: Vector3, r: float, yaw: float, c: Color, portal: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in 40:
		for a in [-1.0, float(i), float(i + 1)]:
			var o := Vector2.ZERO if a < 0.0 else Vector2(cos(a * TAU / 40.0), sin(a * TAU / 40.0))
			st.set_uv(o)
			st.add_vertex(Vector3(o.x, 0, o.y) * r)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = DiscShader
	m.set_shader_parameter("wear_noise", load(PadKit.NOISE))
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("portal", 1.0 if portal else 0.0)
	mi.material_override = m
	mi.layers = PadKit.LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation.y = yaw
	add_child(mi)


## Light standing over a pad: a soft column with rings climbing it. One mesh.
func _energy(at: Vector3, mesh: ArrayMesh, c: Color, strength: float, opts: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = PadKit.energy_mat(opts)
	mi.set_instance_shader_parameter("tint", c)
	mi.set_instance_shader_parameter("strength", strength)
	mi.layers = PadKit.LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	add_child(mi)


func _build_pad(at: Vector3, to: Vector3) -> void:
	# A squat metal housing with a dark lit plate, chevrons running the way it throws you.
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
	var flat := Vector3(to.x - at.x, 0, to.z - at.z)
	var yaw := atan2(-flat.x, -flat.z) if flat.length() > 0.1 else 0.0
	_disc(at + Vector3.UP * (0.21 + lift), PAD_RADIUS - 0.05, yaw, Color(0.2, 1.0, 0.5), false)
	_energy(at + Vector3.UP * (0.2 + lift), PadKit.energy_mesh(PAD_RADIUS * 0.92, PAD_RADIUS * 0.98, 1.1, [PAD_RADIUS * 0.8], 3),
		Color(0.25, 1.0, 0.55), 0.5, {"climb": 1.7, "speed": 0.8, "wrap": 4.0, "far_reach": 1.0, "soft_edge": 0.35})
	_sparks(at, Color(0.5, 1.0, 0.7), PAD_RADIUS * 0.8, 2.5, 0.34)
	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 1.0, 0.6)
	light.light_energy = 0.8
	light.omni_range = 3.0
	light.position = at + Vector3.UP * 0.9
	add_child(light)


func _build_tele(at: Vector3, c: Color) -> void:
	# A metal plinth, a turning whirl of light, a soft light column and drifting motes.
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
	_disc(at + Vector3.UP * (0.2 + lift), TELE_RADIUS + 0.1, 0.0, c, true)
	_energy(at + Vector3.UP * (0.2 + lift), PadKit.energy_mesh(TELE_RADIUS * 0.96, TELE_RADIUS * 0.8, 2.3, [TELE_RADIUS * 0.93], 4),
		c.lightened(0.15), 0.85, {"climb": 2.0, "speed": 0.22, "wrap": 3.0, "swirl": 1.0, "far_reach": 1.0, "soft_edge": 0.3})
	_sparks(at, c.lightened(0.4), TELE_RADIUS * 0.8, 1.6, 0.26)
	var light := OmniLight3D.new()
	light.light_color = c.lightened(0.2)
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
