extends Node
## Server Farm, graphics swarm wave 2 (2026-12-22): the cabinets, and everything that makes the
## hall read as a working building instead of grey boxes. Each block of work is one merged mesh.
##   racks     hundreds of cabinets with painted fronts and blinking lights (3 multimeshes in all)
##   hall      ducts and beams under the roof, cable bundles, rack-top trays, shutter housings
##   wings     round pipes with flanges, tank bands, the dock's roller door, door frames
##   yard      pump skids, the pipe rack, lamp brackets, painted lines and drains
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.

const MeshKit := preload("res://scripts/art/mesh_kit.gd")
const RackShader := preload("res://shaders/data_centre_rack.gdshader")
const MetalShader := preload("res://shaders/worn_metal.gdshader")
const TEX := "res://assets/textures/data_centre/"

const GREY := Color(0.30, 0.33, 0.37)
const DARK := Color(0.10, 0.115, 0.135)
const GALV := Color(0.42, 0.45, 0.48)
const BLUE := Color(0.10, 0.24, 0.36)
const TEAL := Color(0.09, 0.30, 0.32)
const YELLOW := Color(0.72, 0.46, 0.06)
const HX := 30.0
const HZ := 20.0
const HH := 8.0

var map: Node3D
var _rng := RandomNumberGenerator.new()


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--detail-check") or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/data_centre.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


func _ready() -> void:
	map = get_parent() as Node3D
	await get_tree().process_frame   # the map's own _ready runs after this one
	if not is_inside_tree():
		return
	_rng.seed = 4711
	_racks()
	_hall()
	_wings()
	_yard()
	for i in 8:   # the trim kit builds its trims a few physics frames in
		await get_tree().physics_frame
	if is_instance_valid(map):
		_mend_trims()


## The trim kit's pieces on one side of each wall come out inside-out (mirrored, so their
## triangles face the wrong way): jagged, wrongly lit strips. Turn those triangles round.
func _mend_trims() -> void:
	for n in map.get_children():
		var mi := n as MeshInstance3D
		if mi == null or not str(mi.name).begins_with("Trim") and not str(mi.name).begins_with("@MeshInstance3D") or mi.mesh == null:
			continue
		var mat := mi.material_override as ShaderMaterial
		if mat == null or mi.mesh.get_surface_count() != 1:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # flat on the walls: no shadow to see
		var a: Array = mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix := PackedInt32Array(range(v.size()))
		if a[Mesh.ARRAY_INDEX] != null and (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			ix = a[Mesh.ARRAY_INDEX]
		var turned := 0
		for t in range(0, ix.size(), 3):
			var p := v[ix[t]]
			if (v[ix[t + 1]] - p).cross(v[ix[t + 2]] - p).dot(nr[ix[t]]) > 0.0:   # Godot's fronts run clockwise
				var k := ix[t + 1]
				ix[t + 1] = ix[t + 2]
				ix[t + 2] = k
				turned += 1
		if OS.get_cmdline_user_args().has("--detail-check"):
			print("TRIM MEND %s turned %d of %d" % [mi.name, turned, ix.size() / 3])
		if turned == 0:
			continue
		a[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mi.mesh = am


func _metal(wear := 0.6, rust := 0.12, metal := 0.3, rough := 0.5, dirt := 0.12) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = MetalShader
	m.set_shader_parameter("wear_noise", load("res://assets/fx/wear_noise.png"))
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("rust", rust)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("dirt", dirt)
	return m


func _put(k: RefCounted, name_: String, mat: Material, shadow := false) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = k.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


# ---------------------------------------------------------------- cabinets

## Local space: x across the front, y up, +z out into the aisle, 0 = the middle of the row.
func _quad(st: SurfaceTool, p: Array, n: Vector3, c: Color, part := 0.0, uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]) -> void:
	var order := [0, 1, 2, 0, 2, 3] if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_normal(n)
		st.set_color(c)
		st.set_uv(uvs[i])
		st.set_uv2(Vector2(part, 0))
		st.add_vertex(p[i])


## A box's front and four sides (nobody sees its back).
func _block(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, c: Color, part := 0.0) -> void:
	_quad(st, [Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], Vector3.BACK, c, part)
	if z1 - z0 < 0.004:
		return
	_quad(st, [Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], Vector3.LEFT, c)
	_quad(st, [Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0)], Vector3.RIGHT, c)
	_quad(st, [Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], Vector3.UP, c)
	_quad(st, [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], Vector3.DOWN, c)


