extends Node
## Lantern Market's own look (graphics swarm, 2026-12-22): striped canopies lit from inside by
## bulbs, water in the fish tanks, wet floors that mirror the lanterns, glazed tiles, rows of
## lit windows, strings of bulbs, cloth banners and paper lanterns in the hall.
## The map script keeps every solid block and says where things go (stall_spots, tank_spots...).
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for
## "before" shots. Everything is merged into one mesh per material.

const MeshKit := preload("res://scripts/art/mesh_kit.gd")
const Worn := preload("res://shaders/worn_metal.gdshader")
const NOISE := "res://assets/fx/wear_noise.png"
const SH := "res://shaders/market/%s.gdshader"

const RED := Color(0.62, 0.07, 0.05)
const BLUE := Color(0.06, 0.20, 0.42)
const JADE := Color(0.10, 0.30, 0.25)
const CREAM := Color(0.62, 0.56, 0.44)
const WARM := Color(1.0, 0.64, 0.33)
const TIMBER := Color(0.17, 0.065, 0.04)
const LANTERN_LIGHT := Color(1.0, 0.24, 0.09)
const CYAN := Color(0.16, 0.78, 0.85)
const DARK := Color(0.10, 0.10, 0.10)

var map: Node3D
var _noise: Texture2D
var _cloth := Bld.new()
var _glaze := Bld.new()
var _wash := Bld.new()
var _bulbs := Bld.new()
var _panes := Bld.new()
var _lit := Bld.new()
var _kit := MeshKit.new()
var _lanterns: Array = []    # Transform3D
var _rng := RandomNumberGenerator.new()


## A mesh being built. Quads turn themselves to face their normal.
class Bld:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()

	func quad(p: Array, nrm: Array, col: Color, t: Array, t2: Array) -> void:
		var b := v.size()
		for i in 4:
			v.append(p[i])
			n.append(nrm[i % nrm.size()])
			c.append(col)
			uv.append(t[i])
			uv2.append(t2[i % t2.size()])
		if ((p[2] - p[0]) as Vector3).cross(p[3] - p[1]).dot(nrm[0]) > 0.0:
			ix.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
		else:
			ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

	## A flat rectangle: middle, half extents as vectors, facing n; UV = -1..1.
	func card(at: Vector3, a: Vector3, b: Vector3, nrm: Vector3, col: Color, scale := Vector2.ONE, t2 := Vector2.ZERO) -> void:
		quad([at - a - b, at + a - b, at + a + b, at - a + b], [nrm], col,
			[Vector2(-1, -1) * scale, Vector2(1, -1) * scale, Vector2(1, 1) * scale, Vector2(-1, 1) * scale], [t2])

	func box(at: Vector3, s: Vector3, col := Color.WHITE) -> void:
		var h := s * 0.5
		for ax in 3:
			var a := Vector3.ZERO
			var b := Vector3.ZERO
			a[(ax + 1) % 3] = h[(ax + 1) % 3]
			b[(ax + 2) % 3] = h[(ax + 2) % 3]
			for sg: float in [-1.0, 1.0]:
				var nr := Vector3.ZERO
				nr[ax] = sg
				card(at + nr * h[ax], a, b, nr, col)

	func make(parent: Node, name_: String, mat: Material, shadow := false) -> MeshInstance3D:
		if v.is_empty():
			return null
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		mi.name = name_
		mi.mesh = am
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi


static func _show(parent: Node, name_: String, mesh: Mesh, mat: Material, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--detail") or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/wet_market.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


func _ready() -> void:
	map = get_parent() as Node3D
	await get_tree().physics_frame   # the map builds itself in its own _ready
	if not is_instance_valid(map) or not is_inside_tree():
		return
	_rng.seed = 888
	_noise = load(NOISE)
	for b in map.get("old_look"):
		(b as CSGBox3D).layers = 0   # still solid, still heard as water; just not drawn
		(b as CSGBox3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in map.get("stall_spots"):
		_canopy(s[0], s[1], s[2])
	for a in map.get("awning_spots"):
		_awning(a[0], a[1], a[2], a[3])
	for t in map.get("tank_spots"):
		_tank(t[0], t[1])
	_strings()
	_hall()
	_shops()
	_facades()
	_cold_store()
	_wet_floor()
	_commit()


func _mat(name_: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH % name_)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func _commit() -> void:
	_cloth.make(self, "Cloth", _mat("cloth", {"wear_noise": _noise}), true)
	_glaze.make(self, "GlazedTiles", _mat("glaze", {"wear_noise": _noise}))
	var w := _mat("wash")
	w.render_priority = -2
	_wash.make(self, "Lamplight", w)
	_bulbs.make(self, "Bulbs", _mat("bulb"))
	_panes.make(self, "LitWindows", _mat("window"))
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.vertex_color_use_as_albedo = true
	lit.albedo_color = Color(1.5, 1.5, 1.5)
	_lit.make(self, "TankLamps", lit)
	var metal := ShaderMaterial.new()
	metal.shader = Worn
	metal.set_shader_parameter("wear_noise", _noise)
	metal.set_shader_parameter("rust", 0.35)
	_show(self, "Fittings", _kit.commit(), metal)
	# paper lanterns: one mesh, many places
	var lm := _mat("lantern", {"sway": 0.05, "energy": 0.9})
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _lantern_mesh()
	mm.instance_count = _lanterns.size()
	for i in _lanterns.size():
		mm.set_instance_transform(i, _lanterns[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "PaperLanterns"
	mi.multimesh = mm
	mi.material_override = lm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- small parts

func _bulb(at: Vector3, r: float, energy: float, col := Color(1.0, 0.70, 0.36)) -> void:
	# an eight-sided ball: the shader pushes each corner out from the middle
	for y: float in [-1.0, 1.0]:
		for k in 4:
			var a := Vector3(cos(k * PI / 2), 0, sin(k * PI / 2))
			var b := Vector3(cos((k + 1) * PI / 2), 0, sin((k + 1) * PI / 2))
			var i := _bulbs.v.size()
			for d in [a, b, Vector3(0, y, 0)]:
				_bulbs.v.append(at)
				_bulbs.n.append(d)
				_bulbs.c.append(col)
				_bulbs.uv.append(Vector2(r, energy))
				_bulbs.uv2.append(Vector2.ZERO)
			_bulbs.ix.append_array([i, i + 1, i + 2] if y < 0.0 else [i, i + 2, i + 1])


func _cord(a: Vector3, b: Vector3, r := 0.011) -> void:
	_kit.tube(a, b, r, Color(0.05, 0.045, 0.04), 4)


## A dark red painted timber.
func _beam(at: Vector3, size: Vector3) -> void:
	_kit.box(Transform3D(Basis.IDENTITY, at), size, TIMBER, 0.012)


## Bulbs on a sagging wire from a to b.
func _festoon(a: Vector3, b: Vector3, sag := 0.2, every := 0.8, energy := 4.0) -> void:
	var spans := maxi(1, int(round(a.distance_to(b) / 4.0)))
	for s in spans:
		var p := a.lerp(b, float(s) / spans)
		var q := a.lerp(b, float(s + 1) / spans)
		var n := maxi(2, int(round(p.distance_to(q) / every)))
		var last := p
		for i in n:
			var f := float(i + 1) / n
			var at := p.lerp(q, f) - Vector3(0, sag * 4.0 * f * (1.0 - f), 0)
			_cord(last, at, 0.008)
			_bulb(last - Vector3(0, 0.07, 0), 0.065, energy)
			last = at


## Lamplight on a surface: middle, half width and half height as vectors, facing n.
func _light(at: Vector3, a: Vector3, b: Vector3, n: Vector3, col: Color, strength: float) -> void:
	_wash.card(at, a, b, n, Color(col, clampf(strength / 8.0, 0.0, 1.0)), Vector2(a.length(), b.length()), Vector2(a.length(), b.length()))


## The same, but even along its length (a), fading only across (b).
func _light_strip(at: Vector3, a: Vector3, b: Vector3, n: Vector3, col: Color, strength: float) -> void:
	_wash.card(at, a, b, n, Color(col, clampf(strength / 8.0, 0.0, 1.0)), Vector2(a.length(), b.length()), Vector2(-a.length(), b.length()))


func _paper(top: Vector3, height: float) -> void:
	var s := height / 1.9
	_lanterns.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s) * Vector3(1.05, 1.0, 1.05)), top - Vector3(0, height * 0.5, 0)))


func _lantern_mesh() -> ArrayMesh:
	var b := Bld.new()
	var gold := Color(0.75, 0.45, 0.10, 0.0)
	var red := Color(0.75, 0.06, 0.03, 1.0)
	var prof := [[0.0, 0.95, gold], [0.24, 0.93, gold], [0.24, 0.80, gold], [0.30, 0.80, red], [0.52, 0.68, red], [0.66, 0.44, red], [0.70, 0.15, red],
		[0.66, -0.14, red], [0.52, -0.38, red], [0.30, -0.50, red], [0.24, -0.50, gold], [0.24, -0.60, gold], [0.07, -0.62, gold], [0.09, -0.95, red * Color(1, 1, 1, 0.0)], [0.0, -0.95, gold]]
	const N := 12
	for i in prof.size() - 1:
		var p: Array = prof[i]
		var q: Array = prof[i + 1]
		var col: Color = q[2]
		var d := Vector2(q[0] - p[0], q[1] - p[1])
		for k in N:
			var pts := []
			var ns := []
			for e in [[p, k], [q, k], [q, k + 1], [p, k + 1]]:
				var ang: float = TAU * e[1] / N
				var o := Vector3(cos(ang), 0, sin(ang))
				pts.append(o * e[0][0] + Vector3.UP * e[0][1])
				ns.append((o * -d.y + Vector3.UP * d.x).normalized() if col.a < 0.5 else (o * e[0][0] + Vector3.UP * (e[0][1] - 0.15) * 0.8).normalized())
			b.quad(pts, ns, col, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [Vector2.ZERO])
	var holder := Node3D.new()
	var mi := b.make(holder, "x", null)
	var mesh: ArrayMesh = mi.mesh
	holder.free()
	return mesh


# ---------------------------------------------------------------- cloth

