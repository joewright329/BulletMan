extends Node
## Small visual fixes that belong to this map only (underwater).
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.
##
## Graphics swarm (2026-12-22): a real sea outside the glass, and light inside.
## - A reef under and round the base (one ground mesh, rocks, kelp, sea grass, coral, fish and a
##   few sharks), lit in its own shaders and fading into the same blue as the water behind it.
## - Tunnels: clear glass with a silvery edge and algae at the foot, dark seals, brass rails,
##   corner braces and light bars; rippling light on the floors.
## - Rooms: big round windows in the pods and labs, a lit skylight over the hub's pit and glass
##   blocks in the observation deck above it.
## Everything is merged: one mesh or MultiMesh per material. underwater_base.gd records its tunnels.

const RM := preload("res://scripts/art/real_mat.gd")
const Ground := preload("res://shaders/sea_ground.gdshader")
const Life := preload("res://shaders/sea_life.gdshader")
const Shaft := preload("res://shaders/light_shaft.gdshader")
const CORNER := 26.5     # middle of a corner lab
const DECK_Y := 9.54     # top of the observation deck's floor plates

var map: Node3D
var _st := {}            # material -> SurfaceTool
var _solid: Array[Rect2] = []   # rooms and tunnels from above
var _warm: Array[Rect2] = []    # tunnels: their light spills on the sand
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _box := BoxMesh.new()


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/underwater.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


func _ready() -> void:
	map = get_parent() as Node3D
	if not map.is_node_ready():
		await map.ready
	_rng.seed = 90
	_noise.seed = 12
	_noise.frequency = 0.045
	_noise.fractal_octaves = 3
	_footprints()
	_glass()
	_sea()
	_reef()
	_fish()
	_tunnels()
	_windows()
	_skylight()
	_tanks()
	_flush()


# ---------------------------------------------------------------- helpers

func _tex(n: String) -> Texture2D:
	return load("res://assets/textures/underwater/" + n)


func _shader(path: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % path)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func _add(mesh: Mesh, mat: Material, at := Transform3D.IDENTITY) -> void:
	if not _st.has(mat):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = s
	(_st[mat] as SurfaceTool).append_from(mesh, 0, at)


## A box: middle, then its three full-size axes.
func _blk(mat: Material, c: Vector3, x: Vector3, y: Vector3, z: Vector3) -> void:
	var b := Basis(x, y, z)
	if b.determinant() < 0.0:
		b.z = -b.z
	_add(_box, mat, Transform3D(b, c))


func _flush() -> void:
	for mat in _st:
		var mi := MeshInstance3D.new()
		mi.mesh = (_st[mat] as SurfaceTool).commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_st.clear()


func _many(mesh: Mesh, mat: Material, xf: Array, cols: Array, custom: Array = []) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
		if not custom.is_empty():
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-120, -12, -120), Vector3(240, 60, 240))   # shaders move them
	add_child(mi)


# ---------------------------------------------------------------- where things are

func _footprints() -> void:
	_solid.append(Rect2(-10.8, -10.8, 21.6, 21.6))
	for d: Vector2 in [Vector2(0, -26), Vector2(26, 0), Vector2(0, 26), Vector2(-26, 0)]:
		_solid.append(Rect2(d - Vector2(6.6, 6.6), Vector2(13.2, 13.2)))
	for c: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		_solid.append(Rect2(c * CORNER - Vector2(8.5, 8.5), Vector2(17, 17)))
	_solid.append(Rect2(-11, -53, 22, 22))   # the two domed habitats (landmarks.gd)
	_solid.append(Rect2(38, 14, 16, 16))
	for t in map.get("tunnel_log"):
		var a: Vector3 = t.a
		var b: Vector3 = t.b
		var r := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).grow(float(t.w) / 2.0 + 0.4)
		_solid.append(r)
		_warm.append(r)


## Metres from the nearest room or tunnel (0 inside one).
func _clear(x: float, z: float, list: Array[Rect2]) -> float:
	var best := 1e9
	for r in list:
		var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
		var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
		best = minf(best, sqrt(dx * dx + dz * dz))
	return best


## Height of the seabed: a reef top close under the base, falling away past the labs.
func _h(x: float, z: float) -> float:
	var r := Vector2(x, z).length() * 0.55 + maxf(absf(x), absf(z)) * 0.45
	var k := smoothstep(36.0, 58.0, r + _noise.get_noise_2d(x * 0.6, z * 0.6) * 9.0)
	var y := lerpf(-2.6, -7.2, k) + _noise.get_noise_2d(x, z) * lerpf(1.5, 2.6, k) + _noise.get_noise_2d(x * 4.0, z * 4.0) * 0.35
	if maxf(absf(x), absf(z)) < 12.5:
		y = minf(y, -4.4)   # clear of the hub's pit
	return minf(maxf(y, -7.8), -1.1)


