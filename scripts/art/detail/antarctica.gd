extends Node
## Polar Outpost's own visual fixes (graphics swarm wave 2, 2026-12-22). Looks only: adds no
## collision, so it is skipped on servers. --no-detail turns it off for "before" shots.
## - snow and ice ground (shaders/polar_ground.gdshader), the frozen lake drawn into it
## - every plain snow block gets a rounded, wind-carved drift in its place (the block still collides)
## - snow piled along the foot of huts, crates, ramps and ice blocks, wherever rays find snow there
## - snow on the roofs, a cornice along the crevasse, icicles under the eaves
## - lit windows, lamps over the doors with light spilling on the snow, hanging lamps indoors
## - painted boards on the inside of the hut and lab walls (they were the same red iron as outside)
## One mesh per material and building; small things stop drawing far away.

const RM := preload("res://scripts/art/real_mat.gd")
const GroundShader := preload("res://shaders/polar_ground.gdshader")
const TEX := "res://assets/textures/antarctica/"
const WIND := Vector2(-0.62, 0.78)      # which way the wind blows: lips hang on this side

var map: Node3D
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _snow_mat: ShaderMaterial


static func attach(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--detail"):
		return
	if OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/antarctica.gd").new()
	n.name = "MapDetail"
	map.add_child(n)


func _ready() -> void:
	map = get_parent() as Node3D
	for i in 5:   # after the trim kit has looked at the blocks, before StaticBatch merges them
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	_space = map.get_world_3d().direct_space_state
	_rng.seed = 4711
	_noise.seed = 23
	_noise.frequency = 0.55
	_snow_mat = _ground_mat(false, false)
	_ground()
	_drifts()
	_foot_snow()
	_roofs()
	_cornices()
	_icicles()
	_liners()
	_windows()
	_doors()
	_pendants()
	_warm_fills()


# ------------------------------------------------------------------- mesh helpers

class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()

	## Rows of points (all the same length) as a smooth sheet. closed: the last column joins
	## the first. flip: the other side is out.
	func sheet(rows: Array, closed := false, flip := false, col := Color.WHITE) -> void:
		var nc: int = (rows[0] as PackedVector3Array).size()
		var base := v.size()
		for r: PackedVector3Array in rows:
			v.append_array(r)
		n.resize(v.size())
		c.resize(v.size())
		uv.resize(v.size())
		for k in range(base, v.size()):
			n[k] = Vector3.ZERO
			c[k] = col
		for r in rows.size() - 1:
			for k in (nc if closed else nc - 1):
				var k2 := (k + 1) % nc
				var a := base + r * nc + k
				var b := base + r * nc + k2
				var d := base + (r + 1) * nc + k
				var e := base + (r + 1) * nc + k2
				_tri(a, d, b, flip)
				_tri(b, d, e, flip)
		for k in range(base, v.size()):
			n[k] = n[k].normalized() if n[k].length_squared() > 1e-12 else Vector3.UP

	func _tri(a: int, b: int, d: int, flip: bool) -> void:
		var f := (v[d] - v[a]).cross(v[b] - v[a])   # Godot: clockwise is the front
		if f.length_squared() < 1e-12:
			return
		if flip:
			f = -f
			i.append_array([a, d, b])
		else:
			i.append_array([a, b, d])
		n[a] += f
		n[b] += f
		n[d] += f

	func quad(p: Vector3, x: Vector3, y: Vector3, uvr := Rect2(0, 0, 1, 1), cols := [Color.WHITE, Color.WHITE]) -> void:
		var b := v.size()
		var nn := x.cross(y).normalized()
		for q in [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]]:
			v.append(p + x * q[0] + y * q[1])
			n.append(nn)
			uv.append(uvr.position + Vector2(q[0], 1.0 - q[1]) * uvr.size)
			c.append(cols[int(q[1])])
		i.append_array([b, b + 2, b + 1, b, b + 3, b + 2])

	func box(p: Vector3, x: Vector3, y: Vector3, z: Vector3) -> void:   # middle and full lengths
		if x.cross(y).dot(z) < 0.0:
			x = -x
		for f in [[x, y, z], [-x, y, -z], [z, y, -x], [-z, y, x], [x, -z, y], [x, z, -y]]:
			quad(p + (f[2] - f[0] - f[1]) / 2.0, f[0], f[1])


func _put(b: Buf, mat: Material, name_: String, far := 0.0, shadow := false) -> MeshInstance3D:
	if b.i.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b.v
	arr[Mesh.ARRAY_NORMAL] = b.n
	arr[Mesh.ARRAY_COLOR] = b.c
	arr[Mesh.ARRAY_TEX_UV] = b.uv
	arr[Mesh.ARRAY_INDEX] = b.i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	if OS.has_environment("DETAIL_DEBUG"):
		print("DETAIL %s tris=%d" % [name_, b.i.size() / 3])
	add_child(mi)
	return mi


