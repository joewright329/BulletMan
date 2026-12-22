extends Node
## Deep Shaft (mine): sculpted rock (graphics swarm wave 2, 2026-12-22).
## - A skin of broken rock over every flat wall and ceiling: blocks, cracks and bulges, thicker
##   where walls meet the floor and roof, with rubble along the foot. It stays within about
##   20 cm of the wall at body height, so nobody hides behind it, and stops at doorways.
## - Crystals with cut facets and inner light, more of them growing out of the crystal cave,
##   and their glow on the stone round them (stored in the mesh, so it costs nothing).
## - Rusted iron and rough timber on the headframe, carts and door frames, stone on ore heaps.
## - Slack cables hung along the rail tunnel.
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.

const RM := preload("res://scripts/art/real_mat.gd")
const RockShader := preload("res://shaders/mine_rock.gdshader")
const CrystalShader := preload("res://shaders/mine_crystal.gdshader")

const STEP := 0.45     # metres between points of the rock skin
const CELL := 18.0     # one mesh per patch this size and storey
const E := 25.0
const R := 17.0
const C := 13.0
const GY := 4.5
const TOP := 10.0

var _map: Node3D
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _blocks := FastNoiseLite.new()
var _swell := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _patches := {}         # cell -> {v, n, c, i}
var _glows: Array = []     # [position, reach] of every crystal
var _stones: Array = []    # ready-made rock lumps: [verts, normals]
var _tris := 0


