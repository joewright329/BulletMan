extends RefCounted
## Mesh builder for the Sunny Lagoon dressing (scripts/art/detail/beach.gd): collects boxes,
## tubes, strips and grids into one mesh per material. No collision.

var v := PackedVector3Array()
var n := PackedVector3Array()
var u := PackedVector2Array()
var c := PackedColorArray()


## One triangle, turned to face its normals.
func tri(p: Array, nr: Array, uv: Array, col: Array) -> void:
	var order := [0, 1, 2]
	if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(nr[0] + nr[1] + nr[2]) > 0.0:
		order = [0, 2, 1]
	for i: int in order:
		v.append(p[i])
		n.append(nr[i])
		u.append(uv[i])
		c.append(col[i])


func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nr: Vector3, uv: Array, col: Color) -> void:
	tri([a, b, d], [nr, nr, nr], [uv[0], uv[1], uv[2]], [col, col, col])
	tri([a, d, e], [nr, nr, nr], [uv[0], uv[2], uv[3]], [col, col, col])


## A flat patch with a colour, facing nr.
func patch(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nr: Vector3, col: Color) -> void:
	quad(a, b, d, e, nr, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], col)


## A single three-cornered leaf, flag or flap with one normal.
func leaf(a: Vector3, b: Vector3, d: Vector3, nr: Vector3, ca: Color, cb: Color, cd: Color) -> void:
	tri([a, b, d], [nr, nr, nr], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [ca, cb, cd])


## A board: grain runs along its x. The pictures hold 8 boards of 1/8 height each; row picks one.
func board(xf: Transform3D, size: Vector3, col: Color, row := 0, tile := 1.5) -> void:
	var h := size * 0.5
	var v0 := (float(row % 8) + 0.1) / 8.0
	var v1 := (float(row % 8) + 0.9) / 8.0
	var du := size.x / tile
	var u0 := fmod(row * 0.37, 1.0)
	var bs := xf.basis.orthonormalized()
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var d := Vector3.ZERO
			d[ax] = s
			var a := Vector3.ZERO   # across the grain
			var l := Vector3.ZERO   # along it
			if ax == 0:
				a.y = 1.0
				l.z = 1.0
			elif ax == 1:
				a.z = 1.0
				l.x = 1.0
			else:
				a.y = 1.0
				l.x = 1.0
			var uu := du if ax != 0 else 0.06
			var o := d * h
			quad(xf * (o - l * h - a * h), xf * (o + l * h - a * h), xf * (o + l * h + a * h), xf * (o - l * h + a * h), bs * d,
				[Vector2(u0, v0), Vector2(u0 + uu, v0), Vector2(u0 + uu, v1), Vector2(u0, v1)], col)


## A board from a to b (its middle line), w wide and t thick; up is the thick way.
func beam(a: Vector3, b: Vector3, w: float, t: float, up: Vector3, col: Color, row := 0) -> void:
	var x := (b - a).normalized()
	var z := x.cross(up).normalized()
	board(Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3((b - a).length(), t, w), col, row)


## A round pole or rope along points; radii and colours per point. cap closes the far end.
func tube(pts: Array, radii: Array, cols: Array, sides := 7, cap := true, uv_len := 1.0) -> void:
	var rings: Array = []
	var norms: Array = []
	var side := Vector3.ZERO
	for i in pts.size():
		var d: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - pts[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP).normalized()
		side = (side - d * side.dot(d)).normalized()
		var up := d.cross(side)
		var r: Array = []
		var q: Array = []
		for k in sides + 1:
			var a := TAU * k / sides
			var o := side * cos(a) + up * sin(a)
			q.append(o)
			r.append((pts[i] as Vector3) + o * float(radii[i]))
		rings.append(r)
		norms.append(q)
	var along := 0.0
	for i in pts.size() - 1:
		var l: float = ((pts[i + 1] as Vector3) - pts[i]).length() / uv_len
		for k in sides:
			var ua := Vector2(along, 0.125 * k / sides)
			var ub := Vector2(along + l, 0.125 * k / sides)
			var step := Vector2(0, 0.125 / sides)
			tri([rings[i][k], rings[i + 1][k], rings[i + 1][k + 1]], [norms[i][k], norms[i + 1][k], norms[i + 1][k + 1]], [ua, ub, ub + step], [cols[i], cols[i + 1], cols[i + 1]])
			tri([rings[i][k], rings[i + 1][k + 1], rings[i][k + 1]], [norms[i][k], norms[i + 1][k + 1], norms[i][k + 1]], [ua, ub + step, ua + step], [cols[i], cols[i + 1], cols[i]])
		along += l
	if cap:
		var e := pts.size() - 1
		var nr: Vector3 = ((pts[e] as Vector3) - pts[e - 1]).normalized()
		for k in sides:
			tri([pts[e], rings[e][k], rings[e][k + 1]], [nr, nr, nr], [Vector2(0.5, 0.06), Vector2(0.52, 0.02), Vector2(0.52, 0.1)], [cols[e], cols[e], cols[e]])


## A sheet through rows of points, smooth, facing `face` on the whole.
func grid(rows: Array, cols: Array, face: Vector3, uv_scale := 0.4) -> void:
	var nr: Array = []
	var last := rows.size() - 1
	for i in rows.size():
		var line: Array = []
		var w: int = rows[i].size() - 1
		for j in w + 1:
			var a: Vector3 = (rows[mini(i + 1, last)][j] as Vector3) - rows[maxi(i - 1, 0)][j]
			var b: Vector3 = (rows[i][mini(j + 1, w)] as Vector3) - rows[i][maxi(j - 1, 0)]
			var q := a.cross(b).normalized()
			line.append(q)
		nr.append(line)
	var sum := Vector3.ZERO   # one sign for the whole sheet
	for line in nr:
		for q: Vector3 in line:
			sum += q
	var s := 1.0 if sum.dot(face) >= 0.0 else -1.0
	for i in last:
		for j in rows[i].size() - 1:
			var p := [rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]]
			var q := [nr[i][j] * s, nr[i][j + 1] * s, nr[i + 1][j + 1] * s, nr[i + 1][j] * s]
			var k := [cols[i][j], cols[i][j + 1], cols[i + 1][j + 1], cols[i + 1][j]]
			var t := [Vector2(j, i) * uv_scale, Vector2(j + 1, i) * uv_scale, Vector2(j + 1, i + 1) * uv_scale, Vector2(j, i + 1) * uv_scale]
			tri([p[0], p[1], p[2]], [q[0], q[1], q[2]], [t[0], t[1], t[2]], [k[0], k[1], k[2]])
			tri([p[0], p[2], p[3]], [q[0], q[2], q[3]], [t[0], t[2], t[3]], [k[0], k[2], k[3]])


func mesh(tangents := false) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if not tangents:
		return m
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	st.generate_tangents()
	return st.commit()


## Adds it all to the map in up to four pieces (quarters), so what's behind you isn't drawn.
func put(parent: Node3D, mat: Material, name_: String, shadow := true, tangents := false, split := true) -> void:
	var parts := {}
	for i in range(0, v.size(), 3):
		var mid := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		var key := (int(mid.x > 0.0) + 2 * int(mid.z > 4.0)) if split else 0
		if not parts.has(key):
			parts[key] = get_script().new()
		var k: RefCounted = parts[key]
		for q in 3:
			k.v.append(v[i + q])
			k.n.append(n[i + q])
			k.u.append(u[i + q])
			k.c.append(c[i + q])
	for key in parts:
		var mi := MeshInstance3D.new()
		mi.name = name_
		mi.mesh = parts[key].mesh(tangents)
		mi.material_override = mat
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi, true)