# ---------------------------------------------------------------- the sea

func _glass() -> void:
	var g := _shader("sea_glass", {"dirt_tex": load("res://assets/textures/desert/sand.jpg")})
	for n in map.find_children("*", "CSGBox3D", true, false):
		var m := (n as CSGBox3D).material as StandardMaterial3D
		if m and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			(n as CSGBox3D).material_override = g   # its own material stays: bullets and kits read it


func _sea() -> void:
	var dome := SphereMesh.new()
	dome.radius = 150.0
	dome.height = 300.0
	_add(dome, _shader("sea_dome"))
	var old := map.get_node_or_null("SeaFloor") as Node3D
	if old:
		old.visible = false
	# ground: 2 m squares near the base, growing outwards
	var n := 120
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			var x := _spread(float(i) / n * 2.0 - 1.0)
			var z := _spread(float(j) / n * 2.0 - 1.0)
			verts.append(Vector3(x, _h(x, z), z))
			var c := _clear(x, z, _solid)
			var w := _clear(x, z, _warm)
			cols.append(Color(lerpf(0.3, 1.0, smoothstep(-0.5, 3.5, c)), 0.55 * exp(-w * w * 0.16) * smoothstep(-0.2, 0.8, c), 0))
	for j in n:
		for i in n:
			var k := j * (n + 1) + i
			idx.append_array([k, k + 1, k + n + 1, k + 1, k + n + 2, k + n + 1])
	_mesh(verts, cols, idx, _ground_mat(0.0))
	# soft shafts of light in the gaps between the tunnels
	var sm := ShaderMaterial.new()
	sm.shader = Shaft
	sm.set_shader_parameter("strength", 0.13)
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 34.0)
	var xf: Array = []
	var cc: Array = []
	for i in 12:
		var a := i * TAU / 12.0 + 0.3
		for p: Vector2 in [Vector2(cos(a), sin(a)) * _rng.randf_range(36.0, 47.0)]:
			xf.append(Transform3D(Basis.from_euler(Vector3(0.12, a, _rng.randf_range(-0.2, 0.2))), Vector3(p.x, 9, p.y)))
			cc.append(Color.WHITE)
	for s: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		xf.append(Transform3D(Basis.from_euler(Vector3(0, 0, s.x * 0.05)), Vector3(s.x * 13.0, 13.0, s.y * 12.6)))
		cc.append(Color.WHITE)
	_many(q, sm, xf, cc)


func _spread(t: float) -> float:
	return t * 70.0 + signf(t) * pow(absf(t), 5.0) * 75.0


func _ground_mat(rock: float) -> ShaderMaterial:
	return _shader("sea_ground", {"sand_tex": _tex("sand.jpg"), "rock_tex": _tex("rock.jpg"), "caustic_tex": _tex("caustics.png"), "all_rock": rock})


func _mesh(verts: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, mat: Material) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		s.set_color(cols[i])
		s.add_vertex(verts[i])
	for i in idx:
		s.add_index(i)
	s.generate_normals()
	var m := s.commit()
	if mat:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	return m


# ---------------------------------------------------------------- rocks and growth

func _rock_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var rn := FastNoiseLite.new()
	rn.seed = 4
	rn.frequency = 0.9
	rn.noise_type = FastNoiseLite.TYPE_CELLULAR
	var w := 22
	var h := 12
	for j in h + 1:
		for i in w + 1:
			var th := PI * j / h
			var a := TAU * (i % w) / w
			var d := Vector3(sin(th) * cos(a), cos(th), sin(th) * sin(a))
			verts.append(d * (1.0 + rn.get_noise_3dv(d * 1.1) * 0.45 + _noise.get_noise_3dv(d * 40.0) * 0.3))
			var foot := smoothstep(-0.6, 0.5, d.y)
			cols.append(Color(lerpf(0.45, 1.0, foot), 0, 0))
	for j in h:
		for i in w:
			var k := j * (w + 1) + i
			idx.append_array([k, k + w + 1, k + 1, k + 1, k + w + 1, k + w + 2])
	return _mesh(verts, cols, idx, null)