## A striped canopy over a stall: a low ridge, cloth sagging between the poles, a scalloped
## valance and a bulb under it. It hugs the solid slab the map keeps there (2.55 to 2.65 m).
func _canopy(p: Vector3, along_x: bool, blue: bool) -> void:
	var L := Vector3.RIGHT if along_x else Vector3.BACK
	var W := Vector3.BACK if along_x else Vector3.RIGHT
	var hl := 1.8
	var hw := 1.0
	var phase := _rng.randf() * 6.0
	var top := func(u: float, v: float) -> Vector3:
		var sag := 0.075 * absf(sin(u * PI)) * (1.0 - v * v * 0.4)
		var fold := 0.012 * sin(u * 17.0 + phase + v * 2.0)
		return p + L * (u * hl) + W * (v * hw) + Vector3.UP * (2.60 + 0.16 * (1.0 - absf(v)) - sag + fold)
	var col := Color(BLUE if blue else RED, 0.85)
	var bulb := p + Vector3.UP * 2.3
	const NU := 16
	const NV := 6
	for i in NU:
		for j in NV:
			var pts := []
			var ns := []
			var uv := []
			var u2 := []
			for q in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var u: float = -1.0 + 2.0 * (i + q[0]) / NU
				var v: float = -1.0 + 2.0 * (j + q[1]) / NV
				var a: Vector3 = top.call(u, v)
				var du: Vector3 = top.call(u + 0.03, v) - a
				var dv: Vector3 = top.call(u, v + 0.03) - a
				var n := du.cross(dv).normalized()
				pts.append(a)
				ns.append(n if n.y > 0.0 else -n)
				uv.append(Vector2(u * hl, v * hw))
				u2.append(Vector2(a.distance_to(bulb), 0.0))
			_cloth.quad(pts, ns, col, uv, u2)
	# the valance: long sides carry the stripes down, short ends close the gable
	for side in 4:
		var long := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var out := W * s if long else L * s
		var n := 24 if long else 12
		for i in n:
			var pts := []
			var uv := []
			var u2 := []
			for q in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var f: float = -1.0 + 2.0 * (i + q[0]) / n
				var a: Vector3 = top.call(f, s) if long else top.call(s, f)
				var run: float = f * (hl if long else hw)
				var drop := 0.0
				if q[1] == 1:
					drop = (a.y - p.y - 2.42) + 0.05 * absf(sin(run / 0.3 * PI))
				pts.append(a - Vector3.UP * drop + out * (0.015 * q[1] * (1.0 + sin(run * 9.0 + phase))))
				uv.append(Vector2(run, drop))
				u2.append(Vector2(pts[-1].distance_to(bulb), 0.0))
			_cloth.quad(pts, [out], col, uv, u2)
	# the bulb, its enamel shade and flex
	_cord(p + Vector3.UP * 2.74, bulb + Vector3.UP * 0.12)
	_kit.lathe(Transform3D(Basis.IDENTITY, bulb + Vector3.UP * 0.02), [[0.17, 0.0, Color(0.10, 0.22, 0.18), 0.0, 0.0], [0.05, 0.09, Color(0.10, 0.22, 0.18), 0.0, 0.0], [0.03, 0.14, DARK, 0.0, 0.0], [0.0, 0.14, DARK, 0.0, 0.0]], 12)
	_bulb(bulb, 0.06, 5.0)
	_light(p + Vector3.UP * 0.013, L * 2.9, W * 2.3, Vector3.UP, WARM, 1.1)
	# small paper lanterns at two corners
	for s: float in [-1.0, 1.0]:
		var at := p + L * (s * 1.62) + W * (s * 0.98) + Vector3.UP * 2.5
		_paper(at, 0.36)


func _awning(at: Vector3, size: Vector3, out: float, blue: bool) -> void:
	# from the wall (high) down to the front edge, over the shop door
	var wall := at + Vector3(-out * size.x * 0.5, 0.42, 0)
	var front := at + Vector3(out * size.x * 0.5, -0.05, 0)
	_slope(wall, front, Vector3.BACK * size.z * 0.5, Color(BLUE if blue else RED, 0.5), 0.22)


## A sloping striped awning: middle of its top edge, middle of its bottom edge, half width.
func _slope(hi: Vector3, lo: Vector3, half: Vector3, col: Color, drop: float) -> void:
	var n := (lo - hi).cross(half).normalized()
	if n.y < 0.0:
		n = -n
	var out := Vector3(lo.x - hi.x, 0, lo.z - hi.z).normalized()
	var w := half.length()
	var k := maxi(6, int(w * 2.0 / 0.15))
	for i in k:
		var f0 := -1.0 + 2.0 * i / k
		var f1 := -1.0 + 2.0 * (i + 1) / k
		for j in 3:
			var g0 := j / 3.0
			var g1 := (j + 1) / 3.0
			var pts := []
			var uv := []
			for q in [[f0, g0], [f1, g0], [f1, g1], [f0, g1]]:
				pts.append(hi.lerp(lo, q[1]) + half * q[0] - Vector3.UP * 0.05 * sin(q[1] * PI))
				uv.append(Vector2(q[0] * w, q[1]))
			_cloth.quad(pts, [n], col, uv, [Vector2(0.75, 0.0)])
		var s0 := drop + 0.04 * absf(sin(f0 * w / 0.3 * PI))
		var s1 := drop + 0.04 * absf(sin(f1 * w / 0.3 * PI))
		_cloth.quad([lo + half * f0, lo + half * f1, lo + half * f1 - Vector3.UP * s1, lo + half * f0 - Vector3.UP * s0], [out], col,
			[Vector2(f0 * w, 0), Vector2(f1 * w, 0), Vector2(f1 * w, 1), Vector2(f0 * w, 1)], [Vector2(0.9, 0.0)])