static func attach(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/mine.gd").new()
	n.name = "MapDetail"
	map.add_child(n)


func _ready() -> void:
	for i in 6:   # the map's blocks and their collision finish building first
		await get_tree().physics_frame
	_map = get_parent() as Node3D
	if not is_instance_valid(_map):
		return
	var t := Time.get_ticks_msec()
	_space = _map.get_world_3d().direct_space_state
	_rng.seed = 4711
	_blocks.seed = 5
	_blocks.noise_type = FastNoiseLite.TYPE_CELLULAR
	_blocks.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	_blocks.frequency = 0.62
	_blocks.fractal_type = FastNoiseLite.FRACTAL_NONE
	_swell.seed = 9
	_swell.frequency = 0.16
	_swell.fractal_octaves = 2
	_fine.seed = 21
	_fine.frequency = 0.55
	_fine.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_fine.fractal_octaves = 2
	_make_stones()
	_crystals()
	_rock_skin()
	for sx: float in [-1.0, 1.0]:   # the notch where the pit's walls meet, packed with stone
		for sz: float in [-1.0, 1.0]:
			var y := 0.0
			while y < 3.9:
				_stone(Vector3(sx * (C + 0.08), y, sz * (C + 0.08)), _rng.randf_range(0.34, 0.44))
				y += 0.26
	_finish_rock()
	_props()
	_cables()
	get_tree().node_added.connect(_on_node_added)
	if OS.has_environment("MINE_DEBUG"):
		print("MINE DETAIL patches=%d tris=%d ms=%d" % [_patches.size(), _tris, Time.get_ticks_msec() - t])


## Bullet holes are thin decals on the flat wall behind the rock skin: make them deep enough
## to land on it.
func _on_node_added(n: Node) -> void:
	if n is Decal and is_equal_approx((n as Decal).size.y, 0.12):
		(n as Decal).size.y = 0.6
		(n as Decal).upper_fade = 0.05
		(n as Decal).lower_fade = 0.05


# ---------------------------------------------------------------- rock skin

func _rock_mat(kit: String, name: String, metres: float, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = RockShader
	m.set_shader_parameter("albedo_tex", RM.tex(kit, name + ".jpg"))
	m.set_shader_parameter("normal_tex", RM.tex(kit, name + "_n.png"))
	m.set_shader_parameter("metres", metres)
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	return m


func _rock_skin() -> void:
	for n in _map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if not b.is_visible_in_tree() or not b.use_collision:
			continue
		var roof: bool = b.material == _map.rock_dark and b.global_position.y > TOP
		if b.material != _map.rock and not roof:
			continue
		var g := b.global_transform
		var h := b.size * 0.5
		if roof:
			_face(b, Vector3(0, -h.y + g.origin.y, 0), Vector3.RIGHT, Vector3.BACK, Vector3.DOWN, R + 0.2, R + 0.2)
			continue
		if b.size.y < 0.35:
			continue
		var c := g.origin
		var x := g.basis.x.normalized()
		var z := g.basis.z.normalized()
		_face(b, c + x * h.x, z, Vector3.UP, x, h.z, h.y)
		_face(b, c - x * h.x, z, Vector3.UP, -x, h.z, h.y)
		_face(b, c + z * h.z, x, Vector3.UP, z, h.x, h.y)
		_face(b, c - z * h.z, x, Vector3.UP, -z, h.x, h.y)
		if minf(b.size.x, b.size.z) > 2.0:   # tunnel and chamber roofs (not door heads)
			_face(b, c - Vector3.UP * h.y, x, z, Vector3.DOWN, h.x, h.z)


## 1 = the block's own open face here, 0 = something stands against it, -1 = past its edge.
func _probe(p: Vector3, n: Vector3) -> int:
	var q := PhysicsRayQueryParameters3D.create(p + n * 0.42, p - n * 0.03, 1)
	q.hit_back_faces = true
	var hit := _space.intersect_ray(q)
	if hit.is_empty():
		return -1
	return 1 if absf((hit.position - p).dot(n)) < 0.02 and hit.normal.dot(n) > 0.9 else 0


## How far the rock stands out here, -0.3..1.
func _height(p: Vector3) -> float:
	var w := p + Vector3(_swell.get_noise_3dv(p * 3.0), _swell.get_noise_3dv(p * 3.0 + Vector3(40, 0, 0)), _swell.get_noise_3dv(p * 3.0 + Vector3(0, 0, 40))) * 1.1
	w.y = w.y * 1.35 + p.x * 0.12   # blocks lie in slightly tilted beds
	return 0.5 + 0.34 * _blocks.get_noise_3dv(w) + 0.3 * _swell.get_noise_3dv(p * 1.6) + 0.26 * _fine.get_noise_3dv(p)


func _face(b: CSGBox3D, mid: Vector3, u: Vector3, v: Vector3, n: Vector3, hu: float, hv: float) -> void:
	if mid.dot(n) > E + 0.05 and n.y == 0.0:
		return   # outside of the map
	if n.y == 0.0 and hu < 0.45:
		return   # the ends of walls, where the door posts are
	var ceiling := n.y < -0.5
	var big := ceiling and mid.y > 9.0
	var step := 0.6 if big else STEP
	var nu := maxi(1, int(round(hu * 2.0 / step)))
	var nv := maxi(1, int(round(hv * 2.0 / step)))
	var W := nu + 1
	var H := nv + 1
	var open := PackedInt32Array()
	open.resize(W * H)
	var base := PackedVector3Array()
	base.resize(W * H)
	var any := false
	for i in W:
		var s := -hu + 2.0 * hu * i / nu
		var si := clampf(s, -hu + 0.04, hu - 0.04)
		# rock nobody can see: the solid parts between the tunnels
		var dead := false
		if not ceiling:
			var foot := mid + u * si + n * 0.3
			foot.y = maxf(mid.y - hv, 0.0) + 0.4
			if foot.y < 4.0 and maxf(absf(foot.x), absf(foot.z)) > R + 0.3:
				var q := PhysicsRayQueryParameters3D.create(foot, Vector3(foot.x, 6.0, foot.z), 1)
				q.hit_back_faces = true
				dead = _space.intersect_ray(q).is_empty()
		for j in H:
			var t := -hv + 2.0 * hv * j / nv
			var k := j * W + i
			base[k] = mid + u * s + v * t
			open[k] = 0 if dead else _probe(mid + u * si + v * clampf(t, -hv + 0.04, hv - 0.04), n)
			any = any or open[k] == 1
	if not any:
		return
	# how far each point is from a corner (rock meets rock) and from a free edge (a doorway)
	var corner := PackedFloat32Array()
	corner.resize(W * H)
	corner.fill(9.0)
	var free := corner.duplicate()
	var low := corner.duplicate()   # distance up from the floor
	for i in W:
		_sweep(open, corner, free, low if not ceiling else PackedFloat32Array(), i, W, H, 2.0 * hv / nv,
				_beyond(base[i], v, -1.0, n), _beyond(base[(H - 1) * W + i], v, 1.0, n))
	var side := corner.duplicate()
	side.fill(9.0)
	for j in H:
		_sweep(open, side, free, PackedFloat32Array(), j * W, 1, W, 2.0 * hu / nu,
				_beyond(base[j * W], u, -1.0, n), _beyond(base[j * W + W - 1], u, 1.0, n))
	var pts := PackedVector3Array()
	pts.resize(W * H)
	var offs := PackedFloat32Array()
	offs.resize(W * H)
	for k in W * H:
		var p := base[k]
		var h := _height(p)
		var off: float
		var near := minf(corner[k], side[k])
		if big:
			var r := maxf(absf(p.x), absf(p.z))
			var calm := 0.3 if (r < 6.0 or (absf(p.x) < 2.0 and r < 14.0)) else 1.0
			off = (0.15 + maxf(h, 0.0) * 1.0 + 0.5 * maxf(_swell.get_noise_3dv(p * 0.7), 0.0)) * calm
			off += 1.1 * exp(-side[k] * 0.9) + 1.1 * exp(-corner[k] * 0.9) if r > 12.0 else 0.0
		elif ceiling:
			off = clampf(h * 0.24, 0.02, 0.24) + 0.24 * h * exp(-near * 2.6)
		else:
			off = clampf(h * 0.2, 0.015, 0.2)
			var top_d := corner[k] if low[k] > corner[k] + 0.01 else 9.0
			var jut := 0.3 * exp(-low[k] * 5.0) + 0.55 * exp(-top_d * 2.4) + 0.16 * exp(-side[k] * 3.0)
			off += jut * clampf(0.3 + h, 0.2, 1.2)
			if low[k] < 2.4:
				off = minf(off, 0.2)   # the timber posts (24 cm) stand clear of it down to the floor
			if hv < 0.25:
				off = clampf(h * 0.12, 0.015, 0.1)
		off = lerpf(0.012, off, smoothstep(0.0, 0.55, free[k]))
		if open[k] != 1:
			off = -0.12 if not big else 0.02
		offs[k] = off
		pts[k] = p + n * off
	# normals and shade from the finished shape, then into the patches
	var colours := PackedColorArray()
	colours.resize(W * H)
	var norms := PackedVector3Array()
	norms.resize(W * H)
	var flip := u.cross(v).dot(n) < 0.0
	for j in H:
		for i in W:
			var k := j * W + i
			var l := j * W + maxi(i - 1, 0)
			var r := j * W + mini(i + 1, W - 1)
			var d := maxi(j - 1, 0) * W + i
			var a := mini(j + 1, H - 1) * W + i
			var nn := (pts[r] - pts[l]).cross(pts[a] - pts[d])
			if flip:
				nn = -nn
			norms[k] = nn.normalized() if nn.length_squared() > 1e-10 else n
			var around := (offs[l] + offs[r] + offs[d] + offs[a]) * 0.25
			var ao := clampf(0.62 + (offs[k] - around) * (3.0 if not big else 1.0) + offs[k] * (1.1 if not big else 0.2), 0.0, 1.0)
			ao *= 1.0 - 0.45 * exp(-minf(low[k], minf(corner[k], side[k])) * 3.5)
			colours[k] = Color(ao, _glow_at(pts[k], norms[k]), 0.0)
	for j in nv:
		for i in nu:
			var k := j * W + i
			var q := [k, k + 1, k + W + 1, k + W]
			if open[q[0]] != 1 and open[q[1]] != 1 and open[q[2]] != 1 and open[q[3]] != 1:
				continue
			var patch := _patch(base[k])
			var at: int = patch.v.size()
			for m: int in q:
				patch.v.append(pts[m])
				patch.n.append(norms[m])
				patch.c.append(colours[m])
			var order := [0, 2, 1, 0, 3, 2] if (i + j) % 2 == 0 else [0, 3, 1, 1, 3, 2]
			if flip:
				order.reverse()
			for o: int in order:
				patch.i.append(at + o)
	# rubble along the foot and lumps under the roof line
	if ceiling:
		return
	if hv < 0.25:   # the low lip round the pit: a line of broken stones instead of a kerb
		for i in W * 2:
			if _rng.randf() < 0.8:
				_stone(mid + u * _rng.randf_range(-hu + 0.25, hu - 0.25) - n * 0.12 + Vector3.UP * _rng.randf_range(0.0, 0.13), _rng.randf_range(0.18, 0.28))
		return
	for i in range(1, W - 1):
		for j in H:
			var k := j * W + i
			if open[k] != 1 or free[k] < 0.7:
				continue
			if low[k] < 0.05 or (low[k] < step * 1.1 and (j == 0 or open[k - W] != 1)):
				var foot := base[k] - Vector3.UP * minf(low[k], 0.4)
				for s in 3:
					if _rng.randf() < 0.55:
						var rad := _rng.randf_range(0.07, 0.15) if s > 0 else _rng.randf_range(0.16, 0.32)
						_stone(foot + u * _rng.randf_range(-0.3, 0.3) + n * (0.14 + _rng.randf() * maxf(0.3 - rad, 0.0)) + Vector3.UP * rad * 0.3, rad)
				break
		if _rng.randf() < 0.45:
			for j in range(H - 1, -1, -1):
				var k := j * W + i
				if open[k] == 1:
					if corner[k] < step * 1.2 and low[k] > 2.6 and free[k] > 0.7:
						_stone(base[k] + Vector3.UP * minf(corner[k], 0.3) + n * 0.12, _rng.randf_range(0.25, 0.48))
					break


## What lies just past an edge of the face: 0 = more rock or a corner, -1 = open air.
func _beyond(p: Vector3, dir: Vector3, s: float, n: Vector3) -> int:
	# a floor, roof or other wall standing on this edge?
	var from := p - dir * s * 0.15 + n * 0.2
	var e := PhysicsRayQueryParameters3D.create(from, from + dir * s * 0.35, 1)
	e.hit_back_faces = true
	if not _space.intersect_ray(e).is_empty():
		return 0
	var at := p + dir * s * 0.12
	var q := PhysicsRayQueryParameters3D.create(at + n * 0.42, at - n * 0.05, 1)
	q.hit_back_faces = true
	var hit := _space.intersect_ray(q)
	if hit.is_empty():
		return -1
	return 1 if absf((hit.position - at).dot(n)) < 0.03 else 0


## Distances along one row or column to the nearest corner and the nearest free edge.
func _sweep(open: PackedInt32Array, corner: PackedFloat32Array, free: PackedFloat32Array, low: PackedFloat32Array,
		first: int, stride: int, count: int, step: float, before: int, after: int) -> void:
	for dir in 2:
		var c := 0.0 if (before if dir == 0 else after) == 0 else 9.0
		var f := 0.0 if (before if dir == 0 else after) == -1 else 9.0
		for m in count:
			var k := first + (m if dir == 0 else count - 1 - m) * stride
			if open[k] == 0:
				c = 0.0
			elif open[k] == -1:
				f = 0.0
			corner[k] = minf(corner[k], c)
			free[k] = minf(free[k], f)
			if dir == 0 and low.size() > 0:
				low[k] = c
			c += step
			f += step


func _glow_at(p: Vector3, n: Vector3) -> float:
	var g := 0.0
	for c in _glows:
		var d: Vector3 = c[0] - p
		var l := d.length()
		if l < c[1] * 2.2:
			g += exp(-pow(l / c[1], 2.0) * 1.3) * clampf(0.45 + 0.55 * n.dot(d / maxf(l, 0.01)), 0.0, 1.0)
	return clampf(g * 0.8, 0.0, 1.0)


func _patch(p: Vector3) -> Dictionary:
	var key := Vector3i(floori((p.x + CELL * 1.5) / CELL), 0 if p.y < 4.4 else 1, floori((p.z + CELL * 1.5) / CELL))
	if p.y >= 4.4:
		key.x = 0 if p.x < 0.0 else 1
		key.z = 0
	if not _patches.has(key):
		_patches[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	return _patches[key]


func _finish_rock() -> void:
	var mat := _rock_mat("mine", "rock", 2.7, {"bump": 0.75})
	for key in _patches:
		var p: Dictionary = _patches[key]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = p.v
		arr[Mesh.ARRAY_NORMAL] = p.n
		arr[Mesh.ARRAY_COLOR] = p.c
		arr[Mesh.ARRAY_INDEX] = p.i
		_tris += p.i.size() / 3
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_show(mesh, mat, "Rock")


func _show(mesh: Mesh, mat: Material, label: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the flat walls behind still do
	_map.add_child(mi)
	return mi


## A few broken stones, flat sided, to scatter turned and scaled.
func _make_stones() -> void:
	var ico := SphereMesh.new()
	ico.radius = 1.0
	ico.height = 2.0
	ico.radial_segments = 7
	ico.rings = 3
	var a := ico.get_mesh_arrays()
	var src: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for s in 6:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		for t in range(0, idx.size(), 3):
			var tri := []
			for m in 3:
				var p := src[idx[t + m]].normalized()
				var h := 0.86 + 0.5 * _swell.get_noise_3dv(p * 5.0 + Vector3(s * 30.0, 0, 0))
				p = p.snapped(Vector3(0.3, 0.3, 0.3)) * 0.35 + p * 0.65
				tri.append(p * h)
			var nn: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0])
			if nn.length_squared() < 1e-6:
				continue
			for m in 3:
				v.append(tri[m])
				n.append(nn.normalized())
		_stones.append([v, n])


func _stone(at: Vector3, rad: float) -> void:
	var s: Array = _stones[_rng.randi() % _stones.size()]
	var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, _rng.randf_range(-0.5, 0.5))) \
			* Basis.from_scale(Vector3(rad * _rng.randf_range(0.85, 1.25), rad * _rng.randf_range(0.6, 0.95), rad))
	var patch := _patch(at)
	var nb := basis.inverse().transposed()
	var base: int = patch.v.size()
	var sv: PackedVector3Array = s[0]
	var sn: PackedVector3Array = s[1]
	for k in sv.size():
		var p := basis * sv[k]
		var n := (nb * sn[k]).normalized()
		patch.v.append(at + p)
		patch.n.append(n)
		patch.c.append(Color(clampf(0.62 + 0.38 * p.y / rad, 0.1, 1.0), _glow_at(at + p, n), 0.0))
		patch.i.append(base + k)