## A free spot at least `gap` from the base, between two distances from the middle.
func _spot(rmin: float, rmax: float, gap: float) -> Vector3:
	for t in 60:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(rmin * rmin, rmax * rmax))
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if _clear(p.x, p.z, _solid) >= gap:
			p.y = _h(p.x, p.z)
			return p
	return Vector3(rmax, -8, 0)


func _turn(s: Vector3, lean := 0.0) -> Basis:
	return Basis.from_euler(Vector3(_rng.randf_range(-lean, lean), _rng.randf() * TAU, _rng.randf_range(-lean, lean))) * Basis.from_scale(s)


func _reef() -> void:
	var xf: Array = []
	var cols: Array = []
	# rocks close to the glass stay below floor level inside the ring: nothing hides a fighter
	for i in 70:
		var s := _rng.randf_range(0.6, 1.9)
		var p := _spot(12.0, 32.0, s * 1.15)
		var y := minf(p.y + s * 0.2, 0.15 - s * 0.75)
		xf.append(Transform3D(_turn(Vector3(s, s * 0.8, s), 0.2), Vector3(p.x, y, p.z)))
	for i in 60:
		var s := _rng.randf_range(1.2, 4.0)
		var p := _spot(37.0, 62.0, s * 1.2)
		xf.append(Transform3D(_turn(Vector3(s, s * _rng.randf_range(0.6, 1.3), s), 0.3), p))
	for i in 20:   # tall stacks further out: dark shapes against the light
		var s := _rng.randf_range(4.0, 8.0)
		var p := _spot(54.0, 84.0, s * 1.3)
		xf.append(Transform3D(_turn(Vector3(s, s * _rng.randf_range(1.6, 3.2), s), 0.12), p))
	for i in 9:   # and a ring of them close enough to stand over the observation deck's horizon
		var a := i * TAU / 9.0 + _rng.randf_range(-0.2, 0.2)
		var p := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(47.0, 55.0)
		if _clear(p.x, p.z, _solid) < 5.0:
			continue
		var s := _rng.randf_range(3.6, 5.6)
		p.y = _h(p.x, p.z)
		xf.append(Transform3D(_turn(Vector3(s, _rng.randf_range(15.0, 25.0), s), 0.1), p))
	for t in xf:
		cols.append(Color.WHITE)
	_many(_rock_mesh(), _ground_mat(1.0), xf, cols)
	# kelp: groves outside the ring, a few plants in the gaps inside it
	xf = []
	cols = []
	for i in 46:
		var c := _spot(28.0, 58.0, 2.2)
		for k in _rng.randi_range(2, 5):
			var p := c + Vector3(_rng.randf_range(-1.6, 1.6), 0, _rng.randf_range(-1.6, 1.6))
			if _clear(p.x, p.z, _solid) < 1.5:
				continue
			p.y = _h(p.x, p.z) - 0.1
			xf.append(Transform3D(_turn(Vector3(1, _rng.randf_range(0.6, 1.35), 1)), p))
	for s: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		for o: Vector2 in [Vector2(12.6, 12.4), Vector2(13.3, 12.9)]:
			if _clear(s.x * o.x, s.y * o.y, _solid) > 0.8:
				xf.append(Transform3D(_turn(Vector3(0.8, 0.9, 0.8)), Vector3(s.x * o.x, _h(s.x * o.x, s.y * o.y), s.y * o.y)))
	for x: float in [-7.5, 7.5]:   # in the deck's specimen tanks
		for k in 2:
			xf.append(Transform3D(_turn(Vector3(0.24, 0.23, 0.24)), Vector3(x + k * 0.3 - 0.2, DECK_Y, k * 0.3 - 0.15)))
	for t in xf:
		var v := _rng.randf_range(0.75, 1.25)
		cols.append(Color(v, v * _rng.randf_range(0.9, 1.1), v * 0.9))
	_many(_kelp_mesh(), _shader("sea_life"), xf, cols)
	# sea grass
	xf = []
	cols = []
	for i in 90:
		var c := _spot(12.0, 48.0, 0.7)
		for k in 5:
			var p := c + Vector3(_rng.randf_range(-1.2, 1.2), 0, _rng.randf_range(-1.2, 1.2))
			if _clear(p.x, p.z, _solid) < 0.5:
				continue
			p.y = _h(p.x, p.z) - 0.05
			xf.append(Transform3D(_turn(Vector3.ONE * _rng.randf_range(0.7, 1.4)), p))
			cols.append(Color(1, 1, 1) * _rng.randf_range(0.7, 1.2))
	_many(_grass_mesh(), _shader("sea_life", {"sway_h": 1.4, "sway_m": 0.25}), xf, cols)
	# coral: three kinds, warm colours against the blue
	var tones := [Color(0.95, 0.36, 0.2), Color(0.9, 0.5, 0.14), Color(0.72, 0.22, 0.42), Color(0.75, 0.66, 0.4), Color(0.4, 0.27, 0.42)]
	var meshes := [_branch_coral(), _tube_coral(), _plate_coral()]
	for m in 3:
		xf = []
		cols = []
		for i in 44:
			var s := _rng.randf_range(0.7, 1.5)
			var p := _spot(12.0, 36.0, 0.5 + s * 0.6) if i < 32 else _spot(37.0, 55.0, 2.0)
			xf.append(Transform3D(_turn(Vector3.ONE * s, 0.12), p - Vector3(0, 0.05, 0)))
			var t: Color = tones[_rng.randi() % tones.size()]
			cols.append(t * _rng.randf_range(0.7, 1.05))
		_many(meshes[m], _shader("sea_life", {"sway_m": 0.0}), xf, cols)


