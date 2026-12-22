extends Node3D
## The stand every weapon, power-up and piece of equipment sits on (graphics swarm,
## 2026-12-22): a machined, painted-steel cradle with a lit groove round it and a light
## well in the middle, a soft column of light up to the item with thin rings climbing it,
## and an idle look (column gone, groove down to a slow dim pulse) while it is empty.
## Looks only. Two draw calls each. Also the shared bits for jump pads, teleporters and
## objective markers: energy_mesh(), energy_mat(), metal_mat(), highlight().
##   var pad = PadKit.new(); pad.setup(0.65, 0.35, 0.4); pad.set_tint(c); pad.set_live(true)

const MeshKit := preload("res://scripts/art/mesh_kit.gd")
const MetalShader := preload("res://shaders/worn_metal.gdshader")
const EnergyShader := preload("res://shaders/pad_energy.gdshader")
const RimShader := preload("res://shaders/item_rim.gdshader")
const NOISE := "res://assets/fx/wear_noise.png"
## Render layer for pads: map decals (grime, stains, bullet holes) only draw on layer 1.
const LAYER := 2

## Two tiers, so a glance says which: cool white for a normal gun, amber for a power weapon.
const TIER_NORMAL := Color(0.34, 0.72, 1.0)
const TIER_POWER := Color(1.0, 0.58, 0.16)

static var _meshes := {}
static var _rims := {}
static var _shared := {}   # materials every pad uses (its own colour and power are per instance)

var tint := TIER_NORMAL
var live := true
var _body: MeshInstance3D
var _beam: MeshInstance3D
var _power := 1.0
var _item: Node
var _rim: Material
var _rim_on := false
var _check := 0.0


## radius and height of the stand; item: how far over its top the item floats.
func setup(radius: float, height: float, item: float) -> void:
	name = "Pad"
	if not _shared.has("metal"):
		_shared["metal"] = metal_mat({"lift": 0.08, "rust": 0.10, "wear": 0.92, "dirt": 0.25, "metal": 0.4, "rough": 0.42, "glow_energy": 1.5,
			"chip_color": Color(0.62, 0.62, 0.60)})
	_body = MeshInstance3D.new()
	_body.mesh = _stand_mesh(radius, height)
	_body.material_override = _shared["metal"]
	_body.layers = LAYER
	add_child(_body)
	var key := "energy%.2f" % item
	if not _shared.has(key):
		_shared[key] = energy_mat({"climb": item + 0.15})
	_beam = MeshInstance3D.new()
	_beam.mesh = energy_mesh(radius * 0.42, radius * 0.66, item + 0.55, [radius * 0.60], 3, [radius * 0.60, radius * 0.80])
	_beam.material_override = _shared[key]
	_beam.position.y = height * 0.62
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.layers = LAYER
	_beam.visibility_range_end = 36.0   # the shader has faded it out by then
	add_child(_beam)
	set_tint(tint)


func set_tint(c: Color, strength := 0.55) -> void:
	tint = c
	_body.set_instance_shader_parameter("glow_color", c)
	_beam.set_instance_shader_parameter("tint", c)
	_beam.set_instance_shader_parameter("strength", strength)


## Outlines the item on this pad, and stops drawing the outline once it is too far to see.
func light_item(n: Node, c: Color, strength := 0.5) -> void:
	_item = n
	_rim = highlight(n, c, strength)
	_rim_on = true


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0 or not is_instance_valid(_item):
		return
	_check = randf_range(0.2, 0.3)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var near := cam.global_position.distance_to(global_position) < 27.0
	if near != _rim_on:
		_rim_on = near
		for mi in _item.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _rim if near else null


## Live, or empty and waiting. Coming back flares for a moment.
func set_live(on: bool) -> void:
	if on == live:
		return
	live = on
	if not is_inside_tree():
		_set_power(1.0 if on else 0.0)
		return
	var tw := create_tween()
	if on:
		tw.tween_method(_set_power, _power, 1.9, 0.18)
		tw.tween_method(_set_power, 1.9, 1.0, 0.7)
	else:
		tw.tween_method(_set_power, _power, 0.0, 0.35)


func _set_power(v: float) -> void:
	_power = v
	_body.set_instance_shader_parameter("power", v)
	_beam.set_instance_shader_parameter("power", v)
	_beam.visible = v > 0.01


