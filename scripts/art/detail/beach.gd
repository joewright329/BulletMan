extends Node3D
## Small visual fixes that belong to this map only (beach).
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.
##
## The map is built from boxes; this hides the ones that looked it and draws the same places
## properly: one sheet of sand with sloping banks, dunes and green hills instead of sand boxes,
## real boulders, planked docks, plank crates, thatched huts, a striped lifeguard canopy,
## a banded lighthouse and the bits the tide leaves behind. Everything solid stays as it was.
## (--detail-test runs it headless, to catch script errors.)

const Kit := preload("res://scripts/art/detail/beach_kit.gd")
const SandShader := preload("res://shaders/beach_sand.gdshader")
const RockShader := preload("res://shaders/beach_rock.gdshader")
const TEX := "res://assets/textures/beach/"
const RED := Color(0.72, 0.12, 0.08)
const WHITE := Color(0.95, 0.94, 0.9)
const IRON := Color(0.2, 0.2, 0.2)

var _map: Node3D
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _sand := Kit.new()      # everything made of sand
var _wood := Kit.new()      # bare timber
var _paint := Kit.new()     # painted timber
var _cloth := Kit.new()     # plain coloured bits: cloth, rope, shells, weed
var _bits := Kit.new()      # the same but tiny: no shadows
var _straw := Kit.new()     # thatch
var _rocks: Array = [[], [], [], [], [], []]   # transforms per boulder shape; the last two are small stones


static func attach(map: Node3D) -> void:
	var args := OS.get_cmdline_user_args()
	if (DisplayServer.get_name() == "headless" and not args.has("--detail-test")) or args.has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/beach.gd").new()
	n.name = "MapDetail"
	map.add_child(n)


func _ready() -> void:
	_map = get_parent() as Node3D
	await get_tree().physics_frame
	_hide_posts()   # before the trim kit gives them square bases
	for i in 8:   # after the trim and ramp kits have looked at the boxes, before they are merged
		await get_tree().physics_frame
	if not is_instance_valid(_map):
		return
	var t := Time.get_ticks_msec()
	_rng.seed = 2212
	_noise.seed = 77
	_noise.frequency = 0.08
	_hills.seed = 5
	_hills.frequency = 0.013
	_hills.fractal_octaves = 2
	_hide_boxes()
	_ground()
	_banks()
	_inland()
	_props()
	_shore_rocks()
	_docks()
	_huts()
	_shack()
	_towels()
	_lifeguard()
	_lighthouse()
	_tide_line()
	_buoys()
	_finish()
	if OS.get_cmdline_user_args().has("--detail-test"):
		print("DETAIL beach %d ms, corners sand=%d wood=%d paint=%d cloth=%d straw=%d rocks=%s" % [Time.get_ticks_msec() - t,
			_sand.v.size(), _wood.v.size(), _paint.v.size(), _cloth.v.size(), _straw.v.size(), _rocks.map(func(r: Array) -> int: return r.size())])


# ---------------------------------------------------------------- helpers

func _nz(x: float, z: float) -> float:   # about 0 to 1
	return clampf(_noise.get_noise_2d(x, z) * 0.9 + 0.5, 0.0, 1.0)


func _tone(lo := 0.85, hi := 1.1) -> Color:
	var k := _rng.randf_range(lo, hi)
	return Color(k, k * _rng.randf_range(0.97, 1.02), k * _rng.randf_range(0.94, 1.02))


func _row() -> int:
	return _rng.randi_range(0, 7)


func _pick(a: Array) -> Variant:
	return a[_rng.randi_range(0, a.size() - 1)]


func _turned(yaw: float, at := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), at)