func _ground_mat(all_ice: bool, lake: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GroundShader
	m.set_shader_parameter("albedo_tex", load(TEX + ("ice.jpg" if all_ice else "snow.jpg")))
	m.set_shader_parameter("snow_tex", load(TEX + "snow.jpg"))
	m.set_shader_parameter("snow_n", load(TEX + "snow_n.png"))
	m.set_shader_parameter("ice_tex", load(TEX + "ice.jpg"))
	m.set_shader_parameter("wind_tex", load(TEX + "snow_wind.png"))
	m.set_shader_parameter("lake_tex", load(TEX + "lake.png"))
	m.set_shader_parameter("all_ice", all_ice)
	m.set_shader_parameter("has_lake", lake)
	return m


func _n(p: Vector3) -> float:
	return _noise.get_noise_3dv(p)


# --------------------------------------------------------------------------- ground

func _ground() -> void:
	var lake := _ground_mat(false, true)
	var ice := _ground_mat(true, false)
	for n in map.find_children("*", "CSGShape3D", true, false):
		var b := n as CSGShape3D
		var mat: Material = b.get("material")
		if mat == map.ice and b.visible and (b is CSGPolygon3D or (b as CSGBox3D).size.y <= 1.0 and b.use_collision):
			b.material_override = ice   # crevasse floor, its ramps, the bridges
		elif mat == map.snow and b is CSGBox3D and (b as CSGBox3D).size.y == 3.0:
			b.material_override = lake if b.global_position.z > 0.0 and b.use_collision else _snow_mat
		elif mat is StandardMaterial3D and b is CSGBox3D and (b as CSGBox3D).size.is_equal_approx(Vector3(54, 0.04, 20)):
			b.visible = false   # the old flat lake sheet
	# free-standing ice blocks: the same layered blue ice as the crevasse, snow on top
	var blocks := _ground_mat(true, false)
	blocks.set_shader_parameter("block", true)
	for n in map.find_children("*", "Node3D", true, false):
		if n.has_meta("prop") and str(n.get_meta("prop")).get_file() in ["ice", "ap_iceblock"]:
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = blocks
	var far := map.get_node_or_null("Mountains") as MeshInstance3D
	if far != null:
		var m := _ground_mat(false, false)
		m.set_shader_parameter("peaks", true)
		m.set_shader_parameter("ice_tex", load("res://assets/textures/mine/rockdark.jpg"))
		far.material_override = m


# --------------------------------------------------------------------------- drifts

## A rounded drift standing where a box is: half sizes, height, foot at y 0 of xf.
## rings: [how far in from the box's side, height as a share of h, extra height in metres].
const DRIFT := [[-0.80, 0.0, -0.06], [-0.42, 0.05, 0.0], [-0.16, 0.16, 0.0], [0.03, 0.42, 0.0], [0.05, 0.66, 0.0],
	[-0.03, 0.84, 0.0], [0.05, 0.96, 0.0], [0.24, 1.0, 0.05], [0.60, 1.0, 0.09], [1.2, 1.0, 0.08], [2.2, 1.0, 0.04]]
const BLANKET := [[0.05, 0.0, -0.10], [-0.07, 0.0, -0.10], [-0.13, 0.0, -0.01], [-0.10, 0.0, 0.08], [0.05, 0.0, 0.15], [0.35, 0.0, 0.17], [1.2, 0.0, 0.16], [3.0, 0.0, 0.17]]

func _mound(buf: Buf, xf: Transform3D, hx: float, hz: float, h: float, rings: Array, rough := 1.0, corner := 0.5, rise := 0.0) -> void:
	var rc := minf(corner, minf(hx, hz) * 0.8)
	var core: Array = []   # [corner centre, outward] once round
	var step := 0.42
	for side in 4:
		var a: float = [0.0, PI / 2.0, PI, PI * 1.5][side]
		var c := Vector2([hx, -hx, -hx, hx][side], [hz, hz, -hz, -hz][side]) - Vector2([rc, -rc, -rc, rc][side], [rc, rc, -rc, -rc][side])
		for k in 5:
			core.append([c, Vector2.from_angle(a + PI / 2.0 * k / 4.0)])
		var c2 := Vector2([-hx, -hx, hx, hx][side], [hz, -hz, -hz, hz][side]) - Vector2([-rc, -rc, rc, rc][side], [rc, -rc, -rc, rc][side])
		var o := Vector2.from_angle(a + PI / 2.0)
		var m := int(c.distance_to(c2) / step)
		for k in range(1, m):
			core.append([c.lerp(c2, float(k) / m), o])
	var rows: Array = []
	var inner := minf(hx, hz) - 0.02
	for r: Array in rings:
		var row := PackedVector3Array()
		var d: float = minf(r[0], inner)
		for e: Array in core:
			var c: Vector2 = e[0]
			var o: Vector2 = e[1]
			var over := maxf(d - rc, 0.0)
			c = Vector2(signf(c.x) * maxf(absf(c.x) - over, 0.0), signf(c.y) * maxf(absf(c.y) - over, 0.0))
			var p2 := c + o * maxf(rc - d, 0.0)
			var y: float = h * r[1] + r[2]
			var w := xf * Vector3(p2.x, y, p2.y)
			var out3 := (xf.basis * Vector3(o.x, 0, o.y)).normalized()
			var lee := Vector2(out3.x, out3.z).dot(WIND)
			var wob := _n(w * Vector3(0.9, 0.5, 0.9)) * 0.20 + _n(w * 2.6 + Vector3(9, 0, 0)) * 0.07
			if h > 0.5:   # the lee side hangs over in a lip, the windward side leans back
				wob += maxf(lee, 0.0) * (0.12 if r[1] > 0.8 and r[0] < 0.1 else (-0.10 if r[1] > 0.3 and r[1] < 0.8 else 0.0))
				wob += minf(lee, 0.0) * 0.16 * r[1]
			if r[1] == 0.0 and h > 0.5:
				wob = absf(wob) * 1.6
			w += out3 * wob * rough * (1.0 if d < 1.0 else 0.3)
			w.y += _n(w * 0.7 + Vector3(0, 40, 0)) * (0.16 if h > 0.5 else 0.05) * rough * (r[1] if h > 0.5 else 1.0 if r[0] > 0.0 else 0.4)
			if rise > 0.0:   # banks past the edge of play: an uneven crest
				w.y += maxf(_n(Vector3(w.x, 77.0, w.z) * 0.42) + 0.15, 0.0) * rise * r[1]
			row.append(w)
		rows.append(row)
	# close the top along the middle line
	var last: PackedVector3Array = rows[-1]
	var mid := PackedVector3Array()
	var cy := 0.0
	for p in last:
		cy += p.y / last.size()
	var ln := Vector2(maxf(hx - inner, 0.0), maxf(hz - inner, 0.0))
	for e: Array in core:
		var c: Vector2 = e[0]
		var q := Vector2(clampf(c.x, -ln.x, ln.x), clampf(c.y, -ln.y, ln.y))
		var w := xf * Vector3(q.x, 0, q.y)
		mid.append(Vector3(w.x, cy, w.z))
	rows.append(mid)
	buf.sheet(rows, true, true)


func _drifts() -> void:
	var sides := {}
	for n in map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if b.material != map.snow or not b.visible or not b.use_collision or b.size.y == 3.0:
			continue
		b.visible = false
		var g := b.global_position
		var key := "in"
		if maxf(absf(g.x), absf(g.z)) > 36.0:
			key = ("e" if g.x > 0 else "w") if absf(g.x) > absf(g.z) else ("s" if g.z > 0 else "n")
		if not sides.has(key):
			sides[key] = Buf.new()
		var xf := Transform3D(b.global_transform.basis, g - Vector3.UP * b.size.y / 2.0)
		_mound(sides[key], xf, b.size.x / 2.0, b.size.z / 2.0, b.size.y, DRIFT, 1.0, 0.55, 0.0 if key == "in" else 1.3)
	for k in sides:
		_put(sides[k], _snow_mat, "Drifts_" + k, 0.0, true)


# ------------------------------------------------------------- snow at the foot of things

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


func _snow_under(p: Vector3) -> bool:
	var hit := _ray(Vector3(p.x, 1.2, p.z), Vector3(p.x, -0.6, p.z))
	return not hit.is_empty() and hit.collider is CSGBox3D and (hit.collider as CSGBox3D).material == map.snow and absf(hit.position.y) < 0.06


func _foot_snow() -> void:
	var bufs := {}
	for n in map.find_children("*", "CSGShape3D", true, false):
		var b := n as CSGShape3D
		if not b.use_collision or b.get("material") == map.snow:
			continue
		var g := b.global_transform
		if g.basis.y.normalized().y < 0.99:
			continue
		var faces: Array = []   # [from, to, outward, most height]
		if b is CSGBox3D:
			var s := (b as CSGBox3D).size
			var foot := g.origin.y - s.y / 2.0
			if foot > 0.15 or g.origin.y + s.y / 2.0 < 0.35 or minf(s.x, s.z) < 0.12:
				continue
			var top := g.origin.y + s.y / 2.0
			var x := g.basis.x.normalized() * s.x / 2.0
			var z := g.basis.z.normalized() * s.z / 2.0
			var o := Vector3(g.origin.x, 0, g.origin.z)
			for f in [[x, z], [-x, -z], [z, -x], [-z, x]]:
				faces.append([o + f[0] - f[1], o + f[0] + f[1], (f[0] as Vector3).normalized(), top])
		elif b is CSGPolygon3D and (b as CSGPolygon3D).polygon.size() == 3:
			var w := b as CSGPolygon3D
			var ex := g.basis.x.normalized() * w.polygon[1].x
			var ez := g.basis.z.normalized()
			faces.append([g.origin, g.origin + ex, ez, w.polygon[2].y])
			faces.append([g.origin + ex - ez * w.depth, g.origin - ez * w.depth, -ez, w.polygon[2].y])
		var key := "%d_%d" % [floori(g.origin.x / 30.0), floori(g.origin.z / 30.0)]
		if not bufs.has(key):
			bufs[key] = Buf.new()
		for f in faces:
			_foot_face(bufs[key], b, f[0], f[1], f[2], f[3])
	for k in bufs:
		_put(bufs[k], _snow_mat, "FootSnow_" + k)


func _foot_face(buf: Buf, b: CSGShape3D, a: Vector3, z: Vector3, out: Vector3, top: float) -> void:
	var ln := a.distance_to(z)
	if ln < 0.6:
		return
	var steps := maxi(2, int(round(ln / 0.35)))
	var ok: Array = []
	for k in steps + 1:
		var q := a.lerp(z, clampf(float(k) / steps, 0.02, 0.98))
		q.y = 0.0
		var good := _snow_under(q + out * 0.35)
		if good:
			var hit := _ray(q + out * 0.35 + Vector3.UP * 0.22, q - out * 0.1 + Vector3.UP * 0.22)
			good = not hit.is_empty() and hit.collider == b
		ok.append(good)
	var from := 0
	while from <= steps:
		if not ok[from]:
			from += 1
			continue
		var to := from
		while to < steps and ok[to + 1]:
			to += 1
		if to - from >= 2:
			_bank(buf, a.lerp(z, float(from) / steps), a.lerp(z, float(to) / steps), out, top, ln * (to - from) / steps)
		from = to + 1


## Snow blown up against a face, thicker on the lee side and in the middle of long walls.
func _bank(buf: Buf, a: Vector3, z: Vector3, out: Vector3, top: float, ln: float) -> void:
	var lee := Vector2(out.x, out.z).dot(WIND)
	var h := minf(remap(lee, -1.0, 1.0, 0.32, 0.56), top * 0.5)
	var w := remap(lee, -1.0, 1.0, 0.75, 1.25) * minf(1.0, 0.55 + ln * 0.08)
	var n := maxi(3, int(ln / 0.3))
	var rows: Array = []
	var share := [0.0, 0.12, 0.30, 0.55, 0.8, 1.0]
	for s: float in share:
		var row := PackedVector3Array()
		for k in n + 1:
			var t := float(k) / n
			var p := a.lerp(z, t)
			var ends := smoothstep(0.0, minf(0.7, ln * 0.35), minf(t, 1.0 - t) * ln + 0.10)
			var big := clampf(0.62 + _n(p * 0.75 + out * 3.0) * 1.0, 0.15, 1.15)
			var hh := h * big * ends
			var ww := (w * (0.55 + big * 0.55) + _n(p * 2.2) * 0.12) * (0.35 + 0.65 * ends)
			var y := hh * pow(1.0 - s, 1.7) + _n(p * 1.9 + out * s * 2.0) * 0.03 * (1.0 - s) - 0.035 * s
			row.append(Vector3(p.x, y, p.z) + out * (-0.10 + s * (ww + 0.10)))
		rows.append(row)
	buf.sheet(rows, false, (z - a).cross(Vector3.UP).dot(out) > 0.0)


# --------------------------------------------------------------- roofs, cornices, icicles

func _roofs() -> void:
	var buf := Buf.new()
	for r in [[Vector3(0, 7.4, 0), 7.4, 5.4], [Vector3(22, 4.3, 0), 5.3, 4.3], [Vector3(-22, 4.3, 0), 5.3, 4.3], [Vector3(-6, 5.4, -33), 7.4, 4.4]]:
		_mound(buf, Transform3D(Basis.IDENTITY, r[0]), r[1], r[2], 0.0, BLANKET, 1.0, 0.35)
	_mound(buf, Transform3D(Basis.IDENTITY, Vector3(12, 3.5, 0)), 4.65, 1.85, 0.0, BLANKET, 0.8, 0.3)   # east corridor
	_put(buf, _snow_mat, "RoofSnow", 0.0, false)


func _cornices() -> void:
	var buf := Buf.new()
	for s in [1.0, -1.0]:   # both lips of the crevasse, broken at the bridges
		var z: float = map.CREV_Z + s * map.CREV_W / 2.0
		for r in [[-29.6, -11.8], [-8.2, 8.2], [11.8, 29.6]]:
			_lip(buf, Vector3(r[0], 0, z), Vector3(r[1], 0, z), Vector3(0, 0, -s), 1.0)
	# the west corridor's roof is a walkway: only its edges
	_lip(buf, Vector3(-17, 3.5, -1.85), Vector3(-7.4, 3.5, -1.85), Vector3(0, 0, -1), 0.55)
	_lip(buf, Vector3(-17, 3.5, 1.85), Vector3(-13.5, 3.5, 1.85), Vector3(0, 0, 1), 0.55)
	_lip(buf, Vector3(-10.5, 3.5, 1.85), Vector3(-7.4, 3.5, 1.85), Vector3(0, 0, 1), 0.55)
	_put(buf, _snow_mat, "Cornices")


## Snow curling over an edge from a to b; out points into the drop.
func _lip(buf: Buf, a: Vector3, z: Vector3, out: Vector3, size: float) -> void:
	var prof := [[-0.75, -0.02], [-0.40, 0.035], [-0.12, 0.065], [0.06, 0.05], [0.15, -0.03], [0.15, -0.13], [0.07, -0.26], [0.01, -0.44], [-0.05, -0.62]]
	var ln := a.distance_to(z)
	var n := int(ln / 0.28)
	var rows: Array = []
	for q: Array in prof:
		var row := PackedVector3Array()
		for k in n + 1:
			var t := float(k) / n
			var p := a.lerp(z, t)
			var ends := smoothstep(0.0, 0.8, minf(t, 1.0 - t) * ln)
			var big := (0.75 + _n(p * 0.9 + out) * 0.9) * size
			var x: float = q[0] * (big if q[0] > 0.0 else 1.0) * lerpf(0.2, 1.0, ends) + (0.02 if q[0] > 0.0 else 0.0)
			var y: float = q[1] * (big if q[1] < 0.0 else 1.0) * ends - (0.03 * (1.0 - ends))
			row.append(p + out * (x + _n(p * 2.7) * 0.04 * ends) + Vector3.UP * y)
		rows.append(row)
	buf.sheet(rows, false, (z - a).cross(Vector3.UP).dot(out) > 0.0)


func _icicles() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.80, 0.92)
	m.roughness = 0.12
	m.metallic_specular = 0.7
	m.rim_enabled = true
	m.rim = 0.7
	m.rim_tint = 0.2
	var hut_rows := func(c: Vector3, hx: float, hz: float, y: float) -> Array:
		return [[c + Vector3(-hx, y, hz), c + Vector3(hx, y, hz)], [c + Vector3(-hx, y, -hz), c + Vector3(hx, y, -hz)],
			[c + Vector3(-hx, y, -hz), c + Vector3(-hx, y, hz)], [c + Vector3(hx, y, -hz), c + Vector3(hx, y, hz)]]
	var sets := {
		"Lab": hut_rows.call(Vector3.ZERO, 7.34, 5.34, 7.02),
		"East": hut_rows.call(Vector3(22, 0, 0), 5.24, 4.24, 4.02),
		"West": hut_rows.call(Vector3(-22, 0, 0), 5.24, 4.24, 4.02),
		"Garage": hut_rows.call(Vector3(-6, 0, -33), 7.34, 4.34, 5.02),
		"RadarTower": hut_rows.call(Vector3(24, 0, -34), 3.12, 3.12, 4.71),
		"FuelTower": hut_rows.call(Vector3(-28, 0, -33), 3.12, 3.12, 4.71),
		"Crevasse": [],
	}
	for s in [1.0, -1.0]:
		var z: float = map.CREV_Z + s * (map.CREV_W / 2.0 - 0.10)
		for r in [[-22.0, -12.2], [-7.8, 7.8], [12.2, 22.0]]:
			sets.Crevasse.append([Vector3(r[0], -0.10, z), Vector3(r[1], -0.10, z)])
	for x in [-10.0, 10.0]:
		for e in [-1.55, 1.55]:
			sets.Crevasse.append([Vector3(x + e, -0.48, -21.8), Vector3(x + e, -0.48, -18.2)])
	for k in sets:
		var buf := Buf.new()
		for r in sets[k]:
			_icicle_row(buf, r[0], r[1])
		_put(buf, m, "Icicles_" + k, 46.0)


