extends RefCounted
## Builds small detailed props as one mesh (graphics swarm, 2026-12-22): boxes with
## bevelled edges, tubes and turned (lathe) shapes. One draw call per prop and material.
##   var k = MeshKit.new()
##   k.box(Transform3D.IDENTITY, Vector3(1, 1, 1), Color.WHITE)
##   var mesh: ArrayMesh = k.commit()
## Meant for shaders/worn_metal.gdshader: COLOR = paint (a = shade), UV = metres on the
## face, UV2 = face size (0 = no edge that way), CUSTOM0 = glow, bare metal, edge.
## Long sides run along V, so wood grain follows a plank.

var _st := SurfaceTool.new()


func _init() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA8_UNORM)


func _v(p: Vector3, n: Vector3, c: Color, uv: Vector2, size: Vector2, custom: Color) -> void:
	_st.set_normal(n)
	_st.set_color(c)
	_st.set_uv(uv)
	_st.set_uv2(size)
	_st.set_custom(0, custom)
	_st.add_vertex(p)


## Four corners in order round the face. Turned to face `n` whichever way they were given.
func quad(p: Array, n: Array, c: Array, uv: Array, size: Vector2, cu: Array) -> void:
	var face := (p[1] - p[0] as Vector3).cross(p[2] - p[0])
	if face.length_squared() < 1e-12:
		face = (p[2] - p[0] as Vector3).cross(p[3] - p[0])
	var order := [0, 1, 2, 0, 2, 3] if face.dot(n[0] + n[2]) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		_v(p[i], n[i], c[i], uv[i], size, cu[i])


func _flat(p: Array, n: Vector3, c: Color, size: Vector2, cu: Color, flip_uv := false) -> void:
	var uv := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	if flip_uv:
		uv = [Vector2.ZERO, Vector2(0, size.x), Vector2(size.y, size.x), Vector2(size.y, 0)]
		size = Vector2(size.y, size.x)
	quad(p, [n, n, n, n], [c, c, c, c], uv, size, [cu, cu, cu, cu])


## A box with a bevel all round (b metres; 0 = sharp).
func box(xf: Transform3D, size: Vector3, c: Color, b := 0.008, glow := 0.0, bare := 0.0) -> void:
	var h := size * 0.5
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.6)
	var cu := Color(glow, bare, 0.0, 0.0)
	var cu_e := Color(glow, bare, 1.0 if glow == 0.0 else 0.0, 0.0)
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var p := []
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var pt := Vector3.ZERO
				pt[ax] = s * h[ax]
				pt[u] = q.x * (h[u] - b)
				pt[v] = q.y * (h[v] - b)
				p.append(xf * pt)
			var sz := Vector2(size[u] - b * 2.0, size[v] - b * 2.0)
			_flat(p, (xf.basis * n).normalized(), c, sz, cu, sz.x > sz.y)
		if b <= 0.0:
			continue
		# the four bevels running along this axis
		for su in [-1.0, 1.0]:
			for sv in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[u] = su
				n[v] = sv
				var p := []
				for q in [[-1, 0], [1, 0], [1, 1], [-1, 1]]:
					var pt := Vector3.ZERO
					pt[ax] = q[0] * (h[ax] - b)
					pt[u] = su * (h[u] - (b if q[1] == 0 else 0.0))
					pt[v] = sv * (h[v] - (0.0 if q[1] == 0 else b))
					p.append(xf * pt)
				_flat(p, (xf.basis * n).normalized(), c, Vector2.ZERO, cu_e)
	if b > 0.0:
		for i in 8:   # corners
			var s := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
			var a := xf * (s * Vector3(h.x, h.y - b, h.z - b))
			var d := xf * (s * Vector3(h.x - b, h.y, h.z - b))
			var e := xf * (s * Vector3(h.x - b, h.y - b, h.z))
			_flat([a, d, e, e], (xf.basis * s).normalized(), c, Vector2.ZERO, cu_e)


## A turned shape round +Y. profile: [radius, height, colour, glow, bare] per point, from
## the outside bottom inwards; each step between two points is one band.
func lathe(xf: Transform3D, profile: Array, sides := 32, turn := 0.0) -> void:
	for i in profile.size() - 1:
		var a: Array = profile[i]
		var b: Array = profile[i + 1]
		var d := Vector2(b[0] - a[0], b[1] - a[1])
		var l := d.length()
		if l < 1e-5:
			continue
		var edge := 1.0 if l < 0.016 and float(a[3]) + float(b[3]) == 0.0 else 0.0
		for s in sides:
			var p := []
			var n := []
			for q in [[0, s], [1, s], [1, s + 1], [0, s + 1]]:
				var ang: float = turn + TAU * q[1] / sides
				var o := Vector3(cos(ang), 0, sin(ang))
				var pr: Array = b if q[0] == 1 else a
				p.append(xf * (o * pr[0] + Vector3.UP * pr[1]))
				n.append((xf.basis * (o * d.y - Vector3.UP * d.x)).normalized())
			var w: float = TAU * maxf(a[0], b[0]) / sides
			var ca := Color(a[3], a[4], edge, 0)
			var cb := Color(b[3], b[4], edge, 0)
			var col: Color = b[2]
			quad(p, n, [col, col, col, col], [Vector2(s * w, 0), Vector2(s * w, l), Vector2((s + 1) * w, l), Vector2((s + 1) * w, 0)],
				Vector2(0.0, l), [ca, cb, cb, ca])


## A post or pipe between two points, capped.
func tube(a: Vector3, b: Vector3, r: float, c: Color, sides := 12, bare := 0.0, r_top := -1.0) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var l := a.distance_to(b)
	var rt := r if r_top < 0.0 else r_top
	var e := minf(0.006, rt * 0.3)
	lathe(Transform3D(Basis(side, up, side.cross(up)), a), [[0.0, 0.0, c, 0.0, bare], [r, 0.0, c, 0.0, bare],
		[rt, l - e, c, 0.0, bare], [rt - e, l, c, 0.0, bare], [0.0, l, c, 0.0, bare]], sides)


## A bolt head standing on a surface that faces `n`.
func bolt(at: Vector3, n: Vector3, r := 0.018, c := Color(0.42, 0.42, 0.42)) -> void:
	tube(at - n * 0.004, at + n * r * 0.6, r, c, 6, 0.6, r * 0.85)


func commit() -> ArrayMesh:
	_st.index()
	return _st.commit()