func _tex_mat(tex: String, rough: float, two_sided := false) -> StandardMaterial3D:
	var m := _plain(rough, two_sided)
	m.albedo_texture = load(TEX + tex + ".jpg")
	m.normal_enabled = true
	m.normal_texture = load(TEX + tex + "_n.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _plain(rough: float, two_sided := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.metallic_specular = 0.3
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _hide_boxes() -> void:
	for n in _map.get_children() + _map.get_node("Island").get_children():
		var c := n as CSGShape3D
		if c == null:
			continue
		var m: Material = c.get("material")
		if m != null and (m == _map.sand or m == _map.wet_sand):
			c.visible = false
		elif m is ShaderMaterial and c is CSGBox3D:
			var t: Texture2D = (m as ShaderMaterial).get_shader_parameter("albedo_tex")
			if t != null and t.resource_path.ends_with("beach/grass.jpg"):
				c.visible = false
		elif c is CSGCylinder3D and (c as CSGCylinder3D).cone and (c as CSGCylinder3D).radius > 15.0:
			c.visible = false   # the far hills


## The square posts under the pier, the bridge and the lifeguard tower: round ones are drawn.
func _hide_posts() -> void:
	for n in _map.get_children() + _map.get_node("Lifeguard").get_children():
		var b := n as CSGBox3D
		if b != null and b.material == _map.wood and b.size.x < 0.31 and b.size.z < 0.31:
			b.visible = false


## Hides a holder's boxes whose size on one axis is this.
func _hide_sized(holder: Node, axis: int, size: float) -> void:
	for b in holder.get_children():
		if b is CSGBox3D and absf((b as CSGBox3D).size[axis] - size) < 0.01:
			(b as CSGBox3D).visible = false


func _finish() -> void:
	var sm := ShaderMaterial.new()
	sm.shader = SandShader
	sm.set_shader_parameter("albedo_tex", load(TEX + "sand.jpg"))
	sm.set_shader_parameter("normal_tex", load(TEX + "sand_n.png"))
	sm.set_shader_parameter("green_tex", load(TEX + "grass.jpg"))
	_sand.put(self, sm, "Sand", false)
	_wood.put(self, _tex_mat("deck", 0.85), "Timber", true, true)
	_paint.put(self, _tex_mat("paintboard", 0.6), "Paint", true, true)
	_straw.put(self, _tex_mat("thatch", 0.95, true), "Thatch", true, true)
	_cloth.put(self, _plain(0.8, true), "Cloth")
	_bits.put(self, _plain(0.8, true), "Bits", false)
	var rm := ShaderMaterial.new()
	rm.shader = RockShader
	rm.set_shader_parameter("albedo_tex", load(TEX + "boulder.jpg"))
	rm.set_shader_parameter("normal_tex", load(TEX + "boulder_n.png"))
	rm.set_shader_parameter("sand_tex", load(TEX + "sand.jpg"))
	# one MultiMesh per shape and quarter of the map, so what's behind you isn't drawn;
	# stones nobody gets near use fewer corners
	var groups := {}
	for i in _rocks.size():
		for t: Transform3D in _rocks[i]:
			var far := i < 4 and (absf(t.origin.x) > 44.0 or t.origin.z < -31.0)
			var key := [i % 2 if i < 4 and not far else i, far, t.origin.x > 0.0, t.origin.z > 4.0]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(t)
	var meshes := {}
	for key: Array in groups:
		var mk := [key[0], key[1]]
		if not meshes.has(mk):
			meshes[mk] = _boulder(key[0], key[1])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[mk]
		mm.instance_count = groups[key].size()
		for k in groups[key].size():
			mm.set_instance_transform(k, groups[key][k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Boulders"
		mmi.multimesh = mm
		mmi.material_override = rm
		if key[0] > 3 or key[1]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi, true)


# ---------------------------------------------------------------- sand

func _flat(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> void:
	var nr := Vector3(0, z1 - z0, y0 - y1).normalized()
	_sand.patch(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), nr, Color(0, 1, 0))


func _ground() -> void:
	_flat(-46, 46, 5, 36, 0, 0)
	_flat(-46, -30, -34, 5, 0, 0)
	_flat(30, 46, -34, 5, 0, 0)
	_flat(-7, 7, -20, -8, 0.5, 0.5)
	_flat(-30, 30, -3, 5, -4, 0)
	_flat(-30, 30, -34, -3, -4, -4)
	_flat(-2, 2, -5, 1, -2, -2)
	_flat(-2, 2, -8.2, 0.9, 0.5, -2)


## The shape of a bank: metres out from the edge, share of the drop. The first two sit on the land.
const PROFILE := [[-0.5, -0.06], [-0.18, 0.025], [0.06, 0.0], [0.3, 0.07], [0.55, 0.17], [0.85, 0.32], [1.15, 0.52], [1.5, 0.76], [1.85, 1.0]]


## A sloping sand bank down from an edge. pts: points on the edge, out: which way is open.
func _bank(pts: Array, out: Array, bottom: float, wide := 1.0) -> void:
	var rows: Array = []
	var cols: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var o: Vector3 = out[i]
		var line: Array = []
		var cl: Array = []
		var drop := p.y - bottom
		var k := wide * _bank_width(p, o)
		for j in PROFILE.size():
			var a: float = PROFILE[j][0]
			var y: float = PROFILE[j][1]
			var q := p + o * (a * k if a > 0.0 else a)
			q.y = p.y - y * drop if j > 1 else p.y + y
			if j > 2 and j < PROFILE.size() - 1:
				var b := _nz(q.x * 9.0, q.z * 9.0 + q.y * 7.0) - 0.5
				q += o * b * 0.35 + Vector3(0, b * 0.22, 0)
			line.append(q)
			cl.append(Color(0, 1.0 if j < 3 else 0.94, 0))
		rows.append(line)
		cols.append(cl)
	_sand.grid(rows, cols, Vector3.UP)


## Banks along a line of corners, rounding each outside corner. normals: one per side.
func _edge(corners: Array, normals: Array, bottom: float) -> void:
	var pts: Array = []
	var out: Array = []
	for i in corners.size() - 1:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[i + 1]
		var steps := maxi(2, int(a.distance_to(b) / 0.6))
		for s in steps + 1:
			pts.append(a.lerp(b, float(s) / steps))
			out.append(normals[i])
		if i + 1 < normals.size():
			for s in range(1, 5):
				pts.append(b)
				out.append((normals[i] as Vector3).slerp(normals[i + 1], s / 5.0))
	_bank(pts, out, bottom)


func _banks() -> void:
	const F := -4.2
	for s: float in [-1.0, 1.0]:
		# both headlands, then along their sea side
		_edge([Vector3(s * 30, 0, 5), Vector3(s * 30, 0, -34), Vector3(s * 75, 0, -34)], [Vector3(-s, 0, 0), Vector3(0, 0, -1)], F)
		# the ramp up from the sandbar, and the bar
		var pts: Array = []
		var out: Array = []
		for i in 19:
			var z := lerpf(-7.4, 1.0, i / 18.0)
			pts.append(Vector3(s * 2.0, maxf(lerpf(0.5, -2.0, (z + 8.2) / 9.1), -2.0) - 0.01, z))
			out.append(Vector3(s, 0, 0))
		_bank(pts, out, F, 0.8)
	_edge([Vector3(-7, 0.5, -8), Vector3(-7, 0.5, -20), Vector3(7, 0.5, -20), Vector3(7, 0.5, -8), Vector3(-7, 0.5, -8), Vector3(-7, 0.5, -8.6)],
		[Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)], F)


## Height of the land outside the playing area: a dune line, then green hills.
func _land(x: float, z: float) -> float:
	var back := smoothstep(33.6, 35.4, z) * (1.5 + 0.9 * _nz(x * 2.2, 4.0)) * lerpf(1.0, 0.65, smoothstep(37.0, 42.0, z))
	var sides := smoothstep(47.0, 55.0, absf(x)) * (0.5 + 1.8 * _nz(x * 1.3, z * 1.3))
	var h := maxf(back, sides)
	h += smoothstep(38.0, 60.0, z) * 2.2 * _nz(x, z)
	var far := maxf(smoothstep(70.0, 135.0, z), smoothstep(70.0, 135.0, absf(x)) * smoothstep(-34.0, 0.0, z) * 0.8)
	h += far * (5.0 + 27.0 * smoothstep(-0.35, 0.65, _hills.get_noise_2d(x, z)) + 2.5 * _nz(x * 0.6, z * 0.6))
	if z < -30.0:
		h *= smoothstep(-34.0, -30.0, z)
	return h


func _sheet(xs: Array, zs: Array) -> void:
	var rows: Array = []
	var cols: Array = []
	for z: float in zs:
		var line: Array = []
		var cl: Array = []
		for x: float in xs:
			var h := _land(x, z)
			line.append(Vector3(x, h, z))
			var g := maxf(smoothstep(35.5, 47.0, z), smoothstep(50.0, 64.0, absf(x)) * smoothstep(-30.0, -18.0, z))
			cl.append(Color(clampf(g * 0.72 + g * maxf(z, absf(x) * 0.8) * 0.0026, 0.0, 1.0), lerpf(0.9, 1.05, clampf(h / 6.0, 0.0, 1.0)), 0))
		rows.append(line)
		cols.append(cl)
	_sand.grid(rows, cols, Vector3.UP)


func _span(a: float, b: float, step: float) -> Array:
	var out: Array = []
	var k := int(ceil((b - a) / step))
	for i in k + 1:
		out.append(lerpf(a, b, float(i) / k))
	return out


func _inland() -> void:
	_sheet(_span(-46, 46, 1.2), _span(33.6, 44, 0.45))
	_sheet(_span(-46, 46, 4.0), _span(43.6, 60, 2.6) + _span(66, 165, 9.0))
	for s: float in [-1.0, 1.0]:
		var xs := (_span(46, 66, 2.0) + _span(72, 165, 9.0)).map(func(x: float) -> float: return x * s)
		_sheet(xs, _span(-34, 34, 2.6) + _span(35.5, 60, 1.6) + _span(66, 165, 9.0))
	# palm groves behind the dunes and out along the headlands: cheap ones, seen from afar
	var k := Kit.new()
	var groups := [Vector3(-30, 0, 43), Vector3(-9, 0, 42), Vector3(14, 0, 44), Vector3(33, 0, 42)]
	for i in 58:
		var p := Vector3(_rng.randf_range(-60, 60), 0, _rng.randf_range(39.5, 66))
		if i % 4 == 0:
			p = Vector3(_rng.randf_range(51, 72) * (1 if i % 8 else -1), 0, _rng.randf_range(-24, 36))
		elif i % 4 == 1:
			p = Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-2.5, 2.5)) + groups[(i / 4) % 4]
		p.y = _land(p.x, p.z) - 0.2
		_palm(k, p, _rng.randf_range(5.0, 10.5))
	for i in 150:   # low bushes along the dune tops
		var p := Vector3(_rng.randf_range(-48, 48), 0, _rng.randf_range(36.2, 46))
		p.y = _land(p.x, p.z) - 0.1
		_bush(k, p, _rng.randf_range(0.5, 1.5))
	for i in 420:   # beach grass on the face and lip of the dune, in patches
		var p := Vector3(_rng.randf_range(-45, 45), 0, _rng.randf_range(34.6, 36.6))
		if _nz(p.x * 1.6, 90.0) > 0.4:
			p.y = _land(p.x, p.z) - 0.05
			_bush(k, p, _rng.randf_range(0.3, 0.75), true)
	k.put(self, _plain(0.75, true), "Groves", false)


func _palm(k: Kit, p: Vector3, h: float) -> void:
	var lean := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * h * 0.26
	var pts: Array = []
	var rad: Array = []
	var cols: Array = []
	for i in 7:
		var t := i / 6.0
		pts.append(p + Vector3(0, h * t, 0) + lean * t * t)
		rad.append(lerpf(0.24, 0.12, t) * (1.5 if i == 0 else 1.0))
		cols.append(Color(0.42, 0.35, 0.27) * (0.75 if i % 2 else 1.0))
	k.tube(pts, rad, cols, 6, false)
	var top: Vector3 = pts[6]
	var fronds := _rng.randi_range(11, 14)
	for f in fronds:
		var a := TAU * f / fronds + _rng.randf_range(-0.2, 0.2)
		var o := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-o.z, 0, o.x)
		var rise := _rng.randf_range(-0.15, 0.95)
		var ln := h * 0.2 + _rng.randf_range(1.4, 2.0)
		var green := Color(0.24, 0.42, 0.1).lerp(Color(0.44, 0.52, 0.15), _rng.randf())
		if rise < 0.05:
			green = Color(0.5, 0.42, 0.2)   # an old dry one
		var prev := top
		for i in range(1, 9):
			var t := i / 8.0
			var q := top + o * ln * (t - 0.12 * t * t) + Vector3(0, ln * (rise * t - 1.05 * t * t), 0)
			var w := ln * 0.24 * sin(PI * (0.12 + 0.86 * t)) + 0.03
			for s: float in [-1.0, 1.0]:   # leaflets hang from the rib with gaps between
				var tip := q + side * s * w + o * w * 0.5 + Vector3(0, -w * 0.55, 0)
				k.leaf(prev, q, tip, (Vector3.UP + side * s * 0.5).normalized(), green * 0.7, green * 0.8, green * _rng.randf_range(0.8, 1.15))
			prev = q