func _icicle_row(buf: Buf, a: Vector3, z: Vector3) -> void:
	var ln := a.distance_to(z)
	var t := _rng.randf_range(0.1, 0.5)
	while t < ln:
		var p := a.lerp(z, t / ln)
		var thick := _noise.get_noise_2d(p.x * 1.3 + p.z * 1.3, p.y * 9.0)   # they hang in clusters
		if thick > -0.12:
			var l := _rng.randf_range(0.10, 0.30) + maxf(thick, 0.0) * _rng.randf_range(0.2, 1.0)
			var r := 0.018 + l * 0.045
			var lean := Vector3(_rng.randf_range(-0.03, 0.03), 0, _rng.randf_range(-0.03, 0.03))
			var rows: Array = []
			for q in [[0.0, 1.25], [0.25, 0.8], [0.6, 0.45], [1.0, 0.03]]:
				var row := PackedVector3Array()
				for s in 5:
					var d: Vector2 = Vector2.from_angle(TAU * s / 5.0) * r * float(q[1])
					row.append(p + Vector3(d.x, -l * q[0], d.y) + lean * q[0])
				rows.append(row)
			buf.sheet(rows, true)
		t += _rng.randf_range(0.10, 0.26)


# ----------------------------------------------------------------- inside walls

func _indoors(p: Vector3) -> bool:
	for a: AABB in map.shelters:
		if a.position.y > -2.0 and a.has_point(p):
			return true
	return false