func _ribbon(s: SurfaceTool, pts: Array, side: Vector3, widths: Array, c0: Color, c1: Color) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var wa := side * float(widths[i])
		var wb := side * float(widths[i + 1])
		var ca := c0.lerp(c1, float(i) / (pts.size() - 1))
		var cb := c0.lerp(c1, float(i + 1) / (pts.size() - 1))
		var n := side.cross(b - a).normalized()
		for v in [[a - wa, ca], [b - wb, cb], [b + wb, cb], [a - wa, ca], [b + wb, cb], [a + wa, ca]]:
			s.set_color(v[1])
			s.set_normal(n)
			s.add_vertex(v[0])


func _kelp_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := Color(0.05, 0.075, 0.018, 1.0)
	var high := Color(0.2, 0.23, 0.05, 1.0)
	for st in 2:   # two stems
		var off := Vector3(st * 0.35, 0, st * 0.2)
		var stem: Array = []
		var w: Array = []
		for i in 9:
			stem.append(off + Vector3(sin(i * 0.7 + st) * 0.12, i * (1.05 - st * 0.2), cos(i * 0.6) * 0.1))
			w.append(0.035)
		_ribbon(s, stem, Vector3.RIGHT, w, low, high)
		for i in 22:
			var y := 0.7 + i * (0.35 - st * 0.07)
			var a := i * 2.4 + st
			var out := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-out.z, 0.35, out.x).normalized()
			var L := 0.75 + 0.35 * sin(i * 1.7)
			var at := off + Vector3(sin(y * 0.67 + st) * 0.12, y, 0)
			var t := low.lerp(high, y / 8.5)
			_ribbon(s, [at, at + out * L * 0.35 + Vector3(0, 0.22, 0), at + out * L * 0.75 + Vector3(0, 0.2, 0), at + out * L + Vector3(0, -0.02, 0)],
				side, [0.02, 0.085, 0.075, 0.01], t, t * 1.35)
	return s.commit()


func _grass_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a := i * 2.4
		var at := Vector3(cos(a), 0, sin(a)) * (0.04 + 0.03 * i)
		var h := 0.65 + 0.3 * sin(i * 2.1)
		var lean := Vector3(cos(a), 0, sin(a)) * 0.22
		_ribbon(s, [at, at + lean * 0.35 + Vector3(0, h * 0.55, 0), at + lean + Vector3(0, h, 0)], Vector3(-sin(a), 0, cos(a)), [0.035, 0.03, 0.004],
			Color(0.03, 0.07, 0.03), Color(0.14, 0.27, 0.1))
	return s.commit()


func _tube(s: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, c0: Color, c1: Color, sides := 6) -> void:
	var up := (b - a).normalized()
	var x := up.cross(Vector3(0.3, 0.1, 0.95)).normalized()
	var z := x.cross(up)
	for i in sides:
		var a0 := i * TAU / sides
		var a1 := (i + 1) * TAU / sides
		var d0 := x * cos(a0) + z * sin(a0)
		var d1 := x * cos(a1) + z * sin(a1)
		for v in [[a + d0 * ra, d0, c0], [b + d0 * rb, d0, c1], [b + d1 * rb, d1, c1], [a + d0 * ra, d0, c0], [b + d1 * rb, d1, c1], [a + d1 * ra, d1, c0]]:
			s.set_color(v[2])
			s.set_normal(v[1])
			s.add_vertex(v[0])