func _bush(k: Kit, p: Vector3, r: float, dry := false) -> void:
	var green := Color(0.22, 0.36, 0.12).lerp(Color(0.45, 0.5, 0.2), _rng.randf())
	if dry:
		green = Color(0.45, 0.5, 0.24).lerp(Color(0.68, 0.62, 0.36), _rng.randf())
	for i in 22:
		var a := _rng.randf() * TAU
		var o := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-o.z, 0, o.x) * r * (0.07 if dry else 0.13)
		var tip := p + o * r * _rng.randf_range(0.5, 1.0) + Vector3(0, r * _rng.randf_range(0.35, 1.3), 0)
		var base := p + o * r * 0.15
		var mid := base.lerp(tip, 0.55) + Vector3(0, r * 0.18, 0)
		var nr := (o * 0.6 + Vector3.UP).normalized()
		k.leaf(mid - side, mid + side, base, nr, green * 0.8, green * 0.8, green * 0.35)
		k.leaf(mid - side, mid + side, tip, nr, green * 0.8, green * 0.8, green * 1.15)


# ---------------------------------------------------------------- boulders

## A block of stone filling -1..1: a rounded cube with flat broken faces.
func _boulder(kind: int, far := false) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 900 + kind * 13
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 9 if kind > 3 else (15 if far else 24)
	sp.rings = 5 if kind > 3 else (8 if far else 13)
	var arr := sp.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var planes: Array = []
	for i in 16:
		planes.append([Vector3(r.randf_range(-1, 1), r.randf_range(-0.4, 1), r.randf_range(-1, 1)).normalized(), r.randf_range(0.74, 1.0)])
	var lo := Vector3.ONE * 9.0
	var hi := -lo
	for i in vs.size():
		var p := vs[i].normalized()
		var a := p.abs()
		p *= lerpf(1.0, 1.0 / pow(pow(a.x, 5) + pow(a.y, 5) + pow(a.z, 5), 0.2), 0.7)
		for pl: Array in planes:
			var over: float = p.dot(pl[0]) - float(pl[1])
			if over > 0.0:
				p -= (pl[0] as Vector3) * over
		if vs[i].y < 0.0 and vs[i].normalized().y > -0.96:   # stands on a broad foot, not a round belly
			var flat := Vector2(vs[i].x, vs[i].z).normalized()
			var wide := lerpf(1.0, 1.0 / pow(pow(absf(flat.x), 5) + pow(absf(flat.y), 5), 0.2), 0.7) * 0.98
			var have := Vector2(p.x, p.z).length()
			var k := maxf(have, lerpf(have, wide, smoothstep(0.0, 0.3, -vs[i].normalized().y)))
			p = Vector3(flat.x * k, p.y, flat.y * k)
		p *= 1.0 + 0.13 * _noise.get_noise_3d(p.x * 14.0 + kind * 50.0, p.y * 14.0, p.z * 14.0) + 0.05 * _noise.get_noise_3d(p.x * 42.0, p.y * 42.0 + kind * 9.0, p.z * 42.0)
		vs[i] = p
		lo = lo.min(p)
		hi = hi.max(p)
	for i in vs.size():
		vs[i] = (vs[i] - (lo + hi) * 0.5) / ((hi - lo) * 0.5)
	var sum := {}   # smooth across the sphere's seam too
	for t in range(0, ix.size(), 3):
		var f := (vs[ix[t + 2]] - vs[ix[t]]).cross(vs[ix[t + 1]] - vs[ix[t]])
		for q in 3:
			var key := vs[ix[t + q]].snappedf(0.001)
			sum[key] = (sum.get(key, Vector3.ZERO) as Vector3) + f
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	for i in vs.size():
		ns.append((sum.get(vs[i].snappedf(0.001), vs[i]) as Vector3).normalized())
		cs.append(Color(1, lerpf(0.55, 1.05, smoothstep(0.0, 0.45, (vs[i].y + 1.0) * 0.5)), 1))
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_COLOR] = cs
	out[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m


func _bank_width(p: Vector3, o: Vector3) -> float:
	return lerpf(0.62, 1.3, _nz(p.x * 2.6 + o.x * 4.0, p.z * 2.6 + o.z * 4.0))


## A rock half sunk in the bank below edge point p; far: how far down the bank (0 top, 1.85 foot).
func _bank_rock(p: Vector3, o: Vector3, far: float, s: float) -> void:
	var y := 1.0
	for j in range(3, PROFILE.size()):
		if far <= float(PROFILE[j][0]):
			var a: Array = PROFILE[j - 1]
			var b: Array = PROFILE[j]
			y = remap(far, a[0], b[0], a[1], b[1])
			break
	_rock(p + o * (far * _bank_width(p, o) - s * 0.16) + Vector3(0, -y * (p.y + 4.2) - s * 0.12, 0), s)


func _rock(at: Vector3, s: float, tilt := 0.4, long := 1.35) -> void:
	var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-tilt, tilt)) * Basis(Vector3.BACK, _rng.randf_range(-tilt, tilt))
	_rocks[_rng.randi_range(0, 3) if s > 0.5 else _rng.randi_range(4, 5)].append(Transform3D(b * Basis.from_scale(Vector3(s * long, s, s) * 0.5), at))


## The rock and crate models looked like wet clay: same places, same sizes, new shapes.
func _props() -> void:
	for h in _map.find_children("*", "Node3D", true, false):
		var kind := str(h.get_meta("prop", ""))
		if kind == "boat":   # white hull rather than bare grey
			for m in h.find_children("*", "MeshInstance3D", true, false):
				var bm := (m as MeshInstance3D).get_active_material(0)
				if bm is BaseMaterial3D:
					var white := (bm as BaseMaterial3D).duplicate() as BaseMaterial3D
					white.albedo_color = Color(1.0, 0.98, 0.92) * 1.5
					white.metallic = 0.0
					white.metallic_texture = null
					(m as MeshInstance3D).set_surface_override_material(0, white)
		if kind != "rocks" and kind != "crates":
			continue
		for m in h.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var box := mi.get_aabb()
			var xf := mi.global_transform * Transform3D(Basis.IDENTITY, box.get_center())
			var size := xf.basis.get_scale() * box.size
			var turn := Transform3D(xf.basis.orthonormalized(), xf.origin)
			mi.visible = false
			if kind == "crates":
				_crates(turn, size)
				continue
			_rocks[_rng.randi_range(0, 3)].append(turn * _turned(PI if _rng.randf() < 0.5 else 0.0) * Transform3D(Basis.from_scale(size * 0.5), Vector3.ZERO))
			# a few broken pieces and blown sand round its foot
			var foot := turn.origin - Vector3(0, size.y * 0.5, 0)
			var isle := absf(foot.x) < 7.0 and absf(foot.z + 14.0) < 6.0
			if foot.y > -0.7 and absf(foot.x) < 44.5 and foot.z > -31.0:
				_drift(Vector3(foot.x, 0.5 if isle else 0.0, foot.z), turn.basis, Vector2(size.x, size.z) * 0.5)