## Painted boards a centimetre in front of the inside faces: grey-green to waist height, cream over it.
func _liners() -> void:
	var buf := Buf.new()
	var strip := Buf.new()
	var low := Color(0.44, 0.60, 0.62)
	for n in map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if (b.material != map.hut and b.material != map.hut_dark) or not b.use_collision or not b.visible:
			continue
		var g := b.global_position
		var s := b.size
		if g.z < -26.0 or s.y < 0.45:   # the garage stays bare metal
			continue
		var thin := minf(s.x, s.z)
		if thin > 0.45 or thin < 0.25 or maxf(s.x, s.z) < 0.5:
			continue
		var along := Vector3.RIGHT if s.x > s.z else Vector3.BACK
		var out := Vector3.BACK if s.x > s.z else Vector3.RIGHT
		var ln := maxf(s.x, s.z)
		for sg in [1.0, -1.0]:
			var o: Vector3 = out * sg
			if not _indoors(g + o * (thin / 2.0 + 0.25)):
				continue
			var x := along if along.cross(Vector3.UP).dot(o) > 0.0 else -along
			var face := Vector3(g.x, 0, g.z) + o * (thin / 2.0 + 0.011) - x * ln / 2.0
			var y0 := maxf(g.y - s.y / 2.0, 0.1)
			var y1 := g.y + s.y / 2.0
			var two_floors := absf(g.x) < 7.5   # the lab; huts and corridors are one storey
			for band in ([[0.1, 1.2, low], [1.2, 3.5, Color.WHITE], [3.5, 4.7, low], [4.7, 7.0, Color.WHITE]] if two_floors else [[0.1, 1.2, low], [1.2, 7.0, Color.WHITE]]):
				var a := maxf(y0, band[0])
				var z := minf(y1, band[1])
				if z - a > 0.01:
					buf.quad(face + Vector3.UP * a, x * ln, Vector3.UP * (z - a), Rect2(0, 0, 1, 1), [band[2], band[2]])
			for h in [1.2, 4.7]:
				if y0 < h - 0.3 and y1 > h + 0.3:
					strip.quad(face + o * 0.006 + Vector3.UP * (h - 0.03), x * ln, Vector3.UP * 0.06)
	var boards := RM.surface("antarctica", "liner", 2.4, {"grime": 0.35, "macro": 0.2, "tint": Color(0.95, 0.92, 0.86)})
	boards.set_shader_parameter("detail", 0.0)   # its turned second copy crossed the boards like a weave
	_put(buf, boards, "InsideWalls")
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.10, 0.09)
	dark.roughness = 0.6
	_put(strip, dark, "InsideRail", 40.0)