func _cabinet(w: float, door: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := w / 2.0
	var post := Color(0.075, 0.085, 0.10)
	var z := 0.575 if door else 0.485
	_block(st, -h + 0.004, -h + 0.03, 0.0, 2.39, 0.47, 0.6, post)
	_block(st, h - 0.03, h - 0.004, 0.0, 2.39, 0.47, 0.6, post)
	_block(st, -h + 0.03, h - 0.03, 2.27, 2.39, 0.47, 0.597, post * 1.25)
	_block(st, -h + 0.03, h - 0.03, 0.0, 0.10, 0.47, 0.585, post * 0.7)
	for k in 4:   # plinth slots
		_block(st, -0.2, 0.2, 0.02 + k * 0.018, 0.028 + k * 0.018, 0.585, 0.588, Color(0.01, 0.01, 0.012))
	_quad(st, [Vector3(-h + 0.03, 0.10, z), Vector3(h - 0.03, 0.10, z), Vector3(h - 0.03, 2.27, z), Vector3(-h + 0.03, 2.27, z)], Vector3.BACK, Color.WHITE, 1.0)
	_block(st, -0.10, 0.10, 2.325, 2.343, 0.597, 0.604, Color.WHITE, 2.0)   # status bar over the door
	if door:
		_block(st, h - 0.085, h - 0.055, 1.02, 1.36, 0.578, 0.592, Color(0.05, 0.055, 0.06))   # handle: backplate, grip, lock
		_block(st, h - 0.080, h - 0.060, 1.06, 1.27, 0.592, 0.625, Color(0.26, 0.28, 0.30))
		_block(st, h - 0.078, h - 0.062, 1.30, 1.318, 0.592, 0.597, Color(0.4, 0.9, 0.5), 2.0)
		for y in [0.35, 1.2, 2.05]:
			_block(st, -h + 0.024, -h + 0.044, y, y + 0.09, 0.575, 0.606, Color(0.17, 0.185, 0.20))
	else:         # open: you look into the frame, with lit rails
		for s in [-1.0, 1.0]:
			_quad(st, [Vector3(s * (h - 0.03), 0.1, 0.485), Vector3(s * (h - 0.03), 0.1, 0.6), Vector3(s * (h - 0.03), 2.27, 0.6), Vector3(s * (h - 0.03), 2.27, 0.485)], Vector3(-s, 0, 0), post * 0.8)
	return st.commit()


## The panel that closes off the end of a row, with louvres and a tall light at its edge.
func _row_end() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.13, 0.15, 0.175)
	_block(st, -0.6, 0.6, 0.0, 2.39, -0.06, 0.004, c * 0.55)
	for b in [[-0.6, -0.52, 0.0, 2.39], [0.52, 0.6, 0.0, 2.39], [-0.52, 0.52, 2.27, 2.39], [-0.52, 0.52, 0.0, 0.12], [-0.52, 0.52, 1.16, 1.22], [-0.025, 0.025, 0.12, 1.16]]:
		_block(st, b[0], b[1], b[2], b[3], 0.004, 0.024, c)
	for b in [[-0.505, -0.04, 0.135, 1.145], [0.04, 0.505, 0.135, 1.145]]:
		_block(st, b[0], b[1], b[2], b[3], 0.004, 0.013, c * 0.85)
	for k in 13:   # louvres
		var y := 1.30 + k * 0.07
		_quad(st, [Vector3(-0.44, y, 0.022), Vector3(0.44, y, 0.022), Vector3(0.44, y + 0.05, 0.005), Vector3(-0.44, y + 0.05, 0.005)], Vector3(0, 0.32, 0.947), c * 1.3)
	_block(st, 0.545, 0.572, 0.22, 2.17, 0.024, 0.03, Color(0.85, 0.85, 0.85), 2.0)
	return st.commit()