## A low skirt of blown sand round something standing on the beach, and a few stones.
func _drift(at: Vector3, b: Basis, half: Vector2) -> void:
	var rows: Array = [[], [], []]
	var cols: Array = [[], [], []]
	for i in 21:
		var a := TAU * i / 20.0
		var o := b * Vector3(cos(a) * half.x, 0, sin(a) * half.y)
		o.y = 0.0
		var k := 0.6 + 0.8 * _nz(cos(a) * 14.0 + at.x * 5.0, sin(a) * 14.0 + at.z * 5.0)
		rows[0].append(at + o * 0.8 + Vector3(0, 0.2 * k, 0))
		rows[1].append(at + o + o.normalized() * 0.12 + Vector3(0, 0.12 * k, 0))
		rows[2].append(at + o + o.normalized() * (0.3 + 0.4 * k) - Vector3(0, 0.02, 0))
		cols[0].append(Color(0, 0.72, 0))
		cols[1].append(Color(0, 0.9, 0))
		cols[2].append(Color(0, 1, 0))
	_sand.grid(rows, cols, Vector3.UP)
	for i in 4:
		var a := _rng.randf() * TAU
		var o := b * Vector3(cos(a) * half.x, 0, sin(a) * half.y)
		o.y = 0.0
		var s := _rng.randf_range(0.12, 0.34)
		_rock(at + o + o.normalized() * 0.15 + Vector3(0, s * 0.2, 0), s)


## Two crates side by side and smaller ones on top (or fewer if there is less room).
func _crates(t: Transform3D, size: Vector3) -> void:
	if size.z > size.x:
		t = t * _turned(PI / 2)
		size = Vector3(size.z, size.y, size.x)
	var stack := size.y > 1.6
	var h := size.y * (0.53 if stack else 1.0)
	var n := 2 if size.x > size.z * 1.35 else 1
	var w := size.x / n
	for i in n:
		_crate(t * _turned(_rng.randf_range(-0.02, 0.02), Vector3((i - (n - 1) * 0.5) * w, (h - size.y) * 0.5, 0)), Vector3(w - 0.04, h, size.z))
	if stack:
		var h2 := size.y - h
		var y := h - size.y * 0.5   # top of the lower row
		_crate(t * _turned(0.05, Vector3(-size.x * 0.21, y + h2 * 0.5, 0)), Vector3(size.x * 0.56, h2, size.z * 0.95))
		_crate(t * _turned(-0.07, Vector3(size.x * 0.29, y + h2 * 0.41, 0)), Vector3(size.x * 0.4, h2 * 0.82, size.z * 0.86))


func _crate(t: Transform3D, s: Vector3) -> void:
	var base := _tone(0.95, 1.2)
	var upright := Basis(Vector3.BACK, PI / 2)
	_wood.board(t, s - Vector3.ONE * 0.09, Color(0.2, 0.17, 0.14), 1)
	var rows := maxi(3, int(round(s.y / 0.2)))
	var ph := s.y / rows
	for f in 4:   # side boards with gaps, a frame round them and a brace
		var side := t * _turned(f * PI / 2)
		var w := s.x if f % 2 == 0 else s.z
		var d := (s.z if f % 2 == 0 else s.x) * 0.5
		for i in rows:
			_wood.board(side * Transform3D(Basis.IDENTITY, Vector3(0, -s.y * 0.5 + ph * (i + 0.5), d - 0.045)), Vector3(w - 0.06, ph - 0.018, 0.03), base * _rng.randf_range(0.82, 1.08), _row())
		for e: float in [-1.0, 1.0]:
			_wood.board(side * Transform3D(upright, Vector3(e * (w * 0.5 - 0.05), 0, d - 0.012)), Vector3(s.y, 0.1, 0.035), base * 1.08, _row())
			_wood.board(side * Transform3D(Basis.IDENTITY, Vector3(0, e * (s.y * 0.5 - 0.05), d - 0.015)), Vector3(w - 0.2, 0.1, 0.03), base * 1.04, _row())
		var ang := atan2(s.y - 0.2, w - 0.2) * (1.0 if f < 2 else -1.0)
		_wood.board(side * Transform3D(Basis(Vector3.BACK, ang), Vector3(0, 0, d - 0.022)), Vector3(Vector2(w - 0.2, s.y - 0.2).length() - 0.09, 0.09, 0.025), base * 0.96, _row())
	var lid := maxi(3, int(round(s.z / 0.2)))
	for i in lid:
		_wood.board(t * Transform3D(Basis.IDENTITY, Vector3(0, s.y * 0.5 - 0.02, -s.z * 0.5 + s.z / lid * (i + 0.5))), Vector3(s.x, 0.035, s.z / lid - 0.015), base * _rng.randf_range(0.95, 1.18), _row())


## Boulders tumbled down the banks, in groups so stretches of plain sand stay between them.
func _shore_rocks() -> void:
	for s: float in [-1.0, 1.0]:
		var z := 3.0
		while z > -36.0:
			var big := _nz(s * 30.0, z * 2.4)
			if big > 0.42:
				var k := _rng.randf_range(0.5, 0.9) + big
				_bank_rock(Vector3(s * 30.0, 0, z), Vector3(-s, 0, 0), _rng.randf_range(0.7, 1.5), k)
				for i in 4:
					_bank_rock(Vector3(s * 30.0, 0, z + _rng.randf_range(-1.1, 1.1)), Vector3(-s, 0, 0), _rng.randf_range(0.85, 1.35), _rng.randf_range(0.25, 0.75))
			z -= _rng.randf_range(1.1, 2.3)
	# the island: a spot on its edge and which way is out
	for c: Array in [[-7, -9.5, -1, 0], [-7, -11.2, -1, 0], [-7, -18.8, -1, 0], [-5.4, -20, 0, -1], [-3.6, -20, 0, -1], [1.0, -20, 0, -1], [5.2, -20, 0, -1], [7, -19.0, 1, 0], [7, -15.8, 1, 0], [7, -14.0, 1, 0], [7, -9.0, 1, 0], [6.2, -8, 0, 1], [4.4, -8, 0, 1], [-5.8, -8, 0, 1], [-4.2, -8, 0, 1]]:
		var o := Vector3(c[2], 0, c[3])
		var p := Vector3(c[0], 0.5, c[1])
		_bank_rock(p, o, _rng.randf_range(0.9, 1.5), _rng.randf_range(0.8, 1.7))
		for i in 5:
			_bank_rock(p + Vector3(-o.z, 0, o.x) * _rng.randf_range(-1.2, 1.2), o, _rng.randf_range(0.85, 1.35), _rng.randf_range(0.25, 0.8))
	# groynes: rows of old piles stepping down into the lagoon
	for g: Array in [[-1.0, -7.0], [-1.0, -21.0], [1.0, -5.0], [1.0, -26.5]]:
		for i in 9:
			_pile(Vector3(g[0] * (30.1 - i * 0.42), 0, g[1] + _rng.randf_range(-0.05, 0.05)), 0.16 - i * 0.24 + _rng.randf_range(-0.12, 0.12), 0.17)
		_wood.beam(Vector3(g[0] * 30.1, -0.12, g[1] + 0.2), Vector3(g[0] * 26.8, -1.9, g[1] + 0.2), 0.09, 0.2, Vector3.UP, _tone(0.7, 0.8), _row())


## A round post from the lagoon bed up to `top`, green below the tide mark.
func _pile(at: Vector3, top: float, r: float) -> void:
	var ys := [-4.0, -0.5, 0.0, top] if top > 0.05 else [-4.0, minf(-0.5, top - 0.1), top]
	var base := _tone(0.8, 1.05)
	var pts: Array = []
	var rad: Array = []
	var cols: Array = []
	for y: float in ys:
		pts.append(Vector3(at.x, y, at.z))
		rad.append(r)
		cols.append(Color(0.68, 0.68, 0.5) if y < -0.1 else base)
	_wood.tube(pts, rad, cols, 9, true, 1.5)


# ---------------------------------------------------------------- docks

## Loose planks across a deck: the slab under them is no longer drawn, so the gaps show water.
func _planks(a: Vector3, b: Vector3, width: float, w := 0.2) -> void:
	const LIFT := 0.012
	var d := b - a
	var x := d.normalized()
	var side := x.cross(Vector3.UP).normalized()
	var up := side.cross(x)
	var n := int(round(d.length() / w))
	var pitch := d.length() / n
	for i in n:
		var c := a + x * pitch * (i + 0.5) + side * _rng.randf_range(-0.03, 0.03)
		var turn := Basis(side, up, side.cross(up)) * Basis(Vector3.UP, _rng.randf_range(-0.012, 0.012))
		_wood.board(Transform3D(turn, c + up * (LIFT - 0.03 + _rng.randf_range(-0.004, 0.006))), Vector3(width + _rng.randf_range(0.02, 0.12), 0.06, pitch - 0.022), _tone(0.82, 1.18), _row())
		for s: float in [-0.42, 0.42]:   # nail heads
			for o: float in [-0.05, 0.05]:
				var q := c + side * (width * s) + x * o + up * (LIFT + 0.009)
				_bits.patch(q - side * 0.012 - x * 0.012, q + side * 0.012 - x * 0.012, q + side * 0.012 + x * 0.012, q - side * 0.012 + x * 0.012, up, Color(0.16, 0.13, 0.11))
	for s: float in [-0.36, 0.0, 0.36]:   # joists
		_wood.beam(a + side * width * s - up * 0.16, b + side * width * s - up * 0.16, 0.12, 0.2, Vector3.UP, Color(0.55, 0.52, 0.47), _row())