# ------------------------------------------------------------------ windows and lamps

func _windows() -> void:
	var spots: Array = []   # [middle on the wall's centre line, outward, wide, high]
	for s in [1.0, -1.0]:
		for x in [-3.1, 3.1]:
			spots.append([Vector3(s * 22 + x, 1.95, 4.0), Vector3.BACK, 1.3, 0.95])
		spots.append([Vector3(s * 27, 2.0, -1.2), Vector3.RIGHT * s, 1.3, 0.95])
		for x in [8.6, 15.4]:
			spots.append([Vector3(s * x, 1.95, 1.7), Vector3.BACK, 0.95, 0.75])
			spots.append([Vector3(s * x, 1.95, -1.7), Vector3.FORWARD, 0.95, 0.75])
		for x in [-3.3, 3.3]:
			spots.append([Vector3(s * 22 + x, 2.75, -4.0), Vector3.FORWARD, 1.2, 0.7])
	for x in [-5.4, -2.35, 0.75]:
		spots.append([Vector3(x, 5.3, 5.0), Vector3.BACK, 1.4, 1.05])
		spots.append([Vector3(-x, 5.3, -5.0), Vector3.FORWARD, 1.4, 1.05])
	spots.append([Vector3(3.5, 5.3, 5.0), Vector3.BACK, 1.4, 1.05])
	spots.append([Vector3(-3.5, 5.3, -5.0), Vector3.FORWARD, 1.4, 1.05])
	spots.append([Vector3(7.0, 5.3, 2.2), Vector3.RIGHT, 1.4, 1.05])
	spots.append([Vector3(7.0, 5.3, -2.2), Vector3.RIGHT, 1.4, 1.05])
	spots.append([Vector3(-7.0, 5.3, 3.1), Vector3.LEFT, 1.2, 1.05])
	for x in [-10.5, -6.0, -1.5]:
		spots.append([Vector3(x, 3.6, -37.0), Vector3.FORWARD, 1.5, 0.7])
	var glass := Buf.new()
	var frame := Buf.new()
	var snow := Buf.new()
	var i := 0
	for q in spots:
		var c: Vector3 = q[0]
		var out: Vector3 = q[1]
		var w: float = q[2]
		var h: float = q[3]
		var u := Vector3.UP.cross(out).normalized()
		for sg in [1.0, -1.0]:
			var o: Vector3 = out * sg
			var x: Vector3 = u * sg
			var face := _wall_face(c, o, x, w, h)
			if face == Vector3.INF:
				continue
			var cell := Rect2((i * 7 + 2) % 4 * 0.25 + 0.002, 0.0 if sg > 0 else 0.5, 0.246, 0.498)
			glass.quad(face + o * 0.028 - x * w / 2.0 - Vector3.UP * h / 2.0, x * w, Vector3.UP * h, cell)
			for e in [-1.0, 1.0]:
				frame.box(face + o * 0.035 + x * e * (w / 2.0 + 0.035), x * 0.09, Vector3.UP * (h + 0.16), o * 0.09)
				frame.box(face + o * 0.035 + Vector3.UP * e * (h / 2.0 + 0.035), x * (w + 0.14), Vector3.UP * 0.09, o * (0.09 if e > 0 else 0.15))
			if sg > 0:   # snow on the sill and the frame's head
				_ledge(snow, face - Vector3.UP * (h / 2.0 + 0.0), x, o, w, 0.10, 0.09)
				_ledge(snow, face + Vector3.UP * (h / 2.0 + 0.075), x, o, w + 0.1, 0.09, 0.07)
		i += 1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.06, 0.07)
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission_texture = load(TEX + "windows.png")
	m.emission_energy_multiplier = 2.6
	_put(glass, m, "Windows")
	_put(frame, RM.surface("trim", "tr_galv", 0.8, {"grime": 0.3, "tint": Color(0.62, 0.64, 0.68)}), "WindowFrames")
	_put(snow, _snow_mat, "SillSnow", 50.0)