func _racks() -> void:
	var m := ShaderMaterial.new()
	m.shader = RackShader
	m.set_shader_parameter("front_tex", load(TEX + "dc_rack.jpg"))
	m.set_shader_parameter("front_n", load(TEX + "dc_rack_n.png"))
	m.set_shader_parameter("led_tex", load(TEX + "dc_rack_led.png"))
	(map.get("rack_mats") as Array).append(m)
	var end_mesh := _row_end()
	var rows := {}
	for r in map.get("rack_rows"):
		if not rows.has(r[2]):
			rows[r[2]] = []
		rows[r[2]].append(r)
	var ends: Array = []
	var shut: Array = []
	var bare: Array = []
	var closed := _cabinet(0.612, true)
	var open := _cabinet(0.612, false)
	for z in rows:
		for r in rows[z]:
			var x0: float = r[0]
			var x1: float = r[1]
			var n := int(round((x1 - x0) / 0.612))
			var w := (x1 - x0) / n
			for f in [0.0, PI]:
				var variant := 0
				var left := 0
				for i in n:
					if left <= 0:   # same kind in twos and threes, as racks are bought
						variant = [0, 0, 0, 6, 6, 1, 2, 2, 3, 4, 5, 7][_rng.randi() % 12]
						left = 1 if variant in [1, 4, 7] else _rng.randi_range(1, 3)
					left -= 1
					var b := Basis(Vector3.UP, f).scaled_local(Vector3(w / 0.612, 1, 1))
					var xf := Transform3D(b, Vector3(x0 + w * (i + 0.5), 0, z))
					var hue := _rng.randf()
					(shut if variant in [0, 1, 6] else bare).append([xf, Color(variant / 8.0, _rng.randf(), hue, _rng.randf())])
			for e in [[x0 - 0.002, -PI / 2.0], [x1 + 0.002, PI / 2.0]]:
				ends.append([Transform3D(Basis(Vector3.UP, e[1]), Vector3(e[0], 0, z)), Color(0, _rng.randf(), 0.3, 0.5)])
	_multi(closed, shut, m)
	_multi(open, bare, m)
	_multi(end_mesh, ends, m)