func _docks() -> void:
	var px: float = _map.PIER_X
	var top: float = _map.PIER
	for n in _map.get_children():
		var b := n as CSGBox3D
		if b == null or b.material != _map.wood:
			continue
		var s := b.size
		if (absf(s.y - 0.4) < 0.01 and s.x > 1.5) or (absf(s.x - 0.3) < 0.01 and absf(s.z - 0.3) < 0.01) or (s.x < 0.12 and s.z < 0.12):
			b.visible = false   # decks, posts, bridge posts
	_planks(Vector3(px, top, 5.6), Vector3(px, top, -15.5), 3.0)
	_planks(Vector3(px, top, -15.5), Vector3(px, top, -21.5), 6.0)
	var a := Vector3(px + 3.0, top, -16.5)
	var b := Vector3(-7.0, 0.5, -16.5)
	_planks(a, b, 1.8, 0.17)
	var hemp := Color(0.78, 0.66, 0.45)
	for z in range(-20, 5, 4):
		var out := 3.1 if z < -15 else 1.66
		for s: float in [-1.0, 1.0]:
			if s > 0.0 and z == -16:
				continue   # the bridge leaves here
			var at := Vector3(px + s * out, 0, z)
			_pile(at, top + _rng.randf_range(0.16, 0.3), 0.15)
			_cloth.tube([at + Vector3(0, top - 0.1, 0), at + Vector3(0, top + 0.02, 0)], [0.175, 0.175], [hemp * 0.9, hemp], 9, false)
		_wood.beam(Vector3(px - out, top - 0.34, z), Vector3(px + out, top - 0.34, z), 0.18, 0.2, Vector3.UP, Color(0.6, 0.57, 0.5), _row())
		_wood.beam(Vector3(px - out, -1.6, z + 0.1), Vector3(px + out, top - 0.45, z + 0.1), 0.06, 0.14, Vector3.UP, Color(0.5, 0.48, 0.42), _row())
	# the bridge: posts with sagging ropes
	for s: float in [-0.95, 0.95]:
		for i in 5:
			var p := a.lerp(b, i * 0.25) + Vector3(0, 0, s)
			_wood.tube([p - Vector3(0, 0.5, 0), p + Vector3(0, 1.15, 0)], [0.07, 0.06], [_tone(), _tone()], 7)
			for h: float in [0.98, 0.52]:
				if i > 0:
					_rope(a.lerp(b, (i - 1) * 0.25) + Vector3(0, h, s), p + Vector3(0, h, 0), 0.16, 0.022, hemp)


func _rope(from: Vector3, to: Vector3, sag: float, r: float, c: Color) -> void:
	var pts: Array = []
	var rad: Array = []
	var cols: Array = []
	for k in 9:
		pts.append(from.lerp(to, k / 8.0) - Vector3(0, sin(PI * k / 8.0) * sag, 0))
		rad.append(r)
		cols.append(c if k % 2 else c * 0.85)
	_cloth.tube(pts, rad, cols, 5, false)


# ---------------------------------------------------------------- huts

## A thick straw roof over a flat one of half-size r whose top is at `at`.
func _thatch(at: Vector3, r: float, rise := 0.34) -> void:
	var prof := [[r + 0.5, -0.62, 0.5], [r + 0.44, -0.42, 0.8], [r - 0.02, 0.06, 0.95], [r - 0.06, 0.14, 1.12], [r * 0.5, 0.06 + rise * 0.62, 1.0], [r * 0.46, 0.12 + rise * 0.62, 1.15], [0.12, rise + 0.08, 1.05]]
	for f in 4:
		var turn := _turned(f * PI / 2, at)
		var rows: Array = []
		var cols: Array = []
		for p: Array in prof:
			var line: Array = []
			var cl: Array = []
			for i in 15:
				var t := i / 14.0 * 2.0 - 1.0
				var rag := _rng.randf_range(-0.05, 0.05) if i > 0 and i < 14 else 0.0
				line.append(turn * Vector3(t * float(p[0]), float(p[1]) + rag, float(p[0])))
				var k: float = float(p[2]) * _rng.randf_range(0.88, 1.08)
				cl.append(Color(k, k * 0.95, k * 0.82))
			rows.append(line)
			cols.append(cl)
		_straw.grid(rows, cols, turn.basis * Vector3(0, 1, 0.6), 0.32)
		var nr := turn.basis * Vector3(0, 0.3, 1).normalized()
		for i in 74:   # loose ends hanging from the eaves
			var x := _rng.randf_range(-1, 1) * (r + 0.46)
			var w := _rng.randf_range(0.03, 0.07)
			var c := Color(1, 0.94, 0.78) * _rng.randf_range(0.6, 1.0)
			var u := _rng.randf()
			_straw.tri([turn * Vector3(x - w, -0.55, r + 0.5), turn * Vector3(x + w, -0.55, r + 0.5), turn * Vector3(x + _rng.randf_range(-0.05, 0.05), -0.55 - _rng.randf_range(0.1, 0.3), r + 0.55)],
				[nr, nr, nr], [Vector2(u, 0), Vector2(u + 0.05, 0), Vector2(u + 0.02, 0.2)], [c, c, c * 0.8])


## A shuttered window on a wall face. xf: middle of the window, z pointing out of the wall.
func _window(xf: Transform3D, shutter: Color, w := 0.8, h := 0.8) -> void:
	var upright := Basis(Vector3.BACK, PI / 2)
	_cloth.patch(xf * Vector3(-w / 2, -h / 2, 0.012), xf * Vector3(w / 2, -h / 2, 0.012), xf * Vector3(w / 2, h / 2, 0.012), xf * Vector3(-w / 2, h / 2, 0.012), xf.basis.z, Color(0.09, 0.12, 0.14))
	for i in 9:   # slats
		_paint.board(xf * Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, -h / 2 + h / 9.0 * (i + 0.5), 0.03)), Vector3(w, h / 9.0 * 0.95, 0.015), shutter, i)
	for s: float in [-1.0, 1.0]:
		_paint.board(xf * Transform3D(upright, Vector3(s * (w / 2 + 0.04), 0, 0.035)), Vector3(h + 0.16, 0.09, 0.06), WHITE, 3)
		_paint.board(xf * Transform3D(Basis.IDENTITY, Vector3(0, s * (h / 2 + 0.04), 0.035)), Vector3(w + 0.2, 0.09, 0.065 if s > 0 else 0.1), WHITE, 5)
	_paint.board(xf * Transform3D(upright, Vector3(0, 0, 0.045)), Vector3(h, 0.06, 0.04), WHITE, 7)


## White boards round a doorway; xf at the middle of the sill, z out.
func _doorway(xf: Transform3D, w: float, h: float) -> void:
	for s: float in [-1.0, 1.0]:
		_paint.board(xf * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * (w / 2 + 0.06), h / 2, 0.02)), Vector3(h, 0.12, 0.05), WHITE, 3)
	_paint.board(xf * Transform3D(Basis.IDENTITY, Vector3(0, h + 0.07, 0.025)), Vector3(w + 0.34, 0.15, 0.07), WHITE, 5)


## A shut plank door.
func _door(xf: Transform3D, w: float, h: float, c: Color) -> void:
	for k in 5:
		_paint.board(xf * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(w * ((k + 0.5) / 5.0 - 0.5), h / 2, 0.03)), Vector3(h, w / 5.0 - 0.012, 0.035), c, k)
	for y: float in [0.22, 0.8]:
		_paint.board(xf * Transform3D(Basis.IDENTITY, Vector3(0, h * y, 0.055)), Vector3(w - 0.06, 0.12, 0.025), WHITE, 2)
	_doorway(xf, w, h)