## The wall's face at c looking along o, or INF where there isn't flat wall behind the whole window.
func _wall_face(c: Vector3, o: Vector3, x: Vector3, w: float, h: float) -> Vector3:
	var at := Vector3.INF
	for d in [Vector2(0, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p: Vector3 = c + x * d.x * (w / 2.0 + 0.06) + Vector3.UP * d.y * (h / 2.0 + 0.06)
		var hit := _ray(p + o * 0.75, p)
		if hit.is_empty() or not hit.collider is CSGBox3D:
			return Vector3.INF
		var m: Material = (hit.collider as CSGBox3D).material
		var off: float = (hit.position - c).dot(o)
		if (m != map.hut and m != map.hut_dark) or off > 0.26 or off < 0.1:
			return Vector3.INF
		at = c + o * off
	return at


## A little roll of snow lying on a ledge.
func _ledge(buf: Buf, p: Vector3, x: Vector3, o: Vector3, w: float, deep: float, high: float) -> void:
	var rows: Array = []
	for q in [[0.0, 1.0], [0.55, 0.95], [0.95, 0.55], [1.05, 0.0]]:
		var row := PackedVector3Array()
		for k in 9:
			var t := k / 8.0 - 0.5
			var big := (0.75 + _n((p + x * t * w) * 3.0) * 0.7) * (1.0 - pow(absf(t * 2.0), 6.0))
			row.append(p + x * t * w + o * (deep * q[0]) + Vector3.UP * (high * q[1] * big))
		rows.append(row)
	buf.sheet(rows, false, x.cross(Vector3.UP).dot(o) > 0.0)


## Doorways that lead outside: a lamp over each and the light of the room falling on the snow.
func _doors() -> void:
	var doors := [   # middle of the door's foot on the outside face, outward, width, lamp height
		[Vector3(3.5, 0, 5.2), Vector3.BACK, 2.4, 3.72], [Vector3(-3.5, 0, -5.2), Vector3.FORWARD, 2.4, 3.72],
		[Vector3(22, 0, 4.18), Vector3.BACK, 2.2, 3.25], [Vector3(-22, 0, 4.18), Vector3.BACK, 2.2, 3.25],
		[Vector3(22, 0, -4.18), Vector3.FORWARD, 2.2, 3.25], [Vector3(-22, 0, -4.18), Vector3.FORWARD, 2.2, 3.25],
		[Vector3(-6.7, 0, -28.8), Vector3.BACK, 7.0, 4.5], [Vector3(1.2, 0, -33), Vector3.RIGHT, 2.4, 3.5],
	]
	var body := Buf.new()
	var lit := Buf.new()
	var pool := Buf.new()
	for d in doors:
		var p: Vector3 = d[0]
		var o: Vector3 = d[1]
		var u := Vector3.UP.cross(o).normalized()
		var lp: Vector3 = p + Vector3.UP * float(d[3]) + o * 0.12
		body.box(lp + Vector3.UP * 0.10, u * 0.62, Vector3.UP * 0.07, o * 0.34)      # hood
		body.box(lp - o * 0.08, u * 0.5, Vector3.UP * 0.2, o * 0.10)
		lit.box(lp + Vector3.UP * 0.02 + o * 0.03, u * 0.44, Vector3.UP * 0.10, o * 0.12)
		# halo on the wall round the lamp, then the pool on the snow
		_glow_sheet(pool, lp - o * 0.10 + Vector3.UP * 0.0, u, Vector3.UP, 1.5, 0.9, 0.55)
		_pool(pool, p + Vector3.UP * 0.03, u, o, d[2], 6.5 if d[2] > 4.0 else 5.0)
	for h: Vector3 in map.heaters:   # firelight round the burning barrels
		_glow_sheet(pool, h + Vector3.UP * 0.035, Vector3.RIGHT, Vector3.FORWARD, 3.0, 3.0, 0.42)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.17, 0.19)
	dark.metallic = 0.4
	dark.roughness = 0.5
	_put(body, dark, "DoorLamps", 60.0)
	_put(lit, map.glow(Color(1.0, 0.72, 0.38), 5.0), "DoorLampGlass", 90.0)
	var add := StandardMaterial3D.new()
	add.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	add.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	add.vertex_color_use_as_albedo = true
	add.disable_fog = true
	add.cull_mode = BaseMaterial3D.CULL_DISABLED
	_put(pool, add, "WarmPools", 70.0)


const WARM := Color(1.0, 0.47, 0.16)

func _pool(buf: Buf, p: Vector3, u: Vector3, o: Vector3, w: float, reach: float) -> void:
	var base := buf.v.size()
	var nx := 14
	var nz := 14
	for j in nz + 1:
		for k in nx + 1:
			var t := float(j) / nz
			var s := float(k) / nx * 2.0 - 1.0
			var half := w * 0.5 + 0.35 + t * reach * 0.42
			var edge := 1.0 - smoothstep(0.35, 1.0, absf(s))
			var a := edge * pow(1.0 - t, 1.6) * smoothstep(0.0, 0.03, t + 0.012) * 0.62
			buf.v.append(p + u * s * half + o * (t * reach + 0.02))
			buf.n.append(Vector3.UP)
			buf.uv.append(Vector2.ZERO)
			buf.c.append(Color(WARM.r * a, WARM.g * a, WARM.b * a, 1.0))
	_grid_idx(buf, base, nx, nz)


## A soft oval of light lying on a surface: half sizes a (along u) and b (along v).
func _glow_sheet(buf: Buf, p: Vector3, u: Vector3, v: Vector3, a: float, b: float, k0: float) -> void:
	var base := buf.v.size()
	var n := 14
	for j in n + 1:
		for k in n + 1:
			var x := float(k) / n * 2.0 - 1.0
			var y := float(j) / n * 2.0 - 1.0
			var f := pow(maxf(1.0 - Vector2(x, y).length(), 0.0), 1.7) * k0
			buf.v.append(p + u * x * a + v * y * b)
			buf.n.append(Vector3.UP)
			buf.uv.append(Vector2.ZERO)
			buf.c.append(Color(WARM.r * f, WARM.g * f, WARM.b * f, 1.0))
	_grid_idx(buf, base, n, n)


func _grid_idx(buf: Buf, base: int, nx: int, nz: int) -> void:
	for j in nz:
		for k in nx:
			var a := base + j * (nx + 1) + k
			buf.i.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])