# ---------------------------------------------------------------- crystals

func _crystal_mat(uv: bool, y0 := 0.0, height := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CrystalShader
	m.set_shader_parameter("use_uv", uv)
	m.set_shader_parameter("y0", y0)
	m.set_shader_parameter("height", height)
	m.set_shader_parameter("power", 0.95)
	return m


func _crystals() -> void:
	for h in _map.find_children("*", "Node3D", true, false):
		if str(h.get_meta("prop", "")) != "crystals":
			continue
		for m in h.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var bb := mi.mesh.get_aabb()
			mi.material_override = _crystal_mat(false, bb.position.y, bb.size.y)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # they are the light
		_glows.append([(h as Node3D).global_position + Vector3(0, 0.6, 0), 2.0])
	# more of them growing out of the crystal cave's walls, corners and roof
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spots := [   # [root, the way it grows, size, how many]
		[Vector3(-4.6, 0.0, -24.6), Vector3(0.45, 1.0, 0.45), 2.1, 9], [Vector3(4.6, 0.0, -24.6), Vector3(-0.45, 1.0, 0.45), 1.8, 9],
		[Vector3(-1.4, 3.95, -24.5), Vector3(0.1, -1.0, 0.45), 1.2, 9], [Vector3(2.6, 3.95, -22.0), Vector3(0.1, -1.0, 0.1), 0.85, 8],
		[Vector3(-3.0, 3.95, -19.6), Vector3(0.1, -1.0, -0.1), 0.75, 8], [Vector3(-4.65, 2.6, -18.3), Vector3(1.0, -0.25, 0.1), 0.45, 5],
		[Vector3(0.9, 1.7, -24.65), Vector3(0.1, 0.35, 1.0), 0.6, 8], [Vector3(4.65, 2.3, -18.2), Vector3(-1.0, 0.3, 0.1), 0.4, 5],
		# seams glinting high on the cavern's back walls
		[Vector3(-16.5, 7.9, -11.0), Vector3(1.0, 0.2, 0.2), 1.3, 9], [Vector3(16.5, 8.2, 11.0), Vector3(-1.0, 0.1, -0.3), 1.3, 9],
		[Vector3(10.5, 8.0, -16.5), Vector3(0.2, 0.2, 1.0), 1.2, 9], [Vector3(-11.0, 7.8, 16.5), Vector3(-0.2, 0.1, -1.0), 1.2, 9],
	]
	for s in spots:
		var root: Vector3 = s[0]
		var dir: Vector3 = (s[1] as Vector3).normalized()
		_glows.append([root + dir * s[2] * 0.4, 0.7 + s[2] * 0.75])
		for k in int(s[3]):
			var lean := dir if k == 0 else (dir + Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.7, 0.7))).normalized()
			var len_: float = s[2] * (1.0 if k == 0 else _rng.randf_range(0.35, 0.8))
			_shard(st, root - dir * 0.06 + (lean - dir) * s[2] * 0.22, lean, len_, len_ * _rng.randf_range(0.1, 0.15))
	_show(st.commit(), _crystal_mat(true), "Crystals")