func _branch_coral() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 6:
		var a := i * TAU / 6.0
		var d := Vector3(cos(a) * 0.55, 1.0, sin(a) * 0.55).normalized()
		var p := d * 0.45
		_tube(s, Vector3.ZERO, p, 0.09, 0.065, Color(0.35, 0.35, 0.35, 0), Color(0.7, 0.7, 0.7, 0), 5)
		for k in 3:
			var d2 := (d + Vector3(r.randf_range(-0.7, 0.7), r.randf_range(0.0, 0.5), r.randf_range(-0.7, 0.7))).normalized()
			var q := p + d2 * r.randf_range(0.3, 0.5)
			_tube(s, p, q, 0.06, 0.03, Color(0.7, 0.7, 0.7, 0), Color(1.25, 1.25, 1.25, 0), 5)
	return s.commit()


func _tube_coral() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := i * 2.4
		var at := Vector3(cos(a), 0, sin(a)) * 0.09 * sqrt(i * 2.0)
		var top := at * 1.8 + Vector3(0, 0.45 + 0.35 * absf(sin(i * 1.9)), 0)
		_tube(s, at, top, 0.07, 0.11, Color(0.4, 0.4, 0.4, 0), Color(1.1, 1.1, 1.1, 0), 7)
		_tube(s, top, top - Vector3(0, 0.2, 0), 0.105, 0.05, Color(0.5, 0.5, 0.5, 0), Color(0.05, 0.05, 0.05, 0), 7)
	return s.commit()


func _plate_coral() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var y := 0.22 + i * 0.2
		var c := Vector3(0.18 * sin(i * 2.2), y, 0.18 * cos(i * 2.2))
		var r := 0.62 - i * 0.13
		_tube(s, Vector3(c.x * 0.4, 0, c.z * 0.4), c, 0.09, 0.12, Color(0.3, 0.3, 0.3, 0), Color(0.4, 0.4, 0.4, 0), 6)
		var n := 14
		for k in n:
			var a0 := k * TAU / n
			var a1 := (k + 1) * TAU / n
			var p0 := c + Vector3(cos(a0) * r * (1.0 + 0.12 * sin(k * 2.0)), 0.09, sin(a0) * r)
			var p1 := c + Vector3(cos(a1) * r * (1.0 + 0.12 * sin((k + 1) % n * 2.0)), 0.09, sin(a1) * r)
			for v in [[c, 0.55], [p0, 1.2], [p1, 1.2]]:
				s.set_color(Color(v[1], v[1], v[1], 0))
				s.set_normal(Vector3.UP)
				s.add_vertex(v[0])
	return s.commit()


# ---------------------------------------------------------------- fish

## A body along z (nose at -0.5) from [z, half width, half height, middle y] rings, plus flat fins.
func _swimmer(rings: Array, fins: Array, back: Color, belly: Color) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for i in rings.size() - 1:
		for k in n:
			var quad: Array = []
			for e in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
				var r: Array = rings[e[0]]
				var a := float(e[1]) * TAU / n
				var d := Vector3(cos(a), sin(a), 0)
				quad.append([Vector3(d.x * float(r[1]), float(r[3]) + d.y * float(r[2]), float(r[0])), Vector3(d.x / maxf(float(r[1]), 0.01), d.y / maxf(float(r[2]), 0.01), 0).normalized(),
					belly.lerp(back, smoothstep(-0.5, 0.35, d.y))])
			for q in [0, 1, 2, 0, 2, 3]:
				s.set_color(quad[q][2])
				s.set_normal(quad[q][1])
				s.add_vertex(quad[q][0])
	for f in fins:
		for v in f:
			s.set_color(back)
			s.set_normal(Vector3(0.5, 0.6, 0).normalized())
			s.add_vertex(v)
	return s.commit()