## A surfboard leant on a wall. xf: its foot, z pointing out of the wall.
func _surfboard(xf: Transform3D, ln: float, col: Color, stripe: Color) -> void:
	xf = xf * Transform3D(Basis(Vector3.RIGHT, -0.07), Vector3.ZERO)
	var rows: Array = []
	var cols: Array = []
	for i in 15:
		var t := i / 14.0
		var w := 0.27 * pow(sin(PI * clampf(t * 0.93 + 0.035, 0.0, 1.0)), 0.6)
		var line: Array = []
		var cl: Array = []
		for j in 7:
			var s := (j - 3) / 3.0
			line.append(xf * Vector3(s * w, ln * t, 0.05 * (1.0 - s * s) + 0.1 * pow(t, 5.0)))
			cl.append(stripe if j == 3 or (t > 0.62 and t < 0.76) else col)
		rows.append(line)
		cols.append(cl)
	_cloth.grid(rows, cols, xf.basis.z)


func _bunting(a: Vector3, b: Vector3, sag := 0.25) -> void:
	var flags := [Color(0.85, 0.2, 0.15), Color(0.95, 0.75, 0.2), Color(0.2, 0.5, 0.8), Color(0.95, 0.93, 0.88), Color(0.25, 0.65, 0.5)]
	var n := maxi(5, int(a.distance_to(b) / 0.3))
	var nr := (b - a).normalized().cross(Vector3.UP).normalized()
	_rope(a, b, sag, 0.01, Color(0.8, 0.75, 0.65))
	for i in n:
		var p := a.lerp(b, (i + 0.1) / n) - Vector3(0, sin(PI * (i + 0.1) / n) * sag, 0)
		var q := a.lerp(b, (i + 0.9) / n) - Vector3(0, sin(PI * (i + 0.9) / n) * sag, 0)
		var c: Color = flags[i % 5]
		_cloth.leaf(p, q, (p + q) * 0.5 + Vector3(0, -0.26, 0) + nr * _rng.randf_range(-0.06, 0.06), nr, c, c, c * 0.92)


func _huts() -> void:
	var shut := [Color(0.35, 0.62, 0.62), Color(0.95, 0.85, 0.5), Color(0.8, 0.35, 0.28), Color(0.95, 0.62, 0.35)]
	var boards := [[Color(0.95, 0.92, 0.82), RED], [Color(0.95, 0.55, 0.2), WHITE], [Color(0.3, 0.7, 0.75), WHITE], [Color(0.95, 0.8, 0.3), Color(0.15, 0.4, 0.6)]]
	var i := 0
	for x: float in [-12.0, -6.0, 6.0, 12.0]:
		var at := Vector3(x, 0, 25)
		_thatch(at + Vector3(0, 3.15, 0), 1.9)
		_window(_turned(PI, at + Vector3(0, 1.55, -1.7)), shut[i])
		_window(_turned(-PI / 2, at + Vector3(-1.7, 1.55, 0)), shut[i])
		_doorway(_turned(0.0, at + Vector3(-1.6 + 3.2 * (0.3 if i % 2 else 0.7), 0, 1.7)), 1.2, 2.2)
		_doorway(_turned(PI / 2, at + Vector3(1.7, 0, 0)), 1.2, 2.2)
		_surfboard(_turned(PI, at + Vector3(1.12, 0.02, -1.88)), 2.15, boards[i][0], boards[i][1])
		if i % 2:
			_surfboard(_turned(-PI / 2, at + Vector3(-1.88, 0.02, -1.05)), 1.9, Color(0.9, 0.35, 0.3), WHITE)
		i += 1
	_bunting(Vector3(-9.7, 2.85, 24.0), Vector3(-8.3, 2.85, 24.0), 0.12)
	_bunting(Vector3(-3.7, 2.9, 23.2), Vector3(3.7, 2.9, 23.2), 0.3)
	_bunting(Vector3(8.3, 2.85, 24.0), Vector3(9.7, 2.85, 24.0), 0.12)
	# the closed hut on the island
	var o := Vector3(3.5, 0.5, -16.5)
	_hide_sized(_map.get_node("Island"), 0, 3.6)
	_thatch(o + Vector3(0, 2.75, 0), 1.75)
	_paint.board(Transform3D(Basis.IDENTITY, o + Vector3(0, 2.4, 0)), Vector3(3.1, 0.14, 3.1), WHITE, 3)
	_window(_turned(-PI / 2, o + Vector3(-1.5, 1.35, 0)), shut[0])
	_window(_turned(PI / 2, o + Vector3(1.5, 1.35, 0)), shut[0])
	_window(_turned(PI, o + Vector3(0, 1.35, -1.5)), shut[0])
	_window(_turned(0, o + Vector3(0.85, 1.4, 1.5)), shut[0], 0.6, 0.7)
	_door(_turned(0, o + Vector3(-0.5, 0, 1.5)), 1.0, 2.0, shut[0])
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			_paint.board(Transform3D(Basis(Vector3.BACK, PI / 2), o + Vector3(x, 1.2, z)), Vector3(2.4, 0.16, 0.16), WHITE, 3)


## Striped cloth from the line a-b down by `down`, with a scalloped hem.
func _awning(a: Vector3, b: Vector3, down: Vector3, n: int) -> void:
	var nr := (b - a).cross(down).normalized()
	nr *= signf(nr.y)
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, float(i + 1) / n)
		var c := RED if i % 2 else WHITE
		_cloth.patch(p, q, q + down, p + down, nr, c)
		_hem(p + down, q + down, Vector3(down.x, 0, down.z).normalized(), c)


func _hem(a: Vector3, b: Vector3, out: Vector3, c: Color) -> void:
	var d := Vector3(0, 0.17, 0)
	_cloth.patch(a, b, b - d, a - d, out, c * 0.95)
	_cloth.leaf(a - d, b - d, (a + b) * 0.5 - d * 1.7, out, c * 0.95, c * 0.95, c * 0.9)


func _shack() -> void:
	var at := (_map.get_node("Shack") as Node3D).position
	_hide_sized(_map.get_node("Shack"), 1, 0.1)   # the flat awning
	_awning(at + Vector3(-3.25, 3.1, -2.36), at + Vector3(3.25, 3.1, -2.36), Vector3(0, -0.4, -1.05), 13)
	_paint.board(Transform3D(Basis.IDENTITY, at + Vector3(0, 1.13, -2.08)), Vector3(5.7, 0.06, 0.42), WHITE, 3)   # counter top
	for z: float in [-2.33, 2.33]:
		_paint.board(Transform3D(Basis.IDENTITY, at + Vector3(0, 3.15, z)), Vector3(6.7, 0.24, 0.04), WHITE, 5)
	_paint.board(_turned(PI / 2, at + Vector3(-3.33, 3.15, 0)), Vector3(4.7, 0.24, 0.04), WHITE, 5)
	_window(_turned(-PI / 2, at + Vector3(-3.1, 1.6, 0)), Color(0.35, 0.62, 0.62), 1.1, 0.9)
	_surfboard(_turned(-PI / 2, at + Vector3(-3.28, 0.02, 1.25)), 2.2, Color(0.3, 0.7, 0.75), Color(0.95, 0.85, 0.5))


## Towels, the beach ball and the sandcastles were glowing or plain blocks.
func _towels() -> void:
	for n in _map.get_children():
		var b := n as CSGBox3D
		if b != null and b.size.is_equal_approx(Vector3(1.0, 0.03, 2.0)):
			b.visible = false
			var c: Color = _pick([Color(0.85, 0.25, 0.2), Color(0.2, 0.5, 0.75), Color(0.95, 0.7, 0.25), Color(0.2, 0.6, 0.5)])
			var t := _turned(_rng.randf_range(-0.25, 0.25), b.position)
			for i in 10:
				var z := -1.0 + i * 0.2
				_cloth.patch(t * Vector3(-0.5, 0.012, z), t * Vector3(0.5, 0.012, z), t * Vector3(0.5, 0.012, z + 0.2), t * Vector3(-0.5, 0.012, z + 0.2), Vector3.UP, c if i % 2 else WHITE * 0.92)
		elif n is CSGSphere3D and absf((n as CSGSphere3D).radius - 0.4) < 0.01:
			(n as CSGSphere3D).visible = false
			_ball((n as Node3D).position)
	for p: Vector3 in [Vector3(-14, 0, 8), Vector3(4, 0, 9.5), Vector3(14, 0, 7)]:
		_castle(p)