## One six-sided crystal with a cut point.
func _shard(st: SurfaceTool, at: Vector3, dir: Vector3, length: float, r: float) -> void:
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(dir)
	var tip := at + dir * length + (x * _rng.randf_range(-0.5, 0.5) + z * _rng.randf_range(-0.5, 0.5)) * r
	var turn := _rng.randf() * TAU
	for i in 6:
		var a0 := turn + TAU * i / 6.0
		var a1 := turn + TAU * (i + 1) / 6.0
		var d0 := x * cos(a0) + z * sin(a0)
		var d1 := x * cos(a1) + z * sin(a1)
		var b0 := at + d0 * r * 0.8
		var b1 := at + d1 * r * 0.8
		var s0 := at + dir * length * (0.7 + 0.08 * sin(a0 * 2.0)) + d0 * r
		var s1 := at + dir * length * (0.7 + 0.08 * sin(a1 * 2.0)) + d1 * r
		var n := (d0 + d1).normalized()
		for q in [[b0, 0.0], [b1, 0.0], [s1, 0.72], [b0, 0.0], [s1, 0.72], [s0, 0.72], [s0, 0.72], [s1, 0.72], [tip, 1.0]]:
			st.set_normal(n)
			st.set_uv(Vector2(0, q[1]))
			st.add_vertex(q[0])