## The room lamps had no lamp to come from: enamel shades on cords, and the beacon on the fuel
## tower hung in the air: a mast at the deck's corner with an arm out to it.
func _pendants() -> void:
	var body := Buf.new()
	var lit := Buf.new()
	for q in [[Vector3(3, 6.1, 0), 7.0], [Vector3(-3, 6.35, 0), 7.0], [Vector3(22, 3.42, 0), 4.0], [Vector3(-22, 3.42, 0), 4.0],
			[Vector3(-6, 4.45, -33), 5.0], [Vector3(12, 3.0, 0), 3.2], [Vector3(-12, 3.0, 0), 3.2]]:
		var p: Vector3 = q[0]
		var top: float = q[1]
		body.box(Vector3(p.x, (p.y + 0.12 + top) / 2.0, p.z), Vector3.RIGHT * 0.025, Vector3.UP * (top - p.y - 0.12), Vector3.BACK * 0.025)
		_turned(body, p, [[0.05, 0.17], [0.07, 0.10], [0.20, 0.04], [0.27, -0.05], [0.25, -0.05], [0.18, 0.03]])
		_turned(lit, p, [[0.03, 0.03], [0.10, 0.0], [0.11, -0.05], [0.07, -0.10], [0.0, -0.115]])
	var t := Vector3(-28, 0, -33)
	body.box(t + Vector3(-2.95, 6.2, -2.95), Vector3.RIGHT * 0.09, Vector3.UP * 2.4, Vector3.BACK * 0.09)
	var arm := Vector3(2.95, 0, 2.95)
	body.box(t + Vector3(-1.475, 7.36, -1.475), arm * 1.02, Vector3.UP * 0.06, Vector3(1, 0, -1).normalized() * 0.06)
	var enamel := StandardMaterial3D.new()
	enamel.albedo_color = Color(0.10, 0.17, 0.16)
	enamel.roughness = 0.35
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	_put(body, enamel, "LampShades", 60.0)
	_put(lit, map.glow(Color(1.0, 0.82, 0.55), 5.0), "LampBulbs", 60.0)