## A long cloth banner with a plain fish mark, hung flat against a wall.
func _banner(at: Vector3, right: Vector3, n: Vector3, half: Vector2, col: Color) -> void:
	const K := 8
	for i in K:
		var pts := []
		var uv := []
		for q in [[0, 0], [1, 0], [1, 1], [0, 1]]:
			var f := float(i + q[0]) / K
			var s: float = -1.0 + 2.0 * q[1]
			pts.append(at + right * (s * half.x) + Vector3.UP * (half.y * (1.0 - 2.0 * f)) + n * (0.05 + 0.03 * sin(f * 5.0 + at.x + at.z) * f))
			uv.append(Vector2(s, f))
		_cloth.quad(pts, [n], Color(col, 0.0), uv, [Vector2(9.0, 1.0)])
	var rod := at + Vector3.UP * half.y + n * 0.05
	_kit.tube(rod - right * (half.x + 0.08), rod + right * (half.x + 0.08), 0.02, Color(0.35, 0.22, 0.08), 6)


# ---------------------------------------------------------------- fish tanks

func _tank(c: Vector3, size: Vector3) -> void:
	var mid := c + Vector3(0, size.y * 0.5, 0)
	var bm := BoxMesh.new()
	bm.size = size - Vector3.ONE * 0.012
	var water := _show(self, "Water", bm, _mat("tank", {"half_size": bm.size * 0.5}))
	water.position = mid
	var steel := Color(0.16, 0.17, 0.17)
	var h := size * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_kit.box(Transform3D(Basis.IDENTITY, mid + Vector3(sx * h.x, 0, sz * h.z)), Vector3(0.045, size.y, 0.045), steel, 0.006)
	for y: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			_kit.box(Transform3D(Basis.IDENTITY, mid + Vector3(0, y * h.y, s * h.z)), Vector3(size.x + 0.05, 0.05, 0.05), steel, 0.006)
			_kit.box(Transform3D(Basis.IDENTITY, mid + Vector3(s * h.x, y * h.y, 0)), Vector3(0.05, 0.05, size.z + 0.05), steel, 0.006)
	var along := Vector3.RIGHT if size.x > size.z else Vector3.BACK
	var across := Vector3.BACK if size.x > size.z else Vector3.RIGHT
	var hl := maxf(h.x, h.z)
	var hs := minf(h.x, h.z)
	# a middle post on the long glass, gravel, stones and the lamp across the top
	if hl > 1.5:
		for s: float in [-1.0, 1.0]:
			_kit.box(Transform3D(Basis.IDENTITY, mid + across * (s * hs)), Vector3(0.035, size.y, 0.035), steel, 0.005)
	_kit.box(Transform3D(Basis.IDENTITY, c + Vector3(0, 0.035, 0)), Vector3(size.x - 0.06, 0.05, size.z - 0.06), Color(0.50, 0.42, 0.28), 0.0)
	for i in 7:
		var r := _rng.randf_range(0.05, 0.12)
		var at := c + along * _rng.randf_range(-hl + 0.2, hl - 0.2) + across * _rng.randf_range(-hs + 0.15, hs - 0.15) + Vector3(0, 0.05, 0)
		_kit.box(Transform3D(Basis.from_euler(Vector3(_rng.randf(), _rng.randf() * 6.0, _rng.randf())), at), Vector3(r * 1.5, r, r), Color(0.28, 0.27, 0.25), r * 0.3)
	var lid := mid + Vector3(0, h.y + 0.05, 0)
	_kit.box(Transform3D(Basis.IDENTITY, lid), along * (hl * 2.0) + across * 0.2 + Vector3(0, 0.05, 0), steel, 0.01)
	_lit.box(lid - Vector3(0, 0.035, 0), along * (hl * 1.8) + across * 0.1 + Vector3(0, 0.02, 0), Color(0.62, 1.0, 0.96))
	# bubbles from an air stone at each end
	var b := Bld.new()
	for e: float in [-0.8, 0.75]:
		for i in 9:
			var foot: Vector3 = c + along * (hl * e) + across * _rng.randf_range(-0.1, 0.1) + Vector3(0, 0.06, 0)
			var num := _rng.randf()
			var r := _rng.randf_range(0.010, 0.020)
			for y: float in [-1.0, 1.0]:
				for k in 4:
					var j := b.v.size()
					for d in [Vector3(cos(k * PI / 2), 0, sin(k * PI / 2)), Vector3(cos((k + 1) * PI / 2), 0, sin((k + 1) * PI / 2)), Vector3(0, y, 0)]:
						b.v.append(foot)
						b.n.append(d)
						b.c.append(Color.WHITE)
						b.uv.append(Vector2(r, size.y * 0.8 - 0.08))
						b.uv2.append(Vector2(num, 0.32))
					b.ix.append_array([j, j + 1, j + 2] if y < 0.0 else [j, j + 2, j + 1])
	var bub := b.make(self, "Bubbles", _bubble_mat())
	bub.custom_aabb = AABB(c - Vector3(h.x, 0, h.z), size)
	bub.visibility_range_end = 22.0
	if c.y > 1.0:   # the alley tanks stood on nothing: a cabinet under them
		_kit.box(Transform3D(Basis.IDENTITY, Vector3(c.x, (c.y - 0.1) * 0.5, c.z)), Vector3(size.x - 0.04, c.y - 0.1, size.z - 0.04), Color(0.09, 0.24, 0.24), 0.015)
		for s: float in [-0.5, 0.5]:
			for f: float in [-1.0, 1.0]:
				_kit.box(Transform3D(Basis.IDENTITY, Vector3(c.x, 0.56, c.z) + across * (f * (hs - 0.01)) + along * (s * hl)), along * (hl * 0.88) + across * 0.03 + Vector3(0, 0.86, 0), Color(0.12, 0.30, 0.29), 0.01)
	else:           # the hall's counters: tiled sides under a steel lip
		for f: float in [-1.0, 1.0]:
			_tiles(Vector3(c.x, 0, c.z) + across * (f * 0.70), along, across * f, 2.0, 0.86, JADE)
			_tiles(Vector3(c.x, 0, c.z) + along * (f * 2.0), across, along * f, 0.70, 0.86, JADE)
			_kit.box(Transform3D(Basis.IDENTITY, Vector3(c.x, 0.88, c.z) + across * (f * 0.71)), along * 4.08 + across * 0.05 + Vector3(0, 0.07, 0), Color(0.45, 0.46, 0.46), 0.008)
			_kit.box(Transform3D(Basis.IDENTITY, Vector3(c.x, 0.88, c.z) + along * (f * 2.01)), across * 1.46 + along * 0.05 + Vector3(0, 0.07, 0), Color(0.45, 0.46, 0.46), 0.008)
	_light(Vector3(c.x, 0.014, c.z), along * (hl + 1.9), across * (hs + 1.7), Vector3.UP, CYAN, 1.3)