func _multi(mesh: Mesh, list: Array, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_custom_data(i, list[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the dark body behind throws it
	add_child(mi)


# ---------------------------------------------------------------- the hall

func _hall() -> void:
	var k := MeshKit.new()
	# roof beams across the hall
	for x: float in [-17.5, -12.5, -7.5, -2.5, 2.5, 7.5, 12.5, 17.5]:
		k.box(_at(x, HH - 0.05, 0), Vector3(0.26, 0.05, HZ * 2 - 0.6), DARK * 1.3, 0.0)
		k.box(_at(x, HH - 0.2, 0), Vector3(0.05, 0.30, HZ * 2 - 0.6), DARK * 1.1, 0.0)
		k.box(_at(x, HH - 0.36, 0), Vector3(0.26, 0.04, HZ * 2 - 0.6), DARK * 1.4, 0.0)
	# air ducts over the rack rows, flanged every 2 m, with a grille under each length
	for z: float in [-15.4, -9.0, 9.0, 15.4]:
		k.box(_at(0, HH - 0.72, z), Vector3(37.0, 0.55, 0.95), GALV, 0.02)
		for i in 19:
			var x := -18.0 + i * 2.0
			k.box(_at(x, HH - 0.72, z), Vector3(0.05, 0.63, 1.03), GALV * 0.8, 0.006, 0.0, 0.25)
			if i < 18 and i % 2 == 0:
				k.box(_at(x + 1.0, HH - 1.0, z), Vector3(0.9, 0.05, 0.6), GREY, 0.006)
				for s in 5:
					k.box(_at(x + 1.0, HH - 1.03, z - 0.2 + s * 0.1), Vector3(0.8, 0.02, 0.035), DARK * 0.4, 0.0)
		for x: float in [-14.0, -7.0, 0.0, 7.0, 14.0]:   # hangers
			for s in [-0.53, 0.53]:
				k.box(_at(x + 0.6, HH - 0.55, z + s), Vector3(0.025, 1.0, 0.012), GREY, 0.0)
	# sprinkler mains with drops, beside the middle light
	for z: float in [-3.6, 3.6]:
		k.tube(Vector3(-19.5, HH - 0.5, z), Vector3(19.5, HH - 0.5, z), 0.045, Color(0.36, 0.05, 0.035), 8)
		for i in 13:
			k.tube(Vector3(-18.0 + i * 3.0, HH - 0.54, z), Vector3(-18.0 + i * 3.0, HH - 0.72, z), 0.016, Color(0.5, 0.4, 0.2), 6)
	# shutter housings over the main aisle: end plates, hazard lip, bolts
	for x: float in [-10.0, 10.0]:
		for s in [-1.0, 1.0]:
			k.box(_at(x, HH - 0.55, s * 4.62), Vector3(0.95, 1.1, 0.08), GREY, 0.012)
			k.box(_at(x + s * 0.41, HH - 0.98, 0), Vector3(0.04, 0.12, 9.1), YELLOW * 0.8, 0.01)
			for j in 8:
				k.box(_at(x + s * 0.42, HH - 0.5, -4.0 + j * 1.14), Vector3(0.05, 0.9, 0.07), GREY * 1.1, 0.008)
	# fibre trays along the tops of the rows, and bundles dropping into them from the trays above
	for r in map.get("rack_rows"):
		var x0: float = r[0]
		var x1: float = r[1]
		var z: float = r[2]
		var ln := x1 - x0 - 0.8
		k.box(_at((x0 + x1) / 2.0, 2.52, z), Vector3(ln, 0.03, 0.34), GALV * 0.7, 0.0)
		for s in [-0.17, 0.17]:
			k.box(_at((x0 + x1) / 2.0, 2.545, z + s), Vector3(ln, 0.07, 0.015), GREY, 0.0)
		for s in 3:
			k.tube(Vector3(x0 + 0.5, 2.555, z - 0.1 + s * 0.09), Vector3(x1 - 0.5, 2.555, z - 0.1 + s * 0.09), 0.026, [BLUE, YELLOW * 0.7, TEAL][s], 6)
		if absf(z) < 6.0:
			continue
		var tz := signf(z) * (7.0 if absf(z) < 11.0 else 11.0)
		for i in 2:
			var x := lerpf(x0, x1, 0.27 + 0.46 * i) + _rng.randf_range(-0.6, 0.6)
			for c in 5:
				var col: Color = [BLUE * 1.3, YELLOW, TEAL, Color(0.45, 0.47, 0.5), BLUE][(c + i) % 5]
				var o := Vector3(cos(c * 1.257), 0, sin(c * 1.257)) * 0.022   # a round bundle
				var a := Vector3(x, HH - 2.35, tz) + o
				var b := Vector3(x + 0.05, 2.58, z) + o
				var prev := a
				for s in range(1, 15):
					var t := s / 14.0
					var p := Vector3(lerpf(a.x, b.x, t), 0, 0)
					p.z = lerpf(a.z, b.z, smoothstep(0.0, 0.55, t))
					p.y = lerpf(a.y, b.y, smoothstep(0.15, 1.0, t)) - sin(t * PI) * 0.12
					k.tube(prev, p, 0.015, col, 5)
					prev = p
	_put(k, "HallMetal", _metal(0.35, 0.06, 0.35, 0.48))


# ---------------------------------------------------------------- the wings

func _pipe(k: RefCounted, a: Vector3, b: Vector3, r: float, col: Color, joint := 2.5, sides := 14) -> void:
	k.tube(a, b, r, col, sides)
	var d := (b - a).normalized()
	var ln := a.distance_to(b)
	var n := maxi(1, int(ln / joint))
	for i in n + 1:
		var p := a + d * clampf(ln * i / n, 0.03, ln - 0.03)
		k.tube(p - d * 0.028, p + d * 0.028, r * 1.32, col * 0.8, sides, 0.15)


func _wheel(k: RefCounted, at: Vector3, axis: Vector3, r: float) -> void:
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var red := Color(0.45, 0.05, 0.03)
	for i in 10:
		var a := TAU * i / 10.0
		var b := TAU * (i + 1) / 10.0
		k.tube(at + (u * cos(a) + v * sin(a)) * r, at + (u * cos(b) + v * sin(b)) * r, 0.014, red, 6)
	for i in 3:
		var a := PI * i / 3.0
		k.tube(at + (u * cos(a) + v * sin(a)) * r, at - (u * cos(a) + v * sin(a)) * r, 0.010, red, 5)
	k.tube(at - axis * 0.12, at, 0.02, GREY, 6)


func _wings() -> void:
	var k := MeshKit.new()
	# chilled water mains under the cooling plant's roof
	for z: float in [-18.0, -1.0, 17.0]:
		_pipe(k, Vector3(-29.7, HH - 1.85, z), Vector3(-20.3, HH - 1.85, z), 0.16, TEAL)
	for x: float in [-28.5, -21.5]:
		_pipe(k, Vector3(x, HH - 1.4, -HZ + 0.4), Vector3(x, HH - 1.4, HZ - 0.4), 0.22, BLUE, 3.0, 16)
		_pipe(k, Vector3(x + (0.52 if x < -25.0 else -0.52), HH - 1.35, -HZ + 0.4), Vector3(x + (0.52 if x < -25.0 else -0.52), HH - 1.35, HZ - 0.4), 0.13, GALV, 3.0)
		for i in 9:   # trapeze hangers
			var z := -17.6 + i * 4.4
			k.box(_at(x, HH - 1.68, z), Vector3(1.5, 0.06, 0.08), GREY, 0.0)
			for s in [-0.7, 0.7]:
				k.box(_at(x + s, HH - 0.84, z), Vector3(0.02, 1.7, 0.02), GREY, 0.0)
	for z: float in [-12.0, 6.0]:   # drops down to the chillers, above head height
		_pipe(k, Vector3(-23.2, 2.85, z - 0.6), Vector3(-23.2, HH - 1.4, z - 0.6), 0.13, BLUE, 1.6)
		_pipe(k, Vector3(-23.2, HH - 1.4, z - 0.6), Vector3(-21.5, HH - 1.4, z - 0.6), 0.13, BLUE, 1.6)
		_wheel(k, Vector3(-23.2, 4.6, z - 0.36), Vector3.BACK, 0.16)
	# tanks: bands, lid, ladder on the wall side, a gauge
	for z: float in [-16.5, 13.5]:
		for y: float in [0.06, 1.25, 2.5, 3.75, 4.94]:
			k.lathe(_at(-27.5, y, z), [[1.405, -0.05, GREY, 0.0, 0.0], [1.44, -0.05, GREY, 0.0, 0.0], [1.44, 0.05, GREY, 0.0, 0.0], [1.40, 0.05, GREY, 0.0, 0.0]], 40)
		k.lathe(_at(-27.5, 5.0, z), [[1.4, 0.0, GALV, 0.0, 0.0], [1.2, 0.22, GALV, 0.0, 0.0], [0.5, 0.38, GALV, 0.0, 0.0], [0.0, 0.42, GALV, 0.0, 0.0]], 32)
		_pipe(k, Vector3(-27.5, 5.3, z), Vector3(-27.5, HH - 1.4, z), 0.12, BLUE, 1.2)
		_pipe(k, Vector3(-27.5, HH - 1.4, z), Vector3(-28.5, HH - 1.4, z), 0.12, BLUE, 1.2)
		k.box(_at(-26.09, 1.75, z), Vector3(0.05, 0.36, 0.28), DARK, 0.01)
		k.lathe(Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(-26.06, 1.8, z)).rotated_local(Vector3.RIGHT, PI), [[0.10, 0.0, GREY, 0.0, 0.4], [0.10, 0.03, GREY, 0.0, 0.4], [0.085, 0.032, Color(0.75, 0.77, 0.75), 0.0, 0.0], [0.0, 0.032, Color(0.75, 0.77, 0.75), 0.0, 0.0]], 18)
	# the dock's roller door, set on the east wall between z 7 and 13
	var fx := HX - 0.25
	for i in 13:
		var y := 0.28 + i * 0.3
		k.box(Transform3D(Basis(Vector3.BACK, 0.1), Vector3(fx - 0.10, y, 10.0)), Vector3(0.04, 0.31, 5.6), Color(0.33, 0.37, 0.41) * (0.92 + 0.1 * _rng.randf()), 0.006)
	for s in [-1.0, 1.0]:
		k.box(_at(fx - 0.09, 2.05, 10.0 + s * 2.9), Vector3(0.18, 4.1, 0.2), GREY, 0.012)
		k.box(_at(fx - 0.185, 1.0, 10.0 + s * 2.9), Vector3(0.02, 1.9, 0.21), YELLOW, 0.006)
	k.box(_at(fx - 0.17, 4.2, 10.0), Vector3(0.34, 0.5, 6.1), GREY, 0.02)
	k.box(_at(fx - 0.10, 0.07, 10.0), Vector3(0.12, 0.12, 5.6), DARK * 0.5, 0.01)
	k.box(_at(fx - 0.05, 1.5, 13.45), Vector3(0.1, 0.42, 0.26), YELLOW * 0.9, 0.012)   # its control box
	k.lathe(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(fx - 0.1, 1.58, 13.45)), [[0.035, 0.0, Color(0.05, 0.3, 0.1), 0.0, 0.0], [0.03, 0.03, Color(0.05, 0.4, 0.12), 0.0, 0.0], [0.0, 0.032, Color(0.05, 0.4, 0.12), 0.0, 0.0]], 12)
	k.lathe(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(fx - 0.1, 1.44, 13.45)), [[0.045, 0.0, Color(0.5, 0.03, 0.02), 0.0, 0.0], [0.04, 0.04, Color(0.6, 0.04, 0.03), 0.0, 0.0], [0.0, 0.042, Color(0.6, 0.04, 0.03), 0.0, 0.0]], 12)
	# frames round every door through the wing walls
	for x: float in [-20.0, 20.0]:
		for z: float in [-15.0, 0.0, 15.0]:
			for f in [-1.0, 1.0]:
				var px: float = x + f * 0.27
				for s in [-1.0, 1.0]:
					k.box(_at(px, 1.65, z + s * 1.72), Vector3(0.06, 3.3, 0.22), GREY * 0.85, 0.012)
					k.box(_at(px + f * 0.032, 0.62, z + s * 1.72), Vector3(0.012, 1.15, 0.2), YELLOW, 0.0)
				k.box(_at(px, 3.46, z), Vector3(0.08, 0.28, 3.9), GREY * 0.85, 0.012)
	# control room window: sill and head
	for w in [[7.0, -18.3, 3.3], [7.0, -7.5, 11.7], [5.0, -18.3, 3.3], [5.0, -12.8, 1.2], [5.0, -5.7, 8.2]]:   # not across the gantry's doorway
		k.box(_at(20.0, w[0], w[1]), Vector3(0.62, 0.09, w[2]), GREY, 0.015)
	# service mains under the dock's roof
	_pipe(k, Vector3(29.3, HH - 0.9, -5.5), Vector3(29.3, HH - 0.9, 19.6), 0.15, GALV, 3.0)
	_pipe(k, Vector3(28.9, HH - 0.9, -5.5), Vector3(28.9, HH - 0.9, 19.6), 0.08, Color(0.36, 0.05, 0.035), 3.0)
	k.box(_at(21.6, HH - 0.8, 6.8), Vector3(0.9, 0.6, 25.4), GALV, 0.02)
	for i in 13:
		k.box(_at(21.6, HH - 0.8, -5.5 + i * 2.05), Vector3(0.98, 0.68, 0.05), GALV * 0.8, 0.006, 0.0, 0.2)
	_put(k, "WingMetal", _metal(0.5, 0.08, 0.3, 0.46))