func _ball(o: Vector3) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.5)
	for i in 12:
		var rows: Array = [[], []]
		var cols: Array = [[], []]
		var c: Color = [RED, WHITE, Color(0.2, 0.5, 0.8), WHITE, Color(0.95, 0.75, 0.2), WHITE][i / 2]
		for j in 2:
			var a := (i + j) * TAU / 12.0
			for k in 9:
				var e := 0.02 + k * (PI - 0.04) / 8.0
				rows[j].append(o + tilt * Vector3(cos(a) * sin(e), cos(e), sin(a) * sin(e)) * 0.4)
				cols[j].append(c)
		var m := (i + 0.5) * TAU / 12.0
		_cloth.grid(rows, cols, tilt * Vector3(cos(m), 0, sin(m)))


## A sandcastle the size of the block it stands for: a keep, four towers, battlements.
func _castle(p: Vector3) -> void:
	_heap(p, 1.12, 1.05, 0.0, 0.62, 4, PI / 4)
	for a in 4:
		var d := Vector3(0.93, 0, 0).rotated(Vector3.UP, a * PI / 2 + PI / 4)
		_heap(p + d, 0.3, 0.23, 0.0, 0.9, 10)
		for k in 4:
			_heap(p + d + Vector3(0.17, 0, 0).rotated(Vector3.UP, k * PI / 2), 0.07, 0.06, 0.88, 1.0, 5)
	_heap(p, 0.5, 0.36, 0.6, 1.22, 12)
	_heap(p, 0.42, 0.04, 1.2, 1.45, 12)
	_drift(p, Basis.IDENTITY, Vector2(0.95, 0.95))
	_wood.tube([p + Vector3(0, 1.4, 0), p + Vector3(0, 1.85, 0)], [0.012, 0.01], [_tone(), _tone()], 5)
	_cloth.leaf(p + Vector3(0, 1.84, 0), p + Vector3(0, 1.66, 0), p + Vector3(0.24, 1.75, 0.05), Vector3.BACK, RED, RED, RED)


## A bucket-shaped heap of sand.
func _heap(o: Vector3, r0: float, r1: float, y0: float, y1: float, sides: int, turn := 0.0) -> void:
	for i in sides:
		var a := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * i / sides + turn)
		var b := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * (i + 1) / sides + turn)
		var low := Color(0, 0.72, 0)
		var high := Color(0, 0.98, 0)
		var na := a if sides > 6 else (a + b).normalized()
		var nb := b if sides > 6 else na
		var p0 := o + a * r0 + Vector3(0, y0, 0)
		var p1 := o + b * r0 + Vector3(0, y0, 0)
		var p2 := o + b * r1 + Vector3(0, y1, 0)
		var p3 := o + a * r1 + Vector3(0, y1, 0)
		var z := Vector2.ZERO
		_sand.tri([p0, p1, p2], [na, nb, nb], [z, z, z], [low, low, high])
		_sand.tri([p0, p2, p3], [na, nb, na], [z, z, z], [low, high, high])
		_sand.tri([p3, p2, o + Vector3(0, y1, 0)], [Vector3.UP, Vector3.UP, Vector3.UP], [z, z, z], [high, high, high])


# ---------------------------------------------------------------- towers

func _lifeguard() -> void:
	var g := _map.get_node("Lifeguard") as Node3D
	var o := g.position
	_hide_sized(g, 0, 3.4)   # the flat lid
	_hide_sized(g, 0, 0.1)   # its two thin posts
	for x: float in [-1.42, 1.42]:
		for z: float in [-1.42, 1.42]:
			_paint.board(Transform3D(Basis(Vector3.BACK, PI / 2), o + Vector3(x, 4.1, z)), Vector3(2.2, 0.12, 0.12), WHITE, 3)
			_wood.tube([o + Vector3(x, 0, z) * 0.916, o + Vector3(x * 0.916, 2.75, z * 0.916)], [0.14, 0.125], [_tone(0.8, 0.9), _tone()], 10, false, 1.5)
			# braces under the deck, high enough to walk under
			_wood.beam(o + Vector3(x, 2.15, z) * Vector3(0.9, 1, 0.9), o + Vector3(x * 0.42, 2.72, z * 0.9), 0.09, 0.12, Vector3.UP, _tone(), _row())
			_wood.beam(o + Vector3(x, 2.15, z) * Vector3(0.9, 1, 0.9), o + Vector3(x * 0.9, 2.72, z * 0.42), 0.09, 0.12, Vector3.UP, _tone(), _row())
		_paint.board(Transform3D(Basis.IDENTITY, o + Vector3(0, 5.12, x)), Vector3(3.0, 0.14, 0.1), WHITE, 5)
		_paint.board(_turned(PI / 2, o + Vector3(x, 5.12, 0)), Vector3(3.0, 0.14, 0.1), WHITE, 5)
	for f in 4:   # canopy
		var turn := _turned(f * PI / 2, o + Vector3(0, 5.18, 0))
		var nr := (turn.basis.z * 0.45 + Vector3.UP).normalized()
		for i in 10:
			var c := RED if i % 2 else WHITE
			var a := turn * Vector3(-1.95 + 0.39 * i, 0, 1.95)
			var b := turn * Vector3(-1.56 + 0.39 * i, 0, 1.95)
			_cloth.leaf(a, b, turn * Vector3(0, 0.95, 0), nr, c, c, c)
			_hem(a, b, turn.basis.z, c)
	# lifebuoy on the front board, and a flag
	var ring: Array = []
	var rad: Array = []
	var cols: Array = []
	for i in 25:
		var a := TAU * i / 24.0
		ring.append(o + Vector3(cos(a) * 0.33, 3.5 + sin(a) * 0.33, -1.57))
		rad.append(0.075)
		cols.append(RED if (i / 3) % 2 else WHITE)
	_cloth.tube(ring, rad, cols, 8, false)
	var foot := o + Vector3(1.55, 3.0, -1.55)
	_paint.tube([foot, foot + Vector3(0, 4.4, 0)], [0.04, 0.03], [WHITE, WHITE], 7)
	var rows: Array = []
	var fc: Array = []
	for i in 9:
		var t := i / 8.0
		var line: Array = []
		var cl: Array = []
		for j in 5:
			line.append(foot + Vector3(t * 1.25, 4.35 - j * 0.19 - t * 0.1, sin(t * 7.0) * 0.12 * t))
			cl.append(RED if j < 2 else Color(0.95, 0.72, 0.15))
		rows.append(line)
		fc.append(cl)
	_cloth.grid(rows, fc, Vector3.BACK)


func _drum(at: Vector3, r0: float, r1: float, y0: float, y1: float, c: Color) -> void:
	_paint.tube([at + Vector3(0, y0, 0), at + Vector3(0, y1, 0)], [r0, r1], [c, c], 28, true, 2.0)


func _hoop(at: Vector3, r: float) -> void:
	var ring: Array = []
	var rr: Array = []
	var rc: Array = []
	for i in 25:
		ring.append(at + Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0)) * r)
		rr.append(0.035)
		rc.append(IRON)
	_bits.tube(ring, rr, rc, 5, false)