var _bub: ShaderMaterial
func _bubble_mat() -> ShaderMaterial:
	if _bub == null:
		_bub = _mat("bubbles")
	return _bub


# ---------------------------------------------------------------- walls

## Glazed tiles over the foot of a wall. at: a point on the wall's face at floor level.
func _tiles(at: Vector3, right: Vector3, n: Vector3, half: float, high: float, col: Color) -> void:
	var o := at + n * 0.022
	_glaze.quad([o - right * half, o + right * half, o + right * half + Vector3.UP * high, o - right * half + Vector3.UP * high], [n], col,
		[Vector2(-half, 0), Vector2(half, 0), Vector2(half, high), Vector2(-half, high)], [Vector2.ZERO])


## The same with a timber rail along its top.
func _dado(at: Vector3, right: Vector3, n: Vector3, half: float, high: float, col: Color) -> void:
	_tiles(at, right, n, half, high, col)
	var d := (right * half * 2.0 + n * 0.06).abs() + Vector3.UP * 0.09
	_beam(at + n * 0.03 + Vector3.UP * (high + 0.04), d)


## A lit window with a timber frame. at: its middle on the wall's face.
func _window(at: Vector3, right: Vector3, n: Vector3, half: Vector2, bright: float, col := Color(1.0, 0.60, 0.26)) -> void:
	_panes.card(at + n * 0.02, right * half.x, Vector3.UP * half.y, n, Color(col, clampf(bright * 0.5, 0.0, 1.0)), Vector2.ONE, Vector2(_rng.randf() * 50.0, 0))
	var bar := func(o: Vector3, s: Vector3) -> void: _beam(at + o + n * s.z * 0.5, (right * s.x + n * s.z).abs() + Vector3.UP * s.y)
	for s: float in [-1.0, 1.0]:
		bar.call(right * (s * half.x), Vector3(0.10, half.y * 2.0 + 0.1, 0.09))
		bar.call(Vector3.UP * (s * half.y), Vector3(half.x * 2.0 + 0.1, 0.10, 0.09))
	bar.call(Vector3.DOWN * (half.y + 0.06), Vector3(half.x * 2.0 + 0.3, 0.05, 0.16))
	bar.call(Vector3.UP * (half.y * 0.35), Vector3(half.x * 2.0, 0.05, 0.06))
	for k in [-0.33, 0.33] if half.x > 0.7 else [0.0]:
		bar.call(right * (half.x * k), Vector3(0.05, half.y * 2.0, 0.06))
	if bright > 0.4:
		_light(at + n * 0.012, right * (half.x + 1.1), Vector3.UP * (half.y + 1.1), n, col, 1.1 * bright)