## A turned shape round an upright axis: [radius, height] from the top down.
func _turned(buf: Buf, p: Vector3, prof: Array) -> void:
	var rows: Array = []
	for q in prof:
		var row := PackedVector3Array()
		for s in 14:
			var d := Vector2.from_angle(TAU * s / 14.0) * float(q[0])
			row.append(p + Vector3(d.x, q[1], d.y))
		rows.append(row)
	buf.sheet(rows, true)


## Fill lamps that stand by a door or a fire take its colour instead of the cold blue.
func _warm_fills() -> void:
	for i in 40:   # light_fix.gd adds them a frame or two in
		if map.get_node_or_null("Fill") != null:
			break
		await get_tree().process_frame
	for n in map.find_children("*Fill*", "OmniLight3D", true, false):
		var l := n as OmniLight3D
		if l.name == "GunFill" or l.omni_range < 5.0:
			continue
		var p := l.global_position
		if _indoors(p) or minf(Vector2(p.x - 3.5, p.z - 7).length(), Vector2(absf(p.x) - 22, p.z - 6).length()) < 5.0:
			l.light_color = Color(1.0, 0.74, 0.46)
	# the sun's shadows: a small sun disc, so grazing snow isn't dotted with shadow noise
	map.sun.light_angular_distance = 0.0
	map.sun.shadow_blur = 0.6
	map.sun.shadow_normal_bias = 2.6
	map.sun.shadow_bias = 0.06