func _fish() -> void:
	var fish := _swimmer([[-0.5, 0.01, 0.02, 0.0], [-0.36, 0.07, 0.12, 0.0], [-0.12, 0.095, 0.19, 0.0], [0.14, 0.06, 0.13, 0.0], [0.34, 0.02, 0.045, 0.0]],
		[[Vector3(0, 0, 0.3), Vector3(0, 0.2, 0.54), Vector3(0, 0, 0.44)], [Vector3(0, 0, 0.3), Vector3(0, 0, 0.44), Vector3(0, -0.2, 0.54)],
			[Vector3(0, 0.16, -0.18), Vector3(0, 0.3, 0.06), Vector3(0, 0.12, 0.14)]], Color(0.6, 0.6, 0.6, 0), Color(1.2, 1.2, 1.2, 0))
	var xf: Array = []
	var cols: Array = []
	var cd: Array = []
	var tones := [Color(0.85, 0.5, 0.12), Color(0.6, 0.68, 0.72), Color(0.8, 0.26, 0.14), Color(0.75, 0.68, 0.2)]
	# schools: [middle, circle radius, spread, how many]. Kept clear of every room.
	var schools: Array = []
	for s: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		schools.append([Vector3(s.x * 12.9, 1.0, s.y * 12.7), 0.9, 0.35, 12])
		schools.append([Vector3(s.x * 12.6, 1.6, s.y * 31.0), 3.0, 0.9, 20])
		schools.append([Vector3(s.x * 31.0, 1.6, s.y * 12.6), 3.0, 0.9, 20])
	for i in 6:
		var a := i * TAU / 6.0
		schools.append([Vector3(cos(a) * 56.0, 4.0 + 3.0 * sin(i * 2.0), sin(a) * 56.0), 8.0, 2.0, 26])
	schools.append([Vector3(0, 17.0, 0), 11.0, 1.6, 34])
	for i in schools.size():
		var sc: Array = schools[i]
		var tone: Color = tones[i % tones.size()]
		var dir := 1.0 if i % 2 == 0 else -1.0
		for k in int(sc[3]):
			var sz := _rng.randf_range(0.28, 0.5) if float(sc[1]) < 5.0 else _rng.randf_range(0.5, 0.9)
			xf.append(Transform3D(Basis.from_scale(Vector3.ONE * sz), sc[0]))
			cols.append(tone * _rng.randf_range(0.8, 1.15))
			var arc := _rng.randf_range(0.0, 0.42)
			var sp := float(sc[2])
			cd.append(Color(float(sc[1]) + _rng.randf_range(-sp, sp), dir * 0.9 / maxf(float(sc[1]), 1.5), arc + i * 0.13, _rng.randf_range(-sp, sp)))
	_many(fish, _shader("sea_life", {"fish": true}), xf, cols, cd)
	var shark := _swimmer([[-0.5, 0.01, 0.01, 0.0], [-0.42, 0.045, 0.035, 0.0], [-0.25, 0.075, 0.075, 0.0], [-0.02, 0.08, 0.09, 0.0], [0.2, 0.045, 0.055, 0.005], [0.4, 0.012, 0.02, 0.01]],
		[[Vector3(0, 0.07, -0.08), Vector3(0, 0.22, 0.08), Vector3(0, 0.07, 0.07)], [Vector3(0, 0, 0.36), Vector3(0, 0.2, 0.54), Vector3(0, 0.02, 0.43)],
			[Vector3(0, 0.02, 0.36), Vector3(0, 0.02, 0.43), Vector3(0, -0.1, 0.5)],
			[Vector3(0.06, -0.03, -0.2), Vector3(0.28, -0.08, 0.02), Vector3(0.06, -0.03, -0.04)], [Vector3(-0.06, -0.03, -0.2), Vector3(-0.06, -0.03, -0.04), Vector3(-0.28, -0.08, 0.02)]],
		Color(0.12, 0.15, 0.17, 0), Color(0.55, 0.6, 0.6, 0))
	_many(shark, _shader("sea_life", {"fish": true}), [Transform3D(Basis.from_scale(Vector3.ONE * 4.2), Vector3(0, 18.5, 0)),
		Transform3D(Basis.from_scale(Vector3.ONE * 3.4), Vector3(12, -0.5, -44)), Transform3D(Basis.from_scale(Vector3.ONE * 3.8), Vector3(-12, 0.5, 45)),
		Transform3D(Basis.from_scale(Vector3.ONE * 3.6), Vector3(-46, 0.0, -9)), Transform3D(Basis.from_scale(Vector3.ONE * 3.6), Vector3(46, 0.5, 9))],
		[Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE],
		[Color(19, 0.12, 0.2, 0), Color(9, 0.2, 0.3, 0), Color(9, -0.19, 0.7, 0), Color(9, 0.17, 0.1, 0), Color(9, -0.18, 0.55, 0)])


# ---------------------------------------------------------------- tunnels