# ---------------------------------------------------------------- props and cables

func _props() -> void:
	var iron := _rock_mat("mine", "iron", 1.9, {"mute": 0.5, "rough": 0.62, "metal": 0.35, "layers": 0.0, "baked": false, "chisel": 0.0, "bump": 1.2, "tint": Color(0.66, 0.63, 0.62)})
	var iron_moving := iron.duplicate() as ShaderMaterial
	iron_moving.set_shader_parameter("local", true)
	var wood := _rock_mat("mine", "timber", 1.1, {"rough": 0.85, "layers": 0.0, "baked": false, "chisel": 0.0, "bump": 1.3, "tint": Color(1.0, 0.96, 0.9)})
	wood.set_shader_parameter("tint", Color(1.0, 0.95, 0.88))
	var ore := _rock_mat("mine", "rock", 1.1, {"rough": 0.8, "layers": 0.7, "baked": false, "chisel": 0.0, "bump": 1.6, "tint": Color(0.85, 0.83, 0.82)})
	var use := {"lm_mine_headframe": iron, "cart": iron_moving, "support": wood, "ore": ore, "rubble": ore}
	for h in _map.find_children("*", "Node3D", true, false):
		var kind := str(h.get_meta("prop", ""))
		if not use.has(kind):
			continue
		for m in h.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_override = use[kind]