## The plain candy pole on the point becomes a lighthouse: bands, windows, gallery, lamp room.
func _lighthouse() -> void:
	var h := _map.get_node("Lighthouse") as Node3D
	for c in h.get_children():
		if c is CSGCylinder3D or (c is CSGBox3D and (c as CSGBox3D).position.y > 15.0):
			(c as Node3D).visible = false
	var o := h.position + Vector3(1.2, 0, -1.2)
	_drum(o, 2.2, 2.12, 6.0, 6.7, Color(0.62, 0.6, 0.56))
	for i in 5:
		_drum(o, lerpf(2.1, 1.7, i / 5.0), lerpf(2.1, 1.7, (i + 1) / 5.0), lerpf(6.7, 19.0, i / 5.0), lerpf(6.7, 19.0, (i + 1) / 5.0), RED if i % 2 else WHITE)
	_drum(o, 1.72, 2.35, 18.6, 19.2, WHITE)
	_drum(o, 2.45, 2.45, 19.2, 19.4, IRON * 1.4)
	_drum(o, 1.25, 1.25, 19.4, 20.0, WHITE)
	for i in 16:
		var d := o + Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0)) * 2.35
		_cloth.tube([d + Vector3(0, 19.4, 0), d + Vector3(0, 20.4, 0)], [0.03, 0.03], [IRON, IRON], 4)
	for i in 8:
		var d := o + Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * 1.1
		_cloth.tube([d + Vector3(0, 20.0, 0), d + Vector3(0, 21.5, 0)], [0.05, 0.05], [IRON, IRON], 4, false)
	_hoop(o + Vector3(0, 19.9, 0), 2.35)
	_hoop(o + Vector3(0, 20.4, 0), 2.35)
	_drum(o, 1.45, 1.35, 21.5, 21.65, IRON * 1.4)
	_drum(o, 1.35, 0.9, 21.65, 22.2, RED)
	_drum(o, 0.9, 0.12, 22.2, 22.6, RED)
	_cloth.tube([o + Vector3(0, 22.6, 0), o + Vector3(0, 23.6, 0)], [0.05, 0.02], [IRON, IRON], 5)
	var lamp := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.05
	cyl.bottom_radius = 1.05
	cyl.height = 1.5
	cyl.radial_segments = 16
	lamp.mesh = cyl
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.75, 0.88, 0.9)
	lm.roughness = 0.12
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.86, 0.5)
	lm.emission_energy_multiplier = 0.45
	lamp.material_override = lm
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.position = o + Vector3(0, 20.75, 0)
	add_child(lamp)
	for w: Array in [[9.5, 0.0], [12.5, 2.1], [15.5, 4.2], [9.5, 3.14], [13.5, 5.2], [16.0, 1.0]]:
		_window(_turned(w[1], o + Vector3(0, w[0], 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, lerpf(2.1, 1.7, (float(w[0]) - 6.7) / 12.3))), Color(0.3, 0.4, 0.45), 0.5, 0.8)
	_door(_turned(-PI / 4, o + Vector3(0, 6.0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.16)), 0.9, 1.9, Color(0.2, 0.42, 0.5))


# ---------------------------------------------------------------- what the tide leaves

func _tide_line() -> void:
	var spots: Array = []
	for i in 210:
		var x := _rng.randf_range(-29.0, 29.0)
		if absf(x + 18.0) > 2.4:
			spots.append(Vector3(x, 0, 6.5 + _rng.randf_range(-0.9, 0.7)))
	for i in 130:
		spots.append(Vector3((-1.0 if i % 2 else 1.0) * (31.5 + _rng.randf_range(-0.8, 0.9)), 0, _rng.randf_range(-32, 4)))
	for i in 50:
		var a := _rng.randf() * TAU
		spots.append(Vector3(clampf(cos(a) * 9.0, -5.8, 5.8), 0.5, -14.0 + clampf(sin(a) * 8.0, -4.8, 4.8)))
	for p: Vector3 in spots:
		var k := _rng.randf()
		if k < 0.62:
			_shell(p, _rng.randf_range(0.05, 0.11))
		elif k < 0.7:
			_starfish(p, _rng.randf_range(0.1, 0.17))
		else:
			_rock(p + Vector3(0, 0.02, 0), _rng.randf_range(0.06, 0.18))
	# driftwood, lying low: x, z, yaw, length
	for d: Array in [[-24.5, 6.4, 0.2, 2.6], [-9.0, 6.7, -0.15, 2.0], [7.0, 6.2, 0.1, 3.0], [21.5, 6.8, -0.25, 2.3], [31.6, -8.0, 1.4, 2.4], [-31.5, -14.0, 1.7, 2.8], [-31.8, -27.0, 1.5, 1.9], [-4.6, -10.2, 0.9, 1.7], [26.0, 6.3, 0.3, 1.6]]:
		var at := Vector3(d[0], 0.5 if absf(d[0]) < 7.0 and d[1] < 0.0 else 0.0, d[1])
		var dir := Vector3(cos(d[2]), 0, sin(d[2]))
		var side := Vector3(-dir.z, 0, dir.x)
		var pts: Array = []
		var rad: Array = []
		var cols: Array = []
		for i in 7:
			var t := i / 6.0
			pts.append(at + dir * float(d[3]) * (t - 0.5) + side * sin(t * 4.0 + float(d[0])) * 0.13 + Vector3(0, 0.05 + 0.05 * sin(t * 5.0), 0))
			rad.append(lerpf(0.1, 0.035, t) * _rng.randf_range(0.85, 1.15))
			cols.append(Color(1.25, 1.22, 1.18) * _rng.randf_range(0.9, 1.05))
		_wood.tube(pts, rad, cols, 7, true, 1.2)
		var b: Vector3 = pts[3]
		_wood.tube([b, b + side * 0.3 + dir * 0.2 + Vector3(0, 0.05, 0), b + side * 0.5 + dir * 0.5 + Vector3(0, 0.08, 0)], [0.045, 0.03, 0.012], [cols[0], cols[1], cols[2]], 6, true, 1.2)


func _shell(p: Vector3, r: float) -> void:
	var c: Color = _pick([Color(0.95, 0.88, 0.78), Color(0.9, 0.68, 0.58), Color(0.93, 0.93, 0.9), Color(0.78, 0.6, 0.45)])
	var a0 := _rng.randf() * TAU
	var hinge := p - Vector3(cos(a0), 0, sin(a0)) * r * 0.7 + Vector3(0, 0.012, 0)
	for i in 6:   # a ribbed fan, domed
		var a := a0 - 1.1 + 2.2 * i / 6.0
		var b := a0 - 1.1 + 2.2 * (i + 1) / 6.0
		var pa := hinge + Vector3(cos(a), 0, sin(a)) * r * 1.6
		var pb := hinge + Vector3(cos(b), 0, sin(b)) * r * 1.6
		var top := hinge + Vector3(cos((a + b) / 2), 0, sin((a + b) / 2)) * r * 0.9 + Vector3(0, r * 0.45, 0)
		var k := c * (1.0 if i % 2 else 0.84)
		var nr := Vector3(cos(a), 1.3, sin(a)).normalized()
		_bits.leaf(hinge, pa, top, nr, k, k, k)
		_bits.leaf(hinge, pb, top, nr, k, k, k)
		_bits.leaf(pa, pb, top, nr, k, k, k)


func _starfish(p: Vector3, r: float) -> void:
	var c: Color = _pick([Color(0.88, 0.4, 0.2), Color(0.8, 0.25, 0.25), Color(0.9, 0.6, 0.3)])
	var a0 := _rng.randf() * TAU
	for i in 10:
		var a := a0 + TAU * i / 10.0
		var b := a0 + TAU * (i + 1) / 10.0
		var ra := r if i % 2 else r * 0.36
		var rb := r * 0.36 if i % 2 else r
		_bits.leaf(p + Vector3(cos(a) * ra, 0.012, sin(a) * ra), p + Vector3(cos(b) * rb, 0.012, sin(b) * rb), p + Vector3(0, 0.04, 0), Vector3(cos(a), 1.8, sin(a)).normalized(), c * 0.9, c * 0.9, c * 1.1)


## A line of floats across the mouth of the lagoon; they ride the tide with the water.
func _buoys() -> void:
	var water: Node3D = _map.get("water_box")
	if water == null:
		return
	var k := Kit.new()
	var twine := Color(0.75, 0.7, 0.55)
	var last := Vector3.INF
	for i in 47:
		var x := -27.6 + i * 1.2
		var at := Vector3(x, 0.02, -30.5 + sin(x * 0.4) * 0.35)
		var c := RED if i % 2 else WHITE
		var r := Vector3(0.17, 0, 0)
		k.tube([at - r, at - r * 0.6, at, at + r * 0.6, at + r], [0.03, 0.136, 0.17, 0.136, 0.03], [c, c, c, c, c], 8)
		if last != Vector3.INF:
			k.tube([last, at], [0.015, 0.015], [twine, twine], 4, false)
		last = at
	var line := Node3D.new()
	line.position = Vector3(-water.position.x, 0, -water.position.z)
	water.add_child(line)
	k.put(line, _plain(0.45), "Floats", false, false, false)
