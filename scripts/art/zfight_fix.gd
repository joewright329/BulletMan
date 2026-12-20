extends Node
## Stops flicker where two boxes in a map share a face (Joe 2026-12-20: "some
## graphics flicker when i look at them"). When two boxes' faces lie in the same
## plane, face the same way and overlap, the graphics card can't tell which is in
## front and they fight ("z-fighting"), flickering as you move or look around.
## Maps are built from hundreds of boxes, and later layout passes and trim kits
## put new boxes flush on old ones, so it happens all over (about 1,200 places
## across the 13 maps when this was written; tools/zfight_check.gd counts them).
## Fix: in each such pair the smaller box grows by 2 mm on every side (more, if it
## is itself paired with a box that already grew), so its face sits just in front.
## 2 mm is far too small to see or to change how anything plays.
## Maps.build adds this node to every map; it runs once the map and all its kits
## have built (two frames after the map is ready), then removes itself.

const STEP := 0.002     # metres each box in a fighting pair grows past its partner
const MAX_GROW := 0.03     # long chains (a run of steps) need more room
const EPS := 0.004      # faces this close count as the same plane
const MIN_AREA := 0.01  # square metres of overlap worth fixing


var fixed := -1   # pairs fixed, once it has run


static func attach(map: Node3D) -> void:
	var n: Node = load("res://scripts/art/zfight_fix.gd").new()
	n.name = "ZfightFix"
	map.add_child(n)


func _ready() -> void:
	var map := get_parent() as Node3D
	if not map.is_node_ready():
		await map.ready
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(map):
		fixed = 0
		for i in 3:   # growing can line a box up with another one: go round again
			var n := fix(map, EPS if i == 0 else 0.0005)   # later rounds: only faces truly level
			fixed += n
			if n == 0:
				break
		if OS.has_environment("ZF_DEBUG"):
			print("ZF FIXED %d" % fixed)


## Returns how many fighting pairs were found (and fixed).
static func fix(map: Node3D, eps := EPS) -> int:
	var list := boxes(map)
	var pairs := find_pairs(list, eps, MIN_AREA)
	if pairs.is_empty():
		return 0
	# Bigger boxes stay; smaller ones grow past every bigger partner.
	var partners := {}
	for pr in pairs:
		var a: int = pr[0]
		var b: int = pr[1]
		var big := a if _bigger(list[a], list[b]) else b
		var small := b if big == a else a
		if not partners.has(small):
			partners[small] = []
		partners[small].append(big)
	var order := range(list.size())
	order.sort_custom(func(x: int, y: int) -> bool: return _bigger(list[x], list[y]))
	var grow := {}
	for i in order:
		var g := 0.0
		for big in partners.get(i, []):
			g = maxf(g, float(grow.get(big, 0.0)) + STEP)
		if g > 0.0:
			grow[i] = minf(g, MAX_GROW)
	for i in grow.keys():
		_grow(list[i], float(grow[i]))
	return pairs.size()


static func _bigger(a: Array, b: Array) -> bool:
	var va: float = (a[1] as AABB).get_volume()
	var vb: float = (b[1] as AABB).get_volume()
	if absf(va - vb) > 0.0001:
		return va > vb
	return (a[0] as Object).get_instance_id() < (b[0] as Object).get_instance_id()


## Every solid box in the map: [node, AABB in map space, size, transform in map space].
static func boxes(map: Node3D) -> Array:
	var out: Array = []
	_collect(map, Transform3D.IDENTITY, out)
	return out


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		if not c is Node3D:
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		if not (c as Node3D).visible:
			continue
		var size := Vector3.ZERO
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh and not _see_through(c):
			size = ((c as MeshInstance3D).mesh as BoxMesh).size
		elif c is CSGBox3D and (c as CSGShape3D).is_root_shape():
			size = (c as CSGBox3D).size
		if size != Vector3.ZERO and _square(cx.basis):
			out.append([c, cx * AABB(-size / 2.0, size), size, cx])
		_collect(c, cx, out)