# ---------------------------------------------------------------- the yard

func _yard() -> void:
	var k := MeshKit.new()
	for z0: float in [-7.0, 9.0]:   # pump skids, filling the block they stand for
		var o := Vector3(-38.0, 0.0, z0 + 3.4)
		k.box(Transform3D(Basis.IDENTITY, o + Vector3(0, 0.08, 0)), Vector3(2.0, 0.16, 0.8), DARK, 0.015)
		k.box(Transform3D(Basis.IDENTITY, o + Vector3(-0.62, 0.66, 0)), Vector3(0.72, 1.02, 0.74), GREY, 0.02)   # control cabinet
		for s in [-1.0, 1.0]:
			k.box(Transform3D(Basis.IDENTITY, o + Vector3(-0.62, 0.78, s * 0.374)), Vector3(0.6, 0.66, 0.012), GREY * 1.15, 0.004)
			for i in 6:
				k.box(Transform3D(Basis.IDENTITY, o + Vector3(-0.62, 0.56 + i * 0.06, s * 0.383)), Vector3(0.42, 0.025, 0.012), DARK * 0.4, 0.0)
			# motor and pump: a finned drum lying along x on each side
			var c := o + Vector3(0.36, 0.0, s * 0.2)
			for y: float in [0.42, 0.88]:
				k.tube(c + Vector3(-0.6, y, 0), c + Vector3(0.12, y, 0), 0.19, BLUE, 16)
				for i in 7:
					k.tube(c + Vector3(-0.52 + i * 0.085, y, 0), c + Vector3(-0.50 + i * 0.085, y, 0), 0.212, BLUE * 0.8, 16)
				k.tube(c + Vector3(0.12, y, 0), c + Vector3(0.3, y, 0), 0.10, GALV, 12)
				k.tube(c + Vector3(0.3, y, 0), c + Vector3(0.6, y, 0), 0.195, TEAL, 16)
		k.box(Transform3D(Basis.IDENTITY, o + Vector3(0.36, 0.64, 0)), Vector3(1.24, 1.0, 0.1), DARK, 0.0)
		k.box(Transform3D(Basis.IDENTITY, o + Vector3(0.36, 1.14, 0)), Vector3(1.26, 0.06, 0.78), GREY, 0.012)
		_wheel(k, o + Vector3(0.75, 0.9, 0.41), Vector3.BACK, 0.1)
	# pipe rack along the hall wall
	for i in 3:
		_pipe(k, Vector3(-31.2, 3.3 + i * 0.36, -HZ + 1.0), Vector3(-31.2, 3.3 + i * 0.36, HZ - 1.0), [0.16, 0.13, 0.15][i], [BLUE, GALV, TEAL][i], 3.2, 16)
	for z: float in [-16.0, -10.0, -2.0, 4.0, 12.0, 17.0]:
		k.box(_at(-31.2, 4.05, z), Vector3(0.36, 0.08, 0.36), GREY, 0.012)
		k.box(_at(-31.2, 0.02, z), Vector3(0.5, 0.04, 0.5), GREY, 0.01)
		k.box(_at(-30.75, 3.1, z), Vector3(0.9, 0.09, 0.09), GREY, 0.01)
	# lamp brackets
	for p: Vector3 in [Vector3(-45.5, 4.5, -4.0), Vector3(-45.5, 4.5, 14.0), Vector3(-31.0, 5.5, -14.0), Vector3(-31.0, 5.5, 10.0)]:
		var s := -1.0 if p.x < -40.0 else 1.0
		k.box(_at(p.x + s * 0.02, p.y + 0.14, p.z), Vector3(0.62, 0.08, 0.92), DARK, 0.015)
		k.tube(p + Vector3(s * 0.25, 0.16, 0), p + Vector3(s * (0.45 if s < 0.0 else 0.8), -0.35, 0), 0.035, DARK, 8)
		if s < 0.0:
			k.tube(Vector3(-45.98, 3.3, p.z), p + Vector3(-0.45, -0.3, 0), 0.05, DARK, 8)
	# parapet cap and gutter on the hall roof edge, with downpipes
	k.box(_at(-30.3, HH + 0.5, 0), Vector3(0.7, 0.14, HZ * 2 + 1.6), GREY, 0.02)
	k.box(_at(-30.42, HH - 0.1, 0), Vector3(0.26, 0.2, HZ * 2), DARK * 1.4, 0.02)
	for z: float in [-12.4, -5.0, 2.5, 13.8]:
		k.tube(Vector3(-30.36, 0.1, z), Vector3(-30.36, HH - 0.2, z), 0.06, DARK * 1.4, 10)
		for y: float in [0.8, 2.6, 4.6, 6.6]:
			k.box(_at(-30.34, y, z), Vector3(0.18, 0.05, 0.2), GREY, 0.0)
	# drain channels in the slab
	for z: float in [-1.0, 15.5]:
		k.box(_at(-38.5, 0.008, z), Vector3(9.0, 0.02, 0.24), DARK * 0.5, 0.0)
		for i in 44:
			k.box(_at(-42.9 + i * 0.2, 0.022, z), Vector3(0.05, 0.012, 0.17), DARK * 1.6, 0.0)
	_put(k, "YardMetal", _metal(0.7, 0.2, 0.3, 0.5, 0.22))
	# worn painted lines: a walkway along the hall and boxes round the plant
	var p := MeshKit.new()
	var white := Color(0.55, 0.56, 0.54)
	for x: float in [-34.4, -32.4]:
		p.box(_at(x, 0.008, 6.5), Vector3(0.11, 0.012, 25.0), YELLOW, 0.0)
	for z0: float in [-7.0, 9.0]:
		for s in [-1.0, 1.0]:
			p.box(_at(-38.0, 0.008, z0 + 0.6 + s * 4.2), Vector3(7.0, 0.012, 0.1), white, 0.0)
	var lines := _metal(1.1, 0.0, 0.0, 0.7)
	lines.set_shader_parameter("cut", 0.4)
	lines.set_shader_parameter("dirt", 0.6)
	_put(p, "YardLines", lines)