## The market's outer walls as shophouses: posts and rails, a row of lit windows, awnings.
func _facades() -> void:
	for w in [[Vector3(0, 0, -25), Vector3.RIGHT, Vector3.BACK, 29.0, 6], [Vector3(0, 0, 25), Vector3.RIGHT, Vector3.FORWARD, 29.0, 6],
			[Vector3(-29, 0, 0), Vector3.BACK, Vector3.RIGHT, 25.0, 5], [Vector3(29, 0, 0), Vector3.BACK, Vector3.LEFT, 25.0, 5]]:
		var o: Vector3 = w[0]
		var r: Vector3 = w[1]
		var n: Vector3 = w[2]
		var half: float = w[3]
		var tiles_col := CREAM if n.x > 0.0 or n.z < 0.0 else JADE
		var gates := [[-11.8, 1.3], [0.0, 1.5]] if n.x < 0.0 else []
		# tiles between the gates
		var from := -half
		for g in gates + [[half + 0.1, 0.1]]:
			var to: float = g[0] - g[1] - (0.12 if g[0] < half else 0.0)
			_dado(o + r * ((from + to) * 0.5), r, n, (to - from) * 0.5, 1.5, tiles_col)
			from = g[0] + g[1] + 0.12
		for y: float in [3.72, 6.15]:
			_beam(o + n * 0.05 + Vector3.UP * y, (r * half * 2.0 + n * 0.1).abs() + Vector3.UP * 0.16)
		for i in range(-w[4] - 1, w[4] + 1):
			var a := i * 4.0 + 2.0
			var foot := 1.6
			for g in gates:
				if absf(a - g[0]) < g[1] + 0.3:
					foot = 3.7
			_beam(o + r * a + n * 0.055 + Vector3.UP * (foot + 10.0) * 0.5, (r * 0.2 + n * 0.11).abs() + Vector3.UP * (10.0 - foot))
		for i in range(-w[4], w[4] + 1):
			var a := i * 4.0
			var at := o + r * a + Vector3.UP * 4.75
			var bright := 0.12 if _rng.randf() < 0.22 else _rng.randf_range(0.55, 1.0)
			_window(at, r, n, Vector2(0.95, 0.72), bright, Color(1.0, 0.60, 0.26) if _rng.randf() < 0.8 else Color(0.75, 0.85, 0.55))
			# awnings and coolers stay clear of the shop stairs, which climb beside the end walls
			if n.x == 0.0 and absf(a) > 11.0:
				continue
			var pick := _rng.randf()
			if pick < 0.5:
				_slope(at + n * 0.03 + Vector3.UP * 1.12, at + n * 0.75 + Vector3.UP * 0.78, r * 1.2, Color(RED if i % 2 else BLUE, 0.55), 0.16)
			elif pick < 0.8:
				_cooler(at + r * 1.5 + n * 0.2 + Vector3.DOWN * 0.45, r, n)


## An air cooler on brackets.
func _cooler(at: Vector3, r: Vector3, n: Vector3) -> void:
	var b := Basis(r, Vector3.UP, n) if r.cross(Vector3.UP).dot(n) > 0.0 else Basis(-r, Vector3.UP, n)
	_kit.box(Transform3D(b, at), Vector3(0.75, 0.52, 0.3), Color(0.52, 0.50, 0.44), 0.02)
	_kit.lathe(Transform3D(Basis(b.x, n, b.x.cross(n)), at + n * 0.145 - b.x * 0.12), [[0.21, 0.0, DARK, 0.0, 0.0], [0.21, 0.02, DARK, 0.0, 0.0], [0.17, 0.02, DARK, 0.0, 0.0], [0.17, 0.008, Color(0.03, 0.03, 0.03), 0.0, 0.0], [0.0, 0.008, Color(0.03, 0.03, 0.03), 0.0, 0.0]], 16)
	for s: float in [-0.28, 0.28]:
		_kit.box(Transform3D(b, at + b.x * s - Vector3.UP * 0.28), Vector3(0.04, 0.04, 0.36), DARK, 0.0)
	_cord(at - Vector3.UP * 0.2 - n * 0.12 + b.x * 0.34, at - Vector3.UP * 1.0 - n * 0.17 + b.x * 0.34, 0.016)