func _tunnels() -> void:
	var brass := RM.surface("underwater", "trim", 1.5, {"grime": 0.2, "tint": Color(1.05, 0.98, 1.12)})
	var steel := RM.surface("trim", "tr_ruststeel", 0.8, {"grime": 0.2, "tint": Color(0.8, 0.85, 0.9)})
	var seal := StandardMaterial3D.new()
	seal.albedo_color = Color(0.02, 0.024, 0.026)
	seal.roughness = 0.55
	var bar := StandardMaterial3D.new()
	bar.albedo_color = Color(0.4, 0.33, 0.24)
	bar.emission_enabled = true
	bar.emission = Color(1.0, 0.78, 0.5)
	bar.emission_energy_multiplier = 3.0
	var ripple := _shader("sea_caustic_floor", {"caustic_tex": _tex("caustics.png"), "strength": 0.15})
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	for t in map.get("tunnel_log"):
		var a: Vector3 = t.a
		var b: Vector3 = t.b
		var w: float = t.w
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP)
		var L := a.distance_to(b)
		var up := Vector3.UP
		_add(plane, ripple, Transform3D(Basis(side * w, up, -dir * L), (a + b) / 2.0 + up * 0.016))
		for p in t.panes:   # [start, end, wall side]: foot rail, seals and a slim upper rail on each pane
			var pa: Vector3 = p[0]
			var pb: Vector3 = p[1]
			var s: Vector3 = p[2]
			var pm := (pa + pb) / 2.0 + s * (w / 2.0)
			var pl := pa.distance_to(pb)
			_blk(brass, pm + up * 0.11 - s * 0.01, dir * pl, up * 0.22, s * 0.06)
			_blk(seal, pm + up * 0.245, dir * pl, up * 0.05, s * 0.05)
			_blk(steel, pm + up * 2.5, dir * pl, up * 0.07, s * 0.05)
			_blk(seal, pm + up * 3.32, dir * pl, up * 0.16, s * 0.05)
		var k := 0
		for r in t.ribs:   # [middle of the floor, left side open, right side open]
			var c: Vector3 = r[0]
			_blk(steel, c + up * 3.33, side * w, up * 0.13, dir * 0.22)
			for sg: float in [-1.0, 1.0]:
				if r[1 if sg < 0.0 else 2]:
					continue
				var s := side * sg
				# inside flange and seal on the post, and a brace across the top corner
				_blk(seal, c + s * (w / 2.0) + up * 1.7, dir * 0.4, up * 3.3, s * 0.03)
				_blk(brass, c + s * (w / 2.0 - 0.015) + up * 1.7, dir * 0.27, up * 3.3, s * 0.05)
				var d := (up * 0.62 - s * 0.62)
				_blk(brass, c + s * (w / 2.0 - 0.31) + up * 3.0, d * 1.04, (up + s) * 0.07, dir * 0.16)
			if k % 2 == 1 or t.ribs.size() < 3:
				_blk(seal, c + up * 3.25, side * 1.3, up * 0.05, dir * 0.2)
				_blk(bar, c + up * 3.225, side * 1.16, up * 0.05, dir * 0.12)
			k += 1
	# the drained pit catches the skylight too
	_add(plane, ripple, Transform3D(Basis.from_scale(Vector3(11.6, 1, 11.6)), Vector3(0, -2.982, 0)))


# ---------------------------------------------------------------- windows

func _round_window(at: Vector3, n: Vector3, r: float, view: Material, brass: Material, seal: Material, bolt: Material) -> void:
	var u := n.cross(Vector3.UP)
	var face := Basis(u, n, u.cross(n))   # y out of the wall
	if face.determinant() < 0.0:
		face.x = -face.x
	var drum := CylinderMesh.new()
	drum.top_radius = r * 1.2
	drum.bottom_radius = r * 1.28
	drum.height = 0.3
	drum.radial_segments = 28
	drum.rings = 1
	_add(drum, brass, Transform3D(face, at + n * 0.15))
	var ring := TorusMesh.new()
	ring.inner_radius = r * 0.96
	ring.outer_radius = r * 1.24
	ring.rings = 28
	ring.ring_segments = 8
	_add(ring, brass, Transform3D(face, at + n * 0.3))
	var gasket := TorusMesh.new()
	gasket.inner_radius = r * 0.9
	gasket.outer_radius = r * 1.0
	gasket.rings = 28
	gasket.ring_segments = 6
	_add(gasket, seal, Transform3D(face, at + n * 0.33))
	var pane := CylinderMesh.new()
	pane.top_radius = r * 0.97
	pane.bottom_radius = r * 0.97
	pane.height = 0.02
	pane.radial_segments = 28
	pane.rings = 1
	_add(pane, view, Transform3D(face, at + n * 0.325))
	for k in 12:
		var a := k * TAU / 12.0 + 0.13
		_blk(bolt, at + n * 0.44 + (u * cos(a) + Vector3.UP * sin(a)) * r * 1.1, u * 0.07, Vector3.UP * 0.07, n * 0.05)