static func metal_mat(opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = MetalShader
	m.set_shader_parameter("wear_noise", load(NOISE))
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	return m


static func energy_mat(opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = EnergyShader
	m.set_shader_parameter("wear_noise", load(NOISE))
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	return m


## Lights an item's outline so it reads against a dark room.
static func highlight(n: Node, c: Color, strength := 0.5) -> Material:
	var key := "%s_%.2f" % [c.to_html(), strength]
	if not _rims.has(key):
		var m := ShaderMaterial.new()
		m.shader = RimShader
		m.set_shader_parameter("tint", c)
		m.set_shader_parameter("strength", strength)
		_rims[key] = m
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _rims[key]
	return _rims[key]


## A column (r_bot to r_top over height), climbing rings of the given radii (count each)
## and an optional flat halo [inner, outer], for pad_energy.gdshader.
static func energy_mesh(r_bot: float, r_top: float, height: float, rings: Array, count: int, halo := []) -> ArrayMesh:
	var key := "e%.3f_%.3f_%.3f_%s_%d_%s" % [r_bot, r_top, height, rings, count, halo]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 32
	var band := func(r0: float, y0: float, r1: float, y1: float, kind: float, phase: float) -> void:
		for s in sides:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var f: float = float(s + q[0]) / sides
				var o := Vector3(cos(f * TAU), 0, sin(f * TAU))
				var r: float = r1 if q[1] == 1 else r0
				st.set_normal(o)
				st.set_uv(Vector2(f, q[1]))
				st.set_uv2(Vector2(kind, phase))
				st.add_vertex(o * r + Vector3.UP * (y1 if q[1] == 1 else y0))
	if height > 0.0:
		band.call(r_bot, 0.0, r_top, height, 0.0, 0.0)
	for r in rings:
		for i in count:
			band.call(r, 0.0, r, 0.035 + 0.02 * r, 1.0, float(i) / count)
	if halo.size() == 2:
		band.call(halo[0], 0.0, halo[1], 0.0, 2.0, 0.0)
	var m := st.commit()
	# the rings move in the shader: give the mesh room so it isn't dropped at the screen edge
	m.custom_aabb = AABB(Vector3(-2, -0.2, -2) * maxf(r_top, 1.0), Vector3(4, 0, 4) * maxf(r_top, 1.0) + Vector3(0, height + 2.0, 0))
	_meshes[key] = m
	return m


static func _stand_mesh(r: float, h: float) -> ArrayMesh:
	var key := "s%.3f_%.3f" % [r, h]
	if _meshes.has(key):
		return _meshes[key]
	var k := MeshKit.new()
	var dark := Color(0.13, 0.14, 0.15)
	var body := Color(0.27, 0.30, 0.31)
	var pale := Color(0.37, 0.40, 0.41)
	var well := Color(0.10, 0.11, 0.12)
	k.lathe(Transform3D.IDENTITY, [
		[r, 0.0, dark, 0.0, 0.0],
		[r, h * 0.12, dark, 0.0, 0.0],
		[r * 0.97, h * 0.17, dark, 0.0, 0.0],
		[r * 0.93, h * 0.17, dark, 0.0, 0.0],
		[r * 0.86, h * 0.56, body, 0.0, 0.0],
		[r * 0.845, h * 0.56, dark, 0.35, 0.0],
		[r * 0.845, h * 0.57, dark, 1.0, 0.0],
		[r * 0.845, h * 0.67, dark, 1.0, 0.0],     # the lit groove
		[r * 0.845, h * 0.68, dark, 0.35, 0.0],
		[r * 0.87, h * 0.70, dark, 0.0, 0.0],
		[r * 0.87, h * 0.93, pale, 0.0, 0.0],
		[r * 0.845, h * 1.0, pale, 0.0, 0.0],
		[r * 0.66, h * 1.0, pale, 0.0, 0.0],
		[r * 0.64, h * 0.95, dark, 0.15, 0.0],
		[r * 0.62, h * 0.70, well, 0.5, 0.0],
		[r * 0.60, h * 0.62, well, 1.0, 0.0],      # light round the foot of the well
		[r * 0.55, h * 0.60, well, 1.0, 0.0],
		[r * 0.54, h * 0.60, well, 0.28, 0.0],
		[r * 0.24, h * 0.56, well, 0.12, 0.0],
		[r * 0.23, h * 0.66, body, 0.0, 0.0],
		[r * 0.15, h * 0.70, body, 0.0, 0.0],
		[r * 0.145, h * 0.69, dark, 0.8, 0.0],
		[0.0, h * 0.71, dark, 0.8, 0.0],
	], 40)
	for i in 4:   # clamps over the rim
		var b := Basis(Vector3.UP, TAU * i / 4.0 + PI / 4.0)
		var lean := Basis(Vector3.RIGHT, 0.0)
		k.box(Transform3D(b * lean, b * Vector3(0, h * 0.30, r * 0.93)), Vector3(r * 0.34, h * 0.60, r * 0.13), body.darkened(0.25), 0.012)
		k.box(Transform3D(b, b * Vector3(0, h * 0.80, r * 0.80)), Vector3(r * 0.24, h * 0.48, r * 0.30), body, 0.014)
		k.box(Transform3D(b, b * Vector3(0, h * 0.80, r * 0.953)), Vector3(r * 0.10, h * 0.26, 0.008), dark, 0.0, 0.9)
		for x in [-0.12, 0.12]:
			k.bolt(b * Vector3(r * x, h * 0.42, r * 0.995), b * Vector3.BACK, 0.013)
	var m := k.commit()
	_meshes[key] = m
	return m