func _hall() -> void:
	# [middle of a wall's face at the floor, right, out, half length, inside?]
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:
			for inside in [false, true]:
				var off := 0.2 * (-1.0 if inside else 1.0)
				# north / south walls: each side of a 6 m door
				var n := Vector3.BACK * s * (-1.0 if inside else 1.0)
				var at := Vector3(e * 6.55, 0, s * (8.0 + off))
				_hall_side(at, Vector3.RIGHT, n, 3.2 if inside else 3.4, inside)
				# east / west walls
				n = Vector3.RIGHT * s * (-1.0 if inside else 1.0)
				at = Vector3(s * (10.0 + off), 0, e * 5.5)
				_hall_side(at, Vector3.BACK, n, 2.3 if inside else 2.4, inside)
	# timber beams across the boards
	for i in 8:
		_beam(Vector3(-8.75 + i * 2.5, 5.86, 0), Vector3(0.22, 0.28, 15.6))
	# two rows of paper lanterns
	for z: float in [-2.6, 2.6]:
		for i in 7:
			var x := -7.2 + i * 2.4
			_cord(Vector3(x, 5.95, z), Vector3(x, 4.82, z))
			_paper(Vector3(x, 4.84, z), 0.62)
		_light_strip(Vector3(0, 0.0135, z), Vector3.RIGHT * 9.7, Vector3.BACK * 2.6, Vector3.UP, LANTERN_LIGHT, 0.7)
	# bulbs under the eaves, all the way round
	var y := 5.9
	var c := [Vector3(-10.6, y, -8.6), Vector3(10.6, y, -8.6), Vector3(10.6, y, 8.6), Vector3(-10.6, y, 8.6)]
	for i in 4:
		_festoon(c[i], c[(i + 1) % 4])
	for s: float in [-1.0, 1.0]:
		_light_strip(Vector3(0, 5.1, s * 8.3), Vector3.RIGHT * 10.2, Vector3.UP * 2.6, Vector3.BACK * s, WARM, 1.6)
		_light_strip(Vector3(s * 10.3, 5.1, 0), Vector3.BACK * 8.2, Vector3.UP * 2.6, Vector3.RIGHT * s, WARM, 1.6)
	# a painted board along the roof's edge, with a gilt line
	for s: float in [-1.0, 1.0]:
		for g in [[6.2, 0.42, 0.0, Color(0.34, 0.045, 0.03)], [6.05, 0.05, 0.03, Color(0.60, 0.36, 0.08)]]:
			_kit.box(Transform3D(Basis.IDENTITY, Vector3(0, g[0], s * (8.79 + g[2]))), Vector3(21.7 + g[2] * 2.0, g[1], 0.06), g[3], 0.0)
			_kit.box(Transform3D(Basis.IDENTITY, Vector3(s * (10.79 + g[2]), g[0], 0)), Vector3(0.06, g[1], 17.6 + g[2] * 2.0), g[3], 0.0)
	# ice under the auction tuna
	var k := MeshKit.new()
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.04, 0)), Vector3(1.86, 0.12, 1.86), Color.WHITE, 0.03)
	_show(self, "AuctionIce", k.commit(), _mat("ice", {"wear_noise": _noise}))
	# the tanks' own cool light on what stands round them
	for x: float in [-6.0, 6.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 2.2, 0.0)
		l.light_color = Color(0.35, 0.85, 0.95)
		l.light_energy = 0.9
		l.omni_range = 6.5
		l.light_specular = 0.2
		l.light_volumetric_fog_energy = 0.0
		add_child(l)


func _hall_side(at: Vector3, r: Vector3, n: Vector3, half: float, inside: bool) -> void:
	_dado(at, r, n, half, 1.7 if inside else 1.5, CREAM if inside else JADE)
	for s: float in [-1.0, 1.0]:
		_beam(at + r * (s * (half - 0.05)) + n * 0.05 + Vector3.UP * 3.0, (r * 0.2 + n * 0.1).abs() + Vector3.UP * 5.9)
	_beam(at + n * 0.045 + Vector3.UP * 3.78, (r * half * 2.0 + n * 0.09).abs() + Vector3.UP * 0.14)
	if inside:
		var i := 0
		for s: float in [-0.55, 0.55]:
			_banner(at + r * (s * half) + Vector3.UP * 2.85 + n * 0.02, r, n, Vector2(0.48, 0.85), [RED, BLUE][(i + int(absf(at.x))) % 2])
			i += 1
	else:
		for s: float in [-0.48, 0.48]:
			_window(at + r * (s * half) + Vector3.UP * 4.75, r, n, Vector2(0.75, 0.5), 0.9)


## Corner shops: tiled fronts, lit shop windows either side of the doors, bulbs on the parapet.
func _shops() -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var col := JADE if sx * sz > 0 else CREAM
			var n := Vector3.LEFT * sx      # the front on the square
			for m in [[14.95, 1.7], [21.15, 1.75]]:
				var at := Vector3(sx * 14.8, 0, sz * m[0])
				_dado(at, Vector3.BACK, n, m[1], 1.15, col)
				if m[0] < 20.0:   # the sign hangs over the other one
					_window(at + Vector3.UP * 2.1, Vector3.BACK, n, Vector2(1.05, 0.68), 0.8)
				else:
					_window(at + Vector3.UP * 2.1, Vector3.BACK, n, Vector2(0.95, 0.68), 0.65, Color(1.0, 0.72, 0.40))
			n = Vector3.FORWARD * sz        # the front on the alley
			for m in [[17.3, 2.3], [24.7, 2.3]]:
				var at := Vector3(sx * m[0], 0, sz * 12.8)
				_dado(at, Vector3.RIGHT, n, m[1], 1.15, col)
				_window(at + Vector3.UP * 2.1, Vector3.RIGHT, n, Vector2(1.2, 0.68), 0.75)
			_festoon(Vector3(sx * 14.7, 4.25, sz * 12.7), Vector3(sx * 27.0, 4.25, sz * 12.7), 0.14)
			_festoon(Vector3(sx * 14.7, 4.25, sz * 12.7), Vector3(sx * 14.7, 4.25, sz * 23.0), 0.14)
			_light_strip(Vector3(sx * 21.0, 3.3, sz * 12.7), Vector3.RIGHT * 6.2, Vector3.UP * 2.0, Vector3.FORWARD * sz, WARM, 1.1)
			_light_strip(Vector3(sx * 14.7, 3.3, sz * 18.0), Vector3.BACK * 5.2, Vector3.UP * 2.0, Vector3.LEFT * sx, WARM, 1.1)
			# lanterns pass low over the roof
			_light_strip(Vector3(sx * 21.0, 4.315, sz * 16.0), Vector3.RIGHT * 5.8, Vector3.BACK * 2.7, Vector3.UP, LANTERN_LIGHT, 1.6)