func _windows() -> void:
	var view := _shader("sea_window", {"caustic_tex": _tex("caustics.png")})
	var brass := RM.surface("underwater", "trim", 1.5, {"grime": 0.0, "tint": Color(1.35, 1.2, 1.25)})
	var seal := StandardMaterial3D.new()
	seal.albedo_color = Color(0.02, 0.024, 0.026)
	var bolt := RM.surface("trim", "tr_ruststeel", 0.4, {"grime": 0.0, "tint": Color(1.7, 1.6, 1.5)})
	for d: Vector3 in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]:
		_round_window(d * 31.7 + Vector3(0, 5.35, 0), -d, 0.98, view, brass, seal, bolt)
	for c: Vector3 in [Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		var cc := c * CORNER
		_round_window(cc + Vector3(c.x * 7.7, 5.55, -c.z * 2.0), Vector3(-c.x, 0, 0), 1.05, view, brass, seal, bolt)
		_round_window(cc + Vector3(-c.x * 2.0, 5.55, c.z * 7.7), Vector3(0, 0, -c.z), 1.05, view, brass, seal, bolt)


## The hub: daylight through the roof over the pit, and glass blocks in the deck floor above.
func _skylight() -> void:
	var steel := RM.surface("trim", "tr_ruststeel", 0.8, {"grime": 0.0, "tint": Color(0.9, 0.93, 0.96)})
	var up := Vector3.UP
	var sky := QuadMesh.new()
	sky.size = Vector2(7.6, 7.6)
	sky.orientation = PlaneMesh.FACE_Y
	_add(sky, _shader("sea_window", {"caustic_tex": _tex("caustics.png"), "sky": 1.0}), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 8.97, 0)))
	for k in 5:
		var t := -3.8 + k * 1.9
		var wide := 0.3 if k in [0, 4] else 0.12
		_blk(steel, Vector3(t, 8.93, 0), Vector3.RIGHT * wide, up * 0.12, Vector3.BACK * 7.9)
		_blk(steel, Vector3(0, 8.93, t), Vector3.RIGHT * 7.9, up * 0.12, Vector3.BACK * wide)
	var floor_ := PlaneMesh.new()
	floor_.size = Vector2(7.6, 7.6)
	_add(floor_, _shader("sea_deck_glass"), Transform3D(Basis.IDENTITY, Vector3(0, DECK_Y + 0.012, 0)))
	for k in 3:
		var t := -3.8 + k * 3.8
		var wide := 0.34 if k != 1 else 0.2
		_blk(steel, Vector3(t, DECK_Y + 0.012, 0), Vector3.RIGHT * wide, up * 0.03, Vector3.BACK * 7.94)
		_blk(steel, Vector3(0, DECK_Y + 0.012, t), Vector3.RIGHT * 7.94, up * 0.026, Vector3.BACK * wide)


## The specimen tanks were plain green prisms: round glass, lit water, bubbles and metal collars.
func _tanks() -> void:
	var water := _shader("sea_tank")
	var steel := RM.surface("trim", "tr_ruststeel", 0.8, {"grime": 0.0, "tint": Color(1.1, 1.12, 1.15)})
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(0.1, 0.3, 0.26)
	lit.emission_enabled = true
	lit.emission = Color(0.45, 1.0, 0.85)
	lit.emission_energy_multiplier = 1.6
	for n in map.get_node("ObsDeck").get_children():
		var t := n as CSGCylinder3D
		if t == null or t.height < 2.0:
			continue
		t.visible = false   # still solid
		var at := t.global_position
		_add(_cyl(0.9, 0.9, 2.5), water, Transform3D(Basis.IDENTITY, at))
		_add(_cyl(0.95, 1.0, 0.26), steel, Transform3D(Basis.IDENTITY, at - Vector3(0, 1.17, 0)))
		_add(_cyl(0.98, 0.94, 0.22), steel, Transform3D(Basis.IDENTITY, at + Vector3(0, 1.2, 0)))
		_add(_cyl(0.92, 0.92, 0.04), lit, Transform3D(Basis.IDENTITY, at + Vector3(0, 1.07, 0)))
		for k in 4:
			var a := k * TAU / 4.0 + 0.4
			_add(_cyl(0.035, 0.035, 2.4), steel, Transform3D(Basis.IDENTITY, at + Vector3(cos(a), 0, sin(a)) * 0.92))


func _cyl(top: float, foot: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = foot
	c.height = h
	c.radial_segments = 28 if top > 0.2 else 6
	c.rings = 1
	return c