static func _square(b: Basis) -> bool:
	for v in [b.x, b.y, b.z]:
		var n: Vector3 = (v as Vector3).normalized()
		if maxf(absf(n.x), maxf(absf(n.y), absf(n.z))) < 0.999:
			return false
	return true


static func _see_through(m: MeshInstance3D) -> bool:
	if m.transparency > 0.0:
		return true
	var mat := m.material_override
	if mat == null and m.mesh and m.mesh.get_surface_count() > 0:
		mat = m.mesh.surface_get_material(0)
	return mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


## Pairs [i, j, area, axis, centre] of boxes with an overlapping shared face.
static func find_pairs(list: Array, eps: float, min_area: float) -> Array:
	var grid := {}
	for i in list.size():
		var bb: AABB = list[i][1]
		for gx in range(floori(bb.position.x / 4.0), floori(bb.end.x / 4.0) + 1):
			for gz in range(floori(bb.position.z / 4.0), floori(bb.end.z / 4.0) + 1):
				var k := Vector2i(gx, gz)
				if not grid.has(k):
					grid[k] = []
				grid[k].append(i)
	var seen := {}
	var out: Array = []
	for k in grid.keys():
		var cell: Array = grid[k]
		for ai in cell.size():
			for bi in range(ai + 1, cell.size()):
				var i: int = cell[ai]
				var j: int = cell[bi]
				var key := Vector2i(mini(i, j), maxi(i, j))
				if seen.has(key):
					continue
				seen[key] = true
				var r := _coplanar(list[i][1], list[j][1], eps)
				if r[0] > min_area:
					out.append([i, j, r[0], r[1], r[2]])
	return out


static func _coplanar(a: AABB, b: AABB, eps: float) -> Array:
	var best := [0.0, "", Vector3.ZERO]
	for ax in 3:
		for side in [0, 1]:
			var pa: float = a.position[ax] if side == 0 else a.end[ax]
			var pb: float = b.position[ax] if side == 0 else b.end[ax]
			if absf(pa - pb) > eps:
				continue
			if ax == 1 and side == 0 and pa < 0.05:
				continue   # undersides on the ground: never seen
			var o1 := (ax + 1) % 3
			var o2 := (ax + 2) % 3
			var w := minf(a.end[o1], b.end[o1]) - maxf(a.position[o1], b.position[o1])
			var h := minf(a.end[o2], b.end[o2]) - maxf(a.position[o2], b.position[o2])
			if w > 0.0 and h > 0.0 and w * h > best[0]:
				var c := Vector3.ZERO
				c[ax] = pa
				c[o1] = (maxf(a.position[o1], b.position[o1]) + minf(a.end[o1], b.end[o1])) / 2.0
				c[o2] = (maxf(a.position[o2], b.position[o2]) + minf(a.end[o2], b.end[o2])) / 2.0
				best = [w * h, "xyz"[ax] + ("-" if side == 0 else "+"), c.snapped(Vector3.ONE * 0.1)]
	return best


## Grow a box by g metres on every side (in map space), whatever its scale.
static func _grow(entry: Array, g: float) -> void:
	var node: Node3D = entry[0]
	var size: Vector3 = entry[2]
	var xf: Transform3D = entry[3]
	var local := Vector3(g / maxf(xf.basis.x.length(), 0.0001), g / maxf(xf.basis.y.length(), 0.0001),
		g / maxf(xf.basis.z.length(), 0.0001)) * 2.0
	if node is CSGBox3D:
		(node as CSGBox3D).size = size + local
	elif node is MeshInstance3D:
		var mesh := ((node as MeshInstance3D).mesh as BoxMesh).duplicate() as BoxMesh  # may be shared
		mesh.size = size + local
		(node as MeshInstance3D).mesh = mesh