## The big lanterns: wire between them, a flame inside them, their light on the floor.
func _strings() -> void:
	var skins := {}
	for l in map.get("lantern_nodes"):
		for m in (l as Node3D).find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var src := mi.get_active_material(0) as BaseMaterial3D
			if src == null or src.albedo_texture == null:
				continue
			if not skins.has(src.albedo_texture):
				skins[src.albedo_texture] = _mat("lantern", {"has_tex": true, "skin": src.albedo_texture})
			mi.material_override = skins[src.albedo_texture]
	for l in [[Vector3(-27, 6.5, -16), Vector3(27, 6.5, -16)], [Vector3(-27, 6.5, 16), Vector3(27, 6.5, 16)],
			[Vector3(-20, 6, -12), Vector3(-20, 6, 12)], [Vector3(20, 6, -12), Vector3(20, 6, 12)]]:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var n := int(a.distance_to(b) / 3.0)
		var last := a + Vector3.UP * 0.5
		for i in range(1, n + 1):
			var p := a.lerp(b, float(i) / n) + Vector3(0, 0.46 - 0.6 * sin(PI * float(i) / n), 0)
			_cord(last, p, 0.014)
			last = p
		var along := (b - a).normalized()
		var across := along.cross(Vector3.UP)
		_light_strip(Vector3(a.x + b.x, 0.024, a.z + b.z) * Vector3(0.5, 1, 0.5), along * minf(a.distance_to(b) * 0.5, 14.6), across * 3.6, Vector3.UP, LANTERN_LIGHT, 1.0)


func _cold_store() -> void:
	var k := MeshKit.new()
	for p in [Vector3(38.0, 1.3, -7.0), Vector3(38.5, 1.3, 1.5), Vector3(37.5, 1.3, -13.0)]:
		k.box(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.3, 0)), Vector3(1.58, 0.59, 1.18), Color.WHITE, 0.045)
		k.box(Transform3D(Basis.IDENTITY, p + Vector3(-0.395, 0.9, 0)), Vector3(0.78, 0.59, 1.17), Color.WHITE, 0.045)
		k.box(Transform3D(Basis.IDENTITY, p + Vector3(0.40, 0.9, 0)), Vector3(0.77, 0.59, 1.17), Color.WHITE, 0.045)
	_show(self, "IceBlocks", k.commit(), _mat("ice", {"wear_noise": _noise}), true)
	var white := Color(0.50, 0.58, 0.58)
	_dado(Vector3(33.0, 0, -14.75), Vector3.RIGHT, Vector3.BACK, 2.95, 2.0, white)
	_dado(Vector3(33.0, 0, 6.75), Vector3.RIGHT, Vector3.FORWARD, 2.95, 2.0, white)
	_dado(Vector3(37.9, 1.3, -14.75), Vector3.RIGHT, Vector3.BACK, 1.85, 1.6, white)
	_dado(Vector3(37.9, 1.3, 6.75), Vector3.RIGHT, Vector3.FORWARD, 1.85, 1.6, white)
	_dado(Vector3(39.75, 1.3, -4.0), Vector3.BACK, Vector3.LEFT, 10.7, 1.6, white)


# ---------------------------------------------------------------- wet floor

func _wet_floor() -> void:
	var spot := PackedVector4Array()
	var tint := PackedVector4Array()
	for s in map.get("stall_spots"):
		var p: Vector3 = s[0]
		spot.append(Vector4(p.x, 2.35, p.z, 0.30))
		tint.append(Vector4(1.0, 0.52, 0.18, 2.2))
	for t in map.get("tank_spots"):
		var p: Vector3 = t[0]
		if p.y < 1.0:
			spot.append(Vector4(p.x, 1.35, p.z, 0.75))
			tint.append(Vector4(0.12, 0.75, 0.80, 0.8))
	for s in map.get("neon_spots"):
		if spot.size() >= 40:
			break
		var p: Vector3 = s[0]
		var c: Color = s[1]
		spot.append(Vector4(p.x, p.y, p.z, 0.8))
		tint.append(Vector4(c.r, c.g, c.b, 0.9))
	var n := spot.size()
	while spot.size() < 40:
		spot.append(Vector4.ZERO)
		tint.append(Vector4.ZERO)
	var m := _mat("wet", {"spot": spot, "tint": tint, "spots": n})
	m.render_priority = -1
	var b := Bld.new()
	b.card(Vector3(0, 0.034, 0), Vector3.RIGHT * 28.9, Vector3.BACK * 24.9, Vector3.UP, Color.WHITE)
	b.card(Vector3(33.0, 0.034, -4.0), Vector3.RIGHT * 3.0, Vector3.BACK * 10.7, Vector3.UP, Color.WHITE)
	b.make(self, "WetFloor", m)