## Slack power cables from post to post down the outside wall of the rail tunnel.
func _cables() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := R - 0.4 - 0.3
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		for line in 2:
			for bay in [[-15.6, -9.0], [-9.0, -2.6], [2.6, 9.0], [9.0, 15.6]]:
				var y := 3.42 - line * 0.13
				var prev := Vector3.ZERO
				var sag := _rng.randf_range(0.22, 0.5)
				for k in 11:
					var f := k / 10.0
					var p := turn * Vector3(lerpf(bay[0], bay[1], f), y - sag * 4.0 * f * (1.0 - f), -wall + line * 0.05)
					if k > 0:
						_tube(st, prev, p, 0.026)
					prev = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.035, 0.032, 0.03)
	m.roughness = 0.6
	_show(st.commit(), m, "Cables")


func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP).normalized()
	var z := x.cross(d)
	for i in 5:
		var d0 := x * cos(TAU * i / 5.0) + z * sin(TAU * i / 5.0)
		var d1 := x * cos(TAU * (i + 1) / 5.0) + z * sin(TAU * (i + 1) / 5.0)
		for q in [[a, d0], [b, d1], [a, d1], [a, d0], [b, d0], [b, d1]]:
			st.set_normal(q[1])
			st.add_vertex(q[0] + q[1] * r)
